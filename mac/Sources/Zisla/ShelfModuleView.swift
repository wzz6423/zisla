import AppKit
import ImageIO
import ZislaCore
import ZislaKit
import SwiftUI

struct ShelfModuleView: View {
    @ObservedObject var model: AppModel
    @ObservedObject private var noteEditor: ContextNoteShelfEditor
    @ObservedObject private var contextActions: ShelfContextActions
    @StateObject private var dropState = FileDropState()
    @State private var searchText = ""
    @State private var selection = FileShelfSelection()
    @Environment(\.islandControlStyle) private var controlStyle
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.islandHaptic) private var haptic

    nonisolated static let categorySelectionCornerRadius: CGFloat = IslandSurfaceGeometry.moduleInnerCornerRadius

    private static let shelfShape = IslandSurfaceGeometry.moduleContentShape(
        bottomTrailingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
    )

    private static let shareShoulderShape = IslandSurfaceGeometry.moduleContentShape(
        bottomLeadingRadius: IslandSurfaceGeometry.moduleOuterBottomCornerRadius
    )

    init(model: AppModel) {
        self.model = model
        noteEditor = model.contextNoteEditor
        contextActions = model.shelfContextActions
    }

    var body: some View {
        HStack(spacing: IslandModuleLayout.shelfColumnSpacing) {
            shareShoulder
                .frame(width: IslandModuleLayout.shelfShareWidth)
                .onDrop(
                    of: TransferDropDelegate.supportedTypes,
                    delegate: TransferDropDelegate(isTargeted: dropState.binding(\.shareTargeted, haptic: haptic)) {
                        model.share($0)
                    }
                )

            VStack(spacing: 0) {
                HStack {
                    Label(AppLocalization.text("中转站"), systemImage: "tray.full")
                        .font(.system(size: 12, weight: .semibold))
                    Spacer()
                    Text("\(filteredItems.count)")
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(.secondary)

                    Button {
                        if !noteEditor.resumeNew() { model.onBeginContextNote?() }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "square.and.pencil")
                                .font(.system(size: 11, weight: .medium))
                                .skeuomorphicSymbolMotion("square.and.pencil")
                            Text(AppLocalization.text("记录便签"))
                                .font(.system(size: 10, weight: .medium))
                        }
                        .skeuomorphicHoverGroup()
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))

                    Button {
                        model.pasteFilesToShelf()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "doc.on.clipboard")
                                .font(.system(size: 11, weight: .medium))
                                .skeuomorphicSymbolMotion("doc.on.clipboard")
                            Text(AppLocalization.text("粘贴"))
                                .font(.system(size: 10, weight: .medium))
                        }
                        .skeuomorphicHoverGroup()
                    }
                    .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                    .help(AppLocalization.text("粘贴内容到中转站"))
                    .keyboardShortcut(noteEditor.isPresented ? nil : KeyboardShortcut("v", modifiers: .command))

                    if !model.shelf.items.isEmpty {
                        Button {
                            selection.toggleMode()
                        } label: {
                            let symbol = selection.isSelecting ? "checkmark" : "checkmark.circle"
                            HStack(spacing: 4) {
                                Image(systemName: symbol)
                                    .font(.system(size: 11, weight: .medium))
                                    .skeuomorphicSymbolMotion(symbol)
                                Text(AppLocalization.text(selection.isSelecting ? "完成" : "多选"))
                                    .font(.system(size: 10, weight: .medium))
                            }
                            .skeuomorphicHoverGroup()
                        }
                        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                        .accessibilityIdentifier("shelf.selectionMode")
                    }

                    if !model.shelf.items.isEmpty && !selection.isSelecting {
                        ShelfBatchActions(
                            canReveal: model.shelf.items.contains { $0.text == nil },
                            onQuickNote: { model.receiveQuickNoteTransferItems(model.shelfTransferItems(model.shelf.items)) },
                            onCopy: { model.copyShelfItems(model.shelf.items) },
                            onShare: { model.share(model.shelfTransferItems(model.shelf.items)) },
                            onReveal: { revealItems(model.shelf.items) },
                            onSendToLuma: model.agentChat.options.enabled
                                ? { model.sendShelfItemsToAgentChat(model.shelf.items, target: .luma) }
                                : nil,
                            onSendToOrbit: model.orbit.options.enabled
                                ? { model.sendShelfItemsToAgentChat(model.shelf.items, target: .orbit) }
                                : nil
                        )

                        MechanicalCircularActionButton(
                            flatSymbol: "trash",
                            iconAnimation: .trashDump,
                            accentColor: Color.zislaWarning,
                            help: AppLocalization.text("清空中转站"),
                            isDisabled: contextActions.isProcessing,
                            action: confirmClearShelf
                        )
                        .accessibilityLabel(AppLocalization.text("清空中转站"))
                        .accessibilityIdentifier("shelf.clear")
                    }
                }
                .frame(height: 30)
                .padding(.horizontal, 10)

                let presets = model.settingsStore.settings.activeShelfDropPresets
                if !presets.isEmpty {
                    ShelfDropPresetBar(presets: presets, contextActions: contextActions,
                                       applyToSelection: Self.presetSelectionAction(for: selection, items: model.shelf.items) { id, items in
                                           model.performShelfDropPreset(id, from: .selection(items))
                                       },
                                       onDrop: { id, items in model.performShelfDropPreset(id, from: .drop(items)) })
                }

                categoryFilterBar

                searchBar

                VStack(spacing: 0) {
                    if selection.isSelecting {
                        selectionBar
                            .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -4)))
                    }
                }
                .animation(reduceMotion ? nil : ZislaMotion.selection, value: selection.isSelecting)
                if contextActions.isProcessing {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(AppLocalization.text("正在处理…")).font(.system(size: 10))
                        Spacer()
                        Button(AppLocalization.text("取消"), action: contextActions.cancel)
                            .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
                            .disabled(!contextActions.isCancellable)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                }

                Hairline()

                Group {
                    if noteEditor.isPresented, let draft = noteEditor.draft {
                        ContextNoteDetailView(draft: draft, canSetReminder: noteEditor.itemID != nil,
                                              onCopy: { model.copyContextNoteText(draft.text) },
                                              onNavigate: { model.navigateToContextNote(draft.location) },
                                              onSave: { model.saveShelfContextNote() },
                                              onClose: { noteEditor.close() },
                                              onCopyScreenshot: { model.copyContextNoteScreenshot($0) },
                                              onOpenScreenshot: { [model] screenshot in
                                                  noteEditor.screenshotPreview.present(screenshot, onCopy: { [weak model] png in
                                                      model?.copyContextNoteScreenshot(png)
                                                  }, onSave: { [weak model] png in
                                                      ScreenshotImageExport.presentSavePanel(for: png) { [weak model] message in
                                                          if let message { model?.transientMessage = message }
                                                      }
                                                  })
                                              })
                                              .id(ObjectIdentifier(draft))
                    } else if let screenshot = noteEditor.screenshot {
                        let item = model.shelf.items.first { $0.id == screenshot.id }
                        ShelfScreenshotDetailView(detail: screenshot, onCopy: {
                            if let item { model.copyShelfItems([item]) }
                        }, onSave: {
                            if let item { model.saveShelfScreenshot(item) }
                        }, onEdit: item.flatMap(screenshotEditAction(for:)), onClose: { noteEditor.close() })
                    } else if model.shelf.items.isEmpty {
                        EmptyState(
                            symbol: "tray.and.arrow.down",
                            title: AppLocalization.text("中转站为空"),
                            tint: dropState.shelfTargeted
                                ? Color(red: 0.48, green: 0.9, blue: 0.62)
                                : .secondary
                        )
                    } else if filteredItems.isEmpty {
                        EmptyState(
                            symbol: "line.3.horizontal.decrease.circle",
                            title: AppLocalization.text("无符合条件的内容"),
                            tint: .secondary
                        )
                    } else {
                        ScrollView(.vertical) {
                            ShelfItemCollection(items: filteredItems, category: model.selectedShelfCategory) { item in
                                ShelfItemView(
                                    item: item,
                                    onOpen: {
                                        openItems(actionItems(contextID: item.id))
                                    },
                                    onCopy: { model.copyShelfItems(actionItems(contextID: item.id)) },
                                    onSave: { model.saveShelfScreenshot(item) },
                                    onEdit: selection.isSelecting ? nil : screenshotEditAction(for: item),
                                    prepareDragPayload: {
                                        guard item.screenshotMetadata != nil else { return item.payload }
                                        do { return .file(try model.shelf.screenshotFileURL(id: item.id)) }
                                        catch {
                                            model.transientMessage = error.localizedDescription
                                            return nil
                                        }
                                    },
                                    onSendToQuickNote: {
                                        model.receiveQuickNoteTransferItems(model.shelfTransferItems(actionItems(contextID: item.id)))
                                    },
                                    onRemove: {
                                        removeItems([$0])
                                    },
                                    selectionIndex: selection.ids.firstIndex(of: item.id).map { $0 + 1 },
                                    onSelect: selection.isSelecting ? { selection.toggle(item.id) } : nil,
                                    prepareDragPayloads: selection.isSelecting ? {
                                        model.shelfTransferItems(actionItems(contextID: item.id)).compactMap(\.shelfPayload)
                                    } : nil,
                                    menuActions: menuActions(for: actionItems(contextID: item.id))
                                )
                            }
                            .padding(.leading, 4)
                            .padding(.trailing, 8)
                            .padding(.vertical, 7)
                        }
                        .scrollIndicators(.visible)
                        .thinScrollChrome(softensEdges: true)
                    }
                }
                .shelfDropTarget(isTargeted: dropState.binding(\.shelfTargeted, haptic: haptic)) {
                    model.receiveShelfDropItems($0)
                }
            }
            .background {
                moduleBackground(shape: Self.shelfShape, targeted: dropState.shelfTargeted)
            }
            .clipShape(Self.shelfShape)
            .overlay {
                moduleStroke(shape: Self.shelfShape, targeted: dropState.shelfTargeted)
            }
        }
        .frame(height: IslandModuleLayout.shelfContentHeight)
        .onChange(of: filteredItems.map(\.id)) { _, ids in selection.retainVisible(ids) }
        .onChange(of: contextActions.generatedItemID) { _, id in
            if id != nil { searchText = ""; selection.clear() }
        }
    }

    private var selectionBar: some View {
        HStack(spacing: 10) {
            Text(AppLocalization.text("已选择 %ld 个项目", selection.ids.count))
                .font(.system(size: 10, weight: .medium))
            Spacer()
            Button(AppLocalization.text("全选")) { selection.selectAll(filteredItems.map(\.id)) }
                .disabled(filteredItems.isEmpty)
            Button(AppLocalization.text("取消选择")) { selection.clear() }
                .disabled(selection.ids.isEmpty)
            ShelfSelectionMenu(actions: menuActions(for: actionItems()))
                .fixedSize()
                .disabled(selection.ids.isEmpty || contextActions.isProcessing)
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
        .font(.system(size: 10, weight: .medium))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }

    private func actionItems(contextID: UUID? = nil) -> [FileShelfItem] {
        let ids = selection.actionIDs(availableIDs: model.shelf.items.map(\.id), contextID: contextID)
        let items = Dictionary(uniqueKeysWithValues: model.shelf.items.map { ($0.id, $0) })
        return ids.compactMap { items[$0] }
    }

    static func agentChatMenuActions(
        lumaEnabled: Bool,
        orbitEnabled: Bool,
        isEnabled: Bool,
        send: @escaping (AppModel.AgentChatTransferTarget) -> Void
    ) -> [ShelfMenuAction] {
        var result: [ShelfMenuAction] = []
        if lumaEnabled {
            result.append(ShelfMenuAction(title: "发送到 Luma", isEnabled: isEnabled) { send(.luma) })
        }
        if orbitEnabled {
            result.append(ShelfMenuAction(title: "发送到 Orbit", isEnabled: isEnabled) { send(.orbit) })
        }
        return result
    }

    static func cloudShareMenuActions(
        pluginEnabled: Bool,
        isEnabled: Bool,
        share: @escaping () -> Void
    ) -> [ShelfMenuAction] {
        guard pluginEnabled else { return [] }
        return [ShelfMenuAction(title: CloudSharePlugin.titleKey, isEnabled: isEnabled, action: share)]
    }

    static func presetSelectionAction(for selection: FileShelfSelection, items: [FileShelfItem],
                                      run: @escaping (ShelfDropPreset.ID, [FileShelfItem]) -> Void) -> ((ShelfDropPreset.ID) -> Void)? {
        guard !selection.ids.isEmpty else { return nil }
        let itemsByID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        let selected = selection.ids.compactMap { itemsByID[$0] }
        guard selected.contains(where: { $0.text == nil }) else { return nil }
        return { run($0, selected) }
    }

    private func menuActions(for items: [FileShelfItem]) -> [ShelfMenuAction] {
        let canAct = !items.isEmpty && !contextActions.isProcessing
        var actions = [ShelfMenuAction(title: items.count == 1 && items[0].screenshotMetadata != nil ? "预览" : "打开",
                                       isEnabled: canAct && (items.count == 1 || items.allSatisfy { $0.noteLocation == nil && $0.screenshotMetadata == nil }),
                                       action: { openItems(items) })]
        if items.count == 1, let item = items.first, let onEdit = screenshotEditAction(for: item) {
            actions.append(ShelfMenuAction(title: "继续编辑", isEnabled: canAct, action: onEdit))
        }
        actions.append(ShelfMenuAction(title: "在 Finder 中显示", isEnabled: canAct && items.contains { $0.text == nil },
                                       action: { revealItems(items) }))
        actions.append(ShelfMenuAction(title: "复制", isEnabled: canAct, action: { model.copyShelfItems(items) }))
        if model.settingsStore.settings.desktopPinsEnabled, items.count == 1, let item = items.first {
            actions.append(ShelfMenuAction(title: "固定到桌面", isEnabled: canAct,
                                           action: { model.desktopPins.pin(.shelf(item.id)) }))
        }
        if items.contains(where: { $0.screenshotMetadata != nil }) {
            actions.append(ShelfMenuAction(title: "保存", isEnabled: canAct && items.count == 1,
                                           action: { if let item = items.first { model.saveShelfScreenshot(item) } }))
        }
        actions.append(ShelfMenuAction(title: "发送到随记", isEnabled: canAct, action: {
            model.receiveQuickNoteTransferItems(model.shelfTransferItems(items))
        }))
        actions.append(contentsOf: Self.agentChatMenuActions(
            lumaEnabled: model.agentChat.options.enabled,
            orbitEnabled: model.orbit.options.enabled,
            isEnabled: canAct,
            send: { model.sendShelfItemsToAgentChat(items, target: $0) }
        ))
        actions.append(ShelfMenuAction(title: "分享", isEnabled: canAct, action: {
            model.share(model.shelfTransferItems(items))
        }))
        if model.shelfLANTransfer.isEnabled {
            actions.append(ShelfMenuAction(title: "局域网快传", isEnabled: canAct, action: {
                model.shelfLANTransfer.present(items, language: model.languageStore.language)
            }))
        }
        actions.append(contentsOf: Self.cloudShareMenuActions(
            pluginEnabled: model.cloudShare.isEnabled,
            isEnabled: canAct && ShelfContextAction.compressFiles.supports(items),
            share: { model.cloudShare.presentShareWindow(items, language: model.languageStore.language) }
        ))
        for action in ShelfContextAction.allCases {
            let featureEnabled: Bool
            switch action {
            case .editVideo, .importToStudioLibrary: featureEnabled = model.settingsStore.settings.screenRecordingEnabled
            case .resizeImages, .convertImages: featureEnabled = model.settingsStore.settings.imageToolsEnabled
            default: featureEnabled = true
            }
            actions.append(ShelfMenuAction(title: action.title,
                                           isEnabled: canAct && featureEnabled && action.supports(items),
                                           action: { model.performShelfContextAction(action, items: items) }))
        }
        actions.append(ShelfMenuAction(title: "移除", isEnabled: canAct, isDestructive: true, action: { removeItems(items) }))
        return actions
    }

    private func screenshotEditAction(for item: FileShelfItem) -> (() -> Void)? {
        guard model.canEditShelfScreenshot(item) else { return nil }
        return { model.editShelfScreenshot(item) }
    }

    private func revealItems(_ items: [FileShelfItem]) {
        do {
            let urls = try ShelfContextActions.fileURLs(items.filter { $0.text == nil }, in: model.shelf, requiresRegularFile: false)
            defer { urls.forEach(model.shelf.endAccessing) }
            NSWorkspace.shared.activateFileViewerSelecting(urls)
        } catch { model.transientMessage = error.localizedDescription }
    }

    private func openItems(_ items: [FileShelfItem]) {
        if items.count == 1, let item = items.first {
            if item.noteLocation != nil { noteEditor.open(item); return }
            if item.screenshotMetadata != nil {
                do { try noteEditor.openScreenshot(item, in: model.shelf) }
                catch { model.transientMessage = error.localizedDescription }
                return
            }
        }
        do {
            try Self.openFileItems(items, in: model.shelf, open: { NSWorkspace.shared.open($0) })
        } catch { model.transientMessage = error.localizedDescription }
    }

    static func openFileItems(_ items: [FileShelfItem], in shelf: FileShelfStore, open: (URL) -> Bool) throws {
        let files = items.filter { $0.text == nil }
        let urls = try ShelfContextActions.fileURLs(files, in: shelf, requiresRegularFile: false)
        defer { urls.forEach(shelf.endAccessing) }
        let resolved = Dictionary(uniqueKeysWithValues: zip(files.map(\.id), urls))
        for item in items {
            if !open(item.linkURL ?? resolved[item.id] ?? item.url) {
                throw ShelfContextActionError.unavailableFile(item.displayName)
            }
        }
    }

    private func removeItems(_ items: [FileShelfItem]) {
        var errors: [String] = []
        for item in items {
            model.shelf.remove(id: item.id)
            if let error = model.shelf.errorDescription { errors.append(error) }
            if !model.shelf.items.contains(where: { $0.id == item.id }) { noteEditor.removed(item.id) }
        }
        if !errors.isEmpty { model.transientMessage = errors.joined(separator: "\n") }
        selection.retainVisible(filteredItems.map(\.id))
    }

    private func confirmClearShelf() {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppLocalization.text("清空中转站？")
        alert.informativeText = AppLocalization.text("将删除中转站中的全部条目，包括暂存截图和便签。Finder 中的原文件会保留。")
        alert.addButton(withTitle: AppLocalization.text("取消"))
        alert.addButton(withTitle: AppLocalization.text("清空"))
        WindowPlacement.prepareModal(alert.window, on: WindowPlacement.screenUnderMouse())
        guard alert.runModal() == .alertSecondButtonReturn else { return }

        let previousIDs = Set(model.shelf.items.map(\.id))
        model.shelf.removeAll()
        for id in previousIDs.subtracting(model.shelf.items.map(\.id)) {
            noteEditor.removed(id)
        }
        if let error = model.shelf.errorDescription { model.transientMessage = error }
    }

    private var searchBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(.secondary)
            TextField(AppLocalization.text("搜索中转内容"), text: $searchText)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(FileShelfCategory.fileShelfCases) { category in
                    let count = categoryCount(for: category)
                    let isSelected = model.selectedShelfCategory == category
                    Button {
                        model.selectedShelfCategory = category
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: category.symbol)
                                .font(.system(size: 10, weight: .medium))
                                .skeuomorphicSymbolMotion(category.symbol)
                            Text(category.title)
                                .font(.system(size: 10, weight: .medium))
                            if category != .all {
                                Text("\(count)")
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 8)
                        .frame(height: ShelfDropPresetBar.chipHeight)
                        .skeuomorphicHoverGroup()
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: Self.categorySelectionCornerRadius, style: .continuous)
                                    .fill(Color.fillCard)
                                    .shadow(color: Color.black.opacity(0.15), radius: 2, x: 0, y: 1)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: Self.categorySelectionCornerRadius, style: .continuous))
                    }
                    .buttonStyle(IslandPlainButtonStyle())
                    .disabled(count == 0 && category != .all)
                    .opacity(count == 0 && category != .all ? 0.4 : 1)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }

    private var filteredItems: [FileShelfItem] {
        Self.filteredItems(in: model.shelf.items, category: model.selectedShelfCategory, searchText: searchText)
    }

    static func filteredItems(in source: [FileShelfItem], category: FileShelfCategory, searchText: String) -> [FileShelfItem] {
        var items = source

        // Apply the category filter.
        if category != .all {
            items = items.filter { $0.category == category }
        }

        // Apply the search filter.
        if !searchText.isEmpty {
            items = items.filter { item in
                item.searchText.localizedCaseInsensitiveContains(searchText)
            }
        }

        return items
    }

    private func categoryCount(for category: FileShelfCategory) -> Int {
        Self.categoryCount(for: category, in: model.shelf.items)
    }

    static func categoryCount(for category: FileShelfCategory, in items: [FileShelfItem]) -> Int {
        if category == .all {
            return items.count
        }
        return items.filter { $0.category == category }.count
    }

    private var shareShoulder: some View {
        return VStack(spacing: 6) {
            VStack(spacing: 6) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 20, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .skeuomorphicSymbolMotion("square.and.arrow.up")
                Text(AppLocalization.text("共享"))
                    .font(.system(size: 11, weight: .semibold))
            }
            .skeuomorphicHoverGroup()
            Button {
                model.shareFromPasteboard()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 10, weight: .medium))
                        .skeuomorphicSymbolMotion("doc.on.clipboard")
                    Text(AppLocalization.text("粘贴"))
                        .font(.system(size: 10, weight: .medium))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                .skeuomorphicHoverGroup()
            }
            .buttonStyle(IslandPlainButtonStyle())
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .help(AppLocalization.text("从剪贴板共享（文件或文字）"))
        }
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(8)
        .background {
            moduleBackground(shape: Self.shareShoulderShape, targeted: dropState.shareTargeted)
        }
        .clipShape(Self.shareShoulderShape)
        .overlay {
            moduleStroke(shape: Self.shareShoulderShape, targeted: dropState.shareTargeted)
        }
        .help(AppLocalization.text("拖入或粘贴后系统共享"))
    }

    /// Relay and shared blocks use plain card fills because Liquid Glass competes with their file icons;
    /// transparent themes also avoid the glass branch and retain only targeted drag-and-drop feedback.
    @ViewBuilder
    private func moduleBackground<Surface: Shape>(
        shape: Surface,
        targeted: Bool
    ) -> some View {
        ZStack {
            shape.fill(Color.fillCard)
            shape.fill(Color.accentColor.opacity(targeted ? 0.12 : 0))
        }
        .animation(reduceMotion ? nil : ZislaMotion.hover, value: targeted)
        .allowsHitTesting(false)
    }

    private func moduleStroke(shape: UnevenRoundedRectangle, targeted: Bool) -> some View {
        shape.strokeBorder(targeted ? Color.accentColor : .strokeCard, lineWidth: 1)
            .animation(reduceMotion ? nil : ZislaMotion.hover, value: targeted)
    }
}

struct ShelfBatchActions: View {
    let canReveal: Bool
    let onQuickNote: () -> Void
    let onCopy: () -> Void
    let onShare: () -> Void
    let onReveal: () -> Void
    var onSendToLuma: (() -> Void)? = nil
    var onSendToOrbit: (() -> Void)? = nil
    @Environment(\.locale) private var locale

    var body: some View {
        ViewThatFits(in: .horizontal) {
            buttons(compact: false)
            buttons(compact: true)
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
    }

    private func buttons(compact: Bool) -> some View {
        HStack(spacing: 8) {
            button("随记", symbol: "note.text", help: "全部发送到随记", compact: compact, action: onQuickNote)
            if let onSendToLuma {
                button("Luma", symbol: AgentChatPlugin.symbol, help: "发送到 Luma", compact: compact, action: onSendToLuma)
            }
            if let onSendToOrbit {
                button("Orbit", symbol: IslandModule.orbit.symbol, help: "发送到 Orbit", compact: compact, action: onSendToOrbit)
            }
            button("复制", symbol: "doc.on.doc", help: "复制全部内容", compact: compact, action: onCopy)
            button("分享", symbol: "square.and.arrow.up", help: "系统分享", compact: compact, action: onShare)
            button("显示", symbol: "folder", help: "在 Finder 中显示", compact: compact, action: onReveal)
                .disabled(!canReveal)
        }
        .fixedSize()
    }

    private func button(_ title: String, symbol: String, help: String, compact: Bool, action: @escaping () -> Void) -> some View {
        let label = AppLocalization.string(title, locale: locale)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .medium))
                    .skeuomorphicSymbolMotion(symbol)
                if !compact {
                    Text(label).font(.system(size: 10, weight: .medium))
                }
            }
            .frame(minWidth: 24, minHeight: 24)
            .contentShape(Rectangle())
            .skeuomorphicHoverGroup()
        }
        .accessibilityLabel(label)
        .help(AppLocalization.string(help, locale: locale))
    }
}

struct ShelfNoteApplicationGroup: Identifiable {
    enum ID: Hashable {
        case application(String)
        case desktop
    }

    let id: ID
    var items: [FileShelfItem]

    var title: String {
        switch id {
        case .application(let name): name
        case .desktop: AppLocalization.text("桌面")
        }
    }

    static func groups(in items: [FileShelfItem]) -> [Self] {
        var groups: [Self] = []
        for item in items {
            guard let location = item.noteLocation else { continue }
            let id: ID
            switch location {
            case .webPage(_, _, let name), .window(_, let name, _): id = .application(name)
            case .desktop: id = .desktop
            }
            if let index = groups.firstIndex(where: { $0.id == id }) {
                groups[index].items.append(item)
            } else {
                groups.append(Self(id: id, items: [item]))
            }
        }
        return groups
    }
}

struct ShelfItemCollection<Content: View>: View {
    let items: [FileShelfItem]
    let category: FileShelfCategory
    @ViewBuilder var content: (FileShelfItem) -> Content

    var body: some View {
        if category == .note {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(ShelfNoteApplicationGroup.groups(in: items)) { group in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(group.title)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        grid(group.items)
                    }
                }
            }
        } else {
            grid(items)
        }
    }

    private func grid(_ items: [FileShelfItem]) -> some View {
        ShelfGridLayout() {
            ForEach(items) { item in
                content(item)
                    .layoutValue(key: ShelfColumnSpan.self, value: item.noteLocation == nil && item.screenshotMetadata == nil ? 1 : 2)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct ShelfColumnSpan: LayoutValueKey {
    static let defaultValue = 1
}

struct ShelfGridLayout: Layout {
    var layoutDirection: LayoutDirection = .leftToRight

    static func resolvedWidth(proposal: CGFloat?, minimum: CGFloat) -> CGFloat {
        max(proposal.flatMap { $0.isFinite ? $0 : nil } ?? 140, minimum)
    }

    static func frames(columnSpans: [Int], width: CGFloat, layoutDirection: LayoutDirection = .leftToRight) -> [CGRect] {
        let columns = max(columnSpans.max() ?? 1, Int((width + 8) / 74))
        let spacing = columns > 1 ? (width - CGFloat(columns * 66)) / CGFloat(columns - 1) : 8
        var column = 0
        var row = 0
        return columnSpans.map { span in
            if column + span > columns {
                column = 0
                row += 1
            }
            let itemWidth = CGFloat(span * 74 - 8)
            let leading = CGFloat(column) * (66 + spacing) + CGFloat(span - 1) * (spacing - 8) / 2
            let frame = CGRect(
                x: layoutDirection == .rightToLeft ? width - leading - itemWidth : leading,
                y: CGFloat(row * 92), width: itemWidth, height: 84
            )
            column += span
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let spans = subviews.map { $0[ShelfColumnSpan.self] }
        let width = Self.resolvedWidth(
            proposal: proposal.width,
            minimum: CGFloat((spans.max() ?? 1) * 74 - 8)
        )
        let frames = Self.frames(columnSpans: spans, width: width)
        return CGSize(width: width, height: frames.last?.maxY ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = Self.frames(columnSpans: subviews.map { $0[ShelfColumnSpan.self] }, width: bounds.width,
                                 layoutDirection: layoutDirection)
        for (subview, frame) in zip(subviews, frames) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}

struct ShelfMenuAction {
    var title: String
    var isEnabled: Bool = true
    var isDestructive = false
    var action: () -> Void

    @MainActor
    static func nativeMenu(for actions: [Self]) -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        for action in actions {
            let item = FileShelfContextMenuItem(title: action.title, enabled: action.isEnabled, handler: action.action)
            if action.isDestructive, action.isEnabled {
                item.attributedTitle = NSAttributedString(string: item.title, attributes: [.foregroundColor: NSColor.systemRed])
            }
            menu.addItem(item)
        }
        return menu
    }
}

struct ShelfItemView: View {
    @Environment(\.islandMenuTracking) private var trackMenu
    @Environment(\.islandControlStyle) private var controlStyle
    var item: FileShelfItem
    var onOpen: () -> Void
    var onCopy: () -> Void
    var onSave: () -> Void = {}
    var onEdit: (() -> Void)?
    var prepareDragPayload: (() -> TransferPasteboardPayload?)? = nil
    var onSendToQuickNote: () -> Void
    var onRemove: (FileShelfItem) -> Void
    var selectionIndex: Int?
    var onSelect: (() -> Void)?
    var prepareDragPayloads: (() -> [TransferPasteboardPayload])?
    var menuActions: [ShelfMenuAction]?

    var body: some View {
        Group {
            if let location = item.noteLocation {
                contextNoteCard(location: location)
            } else if item.screenshotMetadata != nil {
                screenshotCard
            } else {
                fileCard
            }
        }
        .overlay {
            if onSelect != nil {
                RoundedRectangle(cornerRadius: 9)
                    .strokeBorder(selectionIndex == nil ? Color.strokeCard : Color.accentColor, lineWidth: 2)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottomLeading) {
            if let selectionIndex {
                Text("\(selectionIndex)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                    .padding(4)
                    .background(Color.accentColor, in: Circle())
                    .padding(2)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityValue(selectionIndex.map { AppLocalization.text("选择顺序 %ld", $0) } ?? "")
        .contextMenu {
            if let menuActions {
                ForEach(Array(menuActions.enumerated()), id: \.offset) { _, item in
                    Button(AppLocalization.text(item.title), role: item.isDestructive ? .destructive : nil, action: item.action)
                        .disabled(!item.isEnabled)
                }
            } else {
                Button(AppLocalization.text(item.screenshotMetadata == nil ? "打开" : "预览"), action: onOpen)
                if item.text == nil && item.screenshotMetadata == nil {
                    Button(AppLocalization.text("在 Finder 中显示")) {
                        NSWorkspace.shared.activateFileViewerSelecting([item.url])
                    }
                }
                Button(AppLocalization.text("复制"), action: onCopy)
                if item.screenshotMetadata != nil {
                    Button(AppLocalization.text("保存"), action: onSave)
                } else {
                    Button(AppLocalization.text("发送到随记"), action: onSendToQuickNote)
                }
                Divider()
                Button(AppLocalization.text("移除"), role: .destructive) { onRemove(item) }
            }
        }
    }

    private var screenshotCard: some View {
        ZStack(alignment: .topTrailing) {
            VStack(alignment: .leading, spacing: 4) {
                FileShelfDragSourceView(
                    payload: item.payload,
                    image: FileIconCache.shared.icon(for: item.url.path),
                    onOpen: onOpen,
                    onReveal: onOpen,
                    onCopy: onCopy,
                    onRemove: { onRemove(item) },
                    onSave: onSave,
                    preparePayload: prepareDragPayload,
                    preparePayloads: prepareDragPayloads,
                    onSelect: onSelect,
                    makeContextMenu: menuActions.map { actions in { ShelfMenuAction.nativeMenu(for: actions) } },
                    presentContextMenu: trackMenu
                )
                .frame(width: 124, height: 48)
                HStack(spacing: 4) {
                    Text(item.screenshotMetadata?.source.applicationName ?? AppLocalization.text("截图"))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if let onEdit {
                        Button(action: onEdit) {
                            Text(AppLocalization.text("继续编辑"))
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(Color.fillCard, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .strokeBorder(Color.strokeCard, lineWidth: 0.5)
                                )
                        }
                        .buttonStyle(IslandPlainButtonStyle())
                        .layoutPriority(1)
                        .help(AppLocalization.text("继续编辑"))
                    }
                }
                .frame(width: 124, height: 16)
            }
            .padding(8)
            .frame(width: 140, height: 84, alignment: .topLeading)
            .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 9))
            .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.strokeCard, lineWidth: 1))
            removeButton.padding(2)
        }
    }

    private func contextNoteCard(location: ContextNoteLocation) -> some View {
        ZStack(alignment: .topTrailing) {
            Button(action: onSelect ?? onOpen) {
                VStack(alignment: .leading, spacing: 4) {
                    Label(AppLocalization.text("位置便签"), systemImage: "note.text")
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.trailing, 20)
                    Text(item.text ?? "")
                        .font(.system(size: 11, weight: .medium))
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    Text(ContextNoteDetailView.locationDescription(location))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(8)
                .frame(width: 140, height: 84, alignment: .topLeading)
                .background(Color.yellow.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
                .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.strokeCard, lineWidth: 1))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(AppLocalization.text("查看便签"))
            .accessibilityLabel(item.displayName)
            removeButton.padding(2)
        }
    }

    private var fileCard: some View {
        VStack(spacing: 5) {
            ZStack(alignment: .topTrailing) {
                FileShelfDragSourceView(
                    payload: item.payload,
                    image: FileIconCache.shared.icon(for: item.url.path),
                    onOpen: onOpen,
                    onReveal: { NSWorkspace.shared.activateFileViewerSelecting([item.url]) },
                    onCopy: onCopy,
                    onRemove: { onRemove(item) },
                    preparePayload: prepareDragPayload,
                    preparePayloads: prepareDragPayloads,
                    onSelect: onSelect,
                    makeContextMenu: menuActions.map { actions in { ShelfMenuAction.nativeMenu(for: actions) } },
                    presentContextMenu: trackMenu
                )
                .frame(width: 42, height: 42)
                .frame(width: 66, height: 50)
                removeButton
            }
            Text(item.displayName)
                .font(.system(size: 9, weight: .medium))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 64, height: 24, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture(count: onSelect == nil ? 2 : 1, perform: onSelect ?? onOpen)
        }
        .frame(width: 66, height: 84)
    }

    private var removeButton: some View {
        Button { onRemove(item) } label: {
            Image(systemName: "xmark.circle.fill")
                .symbolRenderingMode(.palette)
                .foregroundStyle(.white, .black.opacity(0.72))
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(IslandPlainButtonStyle(addsSurface: true))
        .help(AppLocalization.text("移除"))
    }

}

@MainActor
final class FileDropState: ObservableObject {
    @Published var shareTargeted = false
    @Published var shelfTargeted = false

    func binding(
        _ target: ReferenceWritableKeyPath<FileDropState, Bool>,
        haptic: @escaping @MainActor (NSHapticFeedbackManager.FeedbackPattern) -> Void
    ) -> Binding<Bool> {
        Binding(get: { self[keyPath: target] }, set: { entered in
            guard self[keyPath: target] != entered else { return }
            self[keyPath: target] = entered
            if entered { haptic(.alignment) }
        })
    }
}

@MainActor
final class FileIconCache {
    static let shared = FileIconCache()
    private final class CachedIcon: NSObject {
        let image: NSImage
        let fileSize: Int?
        let modifiedAt: Date?

        init(image: NSImage, values: URLResourceValues?) {
            self.image = image
            fileSize = values?.fileSize
            modifiedAt = values?.contentModificationDate
        }
    }

    private let cache = NSCache<NSString, CachedIcon>()

    func icon(for path: String) -> NSImage {
        let url = URL(fileURLWithPath: path)
        let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey, .contentModificationDateKey])
        if let cached = cache.object(forKey: path as NSString),
           cached.fileSize == values?.fileSize, cached.modifiedAt == values?.contentModificationDate {
            return cached.image
        }
        let image = Self.thumbnail(for: url, values: values) ?? NSWorkspace.shared.icon(forFile: path)
        cache.setObject(CachedIcon(image: image, values: values), forKey: path as NSString)
        return image
    }

    private static func thumbnail(for url: URL, values: URLResourceValues?) -> NSImage? {
        guard values?.isRegularFile == true,
              let fileSize = values?.fileSize, fileSize <= 32 * 1_024 * 1_024,
              let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              width > 0, height > 0, width <= 16_000_000 / height else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 84,
        ]
        guard let thumbnail = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
        return NSImage(cgImage: thumbnail, size: NSSize(width: thumbnail.width, height: thumbnail.height))
    }
}
