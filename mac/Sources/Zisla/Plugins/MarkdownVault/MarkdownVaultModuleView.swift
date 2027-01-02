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

    private struct SelectionBounds: PreferenceKey {
        static var defaultValue: Anchor<CGRect>? { nil }
        static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
            value = nextValue() ?? value
        }
    }

    @Environment(\.locale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic

    @State private var editorMode: EditorMode = .split
    @State private var hoveredNoteID: String?
    @StateObject private var focusPulse = SettingsSidebarFocusPulse()

    @State private var cachedPreviewSource = ""
    @State private var cachedMetadata: MarkdownVaultParsedMetadata?
    @State private var cachedOutline: [MarkdownVaultHeading] = []
    @State private var cachedStats = MarkdownVaultStats(wordCount: 0, characterCount: 0, lineCount: 0, readingMinutes: 0)
    @State private var renderedPreview = MarkdownVaultRenderedPreview(html: "", codeBlocks: [])
    @State private var previewRefreshTask: Task<Void, Never>?

    @State private var editorFocusNonce = 0
    @State private var jumpToLine: Int?
    @State private var jumpRequestNonce = 0
    @State private var scrollToAnchorID: String?
    @State private var scrollRequestNonce = 0
    @State private var pendingFormatAction: MarkdownFormatAction?
    @State private var formatActionNonce = 0

    @State private var showingOutline = false
    @State private var showingBacklinks = false
    @State private var renameTargetID: String?
    @State private var renameDraft = ""
    @State private var showingRenamePopover = false

    var body: some View {
        HStack(spacing: 0) {
            sidebarColumn
                .frame(width: 184)
            Hairline()
            editorColumn
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task(id: model.isIslandVisible) {
            guard model.isIslandVisible, plugin.isEnabled, store.notes.isEmpty, !store.vaults.isEmpty, !store.isScanning else { return }
            store.refreshAll()
        }
        .onChange(of: store.draftText, initial: true) { _, newValue in
            let immediate = newValue.isEmpty || cachedPreviewSource.isEmpty
            schedulePreviewRefresh(immediate: immediate)
        }
        .onChange(of: store.selectedNoteID) { _, _ in
            schedulePreviewRefresh(immediate: true)
        }
        .onChange(of: editorMode) { _, _ in
            schedulePreviewRefresh(immediate: true)
        }
        .onChange(of: colorScheme) { _, _ in
            schedulePreviewRefresh(immediate: true)
        }
        .onChange(of: locale) { _, _ in
            schedulePreviewRefresh(immediate: true)
        }
        .onDisappear {
            previewRefreshTask?.cancel()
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
                MechanicalCircularActionButton(
                    flatSymbol: "plus",
                    iconAnimation: .penOnPaper,
                    accentColor: .accentColor,
                    help: AppLocalization.string("新建笔记", locale: locale),
                    isDisabled: store.vaults.isEmpty
                ) {
                    createNewEmptyNote()
                }
            }
            .frame(height: 28)
            .padding(.horizontal, 4)

            HStack(spacing: 5) {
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
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                    .accessibilityLabel(AppLocalization.string("清除", locale: locale))
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .islandGlassSurface(.input, cornerRadius: 8)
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
                            createNewEmptyNote()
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
                    noteListView
                }
            }
        }
    }

    private var noteListView: some View {
        let selection = store.selectedNoteID
        let raised = focusPulse.isRaised && !reduceMotion
        let focusedIndex: Int? = raised
            ? store.filteredNotes.firstIndex(where: { $0.id == selection })
            : nil

        return ScrollViewReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(store.filteredNotes.enumerated()), id: \.element.id) { index, note in
                        noteListRow(note, index: index, focusedIndex: focusedIndex)
                            .id(note.id)
                    }
                }
                .padding(.trailing, 6)
                .padding(.bottom, 6)
                .background(
                    SidebarDocumentWidth(scrollersHidden: raised) { offset in
                        focusPulse.observeScrollOffset(offset)
                    }
                    .frame(width: 0, height: 0)
                )
                .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.18 : 0.36), value: raised)
            }
            .scrollIndicators(.visible)
            .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
            .backgroundPreferenceValue(SelectionBounds.self) { anchor in
                if let anchor {
                    GeometryReader { geometry in
                        let bounds = geometry[anchor]
                        SettingsSidebarSelection(raised: raised, glowColor: .accentColor)
                            .frame(width: raised ? geometry.size.width : bounds.width, height: bounds.height)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .animation(reduceMotion ? nil : .smooth(duration: raised ? 0.32 : 0.56), value: raised)
                            .position(x: geometry.size.width / 2, y: bounds.midY)
                            .animation(reduceMotion ? nil : ZislaMotion.selection, value: selection)
                    }
                    .clipped()
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
                }
            }
            .onAppear { focusPulse.observeScrollOffset(0) }
            .onChange(of: selection) { previousID, selectedID in
                if previousID != nil, selectedID != nil {
                    focusPulse.select(reduceMotion: reduceMotion)
                } else {
                    focusPulse.dismiss()
                }
                if let selectedID { proxy.scrollTo(selectedID) }
            }
        }
        .background {
            MarkdownVaultNavigationShortcuts(store: store)
        }
    }

    private func noteListRow(
        _ note: MarkdownVaultNoteSummary,
        index: Int,
        focusedIndex: Int?
    ) -> some View {
        let selected = note.id == store.selectedNoteID
        let depth = focusedIndex.map { min(1, CGFloat(abs(index - $0)) / 4) } ?? 0
        let shortcutNumber = (0..<9).contains(index) ? index + 1 : nil
        return Group {
            if let shortcutNumber {
                noteRow(note, selected: selected, shortcutNumber: shortcutNumber)
                    .keyboardShortcut(KeyEquivalent(Character(String(shortcutNumber))), modifiers: .command)
            } else {
                noteRow(note, selected: selected, shortcutNumber: nil)
            }
        }
        .blur(radius: depth * 2.9)
        .opacity(1 - depth * 0.46)
        .animation(selected || reduceMotion ? nil : ZislaMotion.selection, value: selected)
        .anchorPreference(key: SelectionBounds.self, value: .bounds) { selected ? $0 : nil }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func noteRow(
        _ note: MarkdownVaultNoteSummary,
        selected: Bool,
        shortcutNumber: Int?
    ) -> some View {
        Button {
            store.selectNote(id: note.id)
        } label: {
            HStack(alignment: .top, spacing: 4) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.title)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(selected ? Color.primary : Color.primary.opacity(0.86))
                        .lineLimit(2)
                    if !note.excerpt.isEmpty {
                        Text(note.excerpt)
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Text(note.vaultName)
                            .lineLimit(1)
                        if let firstTag = note.tags.first {
                            Text("#\(firstTag)")
                                .foregroundStyle(Color.accentColor.opacity(0.9))
                                .lineLimit(1)
                        }
                    }
                    .font(.islandMicro())
                    .foregroundStyle(.tertiary)
                }
                Spacer(minLength: 0)
                if let shortcutNumber {
                    Text("⌘\(shortcutNumber)")
                        .font(.system(size: 9.5, weight: .medium, design: .monospaced))
                        .foregroundStyle(.tertiary)
                        .monospacedDigit()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background {
                if !selected && hoveredNoteID == note.id {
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
        .contextMenu {
            noteActionsMenuItems(for: note, includeFrontmatter: false)
        }
    }

    // MARK: - Editor & Web Preview

    private var editorColumn: some View {
        VStack(alignment: .leading, spacing: 5) {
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
                if editorMode != .preview {
                    formattingToolbar
                        .frame(height: 24)
                }
                contentPane(for: doc)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .islandGlassSurface(
                        .input,
                        cornerRadius: IslandSurfaceGeometry.moduleInnerCornerRadius,
                        bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
                    )
                editorFooter
                    .frame(height: 18)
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
        HStack(spacing: 6) {
            if let doc = store.loadedDocument {
                Image(systemName: MarkdownVaultPlugin.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Button {
                    beginRename(for: doc.summary)
                } label: {
                    Text(doc.summary.title)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .buttonStyle(.plain)
                .popover(isPresented: $showingRenamePopover, arrowEdge: .bottom) {
                    renamePopoverContent
                }

                if store.isSaving {
                    ProgressView().controlSize(.mini)
                } else if store.isDirty {
                    AppLocalizedText("未保存")
                        .font(.islandMicro())
                        .foregroundStyle(Color.zislaWarning)
                }
            }

            Spacer(minLength: 4)

            if let doc = store.loadedDocument {
                let backlinks = store.backlinks(for: doc.summary)
                IconButton(
                    symbol: "list.bullet.indent",
                    help: AppLocalization.string("大纲", locale: locale),
                    size: .compact
                ) {
                    showingOutline.toggle()
                }
                .popover(isPresented: $showingOutline, arrowEdge: .bottom) {
                    outlinePopoverContent
                }

                IconButton(
                    symbol: "link",
                    help: AppLocalization.string("反向链接", locale: locale),
                    size: .compact
                ) {
                    showingBacklinks.toggle()
                }
                .popover(isPresented: $showingBacklinks, arrowEdge: .bottom) {
                    backlinksPopoverContent(backlinks)
                }

                Menu {
                    noteActionsMenuItems(for: doc.summary, includeFrontmatter: true)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(AppLocalization.string("更多操作", locale: locale))
            }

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

    private var formattingToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                Menu {
                    Button(AppLocalization.string("一级标题", locale: locale)) { triggerFormat(.heading1) }
                    Button(AppLocalization.string("二级标题", locale: locale)) { triggerFormat(.heading2) }
                    Button(AppLocalization.string("三级标题", locale: locale)) { triggerFormat(.heading3) }
                } label: {
                    Image(systemName: "textformat.size")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 20)
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help(AppLocalization.string("标题级别", locale: locale))

                formatButton("bold", helpKey: "粗体", action: .bold)
                formatButton("italic", helpKey: "斜体", action: .italic)
                formatButton("strikethrough", helpKey: "删除线", action: .strikethrough)
                formatButton("chevron.left.forwardslash.chevron.right", helpKey: "行内代码", action: .inlineCode)
                formatButton("curlybraces", helpKey: "代码块", action: .codeBlock)
                formatButton("text.quote", helpKey: "引用", action: .blockquote)
                formatButton("text.bubble", helpKey: "提示标注", action: .callout)
                formatButton("list.bullet", helpKey: "无序列表", action: .bulletList)
                formatButton("checklist", helpKey: "待办事项", action: .taskList)
                formatButton("tablecells", helpKey: "表格", action: .table)
                formatButton("link", helpKey: "链接", action: .link)
                formatButton("link.badge.plus", helpKey: "双链", action: .wikilink)
            }
            .padding(.horizontal, 2)
        }
    }

    private func formatButton(_ symbol: String, helpKey: String, action: MarkdownFormatAction) -> some View {
        IconButton(
            symbol: symbol,
            help: AppLocalization.string(helpKey, locale: locale),
            size: .compact
        ) {
            triggerFormat(action)
        }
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

    private func contentPane(for doc: MarkdownVaultDocument) -> some View {
        HStack(spacing: 0) {
            if editorMode == .edit || editorMode == .split {
                MarkdownVaultEditorView(
                    noteID: doc.summary.id,
                    text: store.draftText,
                    isDark: colorScheme == .dark,
                    frontmatterTemplate: store.frontmatterTemplate,
                    focusRequestNonce: editorFocusNonce,
                    jumpToLine: jumpToLine,
                    jumpRequestNonce: jumpRequestNonce,
                    pendingAction: pendingFormatAction,
                    actionNonce: formatActionNonce,
                    onTextChange: { store.updateDraft($0) },
                    onSave: { _ = store.flushPendingSave() }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if editorMode == .split {
                Hairline()
            }
            if editorMode == .preview || editorMode == .split {
                MarkdownWebView(
                    html: renderedPreview.html,
                    onCustomLink: { url in
                        handlePreviewCustomLink(url)
                    },
                    scrollToAnchorID: scrollToAnchorID,
                    scrollRequestNonce: scrollRequestNonce
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var editorFooter: some View {
        HStack(spacing: 8) {
            Text(AppLocalization.format("%ld 字", locale: locale, [cachedStats.wordCount]))
            Text(AppLocalization.format("%ld 字符", locale: locale, [cachedStats.characterCount]))
            if cachedStats.readingMinutes > 0 {
                Text(AppLocalization.format("约 %ld 分钟", locale: locale, [cachedStats.readingMinutes]))
            }
            Spacer(minLength: 4)
            if store.isSaving {
                AppLocalizedText("保存中…")
            } else if store.isDirty || store.hasConflict {
                AppLocalizedText("未保存")
                    .foregroundStyle(Color.zislaWarning)
            } else {
                AppLocalizedText("已保存")
            }
        }
        .font(.islandMicro())
        .foregroundStyle(.tertiary)
        .monospacedDigit()
        .padding(.horizontal, 4)
    }

    // MARK: - Popovers & Menus

    private var outlinePopoverContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            AppLocalizedText("大纲")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            if cachedOutline.isEmpty {
                AppLocalizedText("暂无标题")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(cachedOutline) { heading in
                            Button {
                                jumpToLine = heading.lineIndex
                                jumpRequestNonce &+= 1
                                scrollToAnchorID = heading.id
                                scrollRequestNonce &+= 1
                                showingOutline = false
                            } label: {
                                Text(heading.text)
                                    .font(.system(size: 11, weight: heading.level <= 2 ? .semibold : .regular))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .padding(.leading, CGFloat(max(0, heading.level - 1)) * 10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.vertical, 3)
                                    .padding(.horizontal, 6)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(10)
        .frame(width: 220)
    }

    private func backlinksPopoverContent(_ backlinks: [MarkdownVaultNoteSummary]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            AppLocalizedText("反向链接")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
            if backlinks.isEmpty {
                AppLocalizedText("暂无反向链接")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(backlinks) { note in
                            Button {
                                store.selectNote(id: note.id)
                                showingBacklinks = false
                            } label: {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(note.title)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(note.relativePath)
                                        .font(.islandMicro())
                                        .foregroundStyle(.tertiary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.vertical, 3)
                                .padding(.horizontal, 6)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .frame(maxHeight: 220)
            }
        }
        .padding(10)
        .frame(width: 220)
    }

    private var renamePopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            AppLocalizedText("重命名")
                .font(.system(size: 11.5, weight: .semibold))
            TextField(AppLocalization.string("输入新标题", locale: locale), text: $renameDraft)
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .font(.system(size: 11.5))
                .onSubmit(submitRename)
            HStack(spacing: 6) {
                Spacer()
                Button(AppLocalization.string("取消", locale: locale)) {
                    showingRenamePopover = false
                }
                .buttonStyle(IslandBorderedButtonStyle())
                .controlSize(.mini)
                Button(AppLocalization.string("保存", locale: locale), action: submitRename)
                    .buttonStyle(IslandBorderedButtonStyle())
                    .controlSize(.mini)
                    .disabled(renameDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(10)
        .frame(width: 230)
    }

    @ViewBuilder
    private func noteActionsMenuItems(for note: MarkdownVaultNoteSummary, includeFrontmatter: Bool) -> some View {
        Button(AppLocalization.string("在 Finder 中显示", locale: locale)) {
            if let url = store.fileURL(for: note) {
                NSWorkspace.shared.activateFileViewerSelecting([url])
            }
        }
        Button(AppLocalization.string("用默认应用打开", locale: locale)) {
            if let url = store.fileURL(for: note) {
                NSWorkspace.shared.open(url)
            }
        }
        Divider()
        Button(AppLocalization.string("复制 Markdown 源码", locale: locale)) {
            copyMarkdownSource(for: note)
        }
        Button(AppLocalization.string("复制为纯文本", locale: locale)) {
            copyPlainText(for: note)
        }
        if includeFrontmatter {
            Button(AppLocalization.string("插入 Frontmatter", locale: locale)) {
                triggerFormat(.frontmatter)
            }
        }
        Divider()
        Button(AppLocalization.string("重命名", locale: locale)) {
            beginRename(for: note)
        }
        Button(AppLocalization.string("移到废纸篓", locale: locale), role: .destructive) {
            _ = store.deleteNote(id: note.id)
        }
    }

    // MARK: - Actions & Preview Rendering

    private func createNewEmptyNote() {
        guard store.createEmptyNote() != nil else { return }
        if editorMode == .preview {
            editorMode = .split
        }
        editorFocusNonce &+= 1
        schedulePreviewRefresh(immediate: true)
    }

    private func triggerFormat(_ action: MarkdownFormatAction) {
        if editorMode == .preview {
            editorMode = .split
        }
        pendingFormatAction = action
        formatActionNonce &+= 1
    }

    private func beginRename(for note: MarkdownVaultNoteSummary) {
        if note.id != store.selectedNoteID {
            store.selectNote(id: note.id)
        }
        guard store.selectedNoteID == note.id else { return }
        renameTargetID = note.id
        renameDraft = note.fileStem
        showingRenamePopover = true
    }

    private func submitRename() {
        let trimmed = renameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let targetID = renameTargetID else { return }
        if store.renameNote(id: targetID, to: trimmed) != nil {
            showingRenamePopover = false
            schedulePreviewRefresh(immediate: true)
        }
    }

    private func copyMarkdownSource(for note: MarkdownVaultNoteSummary) {
        let text: String
        if store.loadedDocument?.summary.id == note.id {
            text = store.draftText
        } else if let url = store.fileURL(for: note),
                  let content = try? String(contentsOf: url, encoding: .utf8) {
            text = content
        } else {
            return
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func copyPlainText(for note: MarkdownVaultNoteSummary) {
        let raw: String
        if store.loadedDocument?.summary.id == note.id {
            raw = store.draftText
        } else if let url = store.fileURL(for: note),
                  let content = try? String(contentsOf: url, encoding: .utf8) {
            raw = content
        } else {
            return
        }
        let plain = store.service.plainText(from: raw)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(plain, forType: .string)
    }

    private func handlePreviewCustomLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        switch scheme {
        case "folio-task":
            guard url.host?.lowercased() == "toggle",
                  let lineString = url.pathComponents.last,
                  let lineIndex = Int(lineString)
            else {
                return true
            }
            if store.toggleTask(atLine: lineIndex) {
                schedulePreviewRefresh(immediate: true)
            }
            return true
        case "folio-wiki":
            guard url.host?.lowercased() == "open" else { return true }
            let target = String(url.path(percentEncoded: false).dropFirst())
            if !target.isEmpty {
                _ = store.openWikilink(target)
            }
            return true
        case "folio-copy":
            guard url.host?.lowercased() == "code",
                  let indexString = url.pathComponents.last,
                  let index = Int(indexString),
                  renderedPreview.codeBlocks.indices.contains(index)
            else {
                return true
            }
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(renderedPreview.codeBlocks[index], forType: .string)
            return true
        default:
            return false
        }
    }

    private func schedulePreviewRefresh(immediate: Bool) {
        previewRefreshTask?.cancel()
        let draft = store.draftText
        let service = store.service
        cachedPreviewSource = draft
        let parsed = service.parseMetadata(from: draft)
        cachedMetadata = parsed
        cachedOutline = service.extractOutline(from: draft)
        cachedStats = service.documentStats(from: draft)

        guard editorMode != .edit, let doc = store.loadedDocument else { return }
        let rootURL = store.activeVaultRootURL(for: doc.summary.vaultID)
        let relativePath = doc.summary.relativePath
        let lineOffset = service.frontmatterLineOffset(in: draft)
        let dark = colorScheme == .dark
        let placeholder = AppLocalization.string("空笔记，开始输入…", locale: locale)
        let copyLabel = AppLocalization.string("复制代码", locale: locale)

        let renderNow: () -> Void = {
            renderedPreview = MarkdownVaultPreviewHTML.render(
                body: parsed.body,
                vaultRootURL: rootURL,
                noteRelativePath: relativePath,
                bodyLineOffset: lineOffset,
                isDark: dark,
                emptyPlaceholder: placeholder,
                copyLabel: copyLabel
            )
        }

        if immediate {
            renderNow()
        } else {
            previewRefreshTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(120))
                guard !Task.isCancelled else { return }
                renderNow()
            }
        }
    }

    private var connectedVaultBadgeText: String {
        guard let first = store.vaults.first else { return "" }
        if store.vaults.count == 1 { return first.displayName }
        return "\(first.displayName) +\(store.vaults.count - 1)"
    }
}

private struct MarkdownVaultNavigationShortcuts: NSViewRepresentable {
    let store: MarkdownVaultStore

    func makeNSView(context: Context) -> KeyView {
        KeyView(store: store)
    }

    func updateNSView(_ nsView: KeyView, context: Context) {
        nsView.store = store
    }

    final class KeyView: NSView {
        var store: MarkdownVaultStore

        init(store: MarkdownVaultStore) {
            self.store = store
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
            case 126: store.selectAdjacent(in: .previous)
            case 125: store.selectAdjacent(in: .next)
            default: return false
            }
            return true
        }
    }
}
