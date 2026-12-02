import AppKit
import ApplicationServices
import Combine
import SwiftUI
import ZislaCore
import ZislaKit

enum MenuBarOverflowPlacement {
    static func rowHeight(on screen: ScreenSnapshot) -> CGFloat {
        min(32, max(24, screen.menuBarHeightFallback))
    }

    static func anchor(on screen: ScreenSnapshot, rect: CGRect) -> CGFloat? {
        guard !rect.isEmpty,
              rect.midY >= screen.frame.maxY - max(screen.safeAreaInsets.top, screen.menuBarHeightFallback),
              screen.frame.contains(CGPoint(x: rect.midX, y: rect.midY))
        else { return nil }

        if let right = screen.auxiliaryTopRightArea, let left = screen.auxiliaryTopLeftArea,
           rect.minX < right.minX, rect.maxX > left.maxX {
            return nil
        }
        return rect.midX
    }

    static func frame(size: CGSize, screen: ScreenSnapshot, anchorX: CGFloat?) -> CGRect {
        let gap: CGFloat = 8
        let visible = screen.visibleFrame
        let width = min(size.width, max(0, visible.width - 2 * gap))
        let midpoint = anchorX ?? visible.maxX
        let x = min(max(midpoint - width / 2, visible.minX + gap), visible.maxX - gap - width)
        let menuBottom = screen.frame.maxY - max(screen.safeAreaInsets.top, screen.menuBarHeightFallback)
        let top = min(visible.maxY, menuBottom) - gap
        return CGRect(x: x, y: top - size.height, width: width, height: size.height)
    }
}

struct MenuBarOverflowSystemPlacement {
    enum Change {
        case hide
        case restore
    }

    private(set) var pending: [MenuBarOverflowItemID: Change] = [:]
    private(set) var hiddenByUser: Set<MenuBarOverflowItemID> = []

    mutating func request(for id: MenuBarOverflowItemID) {
        pending[id] = hiddenByUser.contains(id) ? .restore : .hide
    }

    mutating func cancel(for id: MenuBarOverflowItemID) {
        pending.removeValue(forKey: id)
    }

    mutating func confirm(for id: MenuBarOverflowItemID, visible: Bool, trusted: Bool) {
        guard trusted, let request = pending[id] else { return }
        switch request {
        case .hide:
            guard !visible else { return }
            hiddenByUser.insert(id)
        case .restore:
            guard visible else { return }
            hiddenByUser.remove(id)
        }
        pending.removeValue(forKey: id)
    }

    mutating func observeVisible(_ visible: Set<MenuBarOverflowItemID>) {
        hiddenByUser.subtract(visible.filter { pending[$0] != .restore })
    }

    mutating func keepOnly(_ selected: Set<MenuBarOverflowItemID>) {
        pending = pending.filter { selected.contains($0.key) }
        hiddenByUser.formIntersection(selected)
    }
}

@MainActor
final class MenuBarOverflowController: NSObject, ObservableObject {
    @Published private(set) var preferences = MenuBarOverflowSettings()
    @Published private(set) var items: [MenuBarOverflowItem] = []
    @Published private(set) var hasAccessibility = false
    @Published private(set) var hasScreenRecording = false
    @Published private(set) var previews: [MenuBarOverflowItemID: MenuBarOverflowPreview] = [:]
    @Published private(set) var currentPreviewIDs: Set<MenuBarOverflowItemID> = []
    @Published private(set) var systemPlacement = MenuBarOverflowSystemPlacement()
    @Published private(set) var isRefreshing = false
    @Published private var activatingItemID: MenuBarOverflowItemID?
    @Published private(set) var unconfirmedAction = false

    var isActivating: Bool { activatingItemID != nil }

    var itemsByID: [MenuBarOverflowItemID: MenuBarOverflowItem] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
    }

    var hasAvailableSelection: Bool {
        let availableIDs = Set(items.filter { $0.action != nil }.map(\.id))
        return preferences.selections.contains { availableIDs.contains($0.id) }
    }

    private let settingsStore: FeatureSettingsStore
    private let languageStore: AppLanguageStore
    private var openSettings: (() -> Void)?
    private var inventory: MenuBarOverflowInventory<AXUIElement> = .system()
    private var inventoryTask: Task<Void, Never>?
    private var previewTask: Task<Void, Never>?
    private var placementToConfirm: MenuBarOverflowItemID?
    private var isPickerVisible = false
    private var refreshPending = false
    private var activationTask: Task<Void, Never>?
    private var placementTask: Task<Void, Never>?
    private var subscriptions: Set<AnyCancellable> = []
    private var enabledSubscriptions: Set<AnyCancellable> = []
    private var statusItem: NSStatusItem?
    private var panel: NSPanel?
    private var displayID: CGDirectDisplayID?
    private var clickAnchorX: CGFloat?
    private var globalClickMonitor: Any?
    private var localClickMonitor: Any?

    init(settingsStore: FeatureSettingsStore, languageStore: AppLanguageStore) {
        self.settingsStore = settingsStore
        self.languageStore = languageStore
    }

    func start(openSettings: @escaping () -> Void) {
        self.openSettings = openSettings
        settingsStore.$settings.map(\.menuBarOverflow).removeDuplicates()
            .sink { [weak self] in self?.apply($0) }
            .store(in: &subscriptions)
        languageStore.$language.removeDuplicates()
            .sink { [weak self] in self?.updateStatusButton(language: $0) }
            .store(in: &subscriptions)
    }

    func stop() {
        subscriptions.removeAll()
        removeStatusItem()
        openSettings = nil
    }

    func refresh() {
        updateScreenRecording()
        guard preferences.enabled, updateAccessibility() else { return }
        guard inventoryTask == nil else {
            refreshPending = true
            return
        }
        let ownPID = ProcessInfo.processInfo.processIdentifier
        let ownBundle = Bundle.main.bundleIdentifier
        var applications = NSWorkspace.shared.runningApplications
        if #available(macOS 27.0, *),
           !applications.contains(where: { $0.bundleIdentifier == MenuBarOverflowApplication.menuBarAgentID }) {
            applications += NSRunningApplication.runningApplications(
                withBundleIdentifier: MenuBarOverflowApplication.menuBarAgentID
            )
        }
        let running = applications.compactMap { app -> MenuBarOverflowApplication? in
            guard !app.isTerminated, app.processIdentifier > 0, app.processIdentifier != ownPID,
                  let bundle = app.bundleIdentifier, bundle != ownBundle
            else { return nil }
            return MenuBarOverflowApplication(
                pid: app.processIdentifier, bundleIdentifier: bundle,
                name: app.localizedName ?? bundle, launchDate: app.launchDate
            )
        }
        let display = inventoryDisplay
        let scope = display?.scope ?? MenuBarOverflowInventoryScope()

        isRefreshing = true
        inventoryTask = Task { [weak self, inventory] in
            let current = await inventory.refresh(running, scope: scope)
            guard let self, !Task.isCancelled else { return }
            inventoryTask = nil
            isRefreshing = false
            guard updateAccessibility() else { return }
            items = current
            let windows = MenuBarOverflowWindow.onScreen()
            let visibleOriginals = Set(current.compactMap {
                let hasVisibleSlot = $0.hasSystemSlot && $0.bounds.map(scope.contains) == true
                let hasStatusWindow = MenuBarOverflowCapturePlan.make(for: $0, scope: scope, windows: windows) != nil
                return hasVisibleSlot || hasStatusWindow ? $0.id : nil
            })
            systemPlacement.observeVisible(visibleOriginals)
            if let placementToConfirm {
                systemPlacement.confirm(for: placementToConfirm, visible: visibleOriginals.contains(placementToConfirm),
                                        trusted: display != nil && AccessibilityPermission.isTrusted)
                self.placementToConfirm = nil
            }
            capturePreviews(on: display)
            locatePanel()
            if refreshPending {
                refreshPending = false
                refresh()
            }
        }
    }

    func setPickerVisible(_ visible: Bool) {
        isPickerVisible = visible
        if visible {
            refresh()
        } else if panel == nil {
            clearInventory()
        }
    }

    func openAccessibilitySettings() {
        if !AccessibilityPermission.promptIfNeeded() {
            NSWorkspace.shared.open(OnboardingPermissionID.accessibility.settingsURL)
        }
        refresh()
    }

    func openScreenRecordingSettings() {
        if !CGPreflightScreenCaptureAccess(), !CGRequestScreenCaptureAccess() {
            NSWorkspace.shared.open(OnboardingPermissionID.screenRecording.settingsURL)
        }
        refresh()
    }

    func openSystemMenuSettings(for id: MenuBarOverflowItemID) {
        guard preferences.enabled, preferences.selections.contains(where: { $0.id == id }),
              let url = URL(string: "x-apple.systempreferences:com.apple.ControlCenter-Settings.extension"),
              NSWorkspace.shared.open(url)
        else { return }
        systemPlacement.request(for: id)
    }

    func cancelSystemPlacement(for id: MenuBarOverflowItemID) {
        systemPlacement.cancel(for: id)
    }

    func confirmSystemPlacement(for id: MenuBarOverflowItemID) {
        guard !isRefreshing, updateAccessibility(), systemPlacement.pending[id] != nil else { return }
        placementToConfirm = id
        refresh()
    }

    func showItemSettings() {
        if !preferences.pinned { closePanel() }
        openSettings?()
    }

    func add(_ item: MenuBarOverflowItem) {
        guard preferences.enabled, updateAccessibility(), item.action != nil, itemsByID[item.id] == item,
              !preferences.selections.contains(where: { $0.id == item.id })
        else { return }
        settingsStore.settings.menuBarOverflow.selections.append(MenuBarOverflowSelection(id: item.id, name: item.name))
    }

    func remove(_ id: MenuBarOverflowItemID) {
        settingsStore.settings.menuBarOverflow.selections.removeAll { $0.id == id }
    }

    func activate(_ item: MenuBarOverflowItem) {
        guard panel != nil, activationTask == nil, updateAccessibility(), item.action != nil,
              preferences.selections.contains(where: { $0.id == item.id }), itemsByID[item.id] == item
        else { return }
        unconfirmedAction = false
        activatingItemID = item.id
        activationTask = Task { [weak self, inventory] in
            let result = await inventory.activate(item)
            guard let self, !Task.isCancelled else { return }
            activationTask = nil
            activatingItemID = nil
            switch result {
            case .sent:
                if !preferences.pinned { closePanel() }
                else { refresh() }
            case .permissionRequired:
                _ = updateAccessibility()
            case .unavailable, .unconfirmed:
                unconfirmedAction = true
                refresh()
                locatePanel()
            }
        }
    }

    func togglePinned() {
        settingsStore.settings.menuBarOverflow.pinned = !preferences.pinned
        if preferences.pinned { cancelExpandedSession() }
        updateClickMonitors()
    }

    func closePanel() {
        if preferences.pinned { settingsStore.settings.menuBarOverflow.pinned = false }
        dismissPanel()
    }

    private func dismissPanel() {
        hidePanel()
        cancelExpandedSession()
    }

    private func cancelExpandedSession() {
        #if compiler(>=6.4)
            if #available(macOS 27.0, *) {
                statusItem?.expandedInterfaceSession?.cancel()
            }
        #endif
    }

    private func apply(_ preferences: MenuBarOverflowSettings) {
        let selectionsChanged = preferences.selections != self.preferences.selections
        self.preferences = preferences
        guard preferences.enabled else {
            if statusItem != nil { removeStatusItem() }
            return
        }
        if let activatingItemID, !preferences.selections.contains(where: { $0.id == activatingItemID }) {
            cancelActivation()
        }
        if statusItem == nil {
            installStatusItem()
            if preferences.pinned { showPanel(at: nil) }
        }
        if selectionsChanged {
            let selected = Set(preferences.selections.map(\.id))
            systemPlacement.keepOnly(selected)
            previews = previews.filter { selected.contains($0.key) }
            currentPreviewIDs.formIntersection(selected)
            capturePreviews(on: inventoryDisplay)
        }
        locatePanel()
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.autosaveName = "MenuBarOverflow"
        statusItem = item
        updateStatusButton(language: languageStore.language)
        configureStatusItem(item)

        item.publisher(for: \.isVisible).removeDuplicates().dropFirst()
            .receive(on: RunLoop.main)
            .sink { [weak self] visible in
                guard let self else { return }
                if !visible { dismissPanel() }
                else if preferences.pinned { showPanel(at: nil) }
            }
            .store(in: &enabledSubscriptions)

        let workspace = NSWorkspace.shared.notificationCenter
        Publishers.Merge(
            workspace.publisher(for: NSWorkspace.didLaunchApplicationNotification),
            workspace.publisher(for: NSWorkspace.didTerminateApplicationNotification)
        )
        .receive(on: RunLoop.main)
        .sink { [weak self] _ in
            guard let self, panel != nil || isPickerVisible else { return }
            refresh()
        }
        .store(in: &enabledSubscriptions)

        workspace.publisher(for: NSWorkspace.activeSpaceDidChangeNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, panel != nil else { return }
                if preferences.pinned {
                    displayID = nil
                    clickAnchorX = nil
                    locatePanel()
                    refresh()
                } else {
                    closePanel()
                }
            }
            .store(in: &enabledSubscriptions)

        workspace.publisher(for: NSWorkspace.sessionDidResignActiveNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in self?.dismissPanel() }
            .store(in: &enabledSubscriptions)
        workspace.publisher(for: NSWorkspace.sessionDidBecomeActiveNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                guard let self, preferences.pinned else { return }
                showPanel(at: nil)
            }
            .store(in: &enabledSubscriptions)
    }

    private func removeStatusItem() {
        hidePanel()
        enabledSubscriptions.removeAll()
        clearInventory()
        clearPreviews()
        systemPlacement = MenuBarOverflowSystemPlacement()
        hasAccessibility = false
        hasScreenRecording = false
        if let statusItem {
            cancelExpandedSession()
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
    }

    private func configureStatusItem(_ item: NSStatusItem) {
        #if compiler(>=6.4)
            if #available(macOS 27.0, *) {
                item.expandedInterfaceDelegate = self
                return
            }
        #endif
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
    }

    private func updateStatusButton(language: AppLanguage) {
        let label = AppLocalization.string("菜单栏二级栏", locale: language.locale)
        statusItem?.button?.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled",
                                            accessibilityDescription: label)
        statusItem?.button?.toolTip = label
    }

    @discardableResult
    private func updateAccessibility() -> Bool {
        let trusted = AccessibilityPermission.isTrusted
        if hasAccessibility != trusted {
            hasAccessibility = trusted
            if !trusted {
                clearInventory()
                clearPreviews()
            }
        }
        return trusted
    }

    private func clearInventory() {
        inventoryTask?.cancel()
        inventoryTask = nil
        previewTask?.cancel()
        previewTask = nil
        currentPreviewIDs.removeAll()
        placementToConfirm = nil
        refreshPending = false
        inventory = .system()
        items = []
        isRefreshing = false
        cancelActivation()
    }

    private func updateScreenRecording() {
        let granted = CGPreflightScreenCaptureAccess()
        if hasScreenRecording != granted {
            hasScreenRecording = granted
            if !granted { clearPreviews() }
        }
    }

    private func clearPreviews() {
        previewTask?.cancel()
        previewTask = nil
        previews.removeAll()
        currentPreviewIDs.removeAll()
    }

    private var inventoryDisplay: MenuBarOverflowDisplay? {
        let screen = NSScreen.screens.first { ScreenSnapshot(screen: $0)?.displayID == displayID }
            ?? WindowPlacement.screenUnderMouse()
        return screen.flatMap { MenuBarOverflowDisplay(screen: $0, excluding: statusButtonRect) }
    }

    private func capturePreviews(on display: MenuBarOverflowDisplay?) {
        previewTask?.cancel()
        previewTask = nil
        guard hasScreenRecording, let display else { return }
        let itemsByID = itemsByID
        let selected = preferences.selections.compactMap { itemsByID[$0.id] }
        guard !selected.isEmpty else {
            currentPreviewIDs.removeAll()
            return
        }
        previewTask = Task { [weak self, inventory] in
            let captured = await MenuBarOverflowPreviewCapture.capture(selected, display: display, inventory: inventory)
            guard let self, !Task.isCancelled else { return }
            previewTask = nil
            updateScreenRecording()
            guard hasScreenRecording, updateAccessibility() else { return }
            previews.merge(captured) { _, new in new }
            currentPreviewIDs = Set(captured.keys)
            locatePanel()
        }
    }

    private func cancelActivation() {
        activationTask?.cancel()
        activationTask = nil
        activatingItemID = nil
    }

    @objc private func togglePanel() {
        if panel != nil { closePanel() }
        else { showPanel(at: NSEvent.mouseLocation) }
    }

    private func showPanel(at point: CGPoint?) {
        guard panel == nil, statusItem?.isVisible == true,
              let screen = WindowPlacement.screenUnderMouse(point: point ?? NSEvent.mouseLocation),
              let snapshot = ScreenSnapshot(screen: screen)
        else { return }
        displayID = snapshot.displayID
        clickAnchorX = point.flatMap {
            MenuBarOverflowPlacement.anchor(on: snapshot, rect: CGRect(origin: $0, size: CGSize(width: 1, height: 1)))
        }
        let panel = MenuBarOverflowPanel(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false
        )
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .stationary]
        panel.hidesOnDeactivate = false
        panel.becomesKeyOnlyIfNeeded = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        let content = MenuBarOverflowHostingView(
            rootView: AppLanguageEnvironment(languageStore: languageStore, content: MenuBarOverflowView(controller: self))
        )
        content.sizingOptions = []
        panel.contentView = content
        self.panel = panel

        unconfirmedAction = false
        refresh()
        locatePanel()
        if point != nil, !preferences.pinned { panel.makeKeyAndOrderFront(nil) }
        else { panel.orderFrontRegardless() }
        updateClickMonitors()
        placementTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                guard let self, !Task.isCancelled else { return }
                let wasTrusted = hasAccessibility
                let couldCapture = hasScreenRecording
                updateScreenRecording()
                if updateAccessibility(), !wasTrusted || (hasScreenRecording && !couldCapture) { refresh() }
                locatePanel()
            }
        }
    }

    private func hidePanel() {
        placementTask?.cancel()
        placementTask = nil
        cancelActivation()
        removeClickMonitors()
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        clickAnchorX = nil
        displayID = nil
        if !isPickerVisible { clearInventory() }
    }

    private func locatePanel() {
        guard let panel else { return }
        let screens = NSScreen.screens.compactMap { ScreenSnapshot(screen: $0) }
        let activeScreen = screens.first { $0.displayID == displayID }
        guard let screen = activeScreen ?? WindowPlacement.screenUnderMouse().flatMap({ ScreenSnapshot(screen: $0) })
        else { return }
        if screen.displayID != displayID {
            displayID = screen.displayID
            clickAnchorX = nil
        }
        let anchor = statusButtonRect.flatMap { MenuBarOverflowPlacement.anchor(on: screen, rect: $0) }
        let width: CGFloat = if !hasAccessibility || !hasAvailableSelection || unconfirmedAction {
            344
        } else {
            min(520, 66 + preferences.selections.reduce(0) {
                $0 + min(144, max(32, (previews[$1.id]?.width ?? 72) + 8))
            })
        }
        let frame = MenuBarOverflowPlacement.frame(size: CGSize(width: width, height: MenuBarOverflowPlacement.rowHeight(on: screen)),
                                                   screen: screen, anchorX: anchor ?? clickAnchorX)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
    }

    private var statusButtonRect: CGRect? {
        guard let button = statusItem?.button else { return nil }
        if let window = button.window {
            return window.convertToScreen(button.convert(button.bounds, to: nil))
        }
        return button.accessibilityFrame()
    }

    private func updateClickMonitors() {
        removeClickMonitors()
        guard !preferences.pinned, panel != nil else { return }
        let clicks: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown]
        localClickMonitor = NSEvent.addLocalMonitorForEvents(matching: clicks.union(.keyDown)) { [weak self] event in
            guard let self else { return event }
            if event.type == .keyDown {
                if event.window === panel, event.keyCode == 53 {
                    closePanel()
                    return nil
                }
            } else if event.window !== panel, !isStatusButton(at: NSEvent.mouseLocation) {
                closePanel()
            }
            return event
        }
        #if compiler(>=6.4)
            if #available(macOS 27.0, *), statusItem?.expandedInterfaceSession != nil { return }
        #endif
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: clicks) { [weak self] _ in
            guard let self, !isStatusButton(at: NSEvent.mouseLocation) else { return }
            closePanel()
        }
    }

    private func isStatusButton(at point: CGPoint) -> Bool {
        if let rect = statusButtonRect, rect.contains(point) { return true }
        guard let clickAnchorX, let screen = WindowPlacement.screenUnderMouse(point: point),
              let snapshot = ScreenSnapshot(screen: screen), snapshot.displayID == displayID,
              point.y > screen.frame.maxY - max(snapshot.safeAreaInsets.top, snapshot.menuBarHeightFallback)
        else { return false }
        return abs(point.x - clickAnchorX) < NSStatusBar.system.thickness
    }

    private func removeClickMonitors() {
        if let localClickMonitor { NSEvent.removeMonitor(localClickMonitor) }
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        localClickMonitor = nil
        globalClickMonitor = nil
    }
}

#if compiler(>=6.4)
    @available(macOS 27.0, *)
    extension MenuBarOverflowController: @MainActor NSStatusItemExpandedInterfaceDelegate {
        func statusItem(_ statusItem: NSStatusItem, didBegin session: NSStatusItemExpandedInterfaceSession) {
            guard statusItem === self.statusItem else { return }
            if panel != nil { closePanel() }
            else { showPanel(at: NSEvent.mouseLocation) }
        }

        func statusItemDidEndExpandedInterfaceSession(_ statusItem: NSStatusItem, animated: Bool) {
            if statusItem === self.statusItem, !preferences.pinned { hidePanel() }
        }
    }
#endif

private final class MenuBarOverflowPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

private final class MenuBarOverflowHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
