import AppKit
import CoreGraphics
import Foundation
import ZislaCore

public struct ScrollEventDeltas: Equatable, Sendable {
    public var isContinuous: Bool
    public var verticalLine: Int32
    public var horizontalLine: Int32
    public var verticalPoint: Int64
    public var horizontalPoint: Int64
    public var verticalFixedPoint: Int64
    public var horizontalFixedPoint: Int64

    public init(
        isContinuous: Bool,
        verticalLine: Int32 = 0,
        horizontalLine: Int32 = 0,
        verticalPoint: Int64 = 0,
        horizontalPoint: Int64 = 0,
        verticalFixedPoint: Int64 = 0,
        horizontalFixedPoint: Int64 = 0
    ) {
        self.isContinuous = isContinuous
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

    public func axesToReverse(isContinuous: Bool) -> (vertical: Bool, horizontal: Bool) {
        if isContinuous {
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
        let axes = configuration.axesToReverse(isContinuous: deltas.isContinuous)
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
    public var inputMonitoring: Bool

    public init(accessibility: Bool, inputMonitoring: Bool) {
        self.accessibility = accessibility
        self.inputMonitoring = inputMonitoring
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

        public init(
            currentPermissions: @escaping () -> ScrollReverserPermissions,
            createEventTap: @escaping (CGEventMask, UnsafeMutableRawPointer) -> CFMachPort?,
            createRunLoopSource: @escaping (CFMachPort) -> CFRunLoopSource?,
            addRunLoopSource: @escaping (CFRunLoopSource) -> Void,
            removeRunLoopSource: @escaping (CFRunLoopSource) -> Void,
            enableTap: @escaping (CFMachPort, Bool) -> Void,
            invalidatePort: @escaping (CFMachPort) -> Void,
            frontmostBundleIdentifier: @escaping () -> String?
        ) {
            self.currentPermissions = currentPermissions
            self.createEventTap = createEventTap
            self.createRunLoopSource = createRunLoopSource
            self.addRunLoopSource = addRunLoopSource
            self.removeRunLoopSource = removeRunLoopSource
            self.enableTap = enableTap
            self.invalidatePort = invalidatePort
            self.frontmostBundleIdentifier = frontmostBundleIdentifier
        }

        public static var live: Backend {
            Backend(
                currentPermissions: {
                    ScrollReverserPermissions(
                        accessibility: AccessibilityPermission.isTrusted,
                        inputMonitoring: GlobalHotkeyManager.hasInputMonitoringAccess
                    )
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
                }
            )
        }
    }

    public private(set) var configuration: ScrollReverserConfiguration
    public private(set) var status: Status = .stopped
    private let backend: Backend
    private var eventTap: CFMachPort?
    private var eventTapRunLoopSource: CFRunLoopSource?

    public init(
        configuration: ScrollReverserConfiguration = ScrollReverserConfiguration(),
        backend: Backend = .live
    ) {
        self.configuration = configuration
        self.backend = backend
    }

    deinit {
        stop()
    }

    public var isRunning: Bool {
        status == .running && eventTap != nil
    }

    public func currentPermissions() -> ScrollReverserPermissions {
        backend.currentPermissions()
    }

    public func updateConfiguration(_ configuration: ScrollReverserConfiguration) {
        self.configuration = configuration
    }

    @discardableResult
    public func start(configuration: ScrollReverserConfiguration? = nil) -> Status {
        if let configuration {
            self.configuration = configuration
        }
        guard backend.currentPermissions().accessibility else {
            stop()
            status = .permissionRequired
            return status
        }
        if isRunning {
            return .running
        }

        let mask = CGEventMask(1) << CGEventType.scrollWheel.rawValue
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let port = backend.createEventTap(mask, selfPtr) else {
            status = .failed
            return status
        }
        guard let source = backend.createRunLoopSource(port) else {
            backend.invalidatePort(port)
            status = .failed
            return status
        }

        eventTap = port
        eventTapRunLoopSource = source
        backend.addRunLoopSource(source)
        backend.enableTap(port, true)
        status = .running
        return status
    }

    public func stop() {
        if let eventTap {
            backend.enableTap(eventTap, false)
        }
        if let eventTapRunLoopSource {
            backend.removeRunLoopSource(eventTapRunLoopSource)
            self.eventTapRunLoopSource = nil
        }
        if let eventTap {
            // Invalidate the Mach port after detaching the run-loop source to break their retain
            // cycle and release the kernel receive right immediately.
            backend.invalidatePort(eventTap)
            self.eventTap = nil
        }
        status = .stopped
    }

    func handleTapEvent(type: CGEventType, deltas: ScrollEventDeltas) -> ScrollEventDeltas? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                backend.enableTap(eventTap, true)
            }
            return nil
        }
        guard type == .scrollWheel else { return nil }
        return ScrollReverserTransform.transform(
            deltas,
            configuration: configuration,
            frontmostBundleIdentifier: backend.frontmostBundleIdentifier()
        )
    }

    fileprivate func handleLiveEvent(type: CGEventType, event: CGEvent) {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            _ = handleTapEvent(type: type, deltas: ScrollEventDeltas(isContinuous: false))
            return
        }
        guard type == .scrollWheel else { return }
        let deltas = ScrollEventDeltas(event: event)
        guard let transformed = handleTapEvent(type: type, deltas: deltas) else { return }
        let axes = configuration.axesToReverse(isContinuous: deltas.isContinuous)
        ScrollReverserTransform.apply(transformed, to: event, axes: axes)
    }
}

private func scrollReverserEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userInfo: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userInfo else { return Unmanaged.passUnretained(event) }
    let service = Unmanaged<ScrollReverserService>.fromOpaque(userInfo).takeUnretainedValue()
    service.handleLiveEvent(type: type, event: event)
    return Unmanaged.passUnretained(event)
}
