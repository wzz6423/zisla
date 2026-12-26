import Foundation

// ---------------------------------------------------------------------------
// Switches
//
// "Turn off Bluetooth" is a state, not a click: the same click turns it on
// when it is already off. The request says which state it wants, the switch
// says which one it has, and only a difference is worth a click.
// ---------------------------------------------------------------------------

struct SwitchRequest: Equatable {
    /// The words that name the switch.
    var name: [String]
    var on: Bool
}

/// Words around a switch's name that do not tell it from another one.
private let switchFiller: Set<String> = [
    "the", "my", "a", "for", "in", "of", "setting", "settings", "mode", "option", "please",
]
/// How a label may start without meaning anything else.
private let switchLabelVerbs: Set<String> = ["allow", "enable", "use"]
/// A label that starts like this is on when the thing it names is off.
private let negatedLabelVerbs: Set<String> = ["disable", "hide", "block", "prevent", "pause", "don", "do"]

private func compileSwitchRegex(_ pattern: String) -> NSRegularExpression {
    try! NSRegularExpression(pattern: pattern, options: [.caseInsensitive])
}

private let turnOnOffFirstRegex = compileSwitchRegex("^(?:please )?(?:turn|switch) (on|off) (.+)$")
private let turnOnOffLastRegex = compileSwitchRegex("^(?:please )?(?:turn|switch) (.+) (on|off)$")
private let enableDisableRegex = compileSwitchRegex("^(?:please )?(enable|activate|disable|deactivate) (.+)$")

private func match(_ regex: NSRegularExpression, _ text: String) -> [String]? {
    guard let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
    else { return nil }
    return (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
}

/// "turn off Bluetooth", "turn the startup sound off", "disable Wi-Fi".
func switchRequest(_ part: String) -> SwitchRequest? {
    let part = part.trimmingCharacters(in: CharacterSet(charactersIn: " .,!?"))
    let name: String, on: Bool
    if let found = match(turnOnOffFirstRegex, part) {
        (name, on) = (found[1], found[0].lowercased() == "on")
    } else if let found = match(turnOnOffLastRegex, part) {
        (name, on) = (found[0], found[1].lowercased() == "on")
    } else if let found = match(enableDisableRegex, part) {
        (name, on) = (found[1], ["enable", "activate"].contains(found[0].lowercased()))
    } else {
        return nil
    }
    let nameWords = words(name).filter { !switchFiller.contains($0) }
    return nameWords.isEmpty ? nil : SwitchRequest(name: nameWords, on: on)
}

/// "Turn off Wi-Fi and Bluetooth" asks for two switches, the second one
/// without the verb.
func withSharedSwitchVerb(_ parts: [String]) -> [String] {
    var result: [String] = []
    for part in parts {
        if let before = result.last.flatMap(switchRequest), switchRequest(part) == nil,
            words(part).count <= 3, !OPERATION_VERBS.contains(words(part).first ?? ""),
            !switchBreakingVerbs.contains(words(part).first ?? "") {
            result.append("turn \(before.on ? "on" : "off") \(part)")
        } else {
            result.append(part)
        }
    }
    return result
}

/// A part that starts with one of these is a request of its own.
private let switchBreakingVerbs: Set<String> = [
    "open", "close", "go", "show", "click", "press", "tap", "select", "choose", "pick", "type", "write",
    "enter", "search", "find", "tell", "scroll", "quit", "launch", "start", "stop", "play", "set", "back",
    "check", "read", "make", "create", "add", "put", "say", "then",
]

func isSwitch(_ element: Element) -> Bool { element.on != nil && element.role != "AXRadioButton" }

private func sameName(_ a: String, _ b: String) -> Bool {
    a == b || (min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a)))
}

/// The switch on screen that is exactly the one asked for. Its label may not
/// say anything the request does not ("Show Bluetooth in menu bar" is not
/// Bluetooth), and what the label leaves out has to be where the steps so
/// far led ("notifications for Messages", with Messages opened).
func switchNamed(
    _ request: SwitchRequest, in elements: [Element], done: [String], appName: String?
) -> Element? {
    let led = done.flatMap(words) + words(appName ?? "")
    let hits = elements.filter { element in
        guard isSwitch(element) else { return false }
        var label = words(element.label).filter { !switchFiller.contains($0) }
        if let first = label.first, label.count > 1, switchLabelVerbs.contains(first) { label.removeFirst() }
        guard !label.isEmpty else { return false }
        if label.joined() == request.name.joined() { return true }
        return label.allSatisfy { word in request.name.contains { sameName($0, word) } }
            && request.name.allSatisfy { word in (label + led).contains { sameName($0, word) } }
    }
    return hits.count == 1 ? hits[0] : nil
}

/// True when a label says the opposite of what it names: "Disable
/// notifications" is not what "turn on notifications" wants on.
func isNegated(_ element: Element, for request: SwitchRequest) -> Bool {
    guard let first = words(element.label).first else { return false }
    return negatedLabelVerbs.contains(first) && !request.name.contains(first)
}

/// The state a switch had when it was clicked, as the history records it.
public func switchNote(_ element: Element) -> String {
    isSwitch(element) ? element.on.map { " (was \($0 ? "on" : "off"))" } ?? "" : ""
}

/// True when the history has a click that brought this switch to the wanted
/// state.
func hasSwitched(_ request: SwitchRequest, _ done: [String]) -> Bool {
    done.contains { step in
        step.hasPrefix("click ") && step.hasSuffix(" (was \(request.on ? "off" : "on"))")
            && (words(step).contains { word in request.name.contains { sameName($0, word) } }
                || words(String(step.dropFirst(6).prefix { $0 != "(" })).joined() == request.name.joined())
    }
}

/// How the request reads back when there is nothing to do.
func alreadySet(_ element: Element) -> String {
    "\(element.label) is already \(element.on == true ? "on" : "off")."
}

// ---------------------------------------------------------------------------
// Looking further
//
// What the request names may be further down a list. Only a request that
// goes somewhere looks around, and it gives up after a few pages.
// ---------------------------------------------------------------------------

private let exploringVerbs: Set<String> = [
    "open", "show", "find", "go", "view", "see", "select", "choose", "pick", "click", "launch", "switch",
]
private let moreLabels: Set<String> = [
    "load more", "show more", "see more", "view more", "more results", "load more results", "show more results",
]
let maxExploringSteps = 6

/// True for a step that only brought more of the same screen into view.
public func isExploring(_ step: String) -> Bool {
    if step.hasPrefix("scroll ") { return true }
    return step.hasPrefix("click ") && moreLabels.contains(step.dropFirst(6).lowercased())
}

/// The step that shows more of this screen, when `part` names something to
/// find on it. A "Load more" button comes first: it is there because the
/// list goes on.
func exploringStep(part: String, done: [String], elements: [Element], appName: String?) -> NextStep? {
    guard switchRequest(part) != nil || exploringVerbs.contains(words(part).first ?? "") else { return nil }
    let named = uncoveredWords(goal: part, done: [], appName: appName).filter { !kindWords.contains($0) }
    guard !named.isEmpty, done.filter(isExploring).count < maxExploringSteps else { return nil }
    if let more = elements.first(where: {
        $0.enabled && ["AXButton", "AXLink"].contains($0.role) && moreLabels.contains($0.label.lowercased())
    }) { return .click(more) }

    var areas: [(area: ScrollArea, inside: [Element])] = []
    for element in elements {
        guard let area = element.area else { continue }
        if let index = areas.firstIndex(where: { $0.area == area }) {
            areas[index].inside.append(element)
        } else {
            areas.append((area, [element]))
        }
    }
    areas.sort { $0.inside.count > $1.inside.count }
    // Down to the end, or up when the list was at its end to begin with. Up
    // is kept up: a list just left behind has more below again.
    let upwards = done.contains { $0.hasPrefix("scroll up") }
    let downwards = done.contains { $0.hasPrefix("scroll down") }
    let choice = upwards
        ? areas.first { $0.area.above }.map { ($0, Direction.up) }
        : areas.first { $0.area.below }.map { ($0, Direction.down) }
            ?? (downwards ? nil : areas.first { $0.area.above }.map { ($0, Direction.up) })
    guard let (found, direction) = choice else { return nil }
    // The pointer goes over something that shows, or another list scrolls.
    let area = found.area
    let middle = area.y + area.height / 2
    let anchor = found.inside
        .filter {
            $0.center.x > area.x && $0.center.x < area.x + area.width
                && $0.center.y > area.y && $0.center.y < area.y + area.height
        }
        .min { abs($0.center.y - middle) < abs($1.center.y - middle) }
    return anchor.map { .scroll(direction, at: $0) }
}
