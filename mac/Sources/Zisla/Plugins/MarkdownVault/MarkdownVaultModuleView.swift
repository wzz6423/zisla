import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct MarkdownVaultModuleView: View {
    @ObservedObject var plugin: MarkdownVaultPlugin
    @ObservedObject private var store: MarkdownVaultStore
    @ObservedObject var model: AppModel
    var onOpenSettings: () -> Void = {}
    var onTransientInteractionChanged: (Bool) -> Void = { _ in }

    init(
        plugin: MarkdownVaultPlugin,
        model: AppModel,
        onOpenSettings: @escaping () -> Void = {},
        onTransientInteractionChanged: @escaping (Bool) -> Void = { _ in }
    ) {
        self.plugin = plugin
        _store = ObservedObject(wrappedValue: plugin.store)
        self.model = model
        self.onOpenSettings = onOpenSettings
        self.onTransientInteractionChanged = onTransientInteractionChanged
    }

    private enum EditorMode: String, CaseIterable, Identifiable {
        case edit
        case split
        case preview

        var id: Self { self }

        var titleKey: String {
            switch self {
            case .edit: "编辑"
            case .split: "分栏"
            case .preview: "预览"
            }
        }
    }

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @FocusState private var isNewNoteTitleFocused: Bool
    @State private var editorMode: EditorMode = .split
    @State private var isCreatingNote = false
    @State private var newNoteTitle = ""
    @State private var hoveredNoteID: String?
    @State private var cachedPreviewSource = ""
    @State private var cachedMetadata: MarkdownVaultParsedMetadata?
    @State private var cachedRenderedSource: String?
    @State private var cachedPreview = AttributedString()

    var body: some View {
        HStack(spacing: 0) {
            sidebarColumn
                .frame(width: 176)
            Hairline()
            editorColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: model.isIslandVisible) {
            guard model.isIslandVisible, plugin.isEnabled, store.notes.isEmpty, !store.vaults.isEmpty, !store.isScanning else { return }
            store.refreshAll()
        }
        .onChange(of: store.draftText, initial: true) { _, newValue in
            refreshPreviewCache(for: newValue, mode: editorMode)
        }
        .onChange(of: editorMode) { _, newMode in
            refreshPreviewCache(for: store.draftText, mode: newMode)
        }
        .onDisappear {
            _ = store.flushPendingSave()
        }
    }

    // MARK: - Sidebar

    private var sidebarColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                AppLocalizedText(MarkdownVaultPlugin.titleKey)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text("\(store.filteredNotes.count)")
                    .font(.islandMicro())
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                if model.settingsStore.settings.quickNotesEnabled {
                    IconButton(
                        symbol: "note.text",
                        help: AppLocalization.string("切换到系统备忘录", locale: locale),
                        size: .compact
                    ) {
                        _ = store.flushPendingSave()
                        model.selectModule(.quickNotes)
                    }
                }
                IconButton(
                    symbol: "folder.badge.plus",
                    help: AppLocalization.string("添加笔记库", locale: locale),
                    size: .compact
                ) {
                    plugin.chooseVaultFolder(onModalPresentationChanged: onTransientInteractionChanged)
                }
                IconButton(
                    symbol: "arrow.clockwise",
                    help: AppLocalization.string("刷新笔记库", locale: locale),
                    size: .compact
                ) {
                    store.refreshAll()
                }
                IconButton(
                    symbol: "plus",
                    help: AppLocalization.string("新建笔记", locale: locale),
                    size: .compact
                ) {
                    if isCreatingNote {
                        cancelNewNoteCreation()
                    } else {
                        beginNewNoteCreation()
                    }
                }
                .disabled(store.vaults.isEmpty)
            }
            .frame(height: 26)
            .padding(.horizontal, 4)

            if isCreatingNote {
                HStack(spacing: 4) {
                    TextField(
                        AppLocalization.string("输入笔记标题", locale: locale),
                        text: $newNoteTitle
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 11))
                    .focused($isNewNoteTitleFocused)
                    .onAppear { isNewNoteTitleFocused = true }
                    .onSubmit(submitNewNote)
                    .onExitCommand(perform: cancelNewNoteCreation)
                    Button(AppLocalization.string("创建", locale: locale), action: submitNewNote)
                        .buttonStyle(IslandBorderedButtonStyle())
                        .controlSize(.mini)
                        .disabled(newNoteTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .onExitCommand(perform: cancelNewNoteCreation)
                .padding(.horizontal, 4)
            }

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                TextField(
                    AppLocalization.string("搜索标题、标签或正文", locale: locale),
                    text: Binding(
                        get: { store.searchQuery },
                        set: { store.searchQuery = $0 }
                    )
                )
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                if !store.searchQuery.isEmpty {
                    Button {
                        store.searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLocalization.string("清除", locale: locale))
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color.fillControl, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
            .padding(.horizontal, 4)

            Group {
                if store.vaults.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: MarkdownVaultPlugin.symbol)
                            .font(.system(size: 20))
                            .foregroundStyle(.secondary)
                        Button(AppLocalization.string("添加笔记库", locale: locale)) {
                            plugin.chooseVaultFolder(onModalPresentationChanged: onTransientInteractionChanged)
                        }
                        .buttonStyle(IslandBorderedButtonStyle())
                        .controlSize(.mini)
                        Button(AppLocalization.string("打开设置", locale: locale), action: onOpenSettings)
                            .buttonStyle(.plain)
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                        if let error = store.errorMessage {
                            Text(AppLocalization.string(error, locale: locale))
                                .font(.islandMicro())
                                .foregroundStyle(Color.zislaWarning)
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.isScanning && store.notes.isEmpty {
                    ProgressView()
                        .controlSize(.small)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.notes.isEmpty {
                    VStack(spacing: 8) {
                        if !connectedVaultBadgeText.isEmpty {
                            Text(verbatim: connectedVaultBadgeText)
                                .font(.islandMicro())
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.fillControl, in: Capsule())
                        }
                        AppLocalizedText("暂无笔记")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                        Button(AppLocalization.string("新建笔记", locale: locale)) {
                            beginNewNoteCreation()
                        }
                        .buttonStyle(IslandBorderedButtonStyle())
                        .controlSize(.mini)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if store.filteredNotes.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "doc.text")
                            .font(.system(size: 16))
                            .foregroundStyle(.tertiary)
                        AppLocalizedText("无匹配笔记")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 2) {
                            ForEach(store.filteredNotes) { note in
                                noteRow(note)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.bottom, 6)
                    }
                    .scrollIndicators(.visible)
                    .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
                }
            }
        }
    }

    private func noteRow(_ note: MarkdownVaultNoteSummary) -> some View {
        let selected = note.id == store.selectedNoteID
        return Button {
            store.selectNote(id: note.id)
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text(note.title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(selected ? Color.white : Color.primary.opacity(0.9))
                    .lineLimit(2)
                if !note.excerpt.isEmpty {
                    Text(note.excerpt)
                        .font(.islandMicro())
                        .foregroundStyle(selected ? Color.white.opacity(0.8) : .secondary)
                        .lineLimit(1)
                }
                HStack(spacing: 4) {
                    Text(note.vaultName)
                        .lineLimit(1)
                    if let firstTag = note.tags.first {
                        Text("#\(firstTag)")
                            .foregroundStyle(selected ? Color.white.opacity(0.85) : Color.accentColor)
                            .lineLimit(1)
                    }
                }
                .font(.islandMicro())
                .foregroundStyle(.tertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.accentColor.opacity(0.82))
                } else if hoveredNoteID == note.id {
                    RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.fillControl)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            if hovering {
                hoveredNoteID = note.id
            } else if hoveredNoteID == note.id {
                hoveredNoteID = nil
            }
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Editor & Live Preview

    private var editorColumn: some View {
        VStack(alignment: .leading, spacing: 6) {
            editorToolbar
                .frame(height: 30)

            if store.hasConflict {
                conflictBanner
            } else if !store.vaults.isEmpty, let error = store.errorMessage {
                Text(AppLocalization.string(error, locale: locale))
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                    .lineLimit(2)
            }

            if let doc = store.loadedDocument {
                let metadata = activeMetadata(for: doc)
                if !metadata.tags.isEmpty || !metadata.wikilinks.isEmpty || metadata.malformed {
                    metadataBar(
                        tags: metadata.tags,
                        wikilinks: metadata.wikilinks,
                        hasMalformedFrontmatter: metadata.malformed
                    )
                }
                contentPane
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .islandGlassSurface(
                        .input,
                        cornerRadius: IslandSurfaceGeometry.moduleInnerCornerRadius,
                        bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
                    )
            } else {
                VStack(spacing: 10) {
                    Image(systemName: MarkdownVaultPlugin.symbol)
                        .font(.system(size: 20))
                        .foregroundStyle(.tertiary)
                    if store.vaults.isEmpty {
                        Button(AppLocalization.string("添加笔记库", locale: locale)) {
                            plugin.chooseVaultFolder(onModalPresentationChanged: onTransientInteractionChanged)
                        }
                        .buttonStyle(IslandBorderedButtonStyle())
                        .controlSize(.mini)
                    } else {
                        AppLocalizedText("选择或新建笔记")
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.leading, 10)
    }

    private var editorToolbar: some View {
        HStack(spacing: 8) {
            if let doc = store.loadedDocument {
                Image(systemName: MarkdownVaultPlugin.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text(doc.summary.title)
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)
                    .truncationMode(.tail)
                if store.isSaving {
                    ProgressView().controlSize(.mini)
                } else if store.isDirty {
                    AppLocalizedText("未保存")
                        .font(.islandMicro())
                        .foregroundStyle(Color.zislaWarning)
                }
            }
            Spacer(minLength: 6)
            DraggableGlassSelector(
                selection: $editorMode,
                options: Array(EditorMode.allCases),
                selectionID: "markdown-vault-editor-mode",
                trackStyle: .island,
                usesLiquidGlass: visualStyle == .transparent,
                accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
                onDragSelectionChange: { haptic(.alignment) }
            ) { mode, isActive in
                AppLocalizedText(mode.titleKey)
                    .fitsSingleLine()
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(isActive ? Color.primary : Color.secondary)
                    .padding(.horizontal, 10)
                    .frame(minHeight: 22)
                    .skeuomorphicHoverGroup()
            }
            .disabled(store.loadedDocument == nil)
            .opacity(store.loadedDocument == nil ? 0.45 : 1)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.14), value: store.isDirty)
    }

    private var conflictBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(Color.zislaWarning)
            AppLocalizedText("文件已在外部被修改，请先重新加载或确认覆盖保存。")
                .font(.islandMicro())
                .foregroundStyle(Color.zislaWarning)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(AppLocalization.string("重新加载", locale: locale)) {
                store.reloadSelectedNote()
            }
            .buttonStyle(IslandBorderedButtonStyle())
            .controlSize(.mini)
            Button(AppLocalization.string("覆盖保存", locale: locale), role: .destructive) {
                _ = store.overwriteConflict()
            }
            .buttonStyle(IslandBorderedButtonStyle())
            .controlSize(.mini)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.zislaWarning.opacity(0.14), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func activeMetadata(for doc: MarkdownVaultDocument) -> (tags: [String], wikilinks: [String], malformed: Bool) {
        if let cachedMetadata, cachedPreviewSource == store.draftText {
            return (cachedMetadata.tags, cachedMetadata.wikilinks, cachedMetadata.hasMalformedFrontmatter)
        }
        return (doc.summary.tags, doc.summary.wikilinks, doc.hasMalformedFrontmatter)
    }

    private func metadataBar(tags: [String], wikilinks: [String], hasMalformedFrontmatter: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                if hasMalformedFrontmatter {
                    Label(
                        AppLocalization.string("Frontmatter 格式异常", locale: locale),
                        systemImage: "exclamationmark.circle"
                    )
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                }
                ForEach(tags, id: \.self) { tag in
                    Button {
                        store.searchQuery = "#\(tag)"
                    } label: {
                        Text("#\(tag)")
                            .font(.islandMicro())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.accentColor.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                ForEach(wikilinks, id: \.self) { link in
                    Button {
                        _ = store.openWikilink(link)
                    } label: {
                        Text("[[\(link)]]")
                            .font(.islandMicro())
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.fillControl, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(height: 20)
    }

    private var contentPane: some View {
        HStack(spacing: 0) {
            if editorMode == .edit || editorMode == .split {
                TextEditor(
                    text: Binding(
                        get: { store.draftText },
                        set: { store.updateDraft($0) }
                    )
                )
                .font(.system(size: 12, design: .monospaced))
                .scrollContentBackground(.hidden)
                .padding(8)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if editorMode == .split {
                Hairline()
            }
            if editorMode == .preview || editorMode == .split {
                ScrollView(.vertical) {
                    Text(cachedPreview)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                }
                .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func refreshPreviewCache(for text: String, mode: EditorMode) {
        if cachedMetadata == nil || cachedPreviewSource != text {
            let parsed = store.service.parseMetadata(from: text)
            cachedPreviewSource = text
            cachedMetadata = parsed
            if mode != .edit {
                cachedRenderedSource = text
                cachedPreview = MarkdownRenderer.attributedString(from: parsed.body)
            }
            return
        }
        if mode != .edit, cachedRenderedSource != text, let cachedMetadata {
            cachedRenderedSource = text
            cachedPreview = MarkdownRenderer.attributedString(from: cachedMetadata.body)
        }
    }

    private var connectedVaultBadgeText: String {
        guard let first = store.vaults.first else { return "" }
        if store.vaults.count == 1 { return first.displayName }
        return "\(first.displayName) +\(store.vaults.count - 1)"
    }

    private func beginNewNoteCreation() {
        isCreatingNote = true
        isNewNoteTitleFocused = true
    }

    private func cancelNewNoteCreation() {
        isCreatingNote = false
        newNoteTitle = ""
        isNewNoteTitleFocused = false
    }

    private func submitNewNote() {
        let trimmed = newNoteTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if store.createNote(title: trimmed) != nil {
            cancelNewNoteCreation()
        }
    }
}
