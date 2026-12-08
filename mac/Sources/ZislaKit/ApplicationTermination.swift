import AppKit
import Foundation

public final class ZislaApplication: NSApplication {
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
