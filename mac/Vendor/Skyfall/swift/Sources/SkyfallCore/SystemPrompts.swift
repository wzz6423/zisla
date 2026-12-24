import AppKit
import Carbon.HIToolbox
import Foundation

// ---------------------------------------------------------------------------
// System prompts: passwords and permissions are the person's to give
//
// macOS shows these from processes of its own, over the app a request is
// about. Skyfall neither clicks nor types while one is on screen.
// ---------------------------------------------------------------------------

public enum SystemPrompts {
    /// Password, permission, Gatekeeper and log-out prompts.
    static let owners: Set<String> = [
        "com.apple.securityagent", "com.apple.tcc.authorizationpromptservice", "com.apple.usernotificationcenter",
        "com.apple.coreservices.uiagent", "com.apple.localauthentication.uiagent",
        "com.apple.accessibility.universalaccessauthwarn", "com.apple.loginwindow",
    ]
    /// The same by process name: one that runs as another user has no
    /// bundle id to read.
    static let names: Set<String> = [
        "securityagent", "authorizationpromptservice", "usernotificationcenter", "coreservicesuiagent",
        "coreautha", "universalaccessauthwarn", "loginwindow",
    ]

    static func isPrompt(bundleId: String?, name: String?, width: Double, height: Double, alpha: Double) -> Bool {
        width >= 100 && height >= 60 && alpha > 0 && owns(bundleId: bundleId, name: name)
    }

    /// True for a process whose windows are such prompts.
    public static func owns(bundleId: String?, name: String?) -> Bool {
        bundleId.map { owners.contains($0.lowercased()) } == true
            || name.map { names.contains($0.lowercased()) } == true
    }

    /// True while a password or permission prompt of macOS is on screen.
    public static func isShowing() -> Bool {
        let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return windows.contains { window in
            let bounds = window[kCGWindowBounds as String] as? [String: Double] ?? [:]
            let pid = window[kCGWindowOwnerPID as String] as? pid_t ?? 0
            return isPrompt(
                bundleId: NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
                name: window[kCGWindowOwnerName as String] as? String,
                width: bounds["Width"] ?? 0, height: bounds["Height"] ?? 0,
                alpha: window[kCGWindowAlpha as String] as? Double ?? 1
            )
        }
    }

    /// True when `pid` has keyboard input protected: it is reading a password,
    /// even in a field that does not say so. Another app may leave this on
    /// for hours, which says nothing about the one being typed into.
    public static func protectsTyping(in pid: pid_t) -> Bool {
        guard IsSecureEventInputEnabled(),
            let session = CGSessionCopyCurrentDictionary() as? [String: Any],
            let owner = session["kCGSSessionSecureInputPID"] as? pid_t
        else { return false }
        return owner == pid
    }
}
