import AppKit
import Combine
import SwiftUI
import ZislaCore
import ZislaKit

struct FileShelfShakeSession {
    private var detector = DragShakeDetector()
    private(set) var changeCount: Int?

    mutating func record(
        _ point: CGPoint,
        at timestamp: TimeInterval,
        changeCount: Int,
        hasSupportedPayload: Bool,
        hasFilePayload: Bool
    ) -> Bool {
        guard hasSupportedPayload, hasFilePayload else {
            reset()
            return false
        }
        if self.changeCount != changeCount {
            detector.reset()
            self.changeCount = changeCount
        }
        return detector.record(point, at: timestamp)
    }

    mutating func reset() {
        detector.reset()
        changeCount = nil
    }
}

enum FileShelfShakeLayout {
    static let shareWidth: CGFloat = 50
    static let targetsHeight: CGFloat = 144
    static let presetBarSpacing: CGFloat = 5
    static let hiddenScale: CGFloat = 0.88
    static let size = CGSize(width: shareWidth + IslandModuleLayout.shelfColumnSpacing + 220, height: targetsHeight)

    static func size(showingPresets: Bool) -> CGSize {
        guard showingPresets else { return size }
        return CGSize(width: size.width, height: targetsHeight + presetBarSpacing + ShelfDropPresetBar.height)
    }

    static func frame(near point: CGPoint, in visibleFrame: CGRect, showingPresets: Bool = false) -> CGRect {
        let bounds = visibleFrame.insetBy(dx: 8, dy: 8)
        let preferred = Self.size(showingPresets: showingPresets)
        let size = CGSize(width: min(preferred.width, bounds.width), height: min(preferred.height, bounds.height))
        let proposedX = point.x + 28 + size.width <= bounds.maxX
            ? point.x + 28 : point.x - 28 - size.width
        return CGRect(
            x: min(max(proposedX, bounds.minX), bounds.maxX - size.width),
            y: min(max(point.y - size.height / 2, bounds.minY), bounds.maxY - size.height),
            width: size.width,
            height: size.height
        )
    }
}

@MainActor
final class FileShelfShakeController: NSObject {
    static let releasePollInterval: TimeInterval = 0.03
    static let appearDuration: TimeInterval = 0.22
    static let dismissDuration: TimeInterval = 0.22
    static let dismissAlphaTiming: CAMediaTimingFunctionName = .easeIn

    private static let fileTypes: [NSPasteboard.PasteboardType] = [.fileURL]
        + NSFilePromiseReceiver.readableDraggedTypes.map { NSPasteboard.PasteboardType($0) }

    private let settingsStore: FeatureSettingsStore
    private let languageStore: AppLanguageStore
    private let dragPasteboard: NSPasteboard
    private let presetActions: ShelfContextActions?
    private let onPresetDrop: (ShelfDropPreset.ID, [FileShelfDropItem]) -> Bool
    private let onItems: ([FileShelfDropItem]) -> Void
    private let onShare: ([TransferDropItem], NSView) -> Void
    private let windowPresenter: (FileShelfShakeController, CGPoint) -> Void
    private let dismissSleeper: @Sendable (Duration) async throws -> Void
    private let pressedMouseButtons: () -> Int
    private let sharePresenter: (@escaping @MainActor () -> Void) -> Void
    private let pointerLocation: () -> CGPoint
    private let dismissWindowAnimator: @MainActor (IslandPanel, FileShelfShakePresentation?, @escaping @MainActor () -> Void) -> Void
    private var settingsSubscription: AnyCancellable?
    private var pointerMonitor: PointerEdgeMonitor?
    private var session = FileShelfShakeSession()
    private var presentation: FileShelfShakePresentation?
    var window: IslandPanel?
    private(set) var closingWindows: [IslandPanel] = []
    private(set) var releaseTimer: Timer?
    private(set) var dismissTask: Task<Void, Never>?
    private var isEnabled = false
    private var isScreenLocked = false
    private var isScreenshotActive = false
    private(set) var isPresented = false
    private(set) var isSharing = false
    private(set) var sharingGeneration: UInt64 = 0

    var isMonitoring: Bool { pointerMonitor?.isRunning == true }

    init(
        settingsStore: FeatureSettingsStore,
        languageStore: AppLanguageStore,
        dragPasteboard: NSPasteboard = NSPasteboard(name: .drag),
        windowPresenter: @escaping (FileShelfShakeController, CGPoint) -> Void = { $0.presentWindow(at: $1) },
        dismissSleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        pressedMouseButtons: @escaping () -> Int = { NSEvent.pressedMouseButtons },
        sharePresenter: @escaping (@escaping @MainActor () -> Void) -> Void = { present in
            // Let AppKit exit performDragOperation and conclude the drag before presenting the picker popover.
            DispatchQueue.main.async {
                MainActor.assumeIsolated { present() }
            }
        },
        pointerLocation: @escaping () -> CGPoint = { NSEvent.mouseLocation },
        dismissWindowAnimator: @escaping @MainActor (IslandPanel, FileShelfShakePresentation?, @escaping @MainActor () -> Void) -> Void = { panel, presentation, completion in
            FileShelfShakeController.animateDismissal(panel: panel, presentation: presentation, completion: completion)
        },
        presetActions: ShelfContextActions? = nil,
        onPresetDrop: @escaping (ShelfDropPreset.ID, [FileShelfDropItem]) -> Bool = { _, _ in false },
        onItems: @escaping ([FileShelfDropItem]) -> Void,
        onShare: @escaping ([TransferDropItem], NSView) -> Void
    ) {
        self.settingsStore = settingsStore
        self.languageStore = languageStore
        self.dragPasteboard = dragPasteboard
        self.windowPresenter = windowPresenter
        self.dismissSleeper = dismissSleeper
        self.pressedMouseButtons = pressedMouseButtons
        self.sharePresenter = sharePresenter
        self.pointerLocation = pointerLocation
        self.dismissWindowAnimator = dismissWindowAnimator
        self.presetActions = presetActions
        self.onPresetDrop = onPresetDrop
        self.onItems = onItems
        self.onShare = onShare
        super.init()

        settingsSubscription = settingsStore.$settings
            .map { $0.fileShelfEnabled && $0.fileShelfShakeEnabled }
            .removeDuplicates()
            .sink { [weak self] enabled in
                self?.isEnabled = enabled
                self?.updateMonitoring()
            }
        NotificationCenter.default.addObserver(
            self, selector: #selector(environmentDidChange),
            name: NSApplication.didChangeScreenParametersNotification, object: nil
        )
        NotificationCenter.default.addObserver(
            self, selector: #selector(sharingPopoverWillClose),
            name: NSPopover.willCloseNotification, object: nil
        )
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.willSleepNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(environmentDidChange), name: name, object: nil
            )
        }
    }

    func setScreenLocked(_ locked: Bool) {
        isScreenLocked = locked
        updateMonitoring()
    }

    func setScreenshotActive(_ active: Bool) {
        isScreenshotActive = active
        updateMonitoring()
    }

    func stop() {
        settingsSubscription = nil
        isEnabled = false
        updateMonitoring()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    isolated deinit {
        pointerMonitor?.stop()
        releaseTimer?.invalidate()
        dismissTask?.cancel()
        closingWindows.forEach { $0.close() }
        window?.close()
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }

    private func updateMonitoring() {
        guard isEnabled, !isScreenLocked, !isScreenshotActive else {
            pointerMonitor?.stop()
            pointerMonitor = nil
            dismiss(animated: false)
            return
        }
        guard pointerMonitor == nil else { return }
        let monitor = PointerEdgeMonitor(dragPasteboard: dragPasteboard) { [weak self] point, interaction in
            self?.handlePointer(at: point, interaction: interaction)
        }
        pointerMonitor = monitor
        monitor.start()
    }

    func handlePointer(
        at point: CGPoint,
        interaction: PointerEdgeMonitor.Interaction,
        timestamp: TimeInterval = ProcessInfo.processInfo.systemUptime
    ) {
        guard isMonitoring, !isSharing else { return }
        switch interaction {
        case .dragging(let supported):
            let changeCount = dragPasteboard.changeCount
            let hasFiles = dragPasteboard.availableType(from: Self.fileTypes) != nil
            if isPresented, !supported || !hasFiles || (session.changeCount != nil && session.changeCount != changeCount) {
                dismiss(animated: false)
            }
            dismissTask?.cancel()
            dismissTask = nil
            if session.record(point, at: timestamp, changeCount: changeCount,
                              hasSupportedPayload: supported, hasFilePayload: hasFiles) {
                isPresented = true
                windowPresenter(self, point)
                let timer = Timer(timeInterval: Self.releasePollInterval, repeats: true) { [weak self] _ in
                    MainActor.assumeIsolated { self?.checkForDragEnd() }
                }
                releaseTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
        case .dragEnded, .moved:
            if isPresented {
                dismissOrSchedule(at: point)
            } else {
                session.reset()
            }
        }
    }

    private func checkForDragEnd() {
        if pressedMouseButtons() == 0 { dismissOrSchedule(at: pointerLocation()) }
    }

    private func dismissOrSchedule(at point: CGPoint) {
        if let panel = window, !panel.frame.contains(point) {
            dismiss(animated: true)
        } else {
            scheduleDismiss()
        }
    }

    func receive(_ items: [FileShelfDropItem], forChangeCount changeCount: Int) {
        guard isPresented, !isSharing, session.changeCount == changeCount else { return }
        dismiss(animated: true)
        onItems(items)
    }

    func receivePreset(_ id: ShelfDropPreset.ID, items: [FileShelfDropItem], forChangeCount changeCount: Int) -> Bool {
        guard isPresented, !isSharing, session.changeCount == changeCount, onPresetDrop(id, items) else { return false }
        dismiss(animated: true)
        return true
    }

    func share(_ items: [TransferDropItem], from anchor: NSView, forChangeCount changeCount: Int) {
        guard isPresented, !isSharing, session.changeCount == changeCount else { return }
        isSharing = true
        sharingGeneration &+= 1
        let generation = sharingGeneration
        dismissTask?.cancel()
        dismissTask = nil
        releaseTimer?.invalidate()
        releaseTimer = nil
        sharePresenter { [weak self, weak anchor] in
            guard let self, self.sharingGeneration == generation, let anchor else { return }
            if let panel = self.window {
                guard anchor.window === panel else {
                    self.dismiss(animated: true)
                    return
                }
                // Give the transient sharing popover an active key anchor without pulling background windows forward.
                panel.avoidsAppActivation = false
                panel.allowsKeyWindow = true
                panel.takeKeyboardFocus()
            }
            self.onShare(items, anchor)
        }
    }

    func sharingDidEnd(for generation: UInt64? = nil) {
        guard isSharing else { return }
        if let generation, generation != sharingGeneration { return }
        dismiss(animated: true)
    }

    @objc private func sharingPopoverWillClose(_ notification: Notification) {
        let popover = notification.object as? NSPopover
        handleSharingPopoverWillClose(popoverWindowParent: popover?.contentViewController?.view.window?.parent)
    }

    func handleSharingPopoverWillClose(popoverWindowParent: NSWindow?) {
        guard isSharing, let panel = window, popoverWindowParent === panel else { return }
        dismiss(animated: true)
    }

    private func scheduleDismiss() {
        guard isPresented, dismissTask == nil else { return }
        // The source mouse-up can precede AppKit's performDragOperation on our destination.
        dismissTask = Task { @MainActor [weak self, dismissSleeper] in
            do { try await dismissSleeper(.milliseconds(200)) } catch { return }
            guard !Task.isCancelled else { return }
            self?.dismiss(animated: true)
        }
    }

    private func dismiss(animated: Bool = false) {
        session.reset()
        dismissTask?.cancel()
        dismissTask = nil
        releaseTimer?.invalidate()
        releaseTimer = nil
        isPresented = false
        isSharing = false
        sharingGeneration &+= 1
        if !animated {
            closeClosingWindows()
        }
        let closingPresentation = presentation
        presentation = nil
        guard let closingPanel = window else { return }
        window = nil
        closingPanel.ignoresMouseEvents = true
        if closingPanel.isKeyWindow {
            closingPanel.resignKey()
        }
        guard animated else {
            closingPanel.close()
            return
        }
        closingWindows.append(closingPanel)
        dismissWindowAnimator(closingPanel, closingPresentation) { [weak self, weak closingPanel] in
            guard let closingPanel else { return }
            self?.closingWindows.removeAll { $0 === closingPanel }
            closingPanel.close()
        }
    }

    private func closeClosingWindows() {
        let windows = closingWindows
        closingWindows.removeAll()
        for panel in windows {
            panel.alphaValue = 0
            panel.close()
        }
    }

    @objc private func environmentDidChange(_ notification: Notification) {
        dismiss(animated: false)
    }

    private func presentWindow(at point: CGPoint) {
        guard let screen = WindowPlacement.screenUnderMouse(point: point) else { return }
        let changeCount = dragPasteboard.changeCount
        let presentation = FileShelfShakePresentation(isVisible: false)
        let content = FileShelfShakeView(
            settingsStore: settingsStore,
            presentation: presentation,
            presetActions: presetActions,
            onPresetDrop: { [weak self] id, items in
                self?.receivePreset(id, items: items, forChangeCount: changeCount) ?? false
            },
            onItems: { [weak self] in
                self?.receive($0, forChangeCount: changeCount)
            },
            onShare: { [weak self] items, anchor in
                self?.share(items, from: anchor, forChangeCount: changeCount)
            }
        )
        let hostingView = NSHostingView(rootView: AppLanguageEnvironment(languageStore: languageStore, content: content))
        hostingView.sizingOptions = []
        let showingPresets = FileShelfShakeView.showsPresets(presetActions: presetActions, settings: settingsStore.settings)
        let panel = Self.makeWindow(
            contentView: hostingView,
            frame: FileShelfShakeLayout.frame(near: point, in: screen.visibleFrame, showingPresets: showingPresets)
        )
        self.presentation = presentation
        window = panel
        Self.animatePresentation(panel: panel, hostingView: hostingView, presentation: presentation)
    }

    static func animatePresentation(
        panel: IslandPanel,
        hostingView: NSView? = nil,
        presentation: FileShelfShakePresentation,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
        orderFront: (IslandPanel) -> Void = { $0.orderFrontRegardless() }
    ) {
        if reduceMotion {
            presentation.isVisible = true
            panel.alphaValue = 1
            orderFront(panel)
            return
        }
        presentation.isVisible = false
        panel.alphaValue = 0
        orderFront(panel)
        hostingView?.layoutSubtreeIfNeeded()
        // Wait one main-queue turn so SwiftUI commits the initial scaled-down frame before animating in.
        DispatchQueue.main.async { [weak panel, weak presentation] in
            MainActor.assumeIsolated {
                guard let panel, !panel.ignoresMouseEvents, let presentation else { return }
                withAnimation(.easeOut(duration: appearDuration)) {
                    presentation.isVisible = true
                }
                NSAnimationContext.runAnimationGroup { context in
                    context.duration = appearDuration
                    context.timingFunction = CAMediaTimingFunction(name: .easeOut)
                    panel.animator().alphaValue = 1
                }
            }
        }
    }

    static func animateDismissal(
        panel: IslandPanel,
        presentation: FileShelfShakePresentation?,
        reduceMotion: Bool = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
        completion: @escaping @MainActor () -> Void
    ) {
        if reduceMotion {
            completion()
            return
        }
        // Defer one main-queue turn so synchronous drop or popover teardown finishes before the fade clock starts.
        DispatchQueue.main.async { [weak panel, weak presentation] in
            MainActor.assumeIsolated {
                guard let panel, panel.alphaValue > 0 else {
                    completion()
                    return
                }
                withAnimation(.easeOut(duration: dismissDuration)) {
                    presentation?.isVisible = false
                }
                NSAnimationContext.runAnimationGroup({ context in
                    context.duration = dismissDuration
                    context.timingFunction = CAMediaTimingFunction(name: dismissAlphaTiming)
                    panel.animator().alphaValue = 0
                }, completionHandler: {
                    MainActor.assumeIsolated { completion() }
                })
            }
        }
    }

    static func makeWindow(contentView: NSView, frame: CGRect) -> IslandPanel {
        let panel = IslandPanel(contentView: contentView, frame: frame, blocksClicksInTransparentAreas: true)
        panel.avoidsAppActivation = true
        panel.hasShadow = true
        return panel
    }
}
