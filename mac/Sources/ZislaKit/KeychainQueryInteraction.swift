import CoreFoundation
import Darwin
import LocalAuthentication
import Security

public enum KeychainQueryInteraction {
    public static func disallow() -> [String: Any]? {
        disallow(legacyPolicy: legacyPolicy)
    }

    static func disallow(legacyPolicy: CFString?) -> [String: Any]? {
        guard let legacyPolicy else { return nil }
        let context = LAContext()
        context.interactionNotAllowed = true
        return [
            kSecUseAuthenticationContext as String: context,
            kSecUseAuthenticationUI as String: legacyPolicy,
        ]
    }

    // A file-based Keychain ACL can ignore LAContext's interaction restriction.
    static var legacyPolicy: CFString? {
        symbol("kSecUseAuthenticationUIFail")?.assumingMemoryBound(to: CFString?.self).pointee
    }

    static func symbol(_ name: String) -> UnsafeMutableRawPointer? {
        securityFramework.flatMap { dlsym($0, name) }
    }

    private nonisolated(unsafe) static let securityFramework = dlopen(
        "/System/Library/Frameworks/Security.framework/Security", RTLD_NOW | RTLD_LOCAL
    )
}
