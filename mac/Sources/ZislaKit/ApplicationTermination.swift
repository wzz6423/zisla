import AppKit
import Foundation

@MainActor
public enum ApplicationTermination {
    private static var isRequestInFlight = false
    private static var isWaitingForReply = false

    public static func request() {
        guard !isRequestInFlight else { return }
        isRequestInFlight = true
        RunLoop.main.perform(inModes: [.common]) {
            MainActor.assumeIsolated {
                NSApp.terminate(nil)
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
