import Foundation

// ---------------------------------------------------------------------------
// AgentSteps: which steps of a coding agent wait for a click
//
// A person's own words can be their yes: "press Return" sends the message. An
// agent names a control or a key and says nothing about why, so only what the
// step does counts.
// ---------------------------------------------------------------------------

private let grants: Set<String> = [
    "allow", "grant", "authorize", "authorise", "permit", "accept", "approve", "agree", "trust",
]
private let refusals: Set<String> = ["don", "dont", "don't", "don\u{2019}t", "not", "never", "deny", "no"]

/// True for a button that gives a permission or agrees to something. Whether
/// it is about cookies or the camera, its name does not say.
func givesPermission(_ element: Element) -> Bool {
    guard element.role != "AXStaticText", element.on != true else { return false }
    let label = words(element.label)
    // Longer names are titles of rows and cards.
    guard let first = label.first, label.count <= 6, !refusals.contains(first) else { return false }
    // "Allow" as a link does the same; "How to grant access" is an article.
    return element.role == "AXLink" ? grants.contains(first) : !grants.isDisjoint(with: label)
}

/// True when an agent's step needs the person's click.
public func agentStepNeedsConfirmation(
    _ action: PlannedAction, frontAppName: String?, bundleId: String? = nil, focused: FocusedField?,
    dialog: @autoclosure () -> String? = nil
) -> Bool {
    if runsCode(name: frontAppName, bundleId: bundleId) {
        // Any of these can start a build or reach the editor's own terminal,
        // and nothing on the screen says for certain which do.
        switch action {
        case .click, .clickPoint, .press, .type, .drag: return true
        default: break
        }
    }
    func risky(_ action: PlannedAction, focused: FocusedField?) -> Bool {
        needsConfirmationAction(
            task: "", action: action, frontAppName: frontAppName, bundleId: bundleId, focused: focused, dialog: dialog()
        )
    }
    if risky(action, focused: focused) { return true }
    switch action {
    case .click(let element, _, _):
        return givesPermission(element)
    case .drag(_, let element) where !fieldRoles.contains(element.role):
        // "Slide to pay". What is written in a drawing area is no name.
        return needsConfirmation(task: "", label: element.label) || givesPermission(element)
    case .press(let combo) where ["return", "space"].contains(combo.key):
        // Presses the button that has the focus.
        guard let focused, !focused.isTextInput, ["AXButton", "AXLink", "AXCheckBox", "AXMenuItem"].contains(focused.role)
        else { return false }
        guard !focused.label.isEmpty else { return true }
        let button = Element(
            id: "", role: focused.role, label: focused.label, x: 0, y: 0, width: 0, height: 0, enabled: true
        )
        return needsConfirmation(task: "", label: button.label) || isRiskyControl(button) || isUnaskedChange(task: "", element: button)
            || givesPermission(button)
    case .type(let text, let into) where text.contains(where: { $0.isNewline || $0 == "\t" }):
        // A line break can send what is in the field.
        return risky(.press(KeyCombo(modifiers: [], key: "return")), focused: into.map(field(of:)) ?? focused)
    default:
        return false
    }
}

/// Why an agent may not press this; nil when it may. These leave the app it
/// was allowed to use, for the search of the whole Mac or another app.
public func agentKeyRefusal(_ combo: KeyCombo) -> String? {
    let leaves = combo.key == "space" && !combo.modifiers.filter { $0 != "shift" }.isEmpty
        || combo.key == "tab" && combo.modifiers.contains("command")
    return leaves ? "\(combo.display) leaves the app. Use `open` to go to another one." : nil
}

/// The keys an agent named, such as "cmd+shift+t"; nil when there are none.
public func agentKeys(_ name: String) -> KeyCombo? {
    KeyCombo(machine: normalizeComboNotation(name)).flatMap { $0.isPressable ? $0 : nil }
}

/// The lines an agent wants drawn; nil when one leaves the area, is no line,
/// or there are too many.
public func agentLines(_ lines: [[[Double]]]) -> [[CGPoint]]? {
    guard !lines.isEmpty, lines.count <= 200, lines.reduce(0, { $0 + $1.count }) <= 4000 else { return nil }
    var out: [[CGPoint]] = []
    for line in lines {
        guard !line.isEmpty, line.allSatisfy({ $0.count == 2 && $0.allSatisfy { (0...1).contains($0) } }) else { return nil }
        out.append(line.map { CGPoint(x: $0[0], y: $0[1]) })
    }
    return out
}

/// The part of `element` that shows: inside its scrolled area and the window.
public func visibleFrame(of element: Element, window: CGRect?) -> CGRect? {
    var frame = CGRect(x: element.x, y: element.y, width: element.width, height: element.height)
    if let area = element.area {
        frame = frame.intersection(CGRect(x: area.x, y: area.y, width: area.width, height: area.height))
    }
    if let window { frame = frame.intersection(window) }
    return frame.isNull || frame.width < 1 || frame.height < 1 ? nil : frame
}

/// Text with nothing in it that is a key rather than a character; nil when
/// there is. Line breaks and tabs are text.
public func agentText(_ text: String) -> String? {
    let text = text.replacingOccurrences(of: "\r\n", with: "\n")
    let isPlain = text.unicodeScalars.allSatisfy { scalar in
        scalar == "\n" || scalar == "\t"
            || scalar.properties.generalCategory != .control && !(0xF700...0xF8FE).contains(scalar.value)
    }
    return isPlain ? text : nil
}
