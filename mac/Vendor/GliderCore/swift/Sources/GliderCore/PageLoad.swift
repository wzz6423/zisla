import Accessibility
import ApplicationServices
import Foundation

// ---------------------------------------------------------------------------
// PageLoad: whether a browser is still fetching a page
//
// After a click on a link the old page stays until the server answers, and it
// goes on saying that it is loaded. Only the browser's reload button tells: it
// is a stop button meanwhile. Its name is in the user's language, so the name
// it has at rest is remembered and compared.
// ---------------------------------------------------------------------------

/// What the names of the reload button say.
struct ReloadNames {
    private var atRest: [pid_t: String] = [:]

    /// The name before a step. The first one counts: pages mostly are at rest.
    mutating func note(_ name: String, pid: pid_t) {
        if atRest[pid] == nil, !Self.saysStop(name) { atRest[pid] = name }
    }

    func isLoading(_ name: String, pid: pid_t) -> Bool {
        Self.saysStop(name) || atRest[pid].map { $0 != name } ?? false
    }

    /// The name did not change back: it may be the one at rest after all.
    mutating func gaveUp(_ name: String, pid: pid_t) {
        if !Self.saysStop(name) { atRest[pid] = name }
    }

    private static func saysStop(_ name: String) -> Bool { name.lowercased().hasPrefix("stop") }
}

public final class PageLoadWatch: @unchecked Sendable {
    private let lock = NSLock()
    private var names = ReloadNames()
    private var known: (window: AXUIElement, button: AXUIElement)?

    public init() {}

    /// Remember how the button looks before a step. False when the app in
    /// `pid` has none, so it is no browser that can be watched.
    @discardableResult
    public func begin(pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let name = buttonName(pid) else { return false }
        names.note(name, pid: pid)
        return true
    }

    public func isLoading(pid: pid_t) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return buttonName(pid).map { names.isLoading($0, pid: pid) } ?? false
    }

    /// The wait for the page ended without the page.
    public func gaveUp(pid: pid_t) {
        lock.lock()
        defer { lock.unlock() }
        if let name = buttonName(pid) { names.gaveUp(name, pid: pid) }
    }

    private func buttonName(_ pid: pid_t) -> String? {
        guard pid > 0, AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, axMessagingTimeout)
        guard let window = axCopyAttribute(app, "AXFocusedWindow").0.flatMap(axElement(of:))
            ?? axCopyAttribute(app, "AXMainWindow").0.flatMap(axElement(of:))
        else { return nil }
        if let known, CFEqual(known.window, window), let name = name(of: known.button) { return name }
        known = reloadButton(in: window).map { (window, $0) }
        return known.flatMap { name(of: $0.button) }
    }

    private static let contentClasses: [AnyClass] = [
        NSArray.self, AXCustomContent.self, NSAttributedString.self, NSDictionary.self, NSString.self,
    ]

    private func name(of button: AXUIElement) -> String? {
        let attrs = axCopyAttributes(button, ["AXCustomContent", "AXDescription", "AXTitle"])
        // Chrome always calls it "Reload"; what it does now is in here.
        if let data = attrs["AXCustomContent"] as? Data,
            let content = try? NSKeyedUnarchiver.unarchivedObject(ofClasses: Self.contentClasses, from: data)
                as? [AXCustomContent],
            let now = content.first(where: { !$0.value.isEmpty })?.value {
            return now
        }
        return [cfToString(attrs["AXDescription"]), cfToString(attrs["AXTitle"])].compactMap { $0 }.first { !$0.isEmpty }
    }

    /// Safari gives it an identifier, Chrome and its relatives a class. The
    /// page itself is not searched: it can be huge, and could pretend.
    private func reloadButton(in window: AXUIElement) -> AXUIElement? {
        var pending = [window]
        var reads = 0
        while !pending.isEmpty, reads < 400 {
            let element = pending.removeFirst()
            reads += 1
            let attrs = axCopyAttributes(element, ["AXRole", "AXIdentifier", "AXDOMClassList", "AXChildren"])
            let role = cfToString(attrs["AXRole"])
            if role == "AXWebArea" { continue }
            if role == "AXButton" {
                let classes = attrs["AXDOMClassList"].map(cfArrayElements)?.compactMap(cfToString) ?? []
                if cfToString(attrs["AXIdentifier"]) == "ReloadButton" || classes.contains("ReloadButton") { return element }
            }
            pending += attrs["AXChildren"].map(cfArrayElements)?.compactMap(axElement(of:)) ?? []
        }
        return nil
    }
}

/// True while the page in `tree` is not all there.
public func pageIsLoading(_ tree: LiveTree) -> Bool { tree.webArea.map(webAreaIsLoading) ?? false }
