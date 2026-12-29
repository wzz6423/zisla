import Foundation

// ---------------------------------------------------------------------------
// The action vocabulary
//
// A decision is an ordered list of steps ([PlannedAction]) plus a `continues`
// flag: the plan is complete, or the request keeps going after the last step
// ("open calculator and add 2 and 2" opens Calculator, then the next request
// is "add 2 and 2").
// ---------------------------------------------------------------------------

/// An application as the action vocabulary and the app index see it.
public struct AppRef: Sendable, Equatable {
    public var bundleId: String
    public var name: String
    public var url: String?

    public init(bundleId: String, name: String, url: String? = nil) {
        self.bundleId = bundleId
        self.name = name
        self.url = url
    }

    public var jsonValue: JSONValue {
        .object([
            ("bundle_id", .string(bundleId)),
            ("name", .string(name)),
            ("url", url.map { JSONValue.string($0) } ?? .null),
        ])
    }

    public init(json: JSONValue) {
        self.bundleId = json.get("bundle_id")?.stringValue ?? ""
        self.name = json.get("name")?.stringValue ?? ""
        self.url = json.get("url")?.stringValue
    }
}

/// Modifier names in canonical order.
public let KEY_MODIFIER_ORDER: [String] = ["command", "shift", "option", "control"]

/// A key combination: modifiers plus one key, in machine notation
/// (`cmd+shift+]`) and display notation (`⌘⇧]`).
public struct KeyCombo: Sendable, Equatable {
    /// Canonical modifier names ("command", "shift", "option", "control"),
    /// in `KEY_MODIFIER_ORDER`.
    public var modifiers: [String]
    /// Canonical key name: a single character ("7", "t", "]", "=") or a word
    /// ("return", "escape", "delete", "space", "up", "down", "left", "right", "tab").
    public var key: String

    public init(modifiers: [String], key: String) {
        var ordered: [String] = []
        for modifier in KEY_MODIFIER_ORDER where modifiers.contains(modifier) {
            ordered.append(modifier)
        }
        self.modifiers = ordered
        self.key = key
    }

    /// Machine notation: `cmd+shift+]`, `cmd+=`, `7`.
    public var keys: String {
        var parts: [String] = []
        for modifier in modifiers { parts.append(modifierNotation(modifier)) }
        parts.append(key)
        return parts.joined(separator: "+")
    }

    /// Display notation: `⌘⇧]`, `⌘=`, `7`, `↩`.
    public var display: String {
        var text = ""
        for modifier in modifiers { text += modifierGlyph(modifier) }
        text += keyGlyph(key)
        return text
    }

    public var jsonValue: JSONValue {
        .object([
            ("keys", .string(display)),
            ("modifiers", .array(modifiers.map { JSONValue.string($0) })),
            ("key", .string(key)),
        ])
    }

    /// Parse machine notation: `cmd+shift+]`, `cmd+=`, `cmd+-`, `cmd+0`,
    /// `7`, `enter`, `cmd+t`. Modifier tokens: cmd/command, shift, opt/option,
    /// ctrl/control; everything after the last `+` is the key.
    public init?(machine text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !trimmed.isEmpty else { return nil }
        var modifiers: [String] = []
        var key = trimmed
        if trimmed.contains("+") {
            let parts = trimmed.split(separator: "+", omittingEmptySubsequences: false).map(String.init)
            guard parts.count >= 2 else { return nil }
            key = parts.last!
            for token in parts.dropLast() {
                switch token {
                case "cmd", "command": modifiers.append("command")
                case "shift": modifiers.append("shift")
                case "opt", "option": modifiers.append("option")
                case "ctrl", "control": modifiers.append("control")
                default: return nil
                }
            }
        } else if trimmed == "cmd" || trimmed == "command" {
            return nil // a modifier with no key
        }
        guard let canonical = Self.canonicalKey(key) else { return nil }
        guard !key.isEmpty else { return nil }
        self.init(modifiers: modifiers, key: canonical)
    }

    /// The keys with a name; every other key is one character.
    private static let namedKeys: Set<String> = [
        "return", "escape", "delete", "space", "up", "down", "left", "right", "tab",
    ]

    /// False for words that are no key ("return please"): nothing would be
    /// pressed.
    var isPressable: Bool { key.count == 1 || Self.namedKeys.contains(key) }

    private static func canonicalKey(_ token: String) -> String? {
        switch token {
        case "enter", "return": return "return"
        case "esc", "escape": return "escape"
        case "backspace", "delete": return "delete"
        case "space", "spacebar": return "space"
        case "up", "down", "left", "right", "tab": return token
        default:
            guard !token.isEmpty else { return nil }
            return token
        }
    }
}

public func modifierNotation(_ modifier: String) -> String {
    switch modifier {
    case "command": return "cmd"
    case "shift": return "shift"
    case "option": return "opt"
    case "control": return "ctrl"
    default: return modifier
    }
}

public func modifierGlyph(_ modifier: String) -> String {
    switch modifier {
    case "command": return "⌘"
    case "shift": return "⇧"
    case "option": return "⌥"
    case "control": return "⌃"
    default: return ""
    }
}

public func keyGlyph(_ key: String) -> String {
    switch key {
    case "return": return "↩"
    case "escape": return "⎋"
    case "delete": return "⌫"
    case "space": return "␣"
    case "up": return "↑"
    case "down": return "↓"
    case "left": return "←"
    case "right": return "→"
    case "tab": return "⇥"
    default:
        guard let first = key.first else { return key }
        return first.isLetter ? String(first).uppercased() : key
    }
}

/// Canonical machine notation for either notation form: `⌘R`, `CMD+R`, and
/// `cmd+r` all become `cmd+r`; glyph-only keys map back to their word names.
public func normalizeComboNotation(_ keys: String) -> String {
    var text = keys.trimmingCharacters(in: .whitespaces)
    for (glyph, machine) in [("⌘", "cmd+"), ("⇧", "shift+"), ("⌥", "opt+"), ("⌃", "ctrl+")] {
        text = text.replacingOccurrences(of: glyph, with: machine)
    }
    for (glyph, word) in [("↩", "return"), ("⎋", "escape"), ("⌫", "delete"), ("␣", "space"), ("↑", "up"), ("↓", "down"), ("←", "left"), ("→", "right"), ("⇥", "tab")] {
        text = text.replacingOccurrences(of: glyph, with: word)
    }
    guard let combo = KeyCombo(machine: text) else { return text.lowercased() }
    return combo.keys
}

public enum Direction: String, Sendable, Equatable, CaseIterable {
    case up
    case down
}

/// The action vocabulary. `click` carries the element it lands on;
/// `clickPoint` is a vision-grounded point with the target phrase.
public enum PlannedAction: Sendable {
    case click(element: Element, x: Double, y: Double)
    case clickPoint(x: Double, y: Double, target: String)
    case press(KeyCombo)
    case type(text: String, into: Element?)
    case scroll(direction: Direction, amount: Int, at: Element?)
    /// Lines drawn with the mouse button held. The points go from 0 to 1
    /// across the part of the element that shows.
    case drag(lines: [[CGPoint]], on: Element)
    case open(app: AppRef)
    case openURL(url: String, browser: AppRef?)
    /// Guidance only: ring the target, do not click.
    case point(element: Element?, x: Double, y: Double, target: String)
    /// Guidance only: underline a passage, do not click.
    case highlight(text: String, x: Double, y: Double, width: Double, height: Double)
    case answer(text: String)
    case decline(reason: String)
    case ask(question: String)

    /// Externally tagged: `{"type": ..., ...fields}`.
    public var jsonValue: JSONValue {
        switch self {
        case .click(let element, let x, let y):
            return .object([
                ("type", .string("click")),
                ("element", element.jsonValue),
                ("x", .number(x)),
                ("y", .number(y)),
            ])
        case .clickPoint(let x, let y, let target):
            return .object([
                ("type", .string("click_point")),
                ("x", .number(x)),
                ("y", .number(y)),
                ("target", .string(target)),
            ])
        case .press(let combo):
            return .object([
                ("type", .string("press")),
                ("keys", .string(combo.display)),
                ("modifiers", .array(combo.modifiers.map { JSONValue.string($0) })),
                ("key", .string(combo.key)),
            ])
        case .type(let text, let into):
            return .object([
                ("type", .string("type")),
                ("text", .string(text)),
                ("into", into.map { $0.jsonValue } ?? .null),
            ])
        case .scroll(let direction, let amount, let at):
            return .object([
                ("type", .string("scroll")),
                ("direction", .string(direction.rawValue)),
                ("amount", .int(amount)),
                ("at", at.map { $0.jsonValue } ?? .null),
            ])
        case .drag(let lines, let element):
            return .object([
                ("type", .string("drag")),
                ("lines", .array(lines.map { .array($0.map { .array([.number($0.x), .number($0.y)]) }) })),
                ("on", element.jsonValue),
            ])
        case .open(let app):
            return .object([
                ("type", .string("open")),
                ("app", app.jsonValue),
            ])
        case .openURL(let url, let browser):
            return .object([
                ("type", .string("open_url")),
                ("url", .string(url)),
                ("browser", browser.map { $0.jsonValue } ?? .null),
            ])
        case .point(let element, let x, let y, let target):
            return .object([
                ("type", .string("point")),
                ("element", element.map { $0.jsonValue } ?? .null),
                ("x", .number(x)),
                ("y", .number(y)),
                ("target", .string(target)),
            ])
        case .highlight(let text, let x, let y, let width, let height):
            return .object([
                ("type", .string("highlight")),
                ("text", .string(text)),
                ("x", .number(x)),
                ("y", .number(y)),
                ("width", .number(width)),
                ("height", .number(height)),
            ])
        case .answer(let text):
            return .object([("type", .string("answer")), ("text", .string(text))])
        case .decline(let reason):
            return .object([("type", .string("decline")), ("reason", .string(reason))])
        case .ask(let question):
            return .object([("type", .string("ask")), ("question", .string(question))])
        }
    }

    /// A one-line description for logs and the CLI.
    public var description: String {
        switch self {
        case .click(let element, let x, let y):
            return "click \(debugQuote(element.label)) at (\(Int(x)), \(Int(y)))"
        case .clickPoint(let x, let y, let target):
            return "click point (\(Int(x)), \(Int(y))) for \(debugQuote(target))"
        case .press(let combo):
            return "press \(debugQuote(combo.display))"
        case .type(let text, _):
            return "type \(debugQuote(text))"
        case .scroll(let direction, let amount, _):
            return "scroll \(direction.rawValue) x\(amount)"
        case .drag(let lines, let element):
            return "drag \(lines.count) lines on \(debugQuote(element.label))"
        case .open(let app):
            return "open \(debugQuote(app.name))"
        case .openURL(let url, let browser):
            if let browser { return "open \(debugQuote(url)) in \(debugQuote(browser.name))" }
            return "open \(debugQuote(url))"
        case .point(_, let x, let y, let target):
            return "point at \(debugQuote(target)) (\(Int(x)), \(Int(y)))"
        case .highlight(let text, _, _, _, _):
            return "highlight \(debugQuote(text))"
        case .answer(let text):
            return "answer \(debugQuote(text))"
        case .decline(let reason):
            return "decline \(debugQuote(reason))"
        case .ask(let question):
            return "ask \(debugQuote(question))"
        }
    }
}

/// The route names the model router chooses between.
public enum Route: String, Sendable, CaseIterable {
    case click
    case press
    case type
    case scroll
    case open
    case answer
    case decline
    case ask
}

/// A routed model call's outcome.
public struct RouteDecision {
    /// `nil` when no route scored (every candidate unscored).
    public var route: Route?
    public var p: Double
    public var prefillMs: Double
    public var routeMs: Double

    public init(route: Route?, p: Double, prefillMs: Double = 0, routeMs: Double = 0) {
        self.route = route
        self.p = p
        self.prefillMs = prefillMs
        self.routeMs = routeMs
    }
}

/// A vision-conversation answer: the text plus the first-token timing.
public struct AnswerResult {
    public var text: String
    /// Time from the request to the first non-empty text chunk.
    public var firstTokenMs: Double
    public var totalMs: Double

    public init(text: String, firstTokenMs: Double, totalMs: Double) {
        self.text = text
        self.firstTokenMs = firstTokenMs
        self.totalMs = totalMs
    }
}
