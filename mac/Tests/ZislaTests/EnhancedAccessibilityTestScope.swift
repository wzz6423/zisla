import AppKit

@MainActor
enum EnhancedAccessibilityTestScope {
    private static let key = "accessibilityEnhancedUserInterface"
    // Async rendering tests can overlap while sharing this process-wide AX state.
    private static var activeScopes = 0
    private static var previousValue: Bool?

    static func acquire() -> @MainActor () -> Void {
        _ = NSApplication.shared
        if activeScopes == 0 {
            previousValue = NSApp.value(forKey: key) as? Bool
            NSApp.setValue(true, forKey: key)
        }
        activeScopes += 1
        return {
            activeScopes -= 1
            if activeScopes == 0 {
                NSApp.setValue(previousValue ?? false, forKey: key)
                previousValue = nil
            }
        }
    }
}
