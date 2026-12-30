import AppKit
import CoreGraphics
import Foundation
import ZislaCore

public struct ScrollEventDeltas: Equatable, Sendable {
    public var isContinuous: Bool
    public var scrollPhase: Int64
    public var momentumPhase: Int64
    public var verticalLine: Int32
    public var horizontalLine: Int32
    public var verticalPoint: Int64
    public var horizontalPoint: Int64
    public var verticalFixedPoint: Int64
    public var horizontalFixedPoint: Int64

    /// True only for continuous events with an active or momentum phase; smooth-scrolling mice emit
    /// continuous events with both phases set to zero.
    public var isTrackpadScroll: Bool {
        isContinuous && (scrollPhase != 0 || momentumPhase != 0)
    }

    public init(
        isContinuous: Bool,
        scrollPhase: Int64 = 0,
        momentumPhase: Int64 = 0,
        verticalLine: Int32 = 0,
        horizontalLine: Int32 = 0,
        verticalPoint: Int64 = 0,
        horizontalPoint: Int64 = 0,
        verticalFixedPoint: Int64 = 0,
        horizontalFixedPoint: Int64 = 0
    ) {
        self.isContinuous = isContinuous
        self.scrollPhase = scrollPhase
        self.momentumPhase = momentumPhase
        self.verticalLine = verticalLine
        self.horizontalLine = horizontalLine
        self.verticalPoint = verticalPoint
        self.horizontalPoint = horizontalPoint
        self.verticalFixedPoint = verticalFixedPoint
        self.horizontalFixedPoint = horizontalFixedPoint
    }

    public init(event: CGEvent) {
        self.init(
            isContinuous: event.getIntegerValueField(.scrollWheelEventIsContinuous) != 0,
            scrollPhase: event.getIntegerValueField(.scrollWheelEventScrollPhase),
            momentumPhase: event.getIntegerValueField(.scrollWheelEventMomentumPhase),
            verticalLine: Int32(clamping: event.getIntegerValueField(.scrollWheelEventDeltaAxis1)),
            horizontalLine: Int32(clamping: event.getIntegerValueField(.scrollWheelEventDeltaAxis2)),
            verticalPoint: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis1),
            horizontalPoint: event.getIntegerValueField(.scrollWheelEventPointDeltaAxis2),
            verticalFixedPoint: event.getIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1),
            horizontalFixedPoint: event.getIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2)
        )
    }
}

public struct ScrollReverserConfiguration: Equatable, Sendable {
    public var reverseMouseVertical: Bool
    public var reverseMouseHorizontal: Bool
    public var reverseTrackpadVertical: Bool
    public var reverseTrackpadHorizontal: Bool
    public var excludedBundleIDs: Set<String>

    public init(
        reverseMouseVertical: Bool = true,
        reverseMouseHorizontal: Bool = false,
        reverseTrackpadVertical: Bool = false,
        reverseTrackpadHorizontal: Bool = false,
        excludedBundleIDs: [String] = []
    ) {
        self.reverseMouseVertical = reverseMouseVertical
        self.reverseMouseHorizontal = reverseMouseHorizontal
        self.reverseTrackpadVertical = reverseTrackpadVertical
        self.reverseTrackpadHorizontal = reverseTrackpadHorizontal
        self.excludedBundleIDs = Set(FeatureSettings.normalizedScrollReverserBundleIDs(excludedBundleIDs))
    }

    public init(settings: FeatureSettings) {
        self.init(
            reverseMouseVertical: settings.scrollReverserReverseMouseVertical,
            reverseMouseHorizontal: settings.scrollReverserReverseMouseHorizontal,
            reverseTrackpadVertical: settings.scrollReverserReverseTrackpadVertical,
            reverseTrackpadHorizontal: settings.scrollReverserReverseTrackpadHorizontal,
            excludedBundleIDs: settings.scrollReverserExcludedBundleIDs
        )
    }

    public func isExcluded(bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier else { return false }
        let normalized = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return !normalized.isEmpty && excludedBundleIDs.contains(normalized)
    }

    public func axesToReverse(for deltas: ScrollEventDeltas) -> (vertical: Bool, horizontal: Bool) {
        if deltas.isTrackpadScroll {
            (reverseTrackpadVertical, reverseTrackpadHorizontal)
        } else {
            (reverseMouseVertical, reverseMouseHorizontal)
        }
    }
}

public enum ScrollReverserTransform {
    public static func negate(_ value: Int64) -> Int64 {
        value == .min ? .max : -value
    }

    public static func negate(_ value: Int32) -> Int32 {
        value == .min ? .max : -value
    }

    /// Returns updated deltas when at least one axis should be reversed, or `nil` to leave the event untouched.
    public static func transform(
        _ deltas: ScrollEventDeltas,
        configuration: ScrollReverserConfiguration,
        frontmostBundleIdentifier: String?
    ) -> ScrollEventDeltas? {
        guard !configuration.isExcluded(bundleIdentifier: frontmostBundleIdentifier) else { return nil }
        let axes = configuration.axesToReverse(for: deltas)
        guard axes.vertical || axes.horizontal else { return nil }

        var updated = deltas
        if axes.vertical {
            updated.verticalLine = negate(deltas.verticalLine)
            updated.verticalPoint = negate(deltas.verticalPoint)
            updated.verticalFixedPoint = negate(deltas.verticalFixedPoint)
        }
        if axes.horizontal {
            updated.horizontalLine = negate(deltas.horizontalLine)
            updated.horizontalPoint = negate(deltas.horizontalPoint)
            updated.horizontalFixedPoint = negate(deltas.horizontalFixedPoint)
        }
        return updated
    }

    /// Writes line deltas before point and fixed-point deltas because CoreGraphics can recompute
    /// derived scroll fields when the line delta is updated afterwards.
    public static func apply(
        _ deltas: ScrollEventDeltas,
        to event: CGEvent,
        axes: (vertical: Bool, horizontal: Bool)
    ) {
        if axes.vertical {
            event.setIntegerValueField(.scrollWheelEventDeltaAxis1, value: Int64(deltas.verticalLine))
        }
        if axes.horizontal {
            event.setIntegerValueField(.scrollWheelEventDeltaAxis2, value: Int64(deltas.horizontalLine))
        }
        if axes.vertical {
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis1, value: deltas.verticalPoint)
        }
        if axes.horizontal {
            event.setIntegerValueField(.scrollWheelEventPointDeltaAxis2, value: deltas.horizontalPoint)
        }
        if axes.vertical {
            event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis1, value: deltas.verticalFixedPoint)
        }
        if axes.horizontal {
            event.setIntegerValueField(.scrollWheelEventFixedPtDeltaAxis2, value: deltas.horizontalFixedPoint)
        }
    }
}

public struct ScrollReverserPermissions: Equatable, Sendable {
    public var accessibility: Bool

    public init(accessibility: Bool) {
        self.accessibility = accessibility
    }
}

/// Manages a main-RunLoop `CGEventTap` that reverses scroll wheel deltas according to the active configuration.
public final class ScrollReverserService: @unchecked Sendable {
    public enum Status: Equatable, Sendable {
        case stopped
        case running
        case permissionRequired
        case failed
    }

    public struct Backend {
        public var currentPermissions: () -> ScrollReverserPermissions
        public var createEventTap: (CGEventMask, UnsafeMutableRawPointer) -> CFMachPort?
        public var createRunLoopSource: (CFMachPort) -> CFRunLoopSource?
        public var addRunLoopSource: (CFRunLoopSource) -> Void
        public var removeRunLoopSource: (CFRunLoopSource) -> Void
        public var enableTap: (CFMachPort, Bool) -> Void
        public var invalidatePort: (CFMachPort) -> Void
        public var frontmostBundleIdentifier: () -> String?
        public var observeActiveApplication: (@escaping @Sendable (String?) -> Void) -> Any?
        public var removeObserver: (Any) -> Void

        public init(
            currentPermissions: @escaping () -> ScrollReverserPermissions,
            createEventTap: @escaping (CGEventMask, UnsafeMutableRawPointer) -> CFMachPort?,
            createRunLoopSource: @escaping (CFMachPort) -> CFRunLoopSource?,
            addRunLoopSource: @escaping (CFRunLoopSource) -> Void,
            removeRunLoopSource: @escaping (CFRunLoopSource) -> Void,
            enableTap: @escaping (CFMachPort, Bool) -> Void,
            invalidatePort: @escaping (CFMachPort) -> Void,
            frontmostBundleIdentifier: @escaping () -> String?,
            observeActiveApplication: @escaping (@escaping @Sendable (String?) -> Void) -> Any? = { _ in nil },
            removeObserver: @escaping (Any) -> Void = { _ in }
        ) {
            self.currentPermissions = currentPermissions
            self.createEventTap = createEventTap
            self.createRunLoopSource = createRunLoopSource
            self.addRunLoopSource = addRunLoopSource
            self.removeRunLoopSource = removeRunLoopSource
            self.enableTap = enableTap
            self.invalidatePort = invalidatePort
            self.frontmostBundleIdentifier = frontmostBundleIdentifier
            self.observeActiveApplication = observeActiveApplication
            self.removeObserver = removeObserver
        }

        public static var live: Backend {
            Backend(
                currentPermissions: {
                    ScrollReverserPermissions(accessibility: AccessibilityPermission.isTrusted)
                },
                createEventTap: { eventMask, userInfo in
                    CGEvent.tapCreate(
                        tap: .cgSessionEventTap,
                        place: .headInsertEventTap,
                        options: .defaultTap,
                        eventsOfInterest: eventMask,
                        callback: scrollReverserEventTapCallback,
                        userInfo: userInfo
                    )
                },
                createRunLoopSource: { port in
                    CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
                },
                addRunLoopSource: { source in
                    CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
                },
                removeRunLoopSource: { source in
                    CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                },
                enableTap: { port, enabled in
                    CGEvent.tapEnable(tap: port, enable: enabled)
                },
                invalidatePort: { port in
                    CFMachPortInvalidate(port)
                },
                frontmostBundleIdentifier: {
                    NSWorkspace.shared.frontmostApplication?.bundleIdentifier
                },
                observeActiveApplication: { handler in
                    NSWorkspace.shared.notificationCenter.addObserver(
                        forName: NSWorkspace.didActivateApplicationNotification,
                        object: nil,
                        queue: nil
                    ) { notification in
                        let app = notification.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                        handler(app?.bundleIdentifier)
                    }
                },
                removeObserver: { observer in
                    NSWorkspace.shared.notificationCenter.removeObserver(observer)
                }
            )
        }
    }

    // Lock ordering: lifecycleLock -> stateLock. Hot-path callbacks only touch TapContext.lock and stateLock.
    private let lifecycleLock = NSLock()
    private let stateLock = NSLock()
    private let backend: Backend
    private var _configuration: ScrollReverserConfiguration
    private var _activeBundleIdentifier: String?
    private var _status: Status = .stopped
    private var _eventTap: CFMachPort?
    private var _eventTapRunLoopSource: CFRunLoopSource?
    private var _activationObserver: Any?
    private var _callbackContext: TapContext?

    public init(
        configuration: ScrollReverserConfiguration = ScrollReverserConfiguration(),
        backend: Backend = .live
    ) {
        _configuration = configuration
        self.backend = backend
    }

    deinit {
        stop()
    }

    public var configuration: ScrollReverserConfiguration {
        stateLock.withLock { _configuration }
    }

    public var status: Status {
        stateLock.withLock { _status }
    }

    public var isRunning: Bool {
        stateLock.withLock { _status == .running && _eventTap != nil }
    }

    public func currentPermissions() -> ScrollReverserPermissions {
        backend.currentPermissions()
    }

    public func updateConfiguration(_ configuration: ScrollReverserConfiguration) {
        stateLock.withLock { _configuration = configuration }
    }

    func updateActiveBundleIdentifier(_ bundleIdentifier: String?) {
        stateLock.withLock { _activeBundleIdentifier = bundleIdentifier }
    }

    @discardableResult
    public func start(configuration: ScrollReverserConfiguration? = nil) -> Status {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }

        if let configuration {
            stateLock.withLock { _configuration = configuration }
        }
        guard backend.currentPermissions().accessibility else {
            stopLocked()
            stateLock.withLock { _status = .permissionRequired }
            return .permissionRequired
        }
        if isRunning {
            return .running
        }

        let mask = CGEventMask(1) << CGEventType.scrollWheel.rawValue
        let context = TapContext(service: self)
        let retainedPtr = Unmanaged.passRetained(context).toOpaque()
        guard let port = backend.createEventTap(mask, retainedPtr) else {
            context.detach()
            Unmanaged<TapContext>.fromOpaque(retainedPtr).release()
            stateLock.withLock { _status = .failed }
            return .failed
        }
        guard let source = backend.createRunLoopSource(port) else {
            context.detach()
            backend.invalidatePort(port)
            Unmanaged<TapContext>.fromOpaque(retainedPtr).release()
            stateLock.withLock { _status = .failed }
            return .failed
        }

        // Seed before registering the observer so an immediate activation cannot be overwritten by a stale seed.
        let initialBundleID = backend.frontmostBundleIdentifier()
        stateLock.withLock { _activeBundleIdentifier = initialBundleID }
        let observer = backend.observeActiveApplication { [weak self] bundleID in
            self?.updateActiveBundleIdentifier(bundleID)
        }

        stateLock.withLock {
            _eventTap = port
            _eventTapRunLoopSource = source
            _activationObserver = observer
            _callbackContext = context
            _status = .running
        }
        backend.addRunLoopSource(source)
        backend.enableTap(port, true)
        return .running
    }

    public func stop() {
        lifecycleLock.lock()
        defer { lifecycleLock.unlock() }
        stopLocked()
    }

    private func stopLocked() {
        let resources = stateLock.withLock { () -> (port: CFMachPort?, source: CFRunLoopSource?, observer: Any?, context: TapContext?) in
            let current = (_eventTap, _eventTapRunLoopSource, _activationObserver, _callbackContext)
            _eventTap = nil
            _eventTapRunLoopSource = nil
            _activationObserver = nil
            _callbackContext = nil
            _activeBundleIdentifier = nil
            _status = .stopped
            return current
        }
        resources.context?.detach()
        if let observer = resources.observer {
            backend.removeObserver(observer)
        }
        if let port = resources.port {
            backend.enableTap(port, false)
        }
        if let source = resources.source {
            backend.removeRunLoopSource(source)
        }
        if let port = resources.port {
            // Invalidate the Mach port after detaching the run-loop source to break their retain
            // cycle and release the kernel receive right immediately.
            backend.invalidatePort(port)
        }
        if let context = resources.context {
            releaseContext(context)
        }
    }

    private func releaseContext(_ context: TapContext) {
        if Thread.isMainThread {
            Unmanaged.passUnretained(context).release()
        } else {
            // Defer release until the main run loop finishes any in-flight event tap callback.
            DispatchQueue.main.async {
                Unmanaged.passUnretained(context).release()
            }
        }
    }

    private func processScrollEvent(
        deltas: ScrollEventDeltas
    ) -> (deltas: ScrollEventDeltas, axes: (vertical: Bool, horizontal: Bool))? {
        let snapshot = stateLock.withLock { (_configuration, _activeBundleIdentifier) }
        guard let transformed = ScrollReverserTransform.transform(
            deltas,
            configuration: snapshot.0,
            frontmostBundleIdentifier: snapshot.1
        ) else { return nil }
        return (transformed, snapshot.0.axesToReverse(for: deltas))
    }

    func handleTapEvent(type: CGEventType, deltas: ScrollEventDeltas) -> ScrollEventDeltas? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            let port = stateLock.withLock { _eventTap }
            if let port {
                backend.enableTap(port, true)
            }
            return nil
        }
        guard type == .scrollWheel else { return nil }
        return processScrollEvent(deltas: deltas)?.deltas
    }

    fileprivate func handleLiveEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            _ = handleTapEvent(type: type, deltas: ScrollEventDeltas(isContinuous: false))
            return
        }
        guard type == .scrollWheel else { return }
        let deltas = ScrollEventDeltas(event: event)
        guard let result = processScrollEvent(deltas: deltas) else { return }
        ScrollReverserTransform.apply(result.deltas, to: event, axes: result.axes)
    }
}

private final class TapContext: @unchecked Sendable {
    private let lock = NSLock()
    private weak var _service: ScrollReverserService?

    init(service: ScrollReverserService) {
        _service = service
    }

    var service: ScrollReverserService? {
        lock.withLock { _service }
    }

    func detach() {
        lock.withLock { _service = nil }
    }
}

private func scrollReverserEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let context = Unmanaged<TapContext>.fromOpaque(userInfo).takeUnretainedValue()
    context.service?.handleLiveEvent(type: type, event: event)
    return Unmanaged.passUnretained(event)
}
