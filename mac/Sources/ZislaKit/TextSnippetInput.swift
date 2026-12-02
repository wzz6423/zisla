import AppKit
@preconcurrency import ApplicationServices
import Carbon.HIToolbox
import ZislaCore

@MainActor
struct TextSnippetEdit {
    let isCurrent: () -> Bool
    let selection: () -> NSRange?
    let read: (NSRange) -> String?
    let select: (NSRange) -> Bool
    let replaceSelection: (String) -> Bool

    func insert(_ text: String, at original: NSRange) -> Bool {
        guard original.length == 0, isCurrent(), selection() == original else { return false }
        return replaceSelection(text)
    }

    func expand(_ snippet: TextSnippet, startingAt position: Int) -> Bool {
        let token = ";\(snippet.shortCode) "
        let length = token.utf16.count
        guard isCurrent(), let caret = selection(), caret.length == 0, caret.location >= length else { return false }
        let range = NSRange(location: caret.location - length, length: length)
        // A listen-only tap can run on either side of the app inserting the leading semicolon.
        guard range.location == position || range.location + 1 == position else { return false }
        if range.location > 0 {
            let preceding = NSRange(location: range.location - 1, length: 1)
            guard let boundary = read(preceding), boundary.count == 1,
                  boundary.first?.isWhitespace == true else { return false }
        }
        guard matches(token, in: range), isCurrent(), selection() == caret else { return false }
        if select(range), isCurrent(), selection() == range, matches(token, in: range),
           isCurrent(), selection() == range, replaceSelection(snippet.text + " ") {
            return true
        }
        if isCurrent(), selection() == range { _ = select(caret) }
        return false
    }

    private func matches(_ token: String, in range: NSRange) -> Bool {
        guard let actual = read(range), actual.utf8.allSatisfy({ $0 < 128 }) else { return false }
        return actual.lowercased() == token
    }
}

@MainActor
public struct TextSnippetInputTarget {
    private typealias AX = VoiceTranscriptDelivery

    let processIdentifier: pid_t
    let application: AXUIElement
    private let element: AXUIElement
    private let caret: NSRange

    public static func capture(settings: TextSnippetSettings) -> Self? {
        guard settings.isEnabled, AccessibilityPermission.isTrusted, !IsSecureEventInputEnabled(),
              let frontmost = NSWorkspace.shared.frontmostApplication,
              settings.permitsApplication(bundleIdentifier: frontmost.bundleIdentifier) else { return nil }
        let pid = frontmost.processIdentifier
        guard AX.isExternalProcess(pid) else { return nil }
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.05)
        guard let element = AX.elementAttribute(kAXFocusedUIElementAttribute, of: application),
              AX.pidOf(element: element) == pid else { return nil }
        AXUIElementSetMessagingTimeout(element, 0.05)
        guard isSupported(element), let caret = selection(in: element), caret.length == 0 else { return nil }
        return Self(processIdentifier: pid, application: application, element: element, caret: caret)
    }

    public func insert(_ text: String) -> Bool {
        editing(isAllowed: { true }).insert(text, at: caret)
    }

    func expand(_ snippet: TextSnippet, isAllowed: @escaping () -> Bool) -> Bool {
        editing(isAllowed: isAllowed).expand(snippet, startingAt: caret.location)
    }

    private var isCurrent: Bool {
        guard AccessibilityPermission.isTrusted, !IsSecureEventInputEnabled(),
              NSWorkspace.shared.frontmostApplication?.processIdentifier == processIdentifier,
              let focused = AX.elementAttribute(kAXFocusedUIElementAttribute, of: application),
              CFEqual(focused, element) else { return false }
        return Self.isSupported(element)
    }

    static func isSupported(role: String?, subrole: String?, isEnabled: Bool, isReadOnly: Bool) -> Bool {
        guard let role, !isReadOnly else { return false }
        return AX.isEditableTextInput(role: role, subrole: subrole, isEnabled: isEnabled)
    }

    private static func isSupported(_ element: AXUIElement) -> Bool {
        var subrole: CFTypeRef?
        let status = AXUIElementCopyAttributeValue(element, kAXSubroleAttribute as CFString, &subrole)
        guard status == .success || status == .attributeUnsupported || status == .noValue else { return false }
        let supported = isSupported(
            role: AX.getAttribute(element, kAXRoleAttribute) as? String,
            subrole: subrole as? String,
            isEnabled: AX.getAttribute(element, kAXEnabledAttribute) as? Bool == true,
            isReadOnly: AX.getAttribute(element, "AXIsReadOnly") as? Bool == true
        )
        guard supported else { return false }
        var canReplace: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &canReplace) == .success
            && canReplace.boolValue
    }

    private static func selection(in element: AXUIElement) -> NSRange? {
        let selections = AX.getAttribute(element, kAXSelectedTextRangesAttribute) as? [AXValue]
        guard (selections?.count ?? 1) <= 1, let range = AX.selectedRange(of: element),
              range.location >= 0, range.length >= 0 else { return nil }
        return NSRange(location: range.location, length: range.length)
    }

    private func editing(isAllowed: @escaping () -> Bool) -> TextSnippetEdit {
        TextSnippetEdit(
            isCurrent: { isAllowed() && isCurrent },
            selection: { Self.selection(in: element) },
            read: { range in
                guard let parameter = Self.rangeValue(range) else { return nil }
                var value: CFTypeRef?
                guard AXUIElementCopyParameterizedAttributeValue(
                    element, kAXStringForRangeParameterizedAttribute as CFString, parameter, &value
                ) == .success else { return nil }
                return AX.stringValue(value)
            },
            select: { range in
                guard let value = Self.rangeValue(range) else { return false }
                return AXUIElementSetAttributeValue(element, kAXSelectedTextRangeAttribute as CFString, value) == .success
            },
            replaceSelection: { AXUIElementSetAttributeValue(element, kAXSelectedTextAttribute as CFString, $0 as CFString) == .success }
        )
    }

    private static func rangeValue(_ range: NSRange) -> AXValue? {
        var value = CFRange(location: range.location, length: range.length)
        return AXValueCreate(.cfRange, &value)
    }
}
