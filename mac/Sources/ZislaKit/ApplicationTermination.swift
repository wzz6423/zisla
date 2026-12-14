import AppKit
import Foundation

public final class ZislaApplication: NSApplication {
    private var originalIcon: NSImage?

    public override var applicationIconImage: NSImage! {
        get { originalIcon ?? super.applicationIconImage }
        set {
            originalIcon = newValue
            super.applicationIconImage = Self.systemIcon(from: newValue)
        }
    }

    // AppKit retains a flattened Retina raster. Keep the multi-resolution source for in-app views.
    static func systemIcon(from image: NSImage?) -> NSImage? {
        let copy = image?.copy() as? NSImage
        copy?.size = NSSize(width: 128, height: 128)
        return copy
    }

    public override func terminate(_ sender: Any?) {
        ApplicationTermination.request { super.terminate(nil) }
    }
}

@MainActor
public enum ApplicationTermination {
    private static var isRequestInFlight = false
    private static var isWaitingForReply = false

    public static func request() {
        NSApp.terminate(nil)
    }

    fileprivate static func request(_ terminate: @escaping @MainActor () -> Void) {
        guard !isRequestInFlight else { return }
        isRequestInFlight = true
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                terminate()
                if !isWaitingForReply { isRequestInFlight = false }
            }
        }
    }

    public static func receivedTerminationReply(_ reply: NSApplication.TerminateReply) {
        isWaitingForReply = reply == .terminateLater
        if !isWaitingForReply { isRequestInFlight = false }
    }

    public static func reply(toApplicationShouldTerminate application: NSApplication, shouldTerminate: Bool) {
        application.reply(toApplicationShouldTerminate: shouldTerminate)
        isWaitingForReply = false
        isRequestInFlight = false
    }
}
