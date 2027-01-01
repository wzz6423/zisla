import ApplicationServices
import AppKit
import Foundation

// ---------------------------------------------------------------------------
// Privacy: password fields and spoken secrets
//
// Secure fields never contribute their value to the tree, the model prompt,
// or the action log. Speech aimed at a password field is replaced with a
// fixed redaction before anything is stored or shown.
// ---------------------------------------------------------------------------

public let SECURE_TEXT_ROLE = "AXSecureTextField"
public let PASSWORD_REDACTION = "(said into a password field, not logged)"

/// True when the role or subrole names a password field.
public func isSecureField(role: String, subrole: String?) -> Bool {
    if role == SECURE_TEXT_ROLE { return true }
    if subrole == SECURE_TEXT_ROLE { return true }
    return false
}

/// The focused control of the frontmost app, when Accessibility can read it.
public struct FocusedField: Sendable, Equatable {
    public var role: String
    public var subrole: String?
    public var label: String
    public var secure: Bool
    /// Part of a web page, in a browser or an app built like one.
    public var inPage: Bool

    public init(role: String, subrole: String? = nil, label: String = "", secure: Bool = false, inPage: Bool = false) {
        self.inPage = inPage
        self.role = role
        self.subrole = subrole
        self.label = label
        self.secure = secure
    }

    public var isTextInput: Bool {
        role == "AXTextField" || role == "AXTextArea" || role == "AXComboBox"
            || subrole == "AXSearchField" || secure
    }

    public var isSearchOrAddress: Bool {
        if subrole == "AXSearchField" { return true }
        let named = Set(words(label))
        if !named.isDisjoint(with: ["search", "find"]) { return true }
        // The address bar is the browser's own. "Email address" and
        // "Location" on a page are fields of a form.
        return !inPage && !named.contains("email") && !named.isDisjoint(with: ["address", "url", "location"])
    }
}

private let focusedFieldLock = NSLock()

/// Read the focused UI element of `pid`, or of the frontmost app.
public func focusedField(pid: pid_t? = nil) -> FocusedField? {
    focusedFieldLock.lock()
    defer { focusedFieldLock.unlock() }
    guard AXIsProcessTrusted() else { return nil }
    let app: AXUIElement
    if let pid {
        app = AXUIElementCreateApplication(pid)
    } else if let front = NSWorkspace.shared.frontmostApplication {
        app = AXUIElementCreateApplication(front.processIdentifier)
    } else {
        return nil
    }
    var focused: CFTypeRef?
    guard AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
        let focused, CFGetTypeID(focused) == AXUIElementGetTypeID()
    else { return nil }
    let element = unsafeDowncast(focused, to: AXUIElement.self)
    let role = axString(element, kAXRoleAttribute as String) ?? ""
    let subrole = axString(element, kAXSubroleAttribute as String)
    let label = axString(element, kAXTitleAttribute as String)
        ?? axString(element, kAXDescriptionAttribute as String)
        ?? axString(element, kAXPlaceholderValueAttribute as String)
        ?? ""
    return FocusedField(
        role: role, subrole: subrole, label: label,
        secure: isSecureField(role: role, subrole: subrole), inPage: isInPage(element)
    )
}

/// The same for a field of a walked window, as if it had the focus.
func field(of element: Element) -> FocusedField {
    let subrole = element.ref.flatMap { axString($0.element, kAXSubroleAttribute as String) }
    return FocusedField(
        role: element.role, subrole: subrole, label: element.label,
        secure: isSecureField(role: element.role, subrole: subrole),
        inPage: element.ref.map { isInPage($0.element) } ?? false
    )
}

/// True for a password field. Safari and Mac apps say it with the role, Chrome
/// only with the subrole.
public func isSecret(_ element: Element) -> Bool {
    element.role == SECURE_TEXT_ROLE || field(of: element).secure
}

/// True when `element` lives inside an `AXWebArea` (a browser page or an
/// embedded web view such as Electron or WKWebView).
public func isInWebArea(_ element: Element) -> Bool {
    element.ref.map { isInPage($0.element) } ?? false
}

/// True when a web area is among the elements around this one.
private func isInPage(_ element: AXUIElement) -> Bool {
    var current = element
    for _ in 0..<60 {
        let role = axString(current, kAXRoleAttribute as String)
        if role == "AXWebArea" { return true }
        if role == "AXWindow" || role == "AXApplication" { return false }
        var parent: CFTypeRef?
        guard AXUIElementCopyAttributeValue(current, kAXParentAttribute as CFString, &parent) == .success,
            let parent, CFGetTypeID(parent) == AXUIElementGetTypeID()
        else { return false }
        current = unsafeDowncast(parent, to: AXUIElement.self)
    }
    return false
}

/// True when the current focus is a password field.
public func focusedFieldIsSecure(pid: pid_t? = nil) -> Bool {
    focusedField(pid: pid)?.secure == true
}

/// Replace a transcript with the redaction when it was spoken into a password
/// field. Typed requests are left alone: the user chose to type them.
public func redactIfSecureSpeech(_ text: String, spoken: Bool, pid: pid_t? = nil) -> String {
    guard spoken, focusedFieldIsSecure(pid: pid) else { return text }
    return PASSWORD_REDACTION
}

private func axString(_ element: AXUIElement, _ attribute: String) -> String? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success,
        let value, CFGetTypeID(value) == CFStringGetTypeID()
    else { return nil }
    return (value as! CFString) as String
}
