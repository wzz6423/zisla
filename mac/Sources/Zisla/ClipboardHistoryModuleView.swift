import AppKit
import ImageIO
import ZislaCore
import ZislaKit
import SwiftUI
import UniformTypeIdentifiers

/// Filter dimension for the clipboard list.
/// - `all`: everything (pinned + history); the default view, equivalent to showing both sections simultaneously.
/// - `pinned`: favorites (pinned/starred items).
/// - `history`: non-favorites (regular history items).
enum ClipboardFilter: String, CaseIterable, Identifiable {
    case all
    case pinned
    case history

    var id: String { rawValue }

    var scope: ClipboardHistoryScope {
        switch self {
        case .all: .all
        case .pinned: .pinned
        case .history: .history
        }
    }

    var title: String {
        switch self {
        case .all: "全部"
        case .pinned: "常用"
        case .history: "临时"
        }
    }

    /// Outline icon when not selected.
    var icon: String {
        switch self {
        case .all: "tray.full"
        case .pinned: "star"
        case .history: "clock"
        }
    }

    /// Filled icon when selected (active), providing a clear visual difference from the unselected state.
    var activeIcon: String {
        switch self {
        case .all: "tray.full.fill"
        case .pinned: "star.fill"
        case .history: "clock.fill"
        }
    }
}

private enum ClipboardAdditionPresentation: Equatable {
    case picker
    case textEditor
}

struct ClipboardHistoryModuleView: View {
    @ObservedObject private var store: ClipboardHistoryStore
    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var filter: ClipboardFilter = .all
    @State private var categoryFilter: FileShelfCategory = .all
    @State private var grouping: ClipboardHistoryGrouping = .none
    @State private var additionPresentation: ClipboardAdditionPresentation?
    @State private var pinConfirmation: (id: UUID, isPinned: Bool)?
    @State private var draftText = ""
    @State private var searchText = ""
    @State private var pageInput = "1"
    @FocusState private var isDraftTextFocused: Bool
    @FocusState private var isSearchFocused: Bool
    private let copyItem: (ClipboardHistoryItem) -> Bool
    private let copyImageText: (ClipboardHistoryItem) -> Void
    private let recognizeImageText: (ClipboardHistoryItem) -> Void
    private let sendToQuickNote: (ClipboardHistoryItem) -> Void
    private let pinToDesktop: (@MainActor @Sendable (ClipboardHistoryItem) -> Void)?
    private static let surfaceShape = IslandSurfaceGeometry.moduleContentShape(
        bottomLeadingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius,
        bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
    )

    init(model: AppModel) {
        let pin: @MainActor @Sendable (ClipboardHistoryItem) -> Void = {
            model.desktopPins.pin(.clipboard($0.id, $0.content))
        }
        self.init(
            store: model.clipboardHistory,
            copyItem: model.copyClipboardHistoryItem,
            copyImageText: { model.recognizeClipboardHistoryImageText($0, copyText: true) },
            recognizeImageText: { model.recognizeClipboardHistoryImageText($0, copyText: false) },
            sendToQuickNote: { model.sendClipboardHistoryItemToQuickNote($0) },
            pinToDesktop: model.settingsStore.settings.desktopPinsEnabled ? pin : nil
        )
    }

    init(
        store: ClipboardHistoryStore,
        copyItem: @escaping (ClipboardHistoryItem) -> Bool,
        copyImageText: @escaping (ClipboardHistoryItem) -> Void = { _ in },
        recognizeImageText: @escaping (ClipboardHistoryItem) -> Void = { _ in },
        sendToQuickNote: @escaping (ClipboardHistoryItem) -> Void,
        pinToDesktop: (@MainActor @Sendable (ClipboardHistoryItem) -> Void)? = nil
    ) {
        _store = ObservedObject(wrappedValue: store)
        _grouping = State(initialValue: store.currentQuery.grouping)
        self.copyItem = copyItem
        self.copyImageText = copyImageText
        self.recognizeImageText = recognizeImageText
        self.sendToQuickNote = sendToQuickNote
        self.pinToDesktop = pinToDesktop
    }

    private var visibleItems: [ClipboardHistoryItem] {
        store.items
    }

    private var visiblePinnedItems: [ClipboardHistoryItem] {
        store.pinnedItems
    }

    private var visibleHistoryItems: [ClipboardHistoryItem] {
        store.historyItems
    }

    private var queryID: String {
        filter.rawValue + "\u{0}" + categoryFilter.rawValue + "\u{0}" + grouping.rawValue + "\u{0}" + searchText
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Label(AppLocalization.text("剪贴板"), systemImage: "clipboard")
                    .font(.system(size: 12, weight: .semibold))
                    .fitsSingleLine()
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                ClipboardFilterSegmentedControl(selection: $filter)
                headerActions
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .trailing)
            }
            .frame(height: 32)
            .padding(.horizontal, 10)

            Hairline()

            categoryFilterBar
                .padding(.horizontal, 10)
                .padding(.top, 6)

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                TextField(AppLocalization.text("搜索内容或应用"), text: $searchText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11))
                    .focused($isSearchFocused)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .padding(.horizontal, 10)
            .padding(.top, 6)

            if let error = store.errorDescription {
                Text(error)
                    .font(.islandMicro())
                    .foregroundStyle(Color.zislaWarning)
                    .lineLimit(2)
                    .help(error)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
            }

            Hairline()

            if store.isLoading && visibleItems.isEmpty {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visibleItems.isEmpty {
                EmptyState(
                    symbol: store.displayedQuery.scope == .pinned ? "star" : "clipboard",
                    title: AppLocalization.text(emptyStateTitle),
                    detail: emptyStateDetail.map { AppLocalization.text($0) }
                )
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        if store.displayedQuery.grouping == .sourceApp {
                            ForEach(Array(visibleItems.enumerated()), id: \.element.id) { index, item in
                                if index == 0 || !Self.hasSameSource(item, visibleItems[index - 1]) {
                                    sectionTitle(item.sourceApp?.name ?? AppLocalization.text("未知应用"))
                                        .accessibilityIdentifier("clipboardHistory.sourceGroup." + (item.sourceApp?.bundleIdentifier ?? "unknown"))
                                }
                                itemRow(item)
                            }
                        } else if store.displayedQuery.scope == .all {
                            if !visiblePinnedItems.isEmpty {
                                sectionTitle("常用")
                                ForEach(visiblePinnedItems) { item in
                                    itemRow(item)
                                }
                            }
                            if !visibleHistoryItems.isEmpty {
                                sectionTitle(AppLocalization.text(ClipboardFilter.history.title))
                                ForEach(visibleHistoryItems) { item in
                                    itemRow(item)
                                }
                                if store.isShowingHistoryPreview,
                                   visibleHistoryItems.count == ClipboardHistoryStore.recentHistoryPreviewLimit {
                                    Color.clear
                                        .frame(height: 1)
                                        .onAppear(perform: store.loadFullHistory)
                                }
                            }
                        } else {
                            ForEach(visibleItems) { item in
                                itemRow(item)
                            }
                        }
                    }
                    .padding(8)
                }
                .scrollIndicators(.visible)
                .thinScrollChrome(scrollerStyle: .overlay, softensEdges: true)
                .id(store.displayedQuery.page)
            }

            if !store.isShowingHistoryPreview, store.pageCount > 1 {
                Hairline()
                HStack(spacing: 8) {
                    Button {
                        store.loadPreviousPage()
                    } label: {
                        Image(systemName: "chevron.left")
                            .skeuomorphicSymbolMotion("chevron.left")
                            .frame(width: 24, height: 22)
                            .contentShape(Rectangle())
                            .skeuomorphicHoverGroup()
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                    .disabled(!store.canLoadPreviousPage)
                    .help(AppLocalization.text("上一页"))

                    TextField(AppLocalization.text("页码"), text: $pageInput)
                        .textFieldStyle(.plain)
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .multilineTextAlignment(.center)
                        .frame(width: 36)
                        .help(AppLocalization.text("输入页码后按回车跳转"))
                        .onSubmit(jumpToEnteredPage)

                    Text("/\(store.pageCount)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Button {
                        store.loadNextPage()
                    } label: {
                        Image(systemName: "chevron.right")
                            .skeuomorphicSymbolMotion("chevron.right")
                            .frame(width: 24, height: 22)
                            .contentShape(Rectangle())
                            .skeuomorphicHoverGroup()
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                    .disabled(!store.canLoadNextPage)
                    .help(AppLocalization.text("下一页"))
                }
                .frame(height: 30)
            }
        }
        .frame(maxHeight: .infinity)
        .background(Color.fillCard)
        .clipShape(Self.surfaceShape)
        .overlay {
            Self.surfaceShape
                .strokeBorder(Color.strokeCard, lineWidth: 1)
        }
        .overlay {
            if additionPresentation != nil {
                ZStack(alignment: .topTrailing) {
                    Color.clear
                        .contentShape(Rectangle())
                        .onTapGesture(perform: dismissAddition)

                    additionOverlay
                        .id(additionPresentation)
                        .transition(reduceMotion ? .identity : .scale(scale: 0.95, anchor: .topTrailing).combined(with: .opacity))
                        .padding(.top, 38)
                        .padding(.trailing, 10)
                }
                .zIndex(1)
            }
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: additionPresentation)
        .task(id: queryID) {
            await Self.updateQuery(store: store, filter: $filter, categoryFilter: $categoryFilter,
                                   grouping: $grouping, searchText: $searchText)
        }
        .onAppear { pageInput = displayedPageNumber }
        .onDisappear { pinConfirmation = nil }
        .onChange(of: store.currentPage) { _, _ in
            pageInput = displayedPageNumber
        }
    }

    static func updateQuery(
        store: ClipboardHistoryStore,
        filter: Binding<ClipboardFilter>,
        categoryFilter: Binding<FileShelfCategory>,
        grouping: Binding<ClipboardHistoryGrouping>,
        searchText: Binding<String>
    ) async {
        let requestedFilter = filter.wrappedValue
        let requestedCategory = categoryFilter.wrappedValue
        let requestedGrouping = grouping.wrappedValue
        let requestedSearch = searchText.wrappedValue
        if !requestedSearch.isEmpty {
            try? await Task.sleep(for: .milliseconds(200))
        }
        guard !Task.isCancelled, filter.wrappedValue == requestedFilter,
              categoryFilter.wrappedValue == requestedCategory, grouping.wrappedValue == requestedGrouping,
              searchText.wrappedValue == requestedSearch else { return }
        let normalizedSearch = requestedSearch.trimmingCharacters(in: .whitespacesAndNewlines)
        let current = store.currentQuery
        if current.scope != requestedFilter.scope || current.category != requestedCategory
            || current.searchText != normalizedSearch || current.grouping != requestedGrouping {
            store.updateQuery(scope: requestedFilter.scope, searchText: requestedSearch,
                              category: requestedCategory, grouping: requestedGrouping)
        } else if !store.isLoading {
            return
        }
        await store.waitUntilLoaded()
        guard !Task.isCancelled, filter.wrappedValue == requestedFilter,
              categoryFilter.wrappedValue == requestedCategory, grouping.wrappedValue == requestedGrouping,
              searchText.wrappedValue == requestedSearch else { return }
        let loaded = store.currentQuery
        guard loaded.scope != requestedFilter.scope || loaded.category != requestedCategory
            || loaded.searchText != normalizedSearch || loaded.grouping != requestedGrouping else { return }
        switch loaded.scope {
        case .all: filter.wrappedValue = .all
        case .pinned: filter.wrappedValue = .pinned
        case .history: filter.wrappedValue = .history
        }
        categoryFilter.wrappedValue = loaded.category
        grouping.wrappedValue = loaded.grouping
        searchText.wrappedValue = loaded.searchText
    }

    static func hasSameSource(_ lhs: ClipboardHistoryItem, _ rhs: ClipboardHistoryItem) -> Bool {
        switch (lhs.sourceApp?.bundleIdentifier, rhs.sourceApp?.bundleIdentifier) {
        case let (left?, right?): left.utf8.elementsEqual(right.utf8)
        case (nil, nil): true
        default: false
        }
    }

    @ViewBuilder
    private var additionOverlay: some View {
        switch additionPresentation {
        case .picker:
            additionPicker
        case .textEditor:
            textAdditionEditor
        case nil:
            EmptyView()
        }
    }

    private var additionPicker: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(AppLocalization.text("添加常用项"))
                .font(.islandMicro(weight: .semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.bottom, 3)

            additionPickerAction("text.alignleft", title: "文字") {
                draftText = ""
                additionPresentation = .textEditor
            }
            additionPickerAction("photo", title: "图片") {
                dismissAddition()
                chooseImage()
            }
            additionPickerAction("doc", title: "文件") {
                dismissAddition()
                chooseFile()
            }
        }
        .frame(width: 148, alignment: .leading)
        .padding(5)
        .islandGlassSurface(.card, cornerRadius: 8)
    }

    private var textAdditionEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(AppLocalization.text("添加常用文字"))
                    .font(.system(size: 12, weight: .semibold))
                Spacer(minLength: 0)
                Button(action: dismissAddition) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .semibold))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                .foregroundStyle(.secondary)
                .help(AppLocalization.text("取消"))
            }

            ZStack(alignment: .topLeading) {
                TextEditor(text: $draftText)
                    .thinScrollChrome(softensEdges: true)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .focused($isDraftTextFocused)
                    .padding(7)

                if draftText.isEmpty {
                    Text(AppLocalization.text("输入文字或 Emoji"))
                        .font(.system(size: 12))
                        .foregroundStyle(.tertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .allowsHitTesting(false)
                }
            }
            .frame(width: 420, height: 170)
            .islandGlassSurface(.input, cornerRadius: 8)

            HStack(spacing: 8) {
                Spacer()
                Button(AppLocalization.text("取消"), action: dismissAddition)
                    .controlSize(.small)
                Button(AppLocalization.text("添加"), action: addDraftText)
                    .buttonStyle(IslandBorderedButtonStyle(prominent: true))
                    .controlSize(.small)
                    .disabled(draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .frame(width: 440, alignment: .leading)
        .padding(10)
        .islandGlassSurface(.card, cornerRadius: 10)
        .onAppear { isDraftTextFocused = true }
        .onDisappear { isDraftTextFocused = false }
    }

    private func additionPickerAction(
        _ symbol: String,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: symbol)
                    .skeuomorphicSymbolMotion(symbol)
                Text(title)
            }
            .font(.system(size: 11, weight: .medium))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .contentShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .skeuomorphicHoverGroup()
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
    }

    private func dismissAddition() {
        isDraftTextFocused = false
        additionPresentation = nil
    }

    private func addDraftText() {
        guard !draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        addPinned(.text(draftText))
        dismissAddition()
    }

    private var emptyStateTitle: String {
        if !store.displayedQuery.searchText.isEmpty || store.displayedQuery.category != .all {
            return "无符合条件的内容"
        }
        return switch store.displayedQuery.scope {
        case .all: "还没有剪贴板历史"
        case .pinned: "还没有常用项"
        case .history: "这里空空如也"
        }
    }

    private var displayedPageNumber: String {
        String(store.currentPage + 1)
    }

    private func jumpToEnteredPage() {
        guard let page = Int(pageInput) else {
            pageInput = displayedPageNumber
            return
        }
        store.loadPage(number: page)
        pageInput = displayedPageNumber
    }

    private var emptyStateDetail: String? {
        if !store.displayedQuery.searchText.isEmpty || store.displayedQuery.category != .all {
            return nil
        }
        return switch store.displayedQuery.scope {
        case .all: "复制内容后会自动记录"
        case .pinned: "点击右上角加号，添加文字、图片或文件"
        case .history: nil
        }
    }

    private func sectionTitle(_ title: String) -> some View {
        Text(title)
            .font(.islandMicro(weight: .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 2)
            .padding(.top, 2)
    }

    private var headerActions: some View {
        HStack(spacing: 8) {
            pinConfirmationBadge
            if store.isLoading && !visibleItems.isEmpty {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityIdentifier("clipboardHistory.refreshing")
            }
            Text("\(store.totalItemCount)")
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
            if filter == .pinned {
                IconButton(
                    symbol: "plus",
                    help: AppLocalization.text("添加常用信息"),
                    isActive: additionPresentation != nil,
                    size: .compact
                ) {
                    additionPresentation = .picker
                }
            }
            IconButton(
                symbol: "trash",
                help: AppLocalization.text("清空历史（保留常用）"),
                size: .compact
            ) {
                store.removeAllHistory()
            }
        }
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: pinConfirmation != nil)
    }

    @ViewBuilder
    private var pinConfirmationBadge: some View {
        if let confirmation = pinConfirmation {
            let title = AppLocalization.text(confirmation.isPinned ? "设为常用" : "移出常用")
            HStack(spacing: 5) {
                Image(systemName: confirmation.isPinned ? "star.fill" : "star")
                Text(title).fitsSingleLine()
                Image(systemName: "checkmark")
                    .foregroundStyle(Color.zislaSuccess)
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Color.zislaSuccess.opacity(0.16), in: Capsule())
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityIdentifier("clipboardHistory.pinConfirmation")
            .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
            .task(id: confirmation.id) {
                try? await Task.sleep(for: .milliseconds(1600))
                guard !Task.isCancelled, pinConfirmation?.id == confirmation.id else { return }
                pinConfirmation = nil
            }
        }
    }

    private func itemRow(_ item: ClipboardHistoryItem) -> some View {
        ClipboardHistoryItemRow(
            item: item,
            onCopy: copyItem,
            recognitionState: store.imageRecognitionStates[item.id],
            recognitionError: store.imageRecognitionError?.id == item.id ? store.imageRecognitionError?.message : nil,
            onCopyImageText: copyImageText,
            onRecognizeImageText: { recognizeImageText(item) },
            onCancelRecognition: { store.cancelImageRecognition(id: item.id) },
            onSendToQuickNote: sendToQuickNote,
            onPinToDesktop: pinToDesktop,
            onSetPinned: { isPinned in
                guard store.setPinned(id: item.id, isPinned: isPinned) else { return false }
                pinConfirmation = (UUID(), isPinned)
                return true
            },
            onRemove: { store.remove(id: item.id) }
        )
        .equatable()
        .id(item.id.uuidString + (item.isPinned ? ".pinned" : ".history"))
    }

    private func chooseImage() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url,
              let image = NSImage(contentsOf: url),
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData),
              let pngData = bitmap.representation(using: .png, properties: [:])
        else { return }
        addPinned(.image(pngData))
    }

    private func chooseFile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.item]
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, let url = panel.url,
              let content = try? ClipboardHistoryContent.file(at: url)
        else { return }
        addPinned(content)
    }

    private func addPinned(_ content: ClipboardHistoryContent) {
        _ = store.recordPinned(content)
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Button {
                    grouping = grouping == .sourceApp ? .none : .sourceApp
                } label: {
                    filterBarLabel(AppLocalization.text("按应用"), symbol: "app", isSelected: grouping == .sourceApp)
                }
                .buttonStyle(IslandPlainButtonStyle())
                .accessibilityIdentifier("clipboardHistory.grouping")
                .accessibilityLabel(AppLocalization.text("按应用"))
                .accessibilityValue(AppLocalization.text(grouping.title))

                ForEach(FileShelfCategory.clipboardCases) { category in
                    let count = categoryCount(for: category)
                    let isSelected = categoryFilter == category
                    let hasItems = category == .all || count > 0

                    Button {
                        categoryFilter = category
                    } label: {
                        filterBarLabel(category.title, symbol: category.symbol,
                                       count: category == .all ? nil : count, isSelected: isSelected)
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .foregroundStyle(hasItems ? .primary : .tertiary)
                    .disabled(!hasItems)
                    .accessibilityIdentifier("clipboardHistory.category." + category.rawValue)
                }
            }
        }
        .frame(height: 28)
    }

    private func filterBarLabel(_ title: String, symbol: String, count: Int? = nil, isSelected: Bool) -> some View {
        HStack(spacing: 4) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .medium))
                .skeuomorphicSymbolMotion(symbol)
            Text(title)
                .font(.system(size: 10, weight: .medium))
            if let count {
                Text("\(count)")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .skeuomorphicHoverGroup()
        .background {
            if isSelected {
                RoundedRectangle(cornerRadius: 999, style: .continuous)
                    .fill(Color.fillCard)
                    .shadow(color: Color.black.opacity(0.15), radius: 2, x: 0, y: 1)
            }
        }
    }

    private func categoryCount(for category: FileShelfCategory) -> Int {
        guard category != .all else { return 0 }
        return store.categoryCounts[category, default: 0]
    }
}

private struct ClipboardFilterSegmentedControl: View {
    @Binding var selection: ClipboardFilter
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic

    var body: some View {
        DraggableGlassSelector(
            selection: $selection,
            options: Array(ClipboardFilter.allCases),
            selectionID: "clipboard-filter-selection",
            usesLiquidGlass: visualStyle == .transparent,
            accessibilityLabel: { AppLocalization.text($0.title) },
            optionHelp: { AppLocalization.text("只看%@", AppLocalization.text($0.title)) },
            onDragSelectionChange: { haptic(.alignment) }
        ) { filter, isActive in
            HStack(spacing: 4) {
                let icon = isActive ? filter.activeIcon : filter.icon
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .skeuomorphicSymbolMotion(icon)
                Text(AppLocalization.text(filter.title))
                    .fitsSingleLine()
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isActive ? .primary : .secondary)
            .padding(.horizontal, 11)
            .frame(minHeight: 20)
            .skeuomorphicHoverGroup()
        }
    }
}

private struct ClipboardCopyButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .highPriorityGesture(TapGesture(count: 2).exclusively(before: TapGesture())
                .onEnded { if case .first = $0 { configuration.trigger() } })
    }
}

private struct ClipboardHistoryItemRow: View, Equatable {
    let item: ClipboardHistoryItem
    let onCopy: (ClipboardHistoryItem) -> Bool
    let recognitionState: ClipboardImageRecognitionState?
    let recognitionError: String?
    let onCopyImageText: (ClipboardHistoryItem) -> Void
    let onRecognizeImageText: () -> Void
    let onCancelRecognition: () -> Void
    let onSendToQuickNote: (ClipboardHistoryItem) -> Void
    let onPinToDesktop: (@MainActor @Sendable (ClipboardHistoryItem) -> Void)?
    let onSetPinned: (Bool) -> Bool
    let onRemove: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandHaptic) private var haptic
    @State private var isHovered = false
    @State private var copyConfirmation: UUID?

    nonisolated static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.item == rhs.item && lhs.recognitionState == rhs.recognitionState && lhs.recognitionError == rhs.recognitionError
            && (lhs.onPinToDesktop == nil) == (rhs.onPinToDesktop == nil)
    }

    var body: some View {
        HStack(spacing: 9) {
            Button {
                copy()
            } label: {
                HStack(spacing: 9) {
                    preview
                        .frame(width: 42, height: 42)
                        .background(Color.fillControl)
                        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            if let confirmation = copyConfirmation {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color.zislaSuccess)
                                    .padding(2)
                                    .transition(reduceMotion ? .identity : .scale.combined(with: .opacity))
                                    .accessibilityHidden(true)
                                    .task(id: confirmation) {
                                        try? await Task.sleep(for: .milliseconds(900))
                                        guard !Task.isCancelled, copyConfirmation == confirmation else { return }
                                        copyConfirmation = nil
                                    }
                            }
                        }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.recognizedImageText.flatMap { $0.isEmpty ? nil : $0 } ?? (item.content.isImage ? AppLocalization.text("图片") : item.content.previewText))
                            .font(.system(size: 11, weight: .medium))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        Text(subtitle)
                            .font(.islandMicro())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .buttonStyle(ClipboardCopyButtonStyle())
            .help(AppLocalization.text(copyConfirmation == nil ? "复制到剪贴板" : "已复制到剪贴板"))

            Button {
                onSendToQuickNote(item)
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "note.text")
                        .font(.system(size: 10))
                        .skeuomorphicSymbolMotion("note.text")
                    Text(AppLocalization.text("随记"))
                        .font(.system(size: 10, weight: .medium))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .foregroundStyle(.secondary)
            .help(AppLocalization.text("发送到随记"))

            // Favorites toggle: filled star = already in favorites; tap to add/remove from favorites.
            Button(action: togglePinned) {
                let starSymbol = item.isPinned ? "star.fill" : "star"
                HStack(spacing: 3) {
                    Image(systemName: starSymbol)
                        .font(.system(size: 10))
                        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                        .skeuomorphicSymbolMotion(starSymbol)
                    Text(AppLocalization.text("常用"))
                        .font(.system(size: 10, weight: .medium))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .foregroundStyle(item.isPinned ? Color.accentColor : .secondary)
            .help(item.isPinned ? AppLocalization.text("移出常用") : AppLocalization.text("设为常用"))

            Button {
                remove()
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10))
                        .skeuomorphicSymbolMotion("xmark")
                    Text(AppLocalization.text("删除"))
                        .font(.system(size: 10, weight: .medium))
                }
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            .foregroundStyle(.secondary)
            .help(AppLocalization.text("删除"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(isHovered ? Color.primary.opacity(0.16) : Color.fillControl)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: isHovered)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: copyConfirmation != nil)
        .animation(reduceMotion ? nil : ZislaMotion.selection, value: item.isPinned)
        .onHover { isHovered = $0 }
        .onDisappear { copyConfirmation = nil }
        .onDrag { dragProvider }
        .contextMenu {
            Button(AppLocalization.text("复制")) { copy() }
            if item.content.isImage {
                if recognitionState != nil {
                    Button(AppLocalization.text("取消图片文字识别"), action: onCancelRecognition)
                } else {
                    Button(AppLocalization.text("识别图片文字"), action: onRecognizeImageText)
                    Button(AppLocalization.text("复制图片文字")) { onCopyImageText(item) }
                }
            }
            Button(AppLocalization.text("发送到随记")) { onSendToQuickNote(item) }
            if let onPinToDesktop {
                Button(AppLocalization.text("固定到桌面")) { onPinToDesktop(item) }
            }
            Button(item.isPinned ? AppLocalization.text("移出常用") : AppLocalization.text("设为常用"), action: togglePinned)
            Divider()
            Button(AppLocalization.text("删除"), role: .destructive) {
                remove()
            }
        }
    }

    private func copy() {
        guard onCopy(item) else {
            copyConfirmation = nil
            return
        }
        copyConfirmation = UUID()
        haptic(.generic)
    }

    private func togglePinned() {
        if onSetPinned(!item.isPinned) { haptic(.generic) }
    }

    private func remove() {
        withAnimation(reduceMotion ? nil : ZislaMotion.selection) {
            onRemove()
        }
    }

    @ViewBuilder
    private var preview: some View {
        switch item.content {
        case .text:
            Image(systemName: "text.alignleft")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
        case .image(let data):
            if let image = ClipboardImagePreviewCache.shared.image(for: item.id, data: data) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .clipped()
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        case .file:
            Image(systemName: "doc")
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private var subtitle: String {
        if let recognitionState {
            return AppLocalization.text(recognitionState == .queued ? "等待识别图片文字" : "正在识别图片文字")
        }
        if let recognitionError { return recognitionError }
        if item.recognizedImageText?.isEmpty == true { return AppLocalization.text("未识别到文字") }
        let detail = AppLocalization.text(contentTypeName)
            + " · "
            + AppLocalization.text("拷贝于 %@", item.lastCopiedAtText())
        if let source = item.sourceApp {
            return source.name + " · " + detail
        }
        return detail
    }

    private var contentTypeName: String {
        switch item.content {
        case .text: "文本"
        case .image: "图片"
        case .file: "文件"
        }
    }

    private var dragProvider: NSItemProvider {
        switch item.content {
        case let .text(value):
            NSItemProvider(object: value as NSString)
        case let .file(reference):
            NSItemProvider(object: reference.url as NSURL)
        case .image:
            NSItemProvider()
        }
    }
}

@MainActor
final class ClipboardImagePreviewCache {
    static let shared = ClipboardImagePreviewCache()

    private let images = NSCache<NSUUID, NSImage>()
    private let maximumPixelSize: Int

    init(maximumPixelSize: Int = 84) {
        self.maximumPixelSize = maximumPixelSize
        images.countLimit = 30
        images.totalCostLimit = max(1_200_000, 4 * maximumPixelSize * maximumPixelSize * 8)
    }

    func image(for id: UUID, data: @autoclosure () -> Data?) -> NSImage? {
        image(for: id) {
            data().flatMap { CGImageSourceCreateWithData($0 as CFData, nil) }
        }
    }

    func image(for id: UUID, fileURL: URL) -> NSImage? {
        guard UTType(filenameExtension: fileURL.pathExtension)?.conforms(to: .image) == true else { return nil }
        return image(for: id) {
            CGImageSourceCreateWithURL(fileURL as CFURL, nil)
        }
    }

    private func image(for id: UUID, source: () -> CGImageSource?) -> NSImage? {
        let key = id as NSUUID
        if let cached = images.object(forKey: key) { return cached }
        guard let source = source() else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
        else { return nil }

        let image = NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
        images.setObject(image, forKey: key, cost: thumbnail.width * thumbnail.height * 4)
        return image
    }
}
