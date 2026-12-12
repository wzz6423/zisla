import AppKit
import CoreGraphics

@MainActor
public final class UserActivityObserver {
    public static let shared = UserActivityObserver { callback in
        let pointerMask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDown, .rightMouseDown, .otherMouseDown,
                                                  .leftMouseDragged, .rightMouseDragged, .otherMouseDragged,
                                                  .scrollWheel]
        let globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: pointerMask) { _ in
            MainActor.assumeIsolated { callback() }
        }
        let localMonitor = NSEvent.addLocalMonitorForEvents(matching: pointerMask.union([.keyDown, .flagsChanged])) { event in
            MainActor.assumeIsolated { callback() }
            return event
        }
        return {
            if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
            if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        }
    }

    private var callbacks: [UUID: @MainActor @Sendable () -> Void] = [:]
    private let startMonitoring: (@escaping @MainActor @Sendable () -> Void) -> () -> Void
    private var cancelMonitoring: (() -> Void)?
    private var monitoringID: UUID?

    init(startMonitoring: @escaping (@escaping @MainActor @Sendable () -> Void) -> () -> Void) {
        self.startMonitoring = startMonitoring
    }

    public func observe(_ callback: @escaping @MainActor @Sendable () -> Void) -> () -> Void {
        let id = UUID()
        callbacks[id] = callback
        if callbacks.count == 1 {
            let id = UUID()
            monitoringID = id
            cancelMonitoring = startMonitoring { [weak self] in
                guard let self, self.monitoringID == id else { return }
                for callback in Array(self.callbacks.values) { callback() }
            }
        }
        return { [weak self] in
            guard let self else { return }
            self.callbacks[id] = nil
            if self.callbacks.isEmpty {
                self.monitoringID = nil
                self.cancelMonitoring?()
                self.cancelMonitoring = nil
            }
        }
    }

    public static func idleSeconds() -> TimeInterval {
        CGEventSource.secondsSinceLastEventType(.combinedSessionState,
                                                eventType: CGEventType(rawValue: UInt32.max)!)
    }

    isolated deinit {
        cancelMonitoring?()
    }
}
