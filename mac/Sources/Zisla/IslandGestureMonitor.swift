import AppKit
import ZislaCore
import ZislaKit

struct IslandGestureHitContext: Equatable {
    let target: IslandGestureTarget
    let dismissalIDs: [String]
    let dismissesAppTransientMessage: Bool
    let dismissesSystemAVHUD: Bool
    let pointerLocation: CGPoint

    init(
        target: IslandGestureTarget,
        dismissalIDs: [String],
        dismissesAppTransientMessage: Bool,
        dismissesSystemAVHUD: Bool = false,
        pointerLocation: CGPoint
    ) {
        self.target = target
        self.dismissalIDs = dismissalIDs
        self.dismissesAppTransientMessage = dismissesAppTransientMessage
        self.dismissesSystemAVHUD = dismissesSystemAVHUD
        self.pointerLocation = pointerLocation
    }

    static func collapsedTransientMessageFrame(for layout: ScreenOverlayLayout) -> CGRect {
        let frame = layout.collapsedFrame
        if layout.style == .pill && layout.placementMode == .custom {
            return frame
        }
        let extra = VoiceRecordingIslandGeometry.transcriptRowHeight
        if layout.edge.isVertical {
            let x = layout.edge == .right ? frame.minX - extra : frame.minX
            return CGRect(x: x, y: frame.minY, width: frame.width + extra, height: frame.height)
        }
        let width = max(frame.width, ScreenLayoutConfiguration.quickActionRowWidth)
        let y = layout.edge == .bottom ? frame.minY : frame.minY - extra
        return CGRect(x: frame.midX - width / 2, y: y, width: width, height: frame.height + extra)
    }

    static func collapsedTransientMessageContext(
        at point: CGPoint,
        activeLayout: ScreenOverlayLayout?,
        hasTransientMessage: Bool,
        isIslandVisible: Bool
    ) -> Self? {
        guard hasTransientMessage,
              !isIslandVisible,
              let activeLayout,
              collapsedTransientMessageFrame(for: activeLayout).contains(point)
        else { return nil }
        return Self(
            target: IslandGestureTarget(
                zone: .collapsed,
                hasDismissibleNotice: true
            ),
            dismissalIDs: [],
            dismissesAppTransientMessage: true,
            pointerLocation: point
        )
    }

    static func expandedContext(
        locationInWindow: CGPoint,
        contentSize: CGSize,
        headerHeight: CGFloat,
        canScrollVertically: Bool,
        canScrollHorizontally: Bool,
        isInteractiveControl: Bool,
        pointerLocation: CGPoint
    ) -> Self {
        let topDownY = contentSize.height - locationInWindow.y
        let zone: IslandGestureZone = topDownY <= headerHeight ? .expandedHeader : .expandedBody
        return Self(
            target: IslandGestureTarget(
                zone: zone,
                canScrollVertically: canScrollVertically,
                canScrollHorizontally: canScrollHorizontally,
                isInteractiveControl: isInteractiveControl
            ),
            dismissalIDs: [],
            dismissesAppTransientMessage: false,
            pointerLocation: pointerLocation
        )
    }
}

@MainActor
final class IslandGestureMonitor {
    var settingsProvider: () -> FeatureSettings
    var isRightToLeftProvider: () -> Bool
    var canHandleGesture: () -> Bool
    var expandedWindowProvider: () -> NSWindow?
    var expandedHeaderHeightProvider: () -> CGFloat
    var isExpandedProvider: () -> Bool
    var compactWindowProvider: (NSWindow) -> Bool
    var collapsedContextProvider: (CGPoint) -> IslandGestureHitContext?
    var onAction: (IslandGestureAction, IslandGestureHitContext) -> Void
    var pressedMouseButtonsProvider: () -> Int = { NSEvent.pressedMouseButtons }
    var mouseLocationProvider: () -> CGPoint = { NSEvent.mouseLocation }
    var eventWindowProvider: (NSEvent) -> NSWindow? = { $0.window }

    private var recognizer = IslandGestureRecognizer()
    private nonisolated(unsafe) var localMonitor: Any?
    private nonisolated(unsafe) var globalMonitor: Any?

    var isRunning: Bool {
        localMonitor != nil || globalMonitor != nil
    }

    init(
        settingsProvider: @escaping () -> FeatureSettings,
        isRightToLeftProvider: @escaping () -> Bool,
        canHandleGesture: @escaping () -> Bool,
        expandedWindowProvider: @escaping () -> NSWindow?,
        expandedHeaderHeightProvider: @escaping () -> CGFloat,
        isExpandedProvider: @escaping () -> Bool,
        compactWindowProvider: @escaping (NSWindow) -> Bool,
        collapsedContextProvider: @escaping (CGPoint) -> IslandGestureHitContext?,
        onAction: @escaping (IslandGestureAction, IslandGestureHitContext) -> Void
    ) {
        self.settingsProvider = settingsProvider
        self.isRightToLeftProvider = isRightToLeftProvider
        self.canHandleGesture = canHandleGesture
        self.expandedWindowProvider = expandedWindowProvider
        self.expandedHeaderHeightProvider = expandedHeaderHeightProvider
        self.isExpandedProvider = isExpandedProvider
        self.compactWindowProvider = compactWindowProvider
        self.collapsedContextProvider = collapsedContextProvider
        self.onAction = onAction
    }

    func setEnabled(_ enabled: Bool) {
        if enabled {
            start()
        } else {
            stop()
        }
    }

    func start() {
        guard !isRunning else { return }
        recognizer.reset()
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            let consumed = MainActor.assumeIsolated {
                self?.handleLocal(event) ?? false
            }
            return consumed ? nil : event
        }
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            MainActor.assumeIsolated {
                self?.handleGlobal(event)
            }
        }
    }

    func stop() {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        localMonitor = nil
        globalMonitor = nil
        recognizer.reset()
    }

    deinit {
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
    }

    static func scrollPhase(from phase: NSEvent.Phase) -> IslandScrollPhase {
        if phase.contains(.cancelled) { return .cancelled }
        if phase.contains(.ended) { return .ended }
        if phase.contains(.began) { return .began }
        if phase.contains(.changed) { return .changed }
        return .none
    }

    /// Returns `true` when the event triggered an island gesture and should be consumed.
    func handleLocal(_ event: NSEvent) -> Bool {
        guard event.type == .scrollWheel else { return false }
        guard event.momentumPhase.isEmpty else { return false }
        let phase = Self.scrollPhase(from: event.phase)
        guard phase != .none else { return false }
        if phase == .ended || phase == .cancelled {
            _ = recognizer.consume(
                deltaX: 0,
                deltaY: 0,
                phase: phase,
                isMomentum: false,
                timestamp: event.timestamp
            )
            return false
        }
        guard canHandleGesture(),
              pressedMouseButtonsProvider() == 0
        else { return false }

        let context: IslandGestureHitContext?
        let eventWindow = eventWindowProvider(event)
        if isExpandedProvider() {
            guard let window = eventWindow, window === expandedWindowProvider() else { return false }
            context = expandedContext(in: window, locationInWindow: event.locationInWindow)
        } else if let window = eventWindow,
                  compactWindowProvider(window) || window === expandedWindowProvider() {
            let screenPoint = window.convertPoint(toScreen: event.locationInWindow)
            context = collapsedContextProvider(screenPoint)
        } else {
            // Collapsed notices/HUD panels ignore mouse events, so while Zisla is active
            // scroll events land on another app window (e.g. Settings) or nil.
            context = collapsedContextProvider(mouseLocationProvider())
        }

        return process(event, context: context)
    }

    func handleGlobal(_ event: NSEvent) {
        guard event.type == .scrollWheel else { return }
        guard event.momentumPhase.isEmpty else { return }
        let phase = Self.scrollPhase(from: event.phase)
        guard phase != .none else { return }
        if phase == .ended || phase == .cancelled {
            _ = recognizer.consume(
                deltaX: 0,
                deltaY: 0,
                phase: phase,
                isMomentum: false,
                timestamp: event.timestamp
            )
            return
        }
        guard canHandleGesture(),
              pressedMouseButtonsProvider() == 0,
              !isExpandedProvider()
        else { return }

        let context = collapsedContextProvider(mouseLocationProvider())
        _ = process(event, context: context)
    }

    private func process(_ event: NSEvent, context: IslandGestureHitContext?) -> Bool {
        let phase = Self.scrollPhase(from: event.phase)
        let isMomentum = !event.momentumPhase.isEmpty
        guard let context else {
            if phase == .ended || phase == .cancelled {
                _ = recognizer.consume(
                    deltaX: 0,
                    deltaY: 0,
                    phase: phase,
                    isMomentum: isMomentum,
                    timestamp: event.timestamp
                )
            }
            return false
        }

        guard let direction = recognizer.consume(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            phase: phase,
            isMomentum: isMomentum,
            isDirectionInvertedFromDevice: event.isDirectionInvertedFromDevice,
            isRightToLeft: isRightToLeftProvider(),
            timestamp: event.timestamp
        ) else { return false }

        guard let action = IslandGestureRouter.resolve(
            direction: direction,
            target: context.target,
            settings: settingsProvider()
        ) else { return false }

        onAction(action, context)
        return true
    }

    private func expandedContext(in window: NSWindow, locationInWindow: CGPoint) -> IslandGestureHitContext? {
        guard let contentView = window.contentView else { return nil }
        let hitPoint = contentView.convert(locationInWindow, from: nil)
        guard contentView.bounds.contains(hitPoint) else { return nil }

        let hitView = contentView.hitTest(hitPoint)
        var isInteractiveControl = false
        var canScrollVertically = false
        var canScrollHorizontally = false

        var cursor = hitView
        while let view = cursor {
            if view is NSSlider || view is MechanicalTimerDialView || view is MechanicalRotaryKnobView {
                isInteractiveControl = true
                break
            }
            if let scrollView = view as? NSScrollView, let documentView = scrollView.documentView {
                let visible = scrollView.contentView.bounds.size
                let document = documentView.bounds.size
                if document.height > visible.height + 1 { canScrollVertically = true }
                if document.width > visible.width + 1 { canScrollHorizontally = true }
            }
            cursor = view.superview
        }

        return IslandGestureHitContext.expandedContext(
            locationInWindow: hitPoint,
            contentSize: contentView.bounds.size,
            headerHeight: expandedHeaderHeightProvider(),
            canScrollVertically: canScrollVertically,
            canScrollHorizontally: canScrollHorizontally,
            isInteractiveControl: isInteractiveControl,
            pointerLocation: window.convertPoint(toScreen: locationInWindow)
        )
    }
}
