import ZislaCore
import ZislaKit
import SwiftUI

/// The "large window" editing view for Quick Note: provides rich-text editing on par with
/// the system Notes app, in a space far larger than the inline Dynamic Island panel, making
/// it convenient to write longer notes with rich media.
///
/// Reads and writes directly to the currently selected note in the system Notes app
/// (sharing `QuickNotesService` with the inline Dynamic Island note), with a 0.8 s
/// debounce before writing back.
struct QuickNoteExpandedView: View {
    @ObservedObject var model: AppModel
    let pinnedNoteID: String?

    @State private var draftHTML: String = "<div><br></div>"
    @State private var draftPlainText: String = ""
    @State private var noteContent: NotesAppBridge.NoteContent?
    @State private var loadedNoteID: String?
    @State private var draftLoadGeneration = 0
    @State private var editorCommand: RichNoteEditorCommand?

    private var service: QuickNotesService { model.quickNotes }
    private var editorNoteID: String? { Self.editorNoteID(pinned: pinnedNoteID, selected: service.selectedID) }
    private var missingPinnedNote: Bool { pinnedNoteID != nil && editorNoteID == nil }

    init(model: AppModel, pinnedNoteID: String? = nil) {
        self.model = model
        self.pinnedNoteID = pinnedNoteID
    }

    static func editorNoteID(pinned: String?, selected: String?) -> String? {
        guard let pinned else { return selected }
        return pinned == selected ? pinned : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            header
                .frame(height: 38)
                .padding(.horizontal, 12)

            Divider().overlay(Color.dividerSubtle)

            toolbarWithWordCount
                .frame(height: 34)
                .padding(.horizontal, 12)

            if !missingPinnedNote, let noteContent, shouldShowMetadata(noteContent) {
                ReadOnlyNoteMetadata(
                    content: noteContent,
                    showNote: service.showSelectedNoteInNotes,
                    showAttachment: { service.showAttachmentInNotes(id: $0.id) },
                    wordCount: draftPlainText.count,
                    showsWordCount: false
                )
                .frame(height: 30)
                .padding(.horizontal, 12)
            }

            if let error = service.errorMessage {
                Text(error)
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12)
            }

            editorPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .preferredColorScheme(.dark)
        .frame(minWidth: 760, minHeight: 540)
        .task {
            await service.refresh()
            if let pinnedNoteID { service.select(id: pinnedNoteID) }
            await loadDraft()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            Task { await service.refreshIfNeeded() }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { notification in
            guard notification.object as? QuickNotesEditorWindow != nil else { return }
            if let pinnedNoteID { service.select(id: pinnedNoteID) }
            Task { await service.refreshIfNeeded() }
        }
        .onChange(of: service.selectedID) { _, _ in
            Task { await loadDraft() }
        }
        .onChange(of: service.attachmentHydrationGeneration) { _, _ in
            refreshHydratedAttachments()
        }
    }

    // MARK: - Toolbar with word count

    private var toolbarWithWordCount: some View {
        HStack(spacing: 0) {
            RichNoteToolbar(command: $editorCommand)
                .frame(maxWidth: .infinity, alignment: .leading)
                .disabled(noteContent == nil || missingPinnedNote || service.isBuiltInWelcomeNoteSelected
                    || noteContent?.requiresNativeTextEditing == true)

            if noteContent != nil {
                Text(AppLocalization.text("%ld 字", draftPlainText.count))
                    .font(.islandMicro())
                    .foregroundStyle(.tertiary)
                    .fixedSize()
                    .padding(.leading, 12)
            }
        }
    }

    private func shouldShowMetadata(_ content: NotesAppBridge.NoteContent) -> Bool {
        content.isPasswordProtected || !content.tags.isEmpty || !content.attachments.isEmpty
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "note.text")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            Text((missingPinnedNote ? nil : service.selectedNote?.title) ?? AppLocalization.text("随记"))
                .font(.system(size: 13, weight: .semibold))
                .fitsSingleLine()
                .truncationMode(.tail)
            if service.isLoadingNote || service.isSaving {
                ProgressView().controlSize(.small)
            }
            Spacer(minLength: 6)
            IconButton(symbol: "square.and.arrow.up", help: AppLocalization.text("系统共享"), size: .compact) {
                model.share([.text(draftPlainText)])
            }
            .disabled(missingPinnedNote || draftPlainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: - Editor

    private var editorPane: some View {
        Group {
            if missingPinnedNote {
                AppLocalizedText("原内容已不可用")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if noteContent?.isPasswordProtected == true {
                LockedNotePlaceholder(showNote: service.showSelectedNoteInNotes)
            } else {
                RichNoteEditor(
                    html: draftHTML,
                    noteID: loadedNoteID,
                    command: service.isBuiltInWelcomeNoteSelected ? nil : editorCommand,
                    isEditable: noteContent != nil && loadedNoteID == editorNoteID && !service.isBuiltInWelcomeNoteSelected,
                    nativeTextContent: noteContent,
                    onNativeTextChange: { id, edit in
                        guard let id, pinnedNoteID == nil || id == editorNoteID else { return }
                        service.scheduleSave(id: id, nativeText: edit)
                        if id == loadedNoteID, id == editorNoteID {
                            draftPlainText = edit.updatedPlainText
                        }
                    }
                ) { id, html, plainText in
                    if let id, !service.isBuiltInWelcomeNote(id: id), pinnedNoteID == nil || id == editorNoteID {
                        service.scheduleSave(id: id, html: html)
                    }
                    guard id == loadedNoteID, id == editorNoteID else { return }
                    draftHTML = html
                    draftPlainText = plainText
                }
            }
        }
        .background(
            VisualEffectBackground()
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(edgeHighlight, lineWidth: 1)
        }
    }

    private var edgeHighlight: LinearGradient {
        LinearGradient(
            stops: [
                .init(color: .white.opacity(0.26), location: 0),
                .init(color: .white.opacity(0.07), location: 0.5),
                .init(color: .white.opacity(0.03), location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    // MARK: - Actions

    private func loadDraft() async {
        draftLoadGeneration &+= 1
        let generation = draftLoadGeneration
        let selectedID = editorNoteID
        let content = selectedID == nil ? nil : await service.loadNote(forceRead: pinnedNoteID != nil)
        guard generation == draftLoadGeneration, selectedID == editorNoteID else { return }
        noteContent = content
        loadedNoteID = content == nil ? nil : selectedID
        draftHTML = RichNoteEditor.editableHTML(for: content)
        draftPlainText = content?.plainText ?? ""
    }

    private func refreshHydratedAttachments() {
        guard let selectedID = editorNoteID, selectedID == loadedNoteID,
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

}
