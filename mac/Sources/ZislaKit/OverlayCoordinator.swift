import AppKit
import ZislaCore

struct CollapseGenerationTracker: Equatable, Sendable {
    private var value: UInt64 = 0

    mutating func advance() -> UInt64 {
        value &+= 1
        return value
    }

    func isCurrent(_ candidate: UInt64) -> Bool {
        candidate == value
    }
}

@MainActor
public final class OverlayCoordinator: NSObject {
    public private(set) var layouts: [ScreenOverlayLayout] = []
    public private(set) var activeDisplayID: CGDirectDisplayID? {
        didSet {
            if oldValue != activeDisplayID {
                transientWindows.removeAll()
                cancelTrackedMenu()
                reportActiveLayout()
            }
        }
    }
    public private(set) var isRunning = false
    public var onVisibilityChanged: (@MainActor (Bool) -> Void)?
    public var onDraggingChanged: (@MainActor (Bool) -> Void)?
    public var onCollapsedSizeChanged: (@MainActor (CGSize) -> Void)?
    public var onActiveDisplayHasPhysicalNotchChanged: (@MainActor (Bool) -> Void)?
    public var onActiveLayoutChanged: (@MainActor (ScreenOverlayLayout?) -> Void)?
    public var onPinnedChanged: (@MainActor (Bool) -> Void)?
    public var collapsedControlContainsPoint: (@MainActor (CGPoint) -> Bool)?
    public private(set) var persistentPanelDisplayIDs: Set<CGDirectDisplayID> = []

    public var isVisible: Bool {
        reducer.state.visibility != .hidden
    }

    public var activeLayout: ScreenOverlayLayout? {
        layout(for: activeDisplayID)
    }

    public var activePanelWindow: NSWindow? {
        panel
    }

    public func releaseKeyboardFocus() {
        guard let panel, panel.isKeyWindow else { return }
        panel.allowsKeyWindow = false
        panel.resignKey()
        if NSApp.isActive,
           !NSApp.windows.contains(where: { $0 !== panel && $0.isVisible && $0.canBecomeMain }) {
            NSApp.deactivate()
        }
    }

    private let contentView: NSView
    private let persistentContentViewProvider: ((ScreenOverlayLayout) -> NSView?)?
    private let persistentPanelFrameProvider: ((ScreenOverlayLayout) -> CGRect)?
    private let persistentContentViewUpdater: ((NSView, ScreenOverlayLayout) -> Void)?
    private var layoutEngine: ScreenLayoutEngine
    private struct CompactStatusOverride: Equatable {
        var expandsForDetailedStatus: Bool
        var compactStatusLength: CGFloat?
        var compactStatusSideWidth: CGFloat?
        var statusIconSize: CGSize?
    }
    private var compactStatusByDisplayID: [CGDirectDisplayID: CompactStatusOverride] = [:]
    private var lastObservedProviderSnapshots: [ScreenSnapshot]?
    private var lastSnapshots: [ScreenSnapshot] = []
    private var lastPhysicalNotchSnapshots: [CGDirectDisplayID: ScreenSnapshot] = [:]
    private var presentedDisplayID: CGDirectDisplayID?
    private var lastReportedActiveLayout: ScreenOverlayLayout?
    private let collapseDelay: Duration
    private let pointerEntryGrace: Duration
    private var reducer = IslandPresentationReducer()
    private var pointerMonitor: PointerEdgeMonitor?
    private(set) var pointerRecoveryTimer: Timer?
    private var panel: IslandPanel?
    private var persistentPanels: [CGDirectDisplayID: IslandPanel] = [:]
    private var collapseTask: Task<Void, Never>?
    private var panelCollapseTask: Task<Void, Never>?
    private var pointerRevalidationTask: Task<Void, Never>?
    private var pointerEntryGraceTask: Task<Void, Never>?
    private var collapseGeneration = CollapseGenerationTracker()
    private var panelCollapseGeneration = CollapseGenerationTracker()
    private var pointerEntryGraceGeneration = CollapseGenerationTracker()
    private var isPointerInside = false
    private var lastPointerLocation: CGPoint?
    private struct TransientWindow {
        weak var window: NSWindow?
        weak var anchor: NSView?
    }
    private var transientWindows: [UUID: TransientWindow] = [:]
    private weak var trackedMenu: NSMenu?
    private var awaitsPointerEntry = false
    private var stopsAfterTransientReveal = false
    private var isPinned = false
    private var allowsKeyWindow = false
    private var focusesKeyboardInputSurface = false
    private var keepsNativeGlassActive = false
    private var isExternalDragging = false
    private var isTransientInteractionVisible = false
    private var isVoiceRecording = false
    private var isTransientNoticePresented = false
    private var systemAVHUDDisplayID: CGDirectDisplayID?
    private var isHoverActivationSuspended = false
    private var hoverSuspendedDisplayID: CGDirectDisplayID?
    private var isScreenshotCaptureInProgress = false
    private var isScreenshotActive = false
    private var isScreenLocked = false
    private var collapsedOnTop = true
    private var isOnboardingActive = false

    internal var collapsedPanelLevel: NSWindow.Level {
        isOnboardingActive || collapsedOnTop ? IslandPanel.onTopLevel : IslandPanel.onBottomLevel
    }
    private var isPersistentContentVisible = true
    internal var applicationActivationHandler: () -> Void = {
        NSApp.activate(ignoringOtherApps: true)
    }
    internal var screenSnapshotProvider: @MainActor () -> [ScreenSnapshot] = {
        NSScreen.screens.compactMap(ScreenSnapshot.init(screen:))
    }
    internal var pointerLocationProvider: @MainActor () -> CGPoint = { NSEvent.mouseLocation }
    internal var pressedMouseButtonsProvider: @MainActor () -> Int = { NSEvent.pressedMouseButtons }

    /// - Parameters:
    ///   - collapseDelay: Grace period between the pointer leaving the island and the fold. Zero by
    ///     design: the island belongs to the pointer, so it recycles the moment the pointer is gone
    ///     — the fold animation is what softens the exit, not a wait. Tests raise it to pin the
    ///     island open.
    ///   - pointerEntryGrace: How long an externally triggered reveal (menu bar, hotkey) stays open
    ///     while the pointer is still somewhere else. Without it the first pointer sample, which
    ///     lands outside the island, would fold it before the pointer could travel there.
    public init(
        contentView: NSView,
        layoutEngine: ScreenLayoutEngine = ScreenLayoutEngine(),
        collapseDelay: Duration = .zero,
        pointerEntryGrace: Duration = .seconds(2),
        persistentContentViewProvider: ((ScreenOverlayLayout) -> NSView?)? = nil,
        persistentPanelFrameProvider: ((ScreenOverlayLayout) -> CGRect)? = nil,
        persistentContentViewUpdater: ((NSView, ScreenOverlayLayout) -> Void)? = nil
    ) {
        self.contentView = contentView
        self.layoutEngine = layoutEngine
        self.collapseDelay = collapseDelay
        self.pointerEntryGrace = pointerEntryGrace
        self.persistentContentViewProvider = persistentContentViewProvider
        self.persistentPanelFrameProvider = persistentPanelFrameProvider
        self.persistentContentViewUpdater = persistentContentViewUpdater
        super.init()
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        refreshScreens()

        let monitor = PointerEdgeMonitor { [weak self] point, interaction in
            self?.handlePointer(at: point, interaction: interaction)
        }
        pointerMonitor = monitor
        monitor.start()

        // A collapsed island passes clicks through, so missed global events also disable expansion.
        // Sample slowly to recover hover without recreating a full-screen Space or taking focus.
        let timer = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.pressedMouseButtonsProvider() == 0 else { return }
                self.refreshScreensIfNeeded()
                let point = self.pointerLocationProvider()
                self.handlePointer(at: point, interaction: .moved)
                // WindowServer can finish the Space transition after the hover has already expanded.
                if let panel = self.panel, !panel.ignoresMouseEvents, !panel.isPresentedOnActiveSpace {
                    self.presentCurrentLayout()
                }
            }
        }
        timer.tolerance = 0.1
        RunLoop.main.add(timer, forMode: .common)
        pointerRecoveryTimer = timer

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screenParametersDidChange),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(activeSpaceDidChange),
            name: NSWorkspace.activeSpaceDidChangeNotification,
            object: NSWorkspace.shared
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(workspaceDidWake),
            name: NSWorkspace.screensDidWakeNotification,
            object: NSWorkspace.shared
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(workspaceDidWake),
            name: NSWorkspace.didWakeNotification,
            object: NSWorkspace.shared
        )
    }

    public func stop() {
        if isRunning {
            NotificationCenter.default.removeObserver(
                self,
                name: NSApplication.didChangeScreenParametersNotification,
                object: nil
            )
            NSWorkspace.shared.notificationCenter.removeObserver(
                self,
                name: NSWorkspace.activeSpaceDidChangeNotification,
                object: NSWorkspace.shared
            )
            NSWorkspace.shared.notificationCenter.removeObserver(
                self,
                name: NSWorkspace.screensDidWakeNotification,
                object: NSWorkspace.shared
            )
            NSWorkspace.shared.notificationCenter.removeObserver(
                self,
                name: NSWorkspace.didWakeNotification,
                object: NSWorkspace.shared
            )
            isRunning = false
        }
        pointerMonitor?.stop()
        pointerMonitor = nil
        pointerRecoveryTimer?.invalidate()
        pointerRecoveryTimer = nil
        cancelScheduledCollapse()
        cancelPendingPanelCollapse()
        cancelPointerRevalidation()
        endPointerEntryGrace()
        cancelTrackedMenu()
        let wasVisible = panel?.isVisible == true
        panel?.keepsNativeGlassActive = false
        panel?.allowsKeyWindow = false
        panel?.orderOut(nil)
        presentedDisplayID = nil
        lastObservedProviderSnapshots = nil
        lastSnapshots.removeAll()
        lastPhysicalNotchSnapshots.removeAll()
        compactStatusByDisplayID.removeAll()
        hidePersistentPanels()
        if wasVisible { onVisibilityChanged?(false) }
        reducer = IslandPresentationReducer()
        activeDisplayID = nil
        isPointerInside = false
        lastPointerLocation = nil
        transientWindows.removeAll()
        stopsAfterTransientReveal = false
        isPinned = false
        if isExternalDragging { onDraggingChanged?(false) }
        isExternalDragging = false
        isTransientInteractionVisible = false
        isVoiceRecording = false
        isTransientNoticePresented = false
        systemAVHUDDisplayID = nil
        isHoverActivationSuspended = false
        hoverSuspendedDisplayID = nil
        isScreenshotCaptureInProgress = false
        isScreenshotActive = false
    }

    isolated deinit {
        pointerRecoveryTimer?.invalidate()
    }

    public func refreshScreens() {
        let snapshots = screenSnapshotProvider()
        lastObservedProviderSnapshots = snapshots
        updateScreens(snapshots)
    }

    public func layouts(for snapshots: [ScreenSnapshot], configuration: ScreenLayoutConfiguration) -> [ScreenOverlayLayout] {
        ScreenLayoutEngine(configuration: configuration).layouts(for: snapshots.map(preservingPhysicalNotch))
    }

    private func refreshScreensIfNeeded() {
        let snapshots = screenSnapshotProvider()
        guard snapshots != lastObservedProviderSnapshots else { return }
        lastObservedProviderSnapshots = snapshots
        updateScreens(snapshots)
    }

    /// Builds the island panel and lays out its content ahead of the first presentation.
    ///
    /// Creating the panel on first use makes that presentation the hosting view's *initial* render:
    /// SwiftUI has no previous state to animate from, so the surface snaps in fully revealed at
    /// whatever size the layout engine happened to hold instead of growing out of the collapsed pill.
    /// Mounting it collapsed up front gives every later reveal a baseline to animate from.
    public func prewarmPanel() {
        guard isRunning, panel == nil else { return }
        ensureActiveDisplay()
        guard let layout = layout(for: activeDisplayID) else { return }
        onCollapsedSizeChanged?(layout.collapsedFrame.size)
        onActiveDisplayHasPhysicalNotchChanged?(layout.topology.hasPhysicalNotch)
        let panel = IslandPanel(
            contentView: contentView,
            frame: layout.expandedFrame,
            blocksClicksInTransparentAreas: true
        )
        panel.isDynamicIsland = true
        panel.ignoresMouseEvents = true
        panel.contentView?.layoutSubtreeIfNeeded()
        self.panel = panel
    }

    public func updateScreens(
        _ snapshots: [ScreenSnapshot],
        repositionVisiblePanel: Bool = true,
        refreshPersistentPanels: Bool = true
    ) {
        let resolvedSnapshots = snapshots.map(preservingPhysicalNotch)
        lastSnapshots = resolvedSnapshots
        let connectedIDs = Set(resolvedSnapshots.map(\.displayID))
        if !connectedIDs.isEmpty {
            lastPhysicalNotchSnapshots = lastPhysicalNotchSnapshots.filter { connectedIDs.contains($0.key) }
            compactStatusByDisplayID = compactStatusByDisplayID.filter { connectedIDs.contains($0.key) }
        }
        layouts = resolvedSnapshots.compactMap(layout(for:))
        let activeDisplayIsHidden = activeDisplayID.map { id in
            connectedIDs.contains(id) && !layouts.contains { $0.displayID == id }
        } == true
        if layouts.isEmpty || activeDisplayIsHidden {
            let wasExpanded = reducer.state.visibility == .expanded
                || reducer.state.visibility == .pinned
            transientWindows.removeAll()
            cancelScheduledCollapse()
            cancelPendingPanelCollapse()
            cancelPointerRevalidation()
            endPointerEntryGrace()
            panel?.orderOut(nil)
            presentedDisplayID = nil
            reducer = IslandPresentationReducer()
            if isPinned {
                isPinned = false
                panel?.isPinned = false
                onPinnedChanged?(false)
            }
            activeDisplayID = nil
            isPointerInside = false
            hidePersistentPanels()
            if wasExpanded { onVisibilityChanged?(false) }
            if layouts.isEmpty { return }
        }

        if let activeDisplayID,
           !layouts.contains(where: { $0.displayID == activeDisplayID }) {
            self.activeDisplayID =
                preferredLayout(at: pointerLocationProvider())?.displayID
                    ?? layouts.first?.displayID
        }

        reportActiveLayout()
        if isVisible, repositionVisiblePanel {
            if activeDisplayID == nil {
                activeDisplayID =
                    preferredLayout(at: pointerLocationProvider())?.displayID
                        ?? layouts.first?.displayID
            }
            presentCurrentLayout()
        }
        if refreshPersistentPanels {
            updatePersistentPanels()
        }
    }

    public func updatePlacement(
        layoutStyle: IslandLayoutStyle,
        placement: IslandPlacement,
        pillSize: CGSize? = nil,
        edgeInset: CGFloat? = nil,
        displaySettings: [String: IslandDisplaySettings] = [:]
    ) {
        var configuration = layoutEngine.configuration
        configuration.layoutStyle = layoutStyle
        configuration.placement = placement
        configuration.displaySettings = displaySettings
        if let pillSize { configuration.pillSize = pillSize }
        if let edgeInset { configuration.edgeInset = edgeInset }
        guard configuration != layoutEngine.configuration else { return }
        layoutEngine.configuration = configuration
        refreshScreens()
        if !isVisible, let layout = activeLayout {
            onCollapsedSizeChanged?(layout.collapsedFrame.size)
            onActiveDisplayHasPhysicalNotchChanged?(layout.topology.hasPhysicalNotch)
            panel?.resize(to: layout.expandedFrame)
        }
    }

    public func updateExpandedSize(_ size: CGSize, centerOffsetX: CGFloat = 0) {
        guard layoutEngine.configuration.expandedSize != size
            || layoutEngine.configuration.expandedCenterOffsetX != centerOffsetX else { return }
        layoutEngine.configuration.expandedSize = size
        layoutEngine.configuration.expandedCenterOffsetX = centerOffsetX
        let snapshots = screenSnapshotProvider()
        lastObservedProviderSnapshots = snapshots
        updateScreens(
            snapshots,
            repositionVisiblePanel: false,
            refreshPersistentPanels: false
        )
        guard isVisible else { return }
        if activeDisplayID == nil { ensureActiveDisplay() }
        guard let layout = layout(for: activeDisplayID) else { return }
        let isExpanded = reducer.state.visibility == .expanded
            || reducer.state.visibility == .pinned
        if let panel {
            cancelPendingPanelCollapse()
            onCollapsedSizeChanged?(layout.collapsedFrame.size)
            onActiveDisplayHasPhysicalNotchChanged?(layout.topology.hasPhysicalNotch)
            panel.resize(to: layout.expandedFrame)
            applyPanelInteractionPolicy()
            applyPanelFocusPolicy()
            applyPanelLevel()
            if isExpanded { schedulePointerRevalidation() }
        } else {
            presentCurrentLayout()
        }
    }

    public func updateCompactStatus(
        for displayID: CGDirectDisplayID? = nil,
        expandsForDetailedStatus: Bool,
        compactStatusLength: CGFloat? = nil,
        compactStatusSideWidth: CGFloat? = nil,
        statusIconSize: CGSize? = nil
    ) {
        if let displayID {
            let override = CompactStatusOverride(
                expandsForDetailedStatus: expandsForDetailedStatus,
                compactStatusLength: compactStatusLength,
                compactStatusSideWidth: compactStatusSideWidth,
                statusIconSize: statusIconSize
            )
            guard compactStatusByDisplayID[displayID] != override else { return }
            compactStatusByDisplayID[displayID] = override
            refreshScreensIfNeeded()
            let snapshots = lastSnapshots.isEmpty ? screenSnapshotProvider() : lastSnapshots
            updateScreens(
                snapshots,
                repositionVisiblePanel: presentedDisplayID == displayID,
                refreshPersistentPanels: true
            )
            if !isVisible, displayID == activeDisplayID, let layout = activeLayout {
                onCollapsedSizeChanged?(layout.collapsedFrame.size)
                panel?.resize(to: layout.expandedFrame)
            }
            return
        }
        guard layoutEngine.configuration.expandsForDetailedStatus != expandsForDetailedStatus
            || layoutEngine.configuration.compactStatusLength != compactStatusLength
            || layoutEngine.configuration.compactStatusSideWidth != compactStatusSideWidth
            || layoutEngine.configuration.statusIconSize != statusIconSize
            || !compactStatusByDisplayID.isEmpty else { return }
        compactStatusByDisplayID.removeAll()
        layoutEngine.configuration.expandsForDetailedStatus = expandsForDetailedStatus
        layoutEngine.configuration.compactStatusLength = compactStatusLength
        layoutEngine.configuration.compactStatusSideWidth = compactStatusSideWidth
        layoutEngine.configuration.statusIconSize = statusIconSize
        refreshScreens()
        if !isVisible, let layout = activeLayout {
            onCollapsedSizeChanged?(layout.collapsedFrame.size)
            panel?.resize(to: layout.expandedFrame)
        }
    }

    public func handlePointer(at point: CGPoint) {
        guard isRunning,
              !isScreenLocked,
              !isVoiceRecording,
              !(isHoverActivationSuspended && hoverSuspendedDisplayID == nil),
              !isScreenshotCaptureInProgress
        else { return }
        guard trackedMenu == nil else { return }
        lastPointerLocation = point
        if !layouts.contains(where: { contains(point, in: $0.screenFrame) }) {
            refreshScreensIfNeeded()
        }
        if let triggerLayout = layoutEngine.layout(containing: point, in: layouts),
           !suppressesHover(on: triggerLayout.displayID),
           collapsedControlContainsPoint?(point) != true {
            let changedDisplay = activeDisplayID != triggerLayout.displayID
            activeDisplayID = triggerLayout.displayID
            endPointerEntryGrace()
            let isExpanded = reducer.state.visibility == .expanded
                || reducer.state.visibility == .pinned
            if changedDisplay, !isExpanded {
                isPointerInside = false
            }
            if isPointerInside {
                if changedDisplay, isVisible {
                    presentCurrentLayout()
                }
            } else {
                setPointerInside(true)
            }
            return
        }

        guard isVisible,
              let activeLayout = layout(for: activeDisplayID)
        else {
            return
        }
        // The expanded region is only used to keep the panel open when already expanded;
        // hovering over the expanded region in the collapsed state does not trigger expansion —
        // only hovering over the notch/island trigger area (triggerFrame) does.
        let isExpanded = reducer.state.visibility == .expanded
            || reducer.state.visibility == .pinned
        let isInside = isExpanded && (
            contains(point, in: activeLayout.expandedFrame)
                || containsTransientWindow(point, in: activeLayout)
        )
        if isInside {
            endPointerEntryGrace()
        } else if awaitsPointerEntry {
            // An external reveal is still waiting for the pointer to arrive; folding now would
            // dismiss the island the instant it appeared.
            return
        }
        setPointerInside(isInside)
    }

    public func setPinned(_ pinned: Bool) {
        guard !pinned || (!isScreenLocked && !isVoiceRecording) else { return }
        if pinned {
            ensureActiveDisplay()
            guard activeLayout != nil else {
                onPinnedChanged?(false)
                return
            }
        }
        isPinned = pinned
        if pinned {
            stopsAfterTransientReveal = false
            ensureActiveDisplay()
            endPointerEntryGrace()
        }
        process(reducer.send(.setPinned(pinned)))
        applyPanelFocusPolicy()
        if pinned { focusKeyboardInputSurfaceIfNeeded() }
    }

    /// Expands the panel without pinning it (does not modify isPinned). Intended for external
    /// entry points such as the menu bar: the panel expands for inspection and collapses
    /// normally once the pointer leaves.
    public func showExpanded() {
        showExpanded(at: pointerLocationProvider())
    }

    /// Expands the panel on the screen containing the given point; used for cross-screen entry
    /// points such as the menu bar.
    public func showExpanded(at point: CGPoint) {
        guard !isScreenLocked, !isVoiceRecording else { return }
        if !isRunning {
            start()
            stopsAfterTransientReveal = true
        }
        refreshScreensIfNeeded()
        guard !layouts.isEmpty else { return }
        if lastSnapshots.contains(where: { contains(point, in: $0.frame) }), preferredLayout(at: point) == nil { return }
        selectActiveDisplay(at: point)
        ensureActiveDisplay()
        // Only a reveal that starts away from the island needs the grace; when the pointer already
        // covers it the normal exit rules apply from the first sample.
        if let expandedFrame = layout(for: activeDisplayID)?.expandedFrame,
           contains(point, in: expandedFrame) {
            endPointerEntryGrace()
        } else {
            beginPointerEntryGrace()
        }
        isPointerInside = true
        process(reducer.send(.pointerEntered))
    }

    public func setDragging(_ dragging: Bool) {
        guard !dragging || (!isScreenLocked && !isVoiceRecording) else { return }
        guard dragging != isExternalDragging else { return }
        isExternalDragging = dragging
        onDraggingChanged?(dragging)
        updateInteractionHold()
    }

    public func setTransientInteractionVisible(_ visible: Bool) {
        guard !visible || (!isScreenLocked && !isVoiceRecording) else { return }
        guard visible != isTransientInteractionVisible else { return }
        isTransientInteractionVisible = visible
        updateInteractionHold()
    }

    public func withAttachedMenuTracking(_ menu: NSMenu, from anchor: NSView, show: () -> Void) {
        let tracked = beginAttachedMenuTracking(menu, from: anchor)
        defer { if tracked { endAttachedMenuTracking(menu) } }
        show()
    }

    @discardableResult
    public func beginAttachedMenuTracking(_ menu: NSMenu, from anchor: NSView) -> Bool {
        // Only the menu opened by this panel can pause its hover handling.
        guard let panel, anchor.window === panel, panel.isVisible, !panel.ignoresMouseEvents, trackedMenu == nil else {
            return false
        }
        trackedMenu = menu
        endPointerEntryGrace()
        cancelScheduledCollapse()
        return true
    }

    public func endAttachedMenuTracking(_ menu: NSMenu) {
        guard trackedMenu === menu else { return }
        trackedMenu = nil
        let wasInside = isPointerInside
        handlePointer(at: pointerLocationProvider())
        if !wasInside, !isPointerInside, reducer.state.visibility == .expanded {
            process(reducer.send(.pointerExited))
        }
    }

    private func cancelTrackedMenu() {
        let menu = trackedMenu
        trackedMenu = nil
        menu?.cancelTracking()
    }

    public func setTransientInteractionWindow(_ window: NSWindow?, anchor: NSView?, id: UUID) {
        if let window, let anchor,
           reducer.state.visibility == .expanded || reducer.state.visibility == .pinned {
            transientWindows[id] = TransientWindow(window: window, anchor: anchor)
        } else {
            transientWindows.removeValue(forKey: id)
        }
        if let lastPointerLocation { handlePointer(at: lastPointerLocation) }
    }

    private func containsTransientWindow(_ point: CGPoint, in layout: ScreenOverlayLayout) -> Bool {
        guard layout.screenFrame.contains(point) else { return false }
        return transientWindows.values.contains { region in
            guard let window = region.window, window.isVisible,
                  let anchor = region.anchor, anchor.window === panel,
                  let host = anchor.window else { return false }
            let anchorFrame = host.convertToScreen(anchor.convert(anchor.bounds, to: nil))
            guard layout.expandedFrame.intersects(anchorFrame) else { return false }
            return window.frame.contains(point)
                || Self.containsPopoverAttachment(point, island: layout.expandedFrame,
                                                  popover: window.frame, anchor: anchorFrame)
        }
    }

    static func containsPopoverAttachment(_ point: CGPoint, island: CGRect, popover: CGRect, anchor: CGRect) -> Bool {
        // Bridge only the arrow's short gap, never the bounding box between two windows.
        let left = max(anchor.minX, popover.minX)
        let right = min(anchor.maxX, popover.maxX)
        if right > left {
            let bottomGap = island.minY - popover.maxY
            if (0...16).contains(bottomGap),
               CGRect(x: left, y: popover.maxY, width: right - left, height: bottomGap).contains(point) {
                return true
            }
            let topGap = popover.minY - island.maxY
            if (0...16).contains(topGap),
               CGRect(x: left, y: island.maxY, width: right - left, height: topGap).contains(point) {
                return true
            }
        }
        let bottom = max(anchor.minY, popover.minY)
        let top = min(anchor.maxY, popover.maxY)
        guard top > bottom else { return false }
        let leftGap = island.minX - popover.maxX
        if (0...16).contains(leftGap),
           CGRect(x: popover.maxX, y: bottom, width: leftGap, height: top - bottom).contains(point) {
            return true
        }
        let rightGap = popover.minX - island.maxX
        return (0...16).contains(rightGap)
            && CGRect(x: island.maxX, y: bottom, width: rightGap, height: top - bottom).contains(point)
    }

    /// Pauses hover expansion while another top-level prompt occupies the island trigger area.
    public func setHoverActivationSuspended(_ suspended: Bool, on displayID: CGDirectDisplayID? = nil) {
        let displayID = suspended ? displayID : nil
        guard isHoverActivationSuspended != suspended || hoverSuspendedDisplayID != displayID else { return }
        isHoverActivationSuspended = suspended
        hoverSuspendedDisplayID = displayID
        if suspended, displayID == nil || displayID == activeDisplayID {
            cancelTrackedMenu()
            endPointerEntryGrace()
            if isPointerInside {
                isPointerInside = false
                process(reducer.send(.pointerExited))
            }
            panel?.orderOut(nil)
            updatePersistentPanels()
        } else if isRunning, reducer.state.visibility != .hidden {
            presentCurrentLayout()
        } else {
            updatePersistentPanels()
        }
    }

    private func suppressesHover(on displayID: CGDirectDisplayID) -> Bool {
        isHoverActivationSuspended && (hoverSuspendedDisplayID == nil || hoverSuspendedDisplayID == displayID)
    }

    /// Hides live island windows after screen capture has produced its frozen frame.
    public func setScreenshotActive(_ active: Bool) {
        guard isScreenshotActive != active else { return }
        isScreenshotActive = active
        if active {
            cancelTrackedMenu()
            cancelScheduledCollapse()
            cancelPendingPanelCollapse()
            cancelPointerRevalidation()
            panel?.orderOut(nil)
            hidePersistentPanels()
        } else if isVisible {
            presentCurrentLayout()
        } else {
            updatePersistentPanels()
        }
    }

    public func setScreenLocked(_ locked: Bool) {
        guard isScreenLocked != locked else { return }
        isScreenLocked = locked
        if locked {
            cancelTrackedMenu()
            cancelScheduledCollapse()
            cancelPendingPanelCollapse()
            cancelPointerRevalidation()
            endPointerEntryGrace()
            isPointerInside = false
            awaitsPointerEntry = false
            stopsAfterTransientReveal = false
            panel?.orderOut(nil)
            hidePersistentPanels()
            if isVisible { onVisibilityChanged?(false) }
        } else if isRunning {
            if isVisible {
                // Locking reported the island as folded; restore that signal only when the reducer
                // still holds it unfolded. Coming back from the lock screen is not a reason to
                // unfold an island the user never opened — the collapsed pill simply returns.
                let isExpanded = reducer.state.visibility == .expanded
                    || reducer.state.visibility == .pinned
                presentCurrentLayout()
                if isExpanded { onVisibilityChanged?(true) }
            } else {
                updatePersistentPanels()
            }
        }
    }

    /// Holds the current island presentation until the screen capture has produced its frozen frame.
    public func setScreenshotCaptureInProgress(_ active: Bool) {
        guard isScreenshotCaptureInProgress != active else { return }
        isScreenshotCaptureInProgress = active
        if active {
            cancelScheduledCollapse()
            cancelPointerRevalidation()
            cancelPendingPanelCollapse()
        } else {
            // Replay presentations deferred until the captured frame is complete.
            if reducer.state.visibility == .expanded || reducer.state.visibility == .pinned || isTransientNoticePresented {
                presentCurrentLayout()
            } else {
                updatePersistentPanels()
            }
            handlePointer(at: pointerLocationProvider())
        }
    }

    /// Immediately folds the island for a foreground panel that must not be obscured by it.
    public func collapseImmediately() {
        guard !isVoiceRecording, !isExternalDragging else { return }
        cancelScheduledCollapse()
        cancelPointerRevalidation()
        endPointerEntryGrace()
        isPinned = false
        process(reducer.send(.collapseImmediately))
    }

    public func setVoiceRecording(_ recording: Bool) {
        setVoiceRecording(recording, at: pointerLocationProvider())
    }

    public func setVoiceRecording(_ recording: Bool, at point: CGPoint) {
        guard !recording || !isScreenLocked else { return }
        guard recording != isVoiceRecording else { return }
        let wasRecording = isVoiceRecording
        isVoiceRecording = recording

        if recording, !wasRecording {
            cancelTrackedMenu()
            selectActiveDisplay(at: point)
            updateInteractionHold()
            endPointerEntryGrace()
            isPinned = false
            process(reducer.send(.setPinned(false)))
            isPointerInside = false
            process(reducer.send(.pointerExited))
            if isVisible {
                presentCurrentLayout()
            }
        } else {
            updateInteractionHold()
        }

        if !recording {
            cancelScheduledCollapse()
            process(reducer.send(.collapseDelayElapsed))
        }
        applyPanelFocusPolicy()
        applyPanelInteractionPolicy()
    }

    /// The collapsed transient notice takes over the pill's row, so the pet panel folds away for
    /// it exactly as it does for recording — otherwise the sprite keeps sitting beside a row it is
    /// no longer part of.
    public func setTransientNoticePresented(_ presented: Bool, at point: CGPoint? = nil) {
        isTransientNoticePresented = presented
        if presented {
            if let point { selectActiveDisplay(at: point) }
            presentCurrentLayout()
        } else {
            updatePersistentPanels()
        }
    }

    public func setSystemAVHUDDisplayID(_ displayID: CGDirectDisplayID?) {
        guard systemAVHUDDisplayID != displayID else { return }
        systemAVHUDDisplayID = displayID
        let isExpanded = reducer.state.visibility == .expanded || reducer.state.visibility == .pinned
        if displayID == activeDisplayID, !isExpanded {
            panel?.orderOut(nil)
        } else if isTransientNoticePresented || isExpanded {
            presentCurrentLayout()
        }
        updatePersistentPanels()
    }

    public func setAllowsKeyWindow(_ allows: Bool, focusesKeyboardInputSurface: Bool = true) {
        allowsKeyWindow = allows
        self.focusesKeyboardInputSurface = focusesKeyboardInputSurface
        applyPanelFocusPolicy()
        if allows { focusKeyboardInputSurfaceIfNeeded() }
    }

    /// Records whether the island shows the transparent style's native glass surface, which the
    /// panel keeps rendering on its own — no focus is taken for it.
    public func setKeepsNativeGlassActive(_ keepsActive: Bool) {
        guard keepsNativeGlassActive != keepsActive else { return }
        keepsNativeGlassActive = keepsActive
        applyPanelFocusPolicy()
    }

    /// Sets the stacking level of the collapsed Dynamic Island.
    ///
    /// When on top, it shares the menu-bar level, floating above all other windows. When at the
    /// bottom, it drops to the normal window level and is covered by other windows and menu-bar
    /// icons. The expanded state always returns to the on-top level; otherwise the panel can be
    /// obscured by other windows and become uninteractable.
    public func setCollapsedOnTop(_ onTop: Bool) {
        guard collapsedOnTop != onTop else { return }
        collapsedOnTop = onTop
        applyPanelLevel()
        applyPersistentPanelLevels()
    }

    public func setOnboardingActive(_ active: Bool) {
        guard isOnboardingActive != active else { return }
        isOnboardingActive = active
        applyPanelLevel()
        if active, isRunning {
            ensureActiveDisplay()
            _ = reducer.start()
            presentCurrentLayout()
        }
    }

    public func setPersistentContentVisible(_ visible: Bool) {
        guard isPersistentContentVisible != visible else { return }
        isPersistentContentVisible = visible
        updatePersistentPanels()
    }

    /// Repositions the transparent persistent-content panels after their external anchor changes.
    public func refreshPersistentPanels() {
        updatePersistentPanels()
    }

    private func applyPanelLevel() {
        guard let panel else { return }
        let isExpanded = reducer.state.visibility == .expanded
            || reducer.state.visibility == .pinned
        let target = isScreenshotActive
            ? IslandPanel.onBottomLevel
            : (isExpanded ? IslandPanel.onTopLevel : collapsedPanelLevel)
        guard panel.level != target else { return }
        panel.level = target
    }

    private func applyPersistentPanelLevels() {
        let target = isScreenshotActive
            ? IslandPanel.onBottomLevel
            : IslandPanel.onTopLevel
        for panel in persistentPanels.values where panel.level != target {
            panel.level = target
        }
    }

    private func applyPanelFocusPolicy() {
        guard let panel else { return }
        let isExpanded = reducer.state.visibility == .expanded
            || reducer.state.visibility == .pinned
        let allowsInteraction = isExpanded && !isVoiceRecording
        // The recording surface is glass too, and it must never pull focus from the target app.
        let showsGlassSurface = isExpanded || isVoiceRecording
        // Pinned panels may also become key windows so input focus works correctly.
        let shouldAllowKeyWindow = allowsKeyWindow && allowsInteraction

        panel.isPinned = isPinned
        panel.avoidsAppActivation = isVoiceRecording
        panel.allowsKeyWindow = shouldAllowKeyWindow
        panel.keepsNativeGlassActive = keepsNativeGlassActive && showsGlassSurface

        if panel.isKeyWindow, isVoiceRecording || !panel.canBecomeKey {
            panel.resignKey()
        }
    }

    /// Hands the caret to the island only when the user has parked it open on purpose *and* the app
    /// reports a text-input surface (quick notes, mail, teleprompter). Automatic reveals — track
    /// changes, notices, repositioning — are never pinned, so they cannot reach this and cannot pull
    /// the caret out of whatever the user is typing in.
    private func focusKeyboardInputSurfaceIfNeeded() {
        guard isPinned, allowsKeyWindow, focusesKeyboardInputSurface, let panel, panel.isVisible, !panel.isKeyWindow else {
            return
        }
        panel.takeKeyboardFocus()
    }

    private func applyPanelInteractionPolicy() {
        guard let panel else { return }
        let isExpanded = reducer.state.visibility == .expanded
            || reducer.state.visibility == .pinned
        panel.ignoresMouseEvents = !isExpanded || isVoiceRecording
    }

    private func setPointerInside(_ inside: Bool) {
        guard inside != isPointerInside else { return }
        isPointerInside = inside
        process(reducer.send(inside ? .pointerEntered : .pointerExited))
    }

    private func handlePointer(
        at point: CGPoint,
        interaction: PointerEdgeMonitor.Interaction
    ) {
        guard !isScreenLocked, !isVoiceRecording, trackedMenu == nil else { return }
        switch interaction {
        case .dragging(let hasSupportedPayload):
            guard hasSupportedPayload else {
                if isExternalDragging { setDragging(false) }
                return
            }
            if let triggerLayout = layoutEngine.transferDragLayout(
                containing: point,
                hasSupportedPayload: true,
                in: layouts
            ), !suppressesHover(on: triggerLayout.displayID) {
                let changedDisplay = activeDisplayID != triggerLayout.displayID
                activeDisplayID = triggerLayout.displayID
                if changedDisplay, isVisible {
                    presentCurrentLayout()
                }
                if !isExternalDragging { setDragging(true) }
            }
        case .dragEnded:
            if isExternalDragging { setDragging(false) }
            handlePointer(at: point)
        case .moved:
            if isExternalDragging { setDragging(false) }
            handlePointer(at: point)
        }
    }

    private func updateInteractionHold() {
        let held = isExternalDragging || isTransientInteractionVisible || isVoiceRecording
        if held { ensureActiveDisplay() }
        process(reducer.send(.setDragging(held)))
    }

    private func process(_ effects: [IslandPresentationReducer.Effect]) {
        for effect in effects {
            switch effect {
            case .show:
                guard !isScreenLocked else { continue }
                guard activeLayout != nil else {
                    reducer = IslandPresentationReducer()
                    continue
                }
                cancelPendingPanelCollapse()
                presentCurrentLayout()
                onVisibilityChanged?(true)
            case .collapse:
                cancelTrackedMenu()
                transientWindows.removeAll()
                // The host view completes the center-mask animation within the fixed expanded size; on collapse
                // only the hit-testing is disabled — avoids touching the visible NSPanel's frame, which would
                // trigger window-server compositing layer rebuilds.
                onVisibilityChanged?(false)
                panel?.ignoresMouseEvents = true
                applyPanelFocusPolicy()
                applyPanelLevel()
                if let systemAVHUDDisplayID, systemAVHUDDisplayID == activeDisplayID {
                    panel?.orderOut(nil)
                }
                updatePersistentPanels(.visibility)
                if stopsAfterTransientReveal { schedulePanelDismiss() }
            case .hide:
                cancelPendingPanelCollapse()
                panel?.ignoresMouseEvents = true
                applyPanelFocusPolicy()
                panel?.dismiss(to: layout(for: activeDisplayID)?.collapsedFrame)
                onVisibilityChanged?(false)
            case .scheduleCollapse:
                scheduleCollapse()
            case .cancelScheduledCollapse:
                cancelScheduledCollapse()
            }
        }
    }

    private func scheduleCollapse() {
        collapseTask?.cancel()
        guard collapseDelay != .zero else {
            process(reducer.send(.collapseDelayElapsed))
            return
        }
        let token = collapseGeneration.advance()
        let delay = collapseDelay
        collapseTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }

            guard let self, collapseGeneration.isCurrent(token) else { return }
            collapseTask = nil
            process(reducer.send(.collapseDelayElapsed))
        }
    }

    private func cancelScheduledCollapse() {
        collapseTask?.cancel()
        collapseTask = nil
        _ = collapseGeneration.advance()
    }

    private func schedulePanelDismiss() {
        panelCollapseTask?.cancel()
        let token = panelCollapseGeneration.advance()
        panelCollapseTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(340))
            } catch {
                return
            }
            guard let self,
                  !Task.isCancelled,
                  panelCollapseGeneration.isCurrent(token)
            else { return }
            self.panelCollapseTask = nil
            self.stop()
        }
    }

    private func cancelPendingPanelCollapse() {
        panelCollapseTask?.cancel()
        panelCollapseTask = nil
        _ = panelCollapseGeneration.advance()
    }

    private func schedulePointerRevalidation() {
        pointerRevalidationTask?.cancel()
        pointerRevalidationTask = Task { @MainActor [weak self] in
            await Task.yield()
            guard let self, !Task.isCancelled,
                  reducer.state.visibility == .expanded || reducer.state.visibility == .pinned
            else { return }
            pointerRevalidationTask = nil
            handlePointer(at: pointerLocationProvider())
        }
    }

    private func cancelPointerRevalidation() {
        pointerRevalidationTask?.cancel()
        pointerRevalidationTask = nil
    }

    /// Holds an externally revealed island open until the pointer reaches it. The pointer sits at
    /// the menu bar when the reveal happens, so the very next pointer sample is an "outside" one
    /// and, with no collapse delay left to absorb it, would fold the island immediately.
    private func beginPointerEntryGrace() {
        awaitsPointerEntry = true
        pointerEntryGraceTask?.cancel()
        let token = pointerEntryGraceGeneration.advance()
        let grace = pointerEntryGrace
        pointerEntryGraceTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: grace)
            } catch {
                return
            }
            guard let self,
                  !Task.isCancelled,
                  pointerEntryGraceGeneration.isCurrent(token),
                  awaitsPointerEntry
            else { return }
            pointerEntryGraceTask = nil
            awaitsPointerEntry = false
            // The pointer never travelled to the island: fold it exactly like a normal exit.
            setPointerInside(false)
        }
    }

    private func endPointerEntryGrace() {
        guard awaitsPointerEntry || pointerEntryGraceTask != nil else { return }
        awaitsPointerEntry = false
        pointerEntryGraceTask?.cancel()
        pointerEntryGraceTask = nil
        _ = pointerEntryGraceGeneration.advance()
    }

    private func ensureActiveDisplay() {
        guard activeDisplayID == nil else { return }
        activeDisplayID =
            preferredLayout(at: pointerLocationProvider())?.displayID
                ?? layouts.first?.displayID
    }

    public func selectActiveDisplay(at point: CGPoint) {
        if !layouts.contains(where: { contains(point, in: $0.screenFrame) }) {
            refreshScreensIfNeeded()
        }
        activeDisplayID = preferredLayout(at: point)?.displayID ?? activeDisplayID
        if let layout = layout(for: activeDisplayID) {
            // Compact surfaces size themselves from the collapsed pill, so its metrics must land
            // before the caller reads them — not later, when the panel is finally presented.
            onCollapsedSizeChanged?(layout.collapsedFrame.size)
            onActiveDisplayHasPhysicalNotchChanged?(layout.topology.hasPhysicalNotch)
        }
    }

    private func preferredLayout(at point: CGPoint) -> ScreenOverlayLayout? {
        layoutEngine.screenLayout(containing: point, in: layouts)
    }

    private func preservingPhysicalNotch(_ snapshot: ScreenSnapshot) -> ScreenSnapshot {
        if ScreenLayoutEngine().layout(for: snapshot).topology.hasPhysicalNotch {
            lastPhysicalNotchSnapshots[snapshot.displayID] = snapshot
            return snapshot
        }
        guard snapshot.auxiliaryTopLeftArea == nil || snapshot.auxiliaryTopRightArea == nil,
              let cached = lastPhysicalNotchSnapshots[snapshot.displayID],
              cached.frame == snapshot.frame
        else {
            lastPhysicalNotchSnapshots.removeValue(forKey: snapshot.displayID)
            return snapshot
        }
        var resolved = snapshot
        resolved.auxiliaryTopLeftArea = cached.auxiliaryTopLeftArea
        resolved.auxiliaryTopRightArea = cached.auxiliaryTopRightArea
        return resolved
    }

    private func layout(for snapshot: ScreenSnapshot) -> ScreenOverlayLayout? {
        guard var configuration = layoutEngine.configuration(for: snapshot, displayCount: lastSnapshots.count) else {
            return nil
        }
        if let override = compactStatusByDisplayID[snapshot.displayID] {
            configuration.expandsForDetailedStatus = override.expandsForDetailedStatus
            configuration.compactStatusLength = override.compactStatusLength
            configuration.compactStatusSideWidth = override.compactStatusSideWidth
            configuration.statusIconSize = override.statusIconSize
        }
        return ScreenLayoutEngine(configuration: configuration).layout(for: snapshot)
    }

    private func reportActiveLayout() {
        let layout = activeLayout
        guard lastReportedActiveLayout != layout else { return }
        lastReportedActiveLayout = layout
        onActiveLayoutChanged?(layout)
    }

    private func layout(for displayID: CGDirectDisplayID?) -> ScreenOverlayLayout? {
        guard let displayID else { return nil }
        return layouts.first { $0.displayID == displayID }
    }

    private enum PersistentPanelUpdate {
        case visibility, layout, rejoinSpace
    }

    private func presentCurrentLayout(persistentPanelUpdate: PersistentPanelUpdate = .visibility) {
        guard !isScreenLocked,
              !isScreenshotCaptureInProgress,
              !isScreenshotActive,
              let layout = layout(for: activeDisplayID),
              layout.displayID != systemAVHUDDisplayID
              || reducer.state.visibility == .expanded || reducer.state.visibility == .pinned,
              !suppressesHover(on: layout.displayID)
        else { return }
        // After repositioning to a different screen, don't let a pending collapse task on the old screen prematurely hide the shared panel.
        cancelPendingPanelCollapse()
        onCollapsedSizeChanged?(layout.collapsedFrame.size)
        onActiveDisplayHasPhysicalNotchChanged?(layout.topology.hasPhysicalNotch)
        let targetFrame = layout.expandedFrame
        let panel: IslandPanel
        if let existingPanel = self.panel {
            panel = existingPanel
        } else {
            panel = IslandPanel(
                contentView: contentView,
                frame: targetFrame,
                blocksClicksInTransparentAreas: true
            )
            panel.isDynamicIsland = true
            self.panel = panel
        }
        panel.applicationActivationHandler = applicationActivationHandler
        applyPanelFocusPolicy()
        applyPanelInteractionPolicy()
        applyPanelLevel()
        let crossesDisplay = presentedDisplayID != nil && presentedDisplayID != layout.displayID
        panel.present(
            at: targetFrame,
            from: layout.collapsedFrame,
            animated: !panel.isVisible,
            crossesDisplay: crossesDisplay
        )
        presentedDisplayID = layout.displayID
        updatePersistentPanels(persistentPanelUpdate)
    }

    private func updatePersistentPanels(_ update: PersistentPanelUpdate = .layout) {
        guard !isScreenshotCaptureInProgress else { return }
        guard !isScreenLocked,
              !isScreenshotActive,
              isPersistentContentVisible,
              let persistentContentViewProvider,
              let persistentPanelFrameProvider
        else {
            hidePersistentPanels()
            return
        }

        let interactiveDisplayID: CGDirectDisplayID?
        if isVoiceRecording || isTransientNoticePresented {
            interactiveDisplayID = activeDisplayID
        } else {
            switch reducer.state.visibility {
            case .expanded, .pinned:
                interactiveDisplayID = activeDisplayID
            case .hidden, .collapsed:
                interactiveDisplayID = nil
            }
        }
        var visibleDisplayIDs: Set<CGDirectDisplayID> = []
        for layout in layouts {
            guard layout.displayID != interactiveDisplayID, layout.displayID != systemAVHUDDisplayID,
                  !suppressesHover(on: layout.displayID) else {
                persistentPanels[layout.displayID]?.orderOut(nil)
                continue
            }
            let panel: IslandPanel
            let isNewPanel: Bool
            if let existingPanel = persistentPanels[layout.displayID] {
                if update == .visibility, existingPanel.isVisible {
                    visibleDisplayIDs.insert(layout.displayID)
                    continue
                }
                if let contentView = existingPanel.contentView {
                    persistentContentViewUpdater?(contentView, layout)
                }
                panel = existingPanel
                isNewPanel = false
            } else {
                guard let contentView = persistentContentViewProvider(layout) else { continue }
                panel = IslandPanel(
                    contentView: contentView,
                    frame: persistentPanelFrameProvider(layout)
                )
                panel.isDynamicIsland = true
                persistentPanels[layout.displayID] = panel
                isNewPanel = true
            }
            panel.allowsKeyWindow = false
            panel.ignoresMouseEvents = true
            panel.applicationActivationHandler = applicationActivationHandler
            panel.level = isScreenshotActive
                ? IslandPanel.onBottomLevel
                : IslandPanel.onTopLevel

            let targetFrame = persistentPanelFrameProvider(layout)
            // Present only new, previously hidden, resized, or explicitly refronted panels.
            let needsPresent = isNewPanel || !panel.isVisible || panel.frame != targetFrame || update == .rejoinSpace
            if needsPresent {
                panel.present(at: targetFrame, animated: false)
            }
            visibleDisplayIDs.insert(layout.displayID)
        }

        persistentPanels.forEach { displayID, panel in
            if !visibleDisplayIDs.contains(displayID) {
                panel.orderOut(nil)
            }
        }
        persistentPanelDisplayIDs = visibleDisplayIDs
    }

    private func hidePersistentPanels() {
        for panel in persistentPanels.values {
            panel.orderOut(nil)
        }
        persistentPanelDisplayIDs.removeAll()
    }

    private func contains(_ point: CGPoint, in frame: CGRect) -> Bool {
        !frame.isNull
            && point.x >= frame.minX && point.x <= frame.maxX
            && point.y >= frame.minY && point.y <= frame.maxY
    }

    @objc
    private func screenParametersDidChange(_ notification: Notification) {
        refreshScreens()
    }

    @objc
    private func workspaceDidWake(_ notification: Notification) {
        refreshScreensIfNeeded()
    }

    @objc
    private func activeSpaceDidChange(_ notification: Notification) {
        refreshScreensIfNeeded()
        if isVisible {
            presentCurrentLayout(persistentPanelUpdate: .rejoinSpace)
        } else {
            updatePersistentPanels(.rejoinSpace)
        }
    }
}
