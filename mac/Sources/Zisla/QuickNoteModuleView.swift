import ZislaCore
import ZislaKit
import SwiftUI

/// "Quick Notes" module: uses the system Notes app as its data source.
///
/// The left column lists existing notes from Notes (with refresh/create/delete actions); the right side
/// edits the note body in a rich-text editor. Drafts are automatically written back to Notes 0.8 s after
/// the user stops typing, enabling both viewing/editing existing notes and creating new ones — not just appending.
struct QuickNoteModuleView: View {
    @ObservedObject var model: AppModel

    @State private var draftHTML: String = "<div><br></div>"
    @State private var draftPlainText: String = ""
    @State private var noteContent: NotesAppBridge.NoteContent?
    @State private var loadedNoteID: String?
    @State private var draftLoadGeneration = 0
    @State private var editorCommand: RichNoteEditorCommand?
    @State private var isTransferTarget = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var noteSelection
    @State private var hoveredNoteID: String?

    private var service: QuickNotesService { model.quickNotes }

    var body: some View {
        HStack(spacing: 0) {
            noteListColumn
                .frame(width: 152)
            Hairline()
            editorColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: model.isIslandVisible) {
            guard model.isIslandVisible else { return }
            await service.refresh()
            reloadDraftIfNeeded()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await service.refreshIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard notification.object as? IslandPanel != nil else { return }
            Task { await service.refreshIfNeeded() }
        }
        .onChange(of: service.selectedID) { _, _ in
            cancelAndLoadDraft()
        }
        .onChange(of: service.attachmentHydrationGeneration) { _, _ in
            refreshHydratedAttachments()
        }
    }

    // MARK: - Note list

    private var noteListColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(AppLocalization.text("随记"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 4)
                Text("\(service.notes.count)")
                    .font(.islandMicro())
                    .foregroundStyle(.secondary)
                IconButton(symbol: "arrow.clockwise", help: AppLocalization.text("刷新备忘录"), size: .compact) {
                    Task { await service.refresh() }
                }
                MechanicalCircularActionButton(
                    flatSymbol: "plus",
                    iconAnimation: .penOnPaper,
                    accentColor: Color(red: 0.98, green: 0.74, blue: 0.22),
                    help: AppLocalization.text("新建随记")
                ) {
                    Task { await createNew() }
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 4)

            Group {
                if service.isLoadingList && service.notes.isEmpty && service.welcomeNote == nil {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let error = service.errorMessage, service.notes.isEmpty, service.welcomeNote == nil {
                    listErrorView(error)
                } else if service.notes.isEmpty, service.welcomeNote == nil {
                    EmptyState(symbol: "note.text", title: AppLocalization.text("备忘录暂无笔记"), detail: AppLocalization.text("点 + 新建一条"))
                } else {
                    QuickNoteListView(service: service, row: noteRow)
                        .animation(reduceMotion ? nil : ZislaMotion.selection, value: service.selectedID)
                }
            }
        }
        .padding(.trailing, 8)
    }

    private func listErrorView(_ message: String) -> some View {
        VStack(spacing: 7) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 16))
                .foregroundStyle(Color.zislaWarning)
            Text(AppLocalization.text("无法读取备忘录"))
                .font(.system(size: 10, weight: .semibold))
            Text(message)
                .font(.islandMicro())
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
            Button(AppLocalization.text("重试")) { Task { await service.refresh() } }
                .buttonStyle(IslandBorderedButtonStyle())
                .controlSize(.mini)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func noteRow(_ note: NotesAppBridge.NoteSummary, shortcutNumber: Int? = nil) -> some View {
        let selected = note.id == service.selectedID
        return Button {
            service.select(id: note.id)
            if selected && noteContent == nil {
                cancelAndLoadDraft()
            }
        } label: {
            HStack(spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title.isEmpty ? AppLocalization.text("无标题") : note.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.86))
                        .lineLimit(2)
                    HStack(spacing: 3) {
                        if note.isPasswordProtected {
                            Image(systemName: "lock.fill")
                        }
                        Text(service.isBuiltInWelcomeNote(id: note.id) ? AppLocalization.text("内置说明") : note.modifiedAt.map { relativeTime($0) } ?? "—")
                    }
                    .font(.islandMicro())
                    .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                if let shortcutNumber {
                    Text("⌘\(shortcutNumber)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                if selected {
                    SelectionGlassBackground(cornerRadius: 7)
                        .matchedGeometryEffect(id: "selected-note", in: noteSelection)
                } else if hoveredNoteID == note.id {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.fillControl)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering { hoveredNoteID = note.id }
            else if hoveredNoteID == note.id { hoveredNoteID = nil }
        }
        .contextMenu {
            if model.settingsStore.settings.desktopPinsEnabled, !service.isBuiltInWelcomeNote(id: note.id) {
                Button(AppLocalization.text("固定到桌面")) { model.desktopPins.pin(.quickNote(note.id)) }
            }
            Button(AppLocalization.text("删除"), role: .destructive) {
                Task { await service.delete(id: note.id) }
            }
        }
    }

    // MARK: - Editing

    private var editorPaneShape: UnevenRoundedRectangle {
        IslandSurfaceGeometry.moduleContentShape(
            bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
        )
    }

    private var editorColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            editorToolbar
                .frame(height: 34)
                .padding(.bottom, 2)

            if let noteContent {
                ReadOnlyNoteMetadata(
                    content: noteContent,
                    showNote: service.showSelectedNoteInNotes,
                    showAttachment: { service.showAttachmentInNotes(id: $0.id) },
                    wordCount: draftPlainText.count
                )
                .frame(height: 20)
                .padding(.bottom, 2)
            }

            if let error = service.errorMessage {
                Text(error)
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                    .textSelection(.enabled)
                    .padding(.bottom, 4)
            }

            editorPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .islandGlassSurface(
                    .input,
                    cornerRadius: IslandSurfaceGeometry.moduleInnerCornerRadius,
                    bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
                )
        }
        .padding(.leading, 10)
    }

    private var editorToolbar: some View {
        HStack(spacing: 8) {
            Image(systemName: "note.text")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text(service.selectedNote?.title ?? AppLocalization.text("随记"))
                .font(.system(size: 11, weight: .semibold))
                .fitsSingleLine()
                .truncationMode(.tail)
            if service.isLoadingNote {
                ProgressView().controlSize(.mini)
            } else if service.isSaving {
                ProgressView().controlSize(.mini)
            }
            Spacer(minLength: 6)
            RichNoteToolbar(command: $editorCommand)
                .frame(maxWidth: .infinity)
                .disabled(service.isBuiltInWelcomeNoteSelected || noteContent?.requiresNativeTextEditing == true)
            IconButton(symbol: "text.viewfinder", help: AppLocalization.text("发送到提词器"), size: .compact) {
                model.sendQuickNoteToTeleprompter(draftPlainText)
            }
            .disabled(draftPlainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            IconButton(symbol: "arrow.up.left.and.arrow.down.right", help: AppLocalization.text("展开大窗口编辑"), size: .compact) {
                (NSApp.delegate as? AppDelegate)?.openQuickNotesEditor()
            }
            IconButton(symbol: "square.and.arrow.up", help: AppLocalization.text("系统共享"), size: .compact) {
                model.share([.text(draftPlainText)])
            }
            .disabled(draftPlainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    private var editorPane: some View {
        Group {
            if noteContent?.isPasswordProtected == true {
                LockedNotePlaceholder(showNote: service.showSelectedNoteInNotes)
            } else {
                RichNoteEditor(
                    html: draftHTML,
                    noteID: loadedNoteID,
                    command: service.isBuiltInWelcomeNoteSelected ? nil : editorCommand,
                    isEditable: !service.isBuiltInWelcomeNoteSelected,
                    onCopy: model.quickNoteDidCopy,
                    nativeTextContent: noteContent,
                    onNativeTextChange: { id, edit in
                        guard let id else { return }
                        service.scheduleSave(id: id, nativeText: edit)
                        if id == loadedNoteID, id == service.selectedID {
                            draftPlainText = edit.updatedPlainText
                        }
                    }
                ) { id, html, plainText in
                    if let id, !service.isBuiltInWelcomeNote(id: id) {
                        service.scheduleSave(id: id, html: html)
                    }
                    guard id == loadedNoteID, id == service.selectedID else { return }
                    draftHTML = html
                    draftPlainText = plainText
                }
            }
        }
        .overlay {
            if isTransferTarget {
                editorPaneShape
                    .strokeBorder(Color.accentColor, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(
            of: TransferDropDelegate.supportedTypes,
            delegate: TransferDropDelegate(isTargeted: $isTransferTarget) {
                model.receiveQuickNoteTransferItems($0)
            }
        )
    }

    // MARK: - Actions

    private func reloadDraftIfNeeded() {
        guard let selectedID = service.selectedID,
              noteContent == nil || loadedNoteID != selectedID
        else { return }
        cancelAndLoadDraft()
    }

    private func cancelAndLoadDraft() {
        draftLoadGeneration &+= 1
        let generation = draftLoadGeneration
        let selectedID = service.selectedID
        Task {
            let content = await service.loadNote()
            guard generation == draftLoadGeneration, selectedID == service.selectedID else { return }
            noteContent = content
            loadedNoteID = selectedID
            draftHTML = RichNoteEditor.editableHTML(for: content)
            draftPlainText = content?.plainText ?? ""
        }
    }

    private func refreshHydratedAttachments() {
        guard let selectedID = service.selectedID, selectedID == loadedNoteID,
              let content = service.cachedContent(for: selectedID),
              content.attachments != (noteContent?.attachments ?? [])
        else { return }
        noteContent = content
        draftHTML = RichNoteEditor.htmlWithInlineAttachments(
            bodyHTML: draftHTML,
            plainText: draftPlainText,
            attachments: content.attachments
        )
    }

    private func createNew() async {
        _ = await service.create(html: RichNoteEditor.newNoteHTML)
    }

    private func relativeTime(_ date: Date) -> String {
        let interval = Date().timeIntervalSince(date)
        if interval < 60 { return AppLocalization.text("刚刚") }
        if interval < 3600 { return AppLocalization.text("%ld 分钟前", Int(interval / 60)) }
        if interval < 86400 { return AppLocalization.text("%ld 小时前", Int(interval / 3600)) }
        let calendar = Calendar.current
        if calendar.isDateInYesterday(date) { return AppLocalization.text("昨天") }
        if calendar.isDateInToday(date) {
            return date.formatted(date: .omitted, time: .shortened)
        }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

struct QuickNoteListView<Row: View>: View {
    @ObservedObject var service: QuickNotesService
    let row: (NotesAppBridge.NoteSummary, Int?) -> Row

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    if let welcomeNote = service.welcomeNote {
                        row(welcomeNote, nil)
                            .id(welcomeNote.id)
                    }
                    if service.welcomeNote != nil && !service.regularNotes.isEmpty {
                        Divider()
                            .overlay(Color.dividerSubtle)
                            .padding(.vertical, 3)
                    }
                    ForEach(Array(service.regularNotes.enumerated()), id: \.element.id) { index, note in
                        Group {
                            if index < 9 {
                                row(note, index + 1)
                                    .keyboardShortcut(
                                        KeyEquivalent(Character(String(index + 1))),
                                        modifiers: .command
                                    )
                            } else {
                                row(note, nil)
                            }
                        }
                    }
                }
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(softensEdges: true)
            .onChange(of: service.selectedID) { _, selectedID in
                if let selectedID {
                    proxy.scrollTo(selectedID)
                }
            }
        }
        .background {
            QuickNoteNavigationShortcuts(service: service)
        }
    }
}

private struct QuickNoteNavigationShortcuts: NSViewRepresentable {
    let service: QuickNotesService

    func makeNSView(context: Context) -> KeyView {
        KeyView(service: service)
    }

    func updateNSView(_ nsView: KeyView, context: Context) {
        nsView.service = service
    }

    final class KeyView: NSView {
        var service: QuickNotesService

        init(service: QuickNotesService) {
            self.service = service
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func performKeyEquivalent(with event: NSEvent) -> Bool {
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
                .subtracting([.capsLock, .numericPad, .function])
            guard event.window === window, modifiers == .command else { return false }
            switch event.keyCode {
            case 126: service.selectAdjacent(in: .previous)
            case 125: service.selectAdjacent(in: .next)
            default: return false
            }
            return true
        }
    }
}
