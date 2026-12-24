import AppKit
import ApplicationServices

// ---------------------------------------------------------------------------
// Pointing: "click this", "what does this do?"
//
// A request that names nothing but "this" or "here" means the control under
// the mouse. One hit test through Accessibility finds it: no model, no
// screenshot, and it works for icons without a visible name and for one of
// several buttons with the same name.
// ---------------------------------------------------------------------------

/// What is asked about the control under the mouse.
public enum PointerRequest: Sendable, Equatable {
    case click
    case describe
}

private let pointerClickVerbs: Set<String> = ["click", "press", "tap", "hit", "push", "select", "choose", "pick"]

/// Words for a control that say nothing about which one.
private let controlNouns: Set<String> = [
    "button", "icon", "link", "item", "thing", "control", "tab", "row", "checkbox", "box", "switch", "toggle",
    "menu", "option", "field",
]

/// The request about the control under the mouse, when `task` is one and
/// nothing else: "click this email" names what it means, and is not.
public func pointerRequest(_ task: String) -> PointerRequest? {
    var said = appTokens(withoutPoliteEnding(withoutPoliteOpening(task)))
    guard let first = said.first else { return nil }

    /// "this", "this one", "this button", "here", "what is under the mouse".
    func isUnderMouse(_ tokens: ArraySlice<String>) -> Bool {
        var rest = Array(tokens)
        if rest == ["here"] || rest == ["right", "here"] || rest == ["this"] { return true }
        if rest.count == 2, rest[0] == "this" { return rest[1] == "one" || controlNouns.contains(rest[1]) }
        if rest.starts(with: ["what", "s"]) { rest.replaceSubrange(0..<2, with: ["what", "is"]) }
        guard let under = rest.firstIndex(of: "under"), rest.count == under + 3,
            ["the", "my"].contains(rest[under + 1]),
            ["mouse", "cursor", "pointer"].contains(rest[under + 2])
        else { return false }
        let before = Array(rest[..<under])
        return before.isEmpty || before == ["what", "is"] || before == ["whatever", "is"]
            || (before.count == 2 && before[0] == "the" && controlNouns.contains(before[1]))
    }

    if pointerClickVerbs.contains(first) {
        said.removeFirst()
        if said.first == "on" { said.removeFirst() }
        return isUnderMouse(said[...]) ? .click : nil
    }
    if first == "explain" { return isUnderMouse(said.dropFirst()) ? .describe : nil }
    guard first == "what" || first == "whats" else { return nil }
    if ["what am i pointing at", "what am i hovering over", "what am i hovering on"]
        .contains(said.joined(separator: " ")) { return .describe }
    said.removeFirst()
    if said.first == "does", said.last == "do" {
        return isUnderMouse(said.dropFirst().dropLast()) ? .describe : nil
    }
    if first == "what" {
        guard let verb = said.first, verb == "is" || verb == "s" else { return nil }
        said.removeFirst()
    }
    if let last = said.last, last == "for" || last == "called" { said.removeLast() }
    return said != ["here"] && said != ["right", "here"] && isUnderMouse(said[...]) ? .describe : nil
}

/// The control under the mouse.
public struct PointedControl: Sendable {
    /// Its label is empty when the app gives the control no name.
    public var element: Element
    /// What macOS calls this kind of control: "button", "pop up button".
    public var kind: String
    /// The tooltip, when it says more than the name.
    public var help: String?
    public var appName: String
    public var pid: Int32

    public init(element: Element, kind: String, help: String? = nil, appName: String, pid: Int32) {
        self.element = element
        self.kind = kind
        self.help = help
        self.appName = appName
        self.pid = pid
    }

    /// What to say about it. Only what the app itself reports: a guess about
    /// what an unnamed icon does would sound just as sure.
    public var spokenDescription: String {
        var parts: [String]
        let article = kind.first.map { "aeio".contains($0) } == true ? "an" : "a"
        if element.label.isEmpty {
            parts = ["This \(kind) in \(appName) has no name, so I can\u{2019}t say what it does."]
        } else {
            parts = ["This is \u{201C}\(element.label)\u{201D}, \(article) \(kind) in \(appName)."]
        }
        if let help { parts.append(help.last.map { ".!?".contains($0) } == true ? help : help + ".") }
        if let on = element.on { parts.append(on ? "It is on." : "It is off.") }
        if !element.enabled { parts.append("It can\u{2019}t be used right now.") }
        return parts.joined(separator: " ")
    }
}

/// Ends the name Skyfall gives a control that has none.
private let underTheMouse = " under the mouse"

/// Larger than this is an area - a page, a document - not a control.
private let largestPointedControl = CGSize(width: 640, height: 240)

/// The control at `point`, whichever app it belongs to; nil over a plain area
/// and over the windows of `ownPid`.
public func pointedControl(at point: CGPoint, ownPid: pid_t) -> PointedControl? {
    guard AXIsProcessTrusted() else { return nil }
    let everything = AXUIElementCreateSystemWide()
    AXUIElementSetMessagingTimeout(everything, axMessagingTimeout)
    var hit: AXUIElement?
    var pid: pid_t = 0
    guard AXUIElementCopyElementAtPosition(everything, Float(point.x), Float(point.y), &hit) == .success,
        let hit, AXUIElementGetPid(hit, &pid) == .success, pid != ownPid
    else { return nil }
    // The hit is often the text or the picture inside the button.
    var next: AXUIElement? = hit
    for _ in 0..<5 {
        guard let element = next else { break }
        AXUIElementSetMessagingTimeout(element, axMessagingTimeout)
        if let control = readPointed(element, pid: pid) { return control }
        next = axCopyAttribute(element, "AXParent").0.flatMap(axElement(of:))
    }
    return nil
}

private func readPointed(_ element: AXUIElement, pid: pid_t) -> PointedControl? {
    let attrs = axCopyAttributes(
        element, ["AXRole", "AXSubrole", "AXRoleDescription", "AXHelp", "AXEnabled", "AXPosition", "AXSize"]
    )
    guard let role = cfToString(attrs["AXRole"]), isControl(element, role: role),
        let position = axPoint(attrs["AXPosition"]), let size = axSize(attrs["AXSize"]),
        size.0 > 0, size.1 > 0,
        size.0 <= largestPointedControl.width || role == "AXRow", size.1 <= largestPointedControl.height
    else { return nil }
    let named = readElement(element) ?? (role == "AXRow" ? rowElement(element) : nil)
    let kind = cfToString(attrs["AXRoleDescription"]) ?? "control"
    // Nothing names a window's own buttons, but their kind says it all.
    let ofWindow = cfToString(attrs["AXSubrole"]).map(windowButtons.contains) ?? false
    let label = ofWindow ? kind : named?.label ?? innerLabel(element) ?? ""
    var found = Element(
        id: "pointed", role: role, label: label, x: position.0, y: position.1, width: size.0, height: size.1,
        enabled: cfToBool(attrs["AXEnabled"]) ?? true, ref: AXRef(element)
    )
    found.on = named?.on
    let help = cfToString(attrs["AXHelp"]).map(cleanLabel).flatMap {
        $0.isEmpty || $0.caseInsensitiveCompare(label) == .orderedSame ? nil : $0
    }
    return PointedControl(
        element: found, kind: ofWindow ? "button" : kind, help: help,
        appName: NSRunningApplication(processIdentifier: pid)?.localizedName ?? "this app", pid: pid
    )
}

private let windowButtons: Set<String> = [
    "AXCloseButton", "AXMinimizeButton", "AXZoomButton", "AXFullScreenButton",
]

private let pointedRoles: Set<String> = [
    "AXButton", "AXLink", "AXMenuItem", "AXMenuBarItem", "AXCheckBox", "AXSwitch", "AXRadioButton", "AXPopUpButton",
    "AXMenuButton", "AXDisclosureTriangle", "AXRow", "AXTab", "AXTextField", "AXTextArea", "AXComboBox",
    "AXSlider", "AXIncrementor", "AXDockItem", "AXColorWell",
]

private func isControl(_ element: AXUIElement, role: String) -> Bool {
    pointedRoles.contains(role) || (role != "AXWindow" && role != "AXWebArea" && supportsPress(element))
}

/// The name of the picture or text inside a control that has none itself.
private func innerLabel(_ element: AXUIElement) -> String? {
    let children = axCopyAttribute(element, "AXChildren").0.map(cfArrayElements) ?? []
    for child in children.prefix(4).compactMap(axElement(of:)) {
        let attrs = axCopyAttributes(child, ["AXRole", "AXTitle", "AXDescription", "AXValue"])
        guard ["AXImage", "AXStaticText"].contains(cfToString(attrs["AXRole"]) ?? "") else { continue }
        for name in ["AXTitle", "AXDescription", "AXValue"] {
            if let text = cfToString(attrs[name]).map(cleanLabel), !text.isEmpty { return text }
        }
    }
    return nil
}

/// A control found under the mouse as it is now; nil when it is gone or has
/// become another one. The walk of the screen may not list it.
public func currentPointed(_ element: Element) -> Element? {
    guard let ref = element.ref else { return nil }
    var pid: pid_t = 0
    guard AXUIElementGetPid(ref.element, &pid) == .success,
        var now = readPointed(ref.element, pid: pid)?.element,
        now.role == element.role
    else { return nil }
    if now.label.isEmpty, element.label.hasSuffix(underTheMouse) { now.label = element.label }
    guard now.label == element.label else { return nil }
    now.isPointed = true
    return now
}

/// The decision about the control under the mouse. `elements` is the walked
/// screen: when it has the control, that one is used, with all the walk knows
/// about it.
public func pointerDecision(
    _ request: PointerRequest, task: String, control: PointedControl, elements: [Element], front: FrontAppInfo?,
    frontPid: Int32, timings: Timings, totalStarted: DispatchTime
) -> Decision {
    var control = control
    var element = control.element
    let walked = elements.first {
        guard let ref = element.ref else { return $0.role == element.role && $0.label == element.label }
        return $0.ref?.isSame(as: ref) == true
    }
    if let walked {
        element = walked
        control.element = walked
    } else {
        element.isPointed = true
        // Text of a dialog the walk saw: "Delete" and "OK" are judged by it.
        element.dialog = elements.first { $0.dialog != nil }?.dialog
    }
    var decision = Decision(task: task, stage: .rule, element: element, p: 1, timings: timings)
    decision.isPointed = true
    decision.note = "rule: the control under the mouse"
    switch request {
    case .describe:
        decision.actions = [.answer(text: control.spokenDescription)]
    case .click where control.pid != frontPid && frontPid > 0:
        decision.element = nil
        decision.actions = [.decline(
            reason: "That is in \(control.appName). Skyfall clicks only in the app in front."
        )]
    case .click where !element.enabled:
        decision.actions = [.decline(reason: control.spokenDescription)]
    case .click:
        let unnamed = element.label.isEmpty
        if unnamed { element.label = "the \(control.kind)" + underTheMouse }
        decision.element = element
        decision.click = Click(x: element.center.x, y: element.center.y)
        decision.actions = [.click(element: element, x: element.center.x, y: element.center.y)]
        decision = finish(decision, totalStarted: totalStarted, frontAppName: front?.name)
        // It could be a delete button: nothing on it says so.
        if unnamed { decision.needsConfirmation = true }
        return decision
    }
    return finish(decision, totalStarted: totalStarted, frontAppName: front?.name)
}
