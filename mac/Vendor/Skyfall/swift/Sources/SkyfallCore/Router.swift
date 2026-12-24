import Foundation

// ---------------------------------------------------------------------------
// The router prompt
//
// Before an element decision, the model routes the request to one of the
// action routes. The prompt mirrors the element-decision template: a system
// turn with the frontmost app and a compact screen summary, the request as
// the user turn, and the route labels scored - words, or single letters when
// a label fails the single-lowercase-word validation.
// ---------------------------------------------------------------------------

/// Route confidence threshold: below it, the cascade asks instead.
public let ROUTE_THRESHOLD: Double = 0.8

/// The single-letter target for each route, used when word labels are invalid.
public let ROUTE_LETTERS: [Route: String] = [
    .click: "c", .press: "p", .type: "y", .scroll: "s",
    .open: "o", .answer: "a", .decline: "d", .ask: "k",
]

/// Every route, in prompt order.
public let ROUTE_ORDER: [Route] = [.click, .press, .type, .scroll, .open, .answer, .decline, .ask]

/// True when every target is a single lowercase alphabetic word.
public func routeTargetsValid(_ targets: [String]) -> Bool {
    for target in targets {
        guard !target.isEmpty else { return false }
        for character in target {
            guard character.isLetter, character.isLowercase, character.asciiValue != nil else {
                return false
            }
        }
    }
    return !targets.isEmpty
}

/// The scored targets: route words, or single letters when words fail.
public func routerTargets(useLetters: Bool) -> [String] {
    if useLetters {
        return ROUTE_ORDER.map { ROUTE_LETTERS[$0]! }
    }
    return ROUTE_ORDER.map { $0.rawValue }
}

/// The route a scored target maps back to.
public func routeFromTarget(_ target: String, useLetters: Bool) -> Route? {
    if useLetters {
        return ROUTE_ORDER.first { ROUTE_LETTERS[$0] == target }
    }
    return Route(rawValue: target)
}

/// A compact screen summary for the router: `role "label"` per element.
public func routerSummary(_ elements: [Element], maxItems: Int = 48, maxChars: Int = 1400) -> String {
    var lines: [String] = []
    var chars = 0
    for element in elements {
        guard lines.count < maxItems else { break }
        let label = String(element.label.prefix(60))
        let line = label.isEmpty ? element.role : "\(element.role) \"\(label)\""
        chars += line.count + 2
        if chars > maxChars { break }
        lines.append(line)
    }
    return lines.joined(separator: "; ")
}

/// The route's follow-up prompt: one short line of answer, appended to the
/// router prefix's turns.
public func routePrompt(_ route: Route, task: String, summary: String) -> String {
    var text = "<|turn>system\n"
    text += "You answer one Skyfall request with one short line.\n"
    if !summary.isEmpty { text += "Screen: \(summary)\n" }
    text += "Request: \(task)\n"
    switch route {
    case .press:
        text += "Reply with one line: press <keys>, where <keys> is a shortcut like cmd+t or a single key like 7. Nothing else.\n"
    case .type:
        text += "Reply with one line: type <text>, the exact text to type. Nothing else.\n"
    case .scroll:
        text += "Reply with one line: scroll up or scroll down. Nothing else.\n"
    case .open:
        text += "Reply with one name: the name of the app to open. Nothing else.\n"
    case .decline:
        text += "Reply with one short sentence explaining why nothing on this screen fulfils the request. Nothing else.\n"
    default:
        text += "Reply with one line. Nothing else.\n"
    }
    text += "<turn|>\n"
    return text
}

/// The router's system+user turns. `suffixText` (Cascade.swift) adds the
/// assistant-open and the request, identical to the element-decision shape.
public func routerPrefixText(appName: String?, summary: String, useLetters: Bool) -> String {
    var text = "<|turn>system\n"
    text += "You route one request to the Skyfall action that fulfils it.\n"
    if let appName { text += "Frontmost app: \(appName)\n" }
    if !summary.isEmpty { text += "Screen: \(summary)\n" }
    text += "Routes: click = point at an element on the screen; press = a keyboard key or shortcut (cmd+l focuses a browser's address or search field); type = write text into a field; scroll = scroll the page up or down; open = open an app, or switch to an app the request implies (a 'show me the X' or 'show the X' request asks about something on the screen, not for an app); answer = answer a question about what is on the screen; decline = the screen cannot fulfil it; ask = unclear, ask the user.\n"
    if useLetters {
        // Letters carry the meaning in the list itself: a bare list of
        // letters gives the model nothing to map the request onto.
        let letters = ROUTE_ORDER.enumerated().map { "\(routerTargets(useLetters: true)[$0.offset]) = \($0.element.rawValue)" }
            .joined(separator: ", ")
        text += "Answer with exactly one of the letters: \(letters).\n"
    } else {
        let words = ROUTE_ORDER.map { $0.rawValue }.joined(separator: ", ")
        text += "Answer with exactly one of: \(words).\n"
    }
    text += "<turn|>\n"
    return text
}