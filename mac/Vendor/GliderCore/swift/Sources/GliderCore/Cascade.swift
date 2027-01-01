import AppKit
import Foundation
import GliderLiteRT

// ---------------------------------------------------------------------------
// Cascade
// ---------------------------------------------------------------------------

/// Maximum width (pixels) captured screenshots are downscaled to.
public let VISION_MAX_WIDTH: UInt32 = 1440

public enum Stage: String, Sendable {
    case rule
    case model
    case vision
    case none

    public init(json: JSONValue) {
        self = Stage(rawValue: json.stringValue ?? "none") ?? .none
    }
}

public struct Timings: Sendable {
    public var loadMs: Double?
    public var axWalkMs: Double?
    public var ruleMs: Double?
    public var prepareMs: Double?
    public var decideMs: Double?
    public var captureMs: Double?
    public var groundMs: Double?
    /// Reading the text on the screenshot, before the model is asked.
    public var readTextMs: Double?
    /// The router call (prepare + route score).
    public var routeMs: Double?
    /// The consistency-check decide against the shuffled tree.
    public var safetyMs: Double?
    /// The verification conversation (does the click perform the request?).
    public var verifyMs: Double?
    /// The vision answer conversation, to the first token.
    public var answerMs: Double?
    /// From the start of the decision to the first text of an answer.
    public var firstTextMs: Double?
    public var totalMs: Double = 0.0

    public init() {}

    public var jsonValue: JSONValue {
        func opt(_ value: Double?) -> JSONValue {
            value.map { JSONValue.number($0) } ?? .null
        }
        return .object([
            ("load_ms", opt(loadMs)),
            ("ax_walk_ms", opt(axWalkMs)),
            ("rule_ms", opt(ruleMs)),
            ("prepare_ms", opt(prepareMs)),
            ("decide_ms", opt(decideMs)),
            ("capture_ms", opt(captureMs)),
            ("ground_ms", opt(groundMs)),
            ("read_text_ms", opt(readTextMs)),
            ("route_ms", opt(routeMs)),
            ("safety_ms", opt(safetyMs)),
            ("verify_ms", opt(verifyMs)),
            ("answer_ms", opt(answerMs)),
            ("first_text_ms", opt(firstTextMs)),
            ("total_ms", .number(totalMs)),
        ])
    }
}

public struct Click: Sendable {
    public var x: Double
    public var y: Double

    public var jsonValue: JSONValue {
        .object([("x", .number(x)), ("y", .number(y))])
    }
}

public struct VisionInfo: Sendable {
    public var image: URL
    public var target: String
    /// Grid coordinates (0–1000, y first) as returned by the model.
    public var y: Int64
    public var x: Int64
    public var raw: String
    /// The surface the grid was mapped onto, in points (or image pixels).
    public var displayWidth: Double
    public var displayHeight: Double

    public var jsonValue: JSONValue {
        .object([
            ("image", .string(image.path)),
            ("target", .string(target)),
            ("y", .int(Int(y))),
            ("x", .int(Int(x))),
            ("raw", .string(raw)),
            ("display_width", .number(displayWidth)),
            ("display_height", .number(displayHeight)),
        ])
    }
}

public struct Decision: Sendable {
    public var task: String
    public var stage: Stage
    public var element: Element?
    public var click: Click?
    public var p: Double?
    public var needsConfirmation: Bool
    public var timings: Timings
    public var vision: VisionInfo?
    /// Why the cascade fell through a stage (for preview output).
    public var note: String?
    /// The ordered action plan; empty for a session-control decline.
    public var actions: [PlannedAction] = []
    /// The route the model router chose, when the model stage routed.
    public var route: String? = nil
    /// The request keeps going after the last step ("...and add 2 and 2").
    public var continues: Bool = false
    /// The cascade would have looked at the screen but `noVision` was set (a
    /// speculative decide): the result must not stand in for a full decide.
    public var visionSkipped: Bool = false
    /// Decided for the first part of "do this and then do that" only.
    public var isFirstPart: Bool = false
    /// About the control under the mouse: there is nothing left to look for.
    public var isPointed: Bool = false
    /// Only the person can resolve this choice. A generic router miss can
    /// still go to the planner for the first step of a longer request.
    public private(set) var requiresAnswer = false
    /// Two picks disagreed about `element`. The planner may take another first
    /// step ("forward the flight email" opens the email), but not click this.
    public private(set) var isDisputed = false

    mutating func askForClarification(_ question: String, requiresAnswer: Bool = true, isDisputed: Bool = false) {
        actions = [.ask(question: question)]
        self.requiresAnswer = requiresAnswer
        self.isDisputed = isDisputed
    }

    /// Whether `step` clicks the control the picks disagreed about, or one
    /// that looks just like it.
    public func disputes(_ step: Decision) -> Bool {
        guard isDisputed, let element, case .click(let clicked, _, _)? = step.actions.first else { return false }
        return clicked.role == element.role && clicked.label == element.label
    }

    public init(
        task: String = "", stage: Stage = .rule, element: Element? = nil,
        click: Click? = nil, p: Double? = nil, needsConfirmation: Bool = false,
        timings: Timings = Timings(), vision: VisionInfo? = nil, note: String? = nil,
        actions: [PlannedAction] = [], route: String? = nil, continues: Bool = false
    ) {
        self.task = task
        self.stage = stage
        self.element = element
        self.click = click
        self.p = p
        self.needsConfirmation = needsConfirmation
        self.timings = timings
        self.vision = vision
        self.note = note
        self.actions = actions
        self.route = route
        self.continues = continues
    }

    /// Derived-`Serialize` field order, like the Rust struct.
    public var jsonValue: JSONValue {
        .object([
            ("task", .string(task)),
            ("stage", .string(stage.rawValue)),
            ("element", element.map { $0.jsonValue } ?? .null),
            ("click", click?.jsonValue ?? .null),
            ("p", p.map { JSONValue.number($0) } ?? .null),
            ("needs_confirmation", .bool(needsConfirmation)),
            ("timings", timings.jsonValue),
            ("vision", vision?.jsonValue ?? .null),
            ("note", note.map { JSONValue.string($0) } ?? .null),
            ("actions", .array(actions.map { $0.jsonValue })),
            ("route", route.map { JSONValue.string($0) } ?? .null),
            ("continues", .bool(continues)),
        ])
    }
}

public struct ActArgs {
    public var task: String
    public var treeFile: URL?
    public var image: URL?
    public var threshold: Double
    public var noVision: Bool
    /// Score only the N elements sharing the most words with the task (+ none).
    public var shortlist: Int?
    public var model: URL
    public var litertLib: URL?
    public var dispatchDir: URL?
    /// The frontmost app for the keymap and the router prompt (name or bundle).
    public var front: String?
    /// Skip the shuffled-tree consistency check and the grounding check.
    public var noSafetyCheck: Bool
    /// Minimum router score (P) to accept a route.
    public var routeThreshold: Double
    /// Round 10 phase 3: reuse the grounding of an unchanged screenshot.
    public var visionCache: VisionCache?
    /// Skip grammar/keymap/app-index so a live follow-up cannot replay the
    /// first instant command after the screen has changed.
    public var skipInstant: Bool
    /// Round 11: the previous decision, so a short follow-up can refer back.
    public var followUp: FollowUpContext?
    /// The rest of a large screen, ranked, beyond the elements the decide
    /// prompt can address: the click route scores it when those miss.
    public var overflow: [Element] = []
    /// Gets an answer while it is written: the whole text so far each time.
    public var answerProgress: ReplyProgress?
    /// Last live scroll, so "more" / "again" can repeat it.
    public var lastScroll: (direction: Direction, amount: Int)?

    public init(
        task: String, treeFile: URL?, image: URL?, threshold: Double, noVision: Bool,
        shortlist: Int?, model: URL,
        litertLib: URL?, dispatchDir: URL?, front: String? = nil, noSafetyCheck: Bool = false,
        routeThreshold: Double = ROUTE_THRESHOLD, visionCache: VisionCache? = nil,
        skipInstant: Bool = false,
        followUp: FollowUpContext? = nil,
        lastScroll: (direction: Direction, amount: Int)? = nil
    ) {
        self.visionCache = visionCache
        self.followUp = followUp
        self.task = task
        self.treeFile = treeFile
        self.image = image
        self.threshold = threshold
        self.noVision = noVision
        self.shortlist = shortlist
        self.model = model
        self.litertLib = litertLib
        self.dispatchDir = dispatchDir
        self.front = front
        self.noSafetyCheck = noSafetyCheck
        self.routeThreshold = routeThreshold
        self.skipInstant = skipInstant
        self.lastScroll = lastScroll
    }
}

/// The frontmost app as the instant layer and the router see it.
public struct FrontAppInfo {
    public var name: String
    public var bundleId: String?

    public init(name: String, bundleId: String?) {
        self.name = name
        self.bundleId = bundleId
    }
}

/// Resolve the frontmost app: `--front` wins, then the live AX walk's app.
public func frontAppInfo(args: ActArgs, live: (name: String, pid: Int32)?) -> FrontAppInfo? {
    if let front = args.front {
        let trimmed = front.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return nil }
        if let app = AppIndex.shared.resolve(trimmed).singleApp {
            return FrontAppInfo(name: app.name, bundleId: app.bundleId)
        }
        return FrontAppInfo(name: trimmed, bundleId: nil)
    }
    if let live {
        return FrontAppInfo(
            name: live.name,
            bundleId: NSRunningApplication(processIdentifier: live.pid)?.bundleIdentifier
        )
    }
    return nil
}

// ---------------------------------------------------------------------------
// The instant layer: grammar + keymap + app index, no model
// ---------------------------------------------------------------------------

/// The steps an instant-layer hit proposes, and whether the request keeps
/// going after them.
struct InstantPlan {
    var steps: [PlannedAction]
    var continues: Bool
    var note: String?
    /// Overrides the first-action confirmation check: a plan carrying ⌘Q
    /// confirms by design even when the first step is the open ("true"); a
    /// close-window plan presses ⌘W without confirming ("false"). `nil`
    /// keeps the first-action check.
    var confirmation: Bool? = nil
}

/// One command -> its steps. Keymap commands decline when the frontmost app
/// has no entry; session control produces no step at all; a quit produces the
/// open + ⌘Q pair, or ⌘Q alone when the named app is frontmost. `nil` when the
/// words alone do not say what to do ("close this popup"): the model decides.
func instantStep(_ command: Command, elements: [Element], keymap: Keymap?, frontApp: FrontAppInfo?) -> [PlannedAction]? {
    switch command {
    case .scroll(let direction, let amount):
        return [.scroll(direction: direction, amount: amount, at: nil)]
    case .press(let combo):
        return [.press(combo)]
    case .type(let text):
        // A fully quoted payload ("type \"hello world\"") types its inner
        // text; the quotes are delimiters, not content.
        let trimmedText = text.trimmingCharacters(in: .whitespaces)
        var payload = text
        for (open, close) in [("\"", "\""), ("'", "'"), ("\u{201C}", "\u{201D}")]
        where trimmedText.count >= 2 && trimmedText.hasPrefix(open) && trimmedText.hasSuffix(close) {
            payload = String(trimmedText.dropFirst().dropLast())
            break
        }
        return [.type(text: payload, into: fieldTarget(elements, task: ""))]
    case .closeWindow(let name):
        if let name {
            guard let frontApp,
                  AppIndex.joined(name) == AppIndex.joined(frontApp.name) else { return nil }
        }
        return [.press(KeyCombo(machine: "cmd+w")!)]
    case .quitApp(let name):
        // A quit can lose unsaved work: the plan carries the confirmation.
        let steps = quitSteps(for: name, frontApp: frontApp)
        return steps.isEmpty ? nil : steps
    case .newWindow:
        // ⌘N is a new message or note elsewhere.
        guard let id = frontApp?.bundleId,
            keymap?.browsers.contains(id) == true || ["com.apple.finder", "com.apple.Terminal"].contains(id)
        else { return nil }
        return [.press(KeyCombo(machine: "cmd+n")!)]
    case .sessionControl:
        return []
    case .open:
        // Only reachable inside a compound ("scroll down and open safari");
        // the compound branch resolves the names instead.
        return []
    case .zoomIn, .zoomOut, .actualSize, .nextTab, .prevTab, .newTab, .closeTab,
         .back, .forward, .reload, .find, .undo, .redo, .copy, .paste, .cut,
         .selectAll, .save, .print:
        guard let (name, verb) = keymapCommand(command) else { return [] }
        if let keymap, let combo = keymap.combo(bundleId: frontApp?.bundleId, command: name) {
            return [.press(combo)]
        }
        let appName = frontApp?.name ?? "this app"
        return [.decline(reason: "\(appName) has nothing to \(verb).")]
    case .openURL(let url, let browserName):
        var browser: AppRef?
        if let browserName, case .found(let app) = AppIndex.shared.resolve(browserName) {
            browser = app
        }
        return [.openURL(url: url, browser: browser)]
    case .point, .highlight, .repeatLast:
        return []
    }
}

/// The instant calculator continuation: "add 2 and 2" presses 2 + 2 =
/// when the front app's tree carries the calculator keys. This makes
/// "open calculator and add 2 and 2" deterministic end to end.
func arithmeticInstantPlan(_ task: String, elements: [Element]) -> InstantPlan? {
    // Transcripts carry punctuation ("Add 2 and 2."): trim it per word.
    let words = task.lowercased().split(whereSeparator: { $0.isWhitespace })
        .map { String($0).trimmingCharacters(in: .punctuationCharacters) }
    guard words.first == "add", let (first, second) = twoNumbers(words.dropFirst()) else { return nil }
    let labels = Set(elements.filter { $0.enabled }.map { $0.label })
    // The macOS Calculator names these keys "Add" and "Equals".
    guard Set((first + second).map(String.init)).isSubset(of: labels),
        !labels.isDisjoint(with: ["+", "Add"]), !labels.isDisjoint(with: ["=", "Equals"])
    else { return nil }
    let keys = first.map(String.init) + ["+"] + second.map(String.init) + ["="]
    var steps: [PlannedAction] = keys.map { .press(KeyCombo(modifiers: [], key: $0)) }
    // The key reads "Clear" while something unfinished is on the display and
    // "All Clear" otherwise. Without this, 7 on the display makes it 77 + 4.
    // A click, because Esc would stop this very request.
    if let clear = elements.first(where: { $0.enabled && $0.role == "AXButton" && $0.label == "Clear" }) {
        steps.insert(.click(element: clear, x: clear.x + clear.width / 2, y: clear.y + clear.height / 2), at: 0)
    }
    return InstantPlan(steps: steps, continues: false, note: "calculator: add \(first) and \(second)")
}

/// The digits of "7 and 4" or "one hundred and five and six". nil unless
/// exactly one "and" can stand between two numbers.
private func twoNumbers(_ words: ArraySlice<String>) -> (String, String)? {
    let pairs = words.indices.filter { words[$0] == "and" }.compactMap { index -> (String, String)? in
        guard let first = spokenNumber(words[..<index]), let second = spokenNumber(words[(index + 1)...])
        else { return nil }
        return (first, second)
    }
    return pairs.count == 1 ? pairs[0] : nil
}

private let smallNumbers: [String: Int] = Dictionary(uniqueKeysWithValues: [
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten",
    "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen",
].enumerated().map { ($1, $0) })
private let tens: [String: Int] = [
    "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
    "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
]

/// The digits of one number, written ("42") or in words up to the thousands
/// ("forty-two", "a hundred and five"). nil when it is not exactly one number.
func spokenNumber(_ words: ArraySlice<String>) -> String? {
    if words.count == 1, let word = words.first, !word.isEmpty, word.allSatisfy({ $0.isNumber }) { return word }
    let words = words.flatMap { $0.split(separator: "-").map(String.init) }
    if let index = words.firstIndex(of: "thousand") {
        let count = words[..<index]
        guard let head = count == ["a"] ? 1 : belowThousand(count), head > 0,
            let rest = afterScale(words[(index + 1)...], belowThousand)
        else { return nil }
        return String(head * 1000 + rest)
    }
    return belowThousand(words[...]).map(String.init)
}

private func belowThousand(_ words: ArraySlice<String>) -> Int? {
    guard let index = words.firstIndex(of: "hundred") else { return belowHundred(words) }
    let head = words[..<index]
    guard head.count == 1, let word = head.first,
        let hundreds = word == "a" ? 1 : smallNumbers[word], (1...9).contains(hundreds),
        let rest = afterScale(words[(index + 1)...], belowHundred)
    else { return nil }
    return hundreds * 100 + rest
}

/// What follows "hundred" or "thousand": nothing, "five" or "and five".
private func afterScale(_ words: ArraySlice<String>, _ read: (ArraySlice<String>) -> Int?) -> Int? {
    if words.isEmpty { return 0 }
    guard let rest = read(words.first == "and" ? words.dropFirst() : words), rest > 0 else { return nil }
    return rest
}

private func belowHundred(_ words: ArraySlice<String>) -> Int? {
    guard let first = words.first else { return nil }
    if words.count == 1 { return smallNumbers[first] ?? tens[first] }
    guard words.count == 2, let ten = tens[first], let last = words.last,
        let unit = smallNumbers[last], (1...9).contains(unit)
    else { return nil }
    return ten + unit
}

/// The instant layer for one request; `nil` falls through to rule matching.
func instantPlan(_ args: ActArgs, elements: [Element], keymap: Keymap?, frontApp: FrontAppInfo?) -> InstantPlan? {
    if let arithmetic = arithmeticInstantPlan(args.task, elements: elements) {
        return arithmetic
    }
    if let question = addressQuestion(args.task) {
        return InstantPlan(steps: [.ask(question: question)], continues: false, note: "unclear address")
    }
    // "Turn off Calendar" with a switch called that on screen means the switch.
    if let request = Language.appRequest(in: args.task), request.verb == .turnOn || request.verb == .turnOff,
        elements.contains(where: { $0.on != nil && AppIndex.joined($0.label) == AppIndex.joined(request.name) }) {
        return nil
    }
    guard let parse = parseRequest(args.task) else { return nil }
    switch parse {
    case .single(let command):
        if case .repeatLast = command {
            guard let last = args.lastScroll else { return nil }
            return InstantPlan(
                steps: [.scroll(direction: last.direction, amount: last.amount, at: nil)],
                continues: false, note: "repeat last scroll"
            )
        }
        if case .point(let target) = command {
            return guidancePlan(target: target, elements: elements, highlight: false)
        }
        if case .highlight(let text) = command {
            return guidancePlan(target: text, elements: elements, highlight: true)
        }
        // Round 11: the front app's keyword rules only apply when no other
        // app is implied; an implied app opens instead, and a frontmost
        // browser gets its address field focused instead of the keyword.
        if isKeymapVerbCommand(command), let plan = impliedAppPlan(args.task, elements: elements, frontApp: frontApp) {
            return plan
        }
        guard let steps = instantStep(command, elements: elements, keymap: keymap, frontApp: frontApp)
        else { return nil }
        if !steps.isEmpty {
            return InstantPlan(
                steps: steps, continues: false, note: nil,
                confirmation: instantConfirmation(steps, task: args.task, frontAppName: frontApp?.name)
            )
        }
        return InstantPlan(steps: [], continues: false, note: "session control (\(command))")
    case .compound(let commands):
        var steps: [PlannedAction] = []
        for command in commands {
            if case .open(let names) = command {
                for name in names {
                    guard let app = heardApp(name, elements: elements) else { return nil }
                    steps.append(.open(app: app))
                }
            } else {
                guard let more = instantStep(command, elements: elements, keymap: keymap, frontApp: frontApp)
                else { return nil }
                steps.append(contentsOf: more)
            }
        }
        guard !steps.isEmpty else { return nil }
        return InstantPlan(
            steps: steps, continues: false, note: nil,
            confirmation: instantConfirmation(steps, task: args.task, frontAppName: frontApp?.name)
        )
    case .openList(let names):
        // Resolve names left to right; the first unresolved name ends the
        // plan and becomes the `continues` remainder.
        var steps: [PlannedAction] = []
        var stopIndex = names.count
        for (index, name) in names.enumerated() {
            if let app = heardApp(name, elements: elements) {
                steps.append(.open(app: app))
            } else if let quit = quitStepsIfQuitToken(name, frontApp: frontApp) {
                // "open calculator and quit safari": the quit verb resolves
                // left to right like the open names.
                steps.append(contentsOf: quit)
            } else {
                stopIndex = index
                break
            }
        }
        guard !steps.isEmpty else { return nil }
        var continues = false
        var note: String?
        if stopIndex < names.count {
            continues = true
            note = "continues: \(names[stopIndex...].joined(separator: " and "))"
        }
        return InstantPlan(
            steps: steps, continues: continues, note: note,
            confirmation: instantConfirmation(steps, task: args.task, frontAppName: frontApp?.name)
        )
    }
}

/// True when something on the screen carries a name that is an app's only in
/// another language, or a nickname: "open plans" next to a link called that is
/// not about Maps, which is "Plans" in French.
func screenHasTranslatedName(_ name: String, elements: [Element]) -> Bool {
    let phrase = normalizePhrase(withoutPoliteEnding(name))
    return AppIndex.shared.isOnlyTranslated(phrase) && !ruleMatches(elements, phrase: phrase).isEmpty
}

/// The app a spoken name means. A name that only sounds like an app's, or is
/// a translated one, is left alone when something on the screen carries it.
func heardApp(_ name: String, elements: [Element]) -> AppRef? {
    if screenHasTranslatedName(name, elements: elements) { return nil }
    if let app = AppIndex.shared.resolveSaid(name).singleApp { return app }
    guard case .found(let app) = AppIndex.shared.resolveHeard(name) else { return nil }
    let heard = AppIndex.joined(name)
    return elements.contains { $0.enabled && AppIndex.joined($0.label) == heard } ? nil : app
}

/// Words that say what kind of control is meant, not what it is called:
/// "the Plugins button" is the control labelled "Plugins".
private let controlKindWords: Set<String> = ["button", "tab", "link", "icon", "checkbox", "switch", "field", "item"]

/// Words that say which one of a kind is meant, not what it is called: "the
/// next tab" is the tab after this one, not a control labelled "Next". "The
/// Next button" is that control.
private let controlPositionWords: Set<String> = ["next", "previous", "last", "new"]

/// The target without the kind word it ends in; nil when it ends in none,
/// is nothing but one ("the button"), or only a position is left ("the next
/// tab").
func withoutControlKind(_ target: String) -> String? {
    let words = target.split(separator: " ")
    guard words.count > 1, let last = words.last, controlKindWords.contains(last.lowercased()) else { return nil }
    let name = words.dropLast()
    let named = name.first.map { ["the", "a", "an"].contains($0.lowercased()) } == true ? name.dropFirst() : name
    guard let only = named.first else { return nil }
    if named.count == 1, last.lowercased() != "button", controlPositionWords.contains(only.lowercased()) { return nil }
    return name.joined(separator: " ")
}

/// Whether the request only asks to be shown where something is ("where is
/// Recents", "point at Save"). Its answer is a mark or a question, never an
/// action. Left out: "how do I…", which names a goal; "where is Share and
/// click it", which goes on to an action; and "highlight…" / "underline…",
/// which may ask for formatting ("underline the selected text").
public func asksOnlyWhere(_ text: String) -> Bool {
    guard case .single(.point(let target))? = parseRequest(text) else { return false }
    return !target.hasPrefix("how do ") && !goesOnToAnAction(target)
}

/// Whether a point target carries a second request: "share and click it",
/// "the sidebar, then close it". The grammar reads the whole of it as the
/// thing to find, so what follows a joining word is looked at on its own: a
/// command, or a click-style verb with an object (clicks are resolved by the
/// cascade, not the grammar). "Find and Replace" is a name: "replace" alone
/// is neither.
private func goesOnToAnAction(_ target: String) -> Bool {
    for separator in [" and then ", ", then ", " then ", " and ", ". "] {
        var rest = Substring(target)
        while let range = rest.range(of: separator) {
            rest = rest[range.upperBound...]
            if LEADING_VERBS.contains(where: { rest.hasPrefix($0 + " ") }) { return true }
            switch parseRequest(String(rest)) {
            case nil, .single(.point)?: continue
            default: return true
            }
        }
    }
    return false
}

/// Point or underline a target without clicking. A unique AX match wins;
/// otherwise the cascade asks.
func guidancePlan(target: String, elements: [Element], highlight: Bool) -> InstantPlan? {
    if highlight {
        let hits = PageWords.hits(of: target, in: elements)
        guard let hit = hits.first else {
            return InstantPlan(
                steps: [.ask(question: "I could not find \(target) on this page.")],
                continues: false, note: "highlight miss"
            )
        }
        let element = hit.element
        return InstantPlan(
            steps: [.highlight(
                text: target, x: element.x, y: element.y,
                width: element.width, height: element.height
            )],
            continues: false, note: "highlight"
        )
    }
    func named(_ target: String) -> [Int] {
        let phrase = normalizePhrase(target)
        return ruleMatches(elements, phrase: phrase.isEmpty ? target : phrase)
    }
    var fuzzy = named(target)
    if fuzzy.isEmpty {
        fuzzy = elements.enumerated().filter { _, element in
            element.enabled && element.label.lowercased().contains(target.lowercased())
        }.map(\.offset)
    }
    // "Where is the Plugins button": no label carries the word "button". The
    // name alone must be a label: "save" inside "Autosave" is another control.
    if fuzzy.isEmpty, let name = withoutControlKind(target) { fuzzy = named(name) }
    guard fuzzy.count == 1 else {
        if fuzzy.isEmpty {
            return InstantPlan(
                steps: [.ask(question: "I could not find \(target) on this screen.")],
                continues: false, note: "point miss"
            )
        }
        return InstantPlan(
            steps: [.ask(question: "Which \(target) did you mean?")],
            continues: false, note: "point ambiguous"
        )
    }
    let element = elements[fuzzy[0]]
    return InstantPlan(
        steps: [.point(
            element: element, x: element.center.x, y: element.center.y, target: element.label
        )],
        continues: false, note: "point"
    )
}

/// The instant plan's confirmation override: a plan carrying ⌘Q confirms by
/// design - the quit check must not be fooled by the leading open step -
/// unless the request says to quit the very app the ⌘Q lands in, and
/// a benign "close window"/"close tab" plan presses ⌘W without confirming.
/// `nil` keeps the first-action check, so a destructive phrasing that lands
/// on the same shortcut ("delete this page") still confirms.
func instantConfirmation(
    _ steps: [PlannedAction], task: String, frontAppName: String? = nil
) -> Bool? {
    var front = frontAppName
    var quits = false
    for action in steps {
        if case .open(let app) = action { front = app.name }
        if case .press(let combo) = action, combo.keys == "cmd+q" {
            guard requestsQuit(of: front, task: task) else { return true }
            quits = true
        }
    }
    if quits { return false }
    if steps.count == 1, case .press(let combo)? = steps.first, combo.keys == "cmd+w" {
        return words(withoutPoliteOpening(task)).first == "close" ? false : nil
    }
    return nil
}

// ---------------------------------------------------------------------------
// Rule matching
// ---------------------------------------------------------------------------

let LEADING_VERBS = [
    "click", "press", "tap", "open", "select", "choose", "go to", "hit", "push",
    "check",
]
let STOP_WORDS: Set<String> = ["the", "a", "an", "my", "button", "link", "field", "tab"]

/// First quoted string in the task (`"..."`, `'...'`, or curly quotes).
public func quotedString(_ task: String) -> String? {
    for (open, close) in [("\"", "\""), ("'", "'"), ("\u{201C}", "\u{201D}")] {
        guard let start = task.firstRange(of: String(open)) else { continue }
        let rest = task[start.upperBound...]
        guard let end = rest.firstRange(of: String(close)) else { continue }
        let inner = String(rest[..<end.lowerBound]).trimmingCharacters(in: .whitespaces)
        if !inner.isEmpty { return inner }
    }
    return nil
}

/// Lowercase, strip punctuation, strip one leading verb and the stop words.
public func normalizePhrase(_ task: String) -> String {
    let source = quotedString(task) ?? task
    let lowered = String(source.lowercased().map { character -> Character in
        if character.isLetter || character.isNumber || character == " " || character == "-" {
            return character
        }
        return " "
    })
    let trimmed = lowered.trimmingCharacters(in: .whitespaces)
    var withoutVerb = trimmed
    for verb in LEADING_VERBS {
        if trimmed.hasPrefix(verb) {
            let rest = String(trimmed.dropFirst(verb.count))
            if rest.isEmpty || rest.hasPrefix(" ") {
                withoutVerb = String(rest.trimmingCharacters(in: .whitespaces))
                break
            }
        }
    }
    return withoutVerb
        .split(separator: " ", omittingEmptySubsequences: true)
        .filter { !STOP_WORDS.contains(String($0)) }
        .joined(separator: " ")
}

func normalizeLabel(_ label: String) -> String {
    label
        .split(separator: " ", omittingEmptySubsequences: true)
        .joined(separator: " ")
        .lowercased()
}

/// The menu-bar item a display request names: "show me the Apple menu" ->
/// the one enabled AXMenuBarItem labelled "Apple". `nil` when the request is
/// not a display request for a menu, or no single item matches.
public func displayMenuMatch(_ elements: [Element], task: String) -> Int? {
    guard let target = displayTarget(task) else { return nil }
    let phrase = normalizeLabel(target)
    guard phrase.hasSuffix(" menu") else { return nil }
    let title = String(phrase.dropLast(" menu".count)).trimmingCharacters(in: .whitespaces)
    guard !title.isEmpty else { return nil }
    let matches = elements.enumerated().filter { _, element in
        element.enabled && element.role == "AXMenuBarItem" && normalizeLabel(element.label) == title
    }
    return matches.count == 1 ? matches[0].offset : nil
}

/// Lowercased words with punctuation dropped: "Google Event." -> "google event".
func plainText(_ text: String) -> String {
    String(text.lowercased().map { $0.isLetter || $0.isNumber ? $0 : " " })
        .split(separator: " ", omittingEmptySubsequences: true)
        .joined(separator: " ")
}

/// A sentence-style label's leading segment, plain: Calendar names an event
/// "Google Event. Starts on 28 December 2026 at 12:00 …" -> "google event".
/// `nil` when the label has no such separator.
func labelHead(_ label: String) -> String? {
    for separator in [". ", ", ", " – ", " — ", ": "] {
        if let range = label.range(of: separator) {
            let head = plainText(String(label[..<range.lowerBound]))
            return head.isEmpty ? nil : head
        }
    }
    return nil
}

/// Indices of enabled elements whose label equals the phrase exactly; when
/// none does, those whose label's leading segment does ("click Google
/// Event" -> "Google Event. Starts on …").
public func ruleMatches(_ elements: [Element], phrase: String) -> [Int] {
    if phrase.isEmpty { return [] }
    let exact = elements.enumerated().filter { _, element in
        element.enabled && normalizeLabel(element.label) == phrase
    }.map { $0.offset }
    if !exact.isEmpty { return exact }
    return elements.enumerated().filter { _, element in
        element.enabled && labelHead(element.label) == phrase
    }.map { $0.offset }
}

/// Creation verbs: "compose a new message" asks for the app's "New
/// Message" control, which the operation-verb gate would otherwise refuse
/// because the label does not state "compose".
let CREATION_VERBS = ["compose", "create", "write", "start", "make", "draft", "begin", "add"]

/// Words that name the same new thing across apps' "New …" controls.
let CREATION_SYNONYMS: [Set<String>] = [
    ["message", "email", "mail", "e mail"],
    ["event", "meeting", "appointment"],
    ["document", "file"],
]

/// The thing a creation request asks for: "Compose a new message." ->
/// "message"; `nil` when the request is not "<creation verb> (a|an) new X"
/// or "<creation verb> a|an X".
func creationObject(_ task: String) -> String? {
    let words = plainText(task).split(separator: " ").map(String.init)
    guard let verb = words.first, CREATION_VERBS.contains(verb) else { return nil }
    var rest = Array(words.dropFirst())
    var sawArticleOrNew = false
    if let first = rest.first, ["a", "an", "the"].contains(first) { rest.removeFirst(); sawArticleOrNew = true }
    if rest.first == "new" { rest.removeFirst(); sawArticleOrNew = true }
    guard sawArticleOrNew, !rest.isEmpty else { return nil }
    return rest.joined(separator: " ")
}

/// The one enabled "New X" control a creation request names, synonyms
/// included ("write a new email" -> "New Message"). `nil` when none or
/// several match.
public func creationMatch(_ elements: [Element], task: String) -> Int? {
    guard let object = creationObject(task) else { return nil }
    let objects = CREATION_SYNONYMS.first { $0.contains(object) } ?? [object]
    let labels = Set(objects.map { "new \($0)" })
    let matches = elements.enumerated().filter { _, element in
        element.enabled && labels.contains(plainText(element.label))
    }.map { $0.offset }
    return matches.count == 1 ? matches[0] : nil
}

/// The on-screen element a display request names: "show me Google Event"
/// -> the one enabled element labelled "Google Event" or whose label starts
/// with it ("Google Event. Starts on …"). `nil` when the request is not a
/// display request or no single element matches.
public func displayElementMatch(_ elements: [Element], task: String) -> Int? {
    guard let target = displayTarget(task) else { return nil }
    /// The one element with this name; `several` when more than one has it.
    func match(_ name: String) -> (index: Int?, several: Bool) {
        let phrase = plainText(name)
        guard !phrase.isEmpty else { return (nil, false) }
        let exact = elements.enumerated().filter { _, element in
            element.enabled && plainText(element.label) == phrase
        }.map { $0.offset }
        if exact.count == 1 { return (exact[0], false) }
        guard exact.isEmpty else { return (nil, true) }
        let head = elements.enumerated().filter { _, element in
            element.enabled && labelHead(element.label) == phrase
        }.map { $0.offset }
        return (head.count == 1 ? head[0] : nil, head.count > 1)
    }
    let named = match(target)
    if named.index != nil || named.several { return named.index }
    // "Show me the Plugins button": the label is "Plugins".
    return withoutControlKind(target).flatMap { match($0).index }
}

// ---------------------------------------------------------------------------
// Irreversible-action check
// ---------------------------------------------------------------------------

/// True when the task or the picked label names an irreversible action.
public func needsConfirmation(task: String, label: String) -> Bool {
    Language.namesRiskyAct(task) || (!isHarmlessLabel(label) && Language.namesRiskyAct(label))
}

// ---------------------------------------------------------------------------
// The cascade
// ---------------------------------------------------------------------------

/// One image source for the vision stages: `--image` when given, otherwise a
/// fresh capture; the capture directory lives and dies with the call.
struct VisionSource {
    var path: URL
    var display: (Double, Double)
    var origin: (Double, Double)
    var captureDir: URL?
    /// The display the picture was taken of; nil for a given image.
    var screen: DisplayGeometry?
}

func visionSource(args: ActArgs, timings: inout Timings) throws -> VisionSource {
    let captureStarted = DispatchTime.now()
    if let image = args.image {
        let display = try imagePixelSize(image)
        timings.captureMs = elapsedMsPublic(captureStarted)
        return VisionSource(path: image, display: display, origin: (0, 0), captureDir: nil)
    }
    let screen = targetDisplay(
        pid: NSWorkspace.shared.frontmostApplication?.processIdentifier
    )
    let (path, dir) = try captureJPEG(maxWidth: VISION_MAX_WIDTH, display: screen)
    timings.captureMs = elapsedMsPublic(captureStarted)
    return VisionSource(
        path: path, display: try displayPoints(screen),
        origin: (screen.x, screen.y), captureDir: dir, screen: screen
    )
}

/// Whether a click the tree has no target for is looked for on the screenshot.
func looksAtScreen(_ args: ActArgs, route: Route) -> Bool {
    if namesVisibleTarget(args.task) { return true }
    guard route == .click || Language.clickTarget(args.task) != nil else { return false }
    // Reading the text is an extra: without the permission the request ends in
    // a question as before, not in an error or the system's prompt.
    return args.image != nil || CGPreflightScreenCaptureAccess()
}

/// Marks a point that is the place of a line the model picked.
let PICKED_TEXT = "picked: "

/// The target's place when its name is written on the screen, on the model's
/// 0-1000 grid. Only the front window counts: the same word may be in others.
/// A line that does not say it word for word is the model's to pick.
func writtenTarget(
    _ phrase: String, source: VisionSource, timings: inout Timings,
    model: any Model, task: String, threshold: Double
) throws -> GroundPoint? {
    let started = DispatchTime.now()
    defer { timings.readTextMs = elapsedMsPublic(started) }
    var area: CGRect?
    if source.captureDir != nil {
        guard let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
            let window = frontWindowFrame(pid: pid)
        else { return nil }
        area = CGRect(
            x: (window.minX - source.origin.0) / source.display.0, y: (window.minY - source.origin.1) / source.display.1,
            width: window.width / source.display.0, height: window.height / source.display.1
        )
    }
    var lines: [ScreenLine]?
    if let screen = source.screen, let area { lines = readScreenText(on: screen, area: area) }
    let read = lines ?? readScreenText(source.path)
    // The whole name first: the phrase of "click My Fonts" is only "fonts".
    var line = Language.clickTarget(task).flatMap { lineSaying($0, in: read, area: area) }
        ?? lineSaying(phrase, in: read, area: area)
    let exact = line != nil
    if line == nil {
        line = try pickedLine(task, in: read, area: area, model: model, threshold: threshold)
    }
    guard let line else { return nil }
    return GroundPoint(
        y: Int64((line.frame.midY * 1000).rounded()), x: Int64((line.frame.midX * 1000).rounded()),
        raw: (exact ? "text: " : PICKED_TEXT) + line.text
    )
}

/// Parse one line of model output back into a key combo: "press cmd+t",
/// "⌘T", "cmd+t", "7".
func keyComboFromReply(_ reply: String) -> KeyCombo? {
    var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
    for prefix in ["press ", "hit ", "push ", "keys "] where text.lowercased().hasPrefix(prefix) {
        text = String(text.dropFirst(prefix.count))
    }
    text = text.trimmingCharacters(in: CharacterSet(charactersIn: "\"'` \n"))
    for (glyph, machine) in [("⌘", "cmd+"), ("⇧", "shift+"), ("⌥", "opt+"), ("⌃", "ctrl+")] {
        text = text.replacingOccurrences(of: glyph, with: machine)
    }
    return KeyCombo(machine: text).flatMap { $0.isPressable ? $0 : nil }
}

/// What a request says when it means a key that is pressed alone.
private let keyNames: [String: [String]] = [
    "return": ["return", "enter", "submit", "send", "confirm", "go", "ok", "zatwierdź", "wyślij", "potwierdź", "intro",
        "enviar", "envía", "confirmar", "entrée", "envoyer", "valider", "eingabe", "senden", "回车", "回車", "发送", "發送", "确认",
        "엔터", "보내", "확인"],
    "escape": ["escape", "esc", "cancel", "close", "dismiss", "exit", "leave", "anuluj", "zamknij", "cancelar", "cerrar",
        "annuler", "fermer", "退出", "取消", "关闭", "취소", "닫"],
    "delete": ["delete", "backspace", "erase", "remove", "clear", "usuń", "skasuj", "borra", "borrar", "eliminar",
        "effacer", "supprimer", "删除", "刪除", "삭제", "지워"],
    "space": ["space", "spacebar", "play", "pause", "spacja", "espacio", "espace", "空格", "播放", "暂停", "스페이스"],
    "tab": ["tab", "field", "next", "previous"],
    "up": ["up", "previous", "above", "góra", "górę", "arriba", "haut", "上", "위"],
    "down": ["down", "next", "below", "dół", "abajo", "bas", "下", "아래"],
    "left": ["left", "back", "previous", "lewo", "izquierda", "gauche", "左", "왼쪽"],
    "right": ["right", "forward", "next", "prawo", "derecha", "droite", "右", "오른쪽"],
]

/// Whether a key the model wrote down can be what was asked for. It writes one
/// for anything: Return for "thank you", which sends a message, and ⌘Q for "bye".
func requestAllows(_ combo: KeyCombo, task: String) -> Bool {
    let lowered = task.lowercased()
    let said = words(lowered)
    if combo.modifiers.isEmpty || combo.modifiers == ["shift"] {
        guard let names = keyNames[combo.key] else { return said.contains(combo.key.lowercased()) }
        // Chinese and Korean words are not apart from the ones around them.
        return names.contains { name in
            said.contains(name) || (name.unicodeScalars.contains { $0.value > 0x2E80 } && lowered.contains(name))
        }
    }
    // One word is no description of a shortcut; Chinese has no spaces.
    return said.count >= 2 || lowered.unicodeScalars.filter { $0.value > 0x2E80 && $0.properties.isAlphabetic }.count >= 3
}

/// The open-type verbs: the open route may only produce `open` when the
/// request carries one of them.
let OPEN_VERB_PREFIXES = [
    "open up ", "open ", "launch ", "start ", "switch to ", "go to ", "show ",
    "bring up ", "pull up ", "take me to ", "get me to ",
]
/// The close/quit verbs: "quit calculator" quits instead of opening.
let QUIT_VERB_PREFIXES = ["quit ", "exit ", "close "]

/// Split an open-style request into (verb, remainder) when the request
/// carries an open-type verb; `nil` when the verb is missing or is a
/// close/quit verb - the open route downgrades instead of emitting `open`.
/// The display request's object: "show me the X" / "show the X" -> "X".
/// These ask to display something on screen, not to open an app, so the
/// open route must not claim them ("show me a map" still opens Maps).
func displayTarget(_ task: String) -> String? {
    // Voice transcripts punctuate freely ("Show me. Google Event."): drop
    // punctuation at word edges, keep it inside words ("google.com").
    let words = task.split(separator: " ").map {
        $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,!?;:"))
    }.filter { !$0.isEmpty }
    let cleaned = words.joined(separator: " ")
    let lowered = cleaned.lowercased()
    for prefix in ["show me the ", "show the "] where lowered.hasPrefix(prefix) {
        let rest = String(cleaned.dropFirst(prefix.count))
        if !rest.isEmpty { return rest }
    }
    // "show me X" displays X, unless X is an app ("show me Safari") or an
    // app-ish phrase with an article ("show me a map" still opens Maps).
    if lowered.hasPrefix("show me ") {
        let rest = String(cleaned.dropFirst("show me ".count))
        let restLowered = rest.lowercased()
        for article in ["a ", "an ", "my ", "some "] where restLowered.hasPrefix(article) { return nil }
        if rest.isEmpty || AppIndex.shared.resolve(rest).singleApp != nil { return nil }
        return rest
    }
    return nil
}

public func openVerbPrefix(_ task: String) -> (verb: String, rest: String)? {
    let trimmed = withoutPoliteOpening(task)
    let lowered = trimmed.lowercased()
    for prefix in OPEN_VERB_PREFIXES where lowered.hasPrefix(prefix) {
        let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { continue }
        if prefix == "show ", displayTarget(task) != nil { continue }
        return (String(prefix.dropLast()), rest)
    }
    return nil
}

/// The steps a quit/close request produces: ⌘Q on the frontmost app when the
/// request names it (or names nothing), otherwise the named app opened first
/// and then ⌘Q - ⌘Q alone would hit whatever is frontmost. The plan carries
/// the confirmation: a quit can lose unsaved work. Empty when the name is no
/// app: "close this popup" must never quit the app in front.
func quitSteps(for name: String, frontApp: FrontAppInfo? = nil) -> [PlannedAction] {
    let trimmed = name.trimmingCharacters(in: .whitespaces)
    if trimmed.isEmpty {
        return [.press(KeyCombo(machine: "cmd+q")!)]
    }
    if let frontApp, frontApp.name.lowercased() == trimmed.lowercased() {
        return [.press(KeyCombo(machine: "cmd+q")!)]
    }
    if let app = AppIndex.shared.resolveSaid(trimmed).singleApp {
        if let frontApp, frontApp.bundleId == app.bundleId { return [.press(KeyCombo(machine: "cmd+q")!)] }
        return [.open(app: app), .press(KeyCombo(machine: "cmd+q")!)]
    }
    return []
}

/// Quit steps when the token carries a close/quit verb, else `nil`.
func quitStepsIfQuitToken(_ token: String, frontApp: FrontAppInfo? = nil) -> [PlannedAction]? {
    let lowered = token.lowercased()
    for prefix in QUIT_VERB_PREFIXES where lowered.hasPrefix(prefix) {
        let rest = String(token.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        let steps = quitSteps(for: rest, frontApp: frontApp)
        return steps.isEmpty ? nil : steps
    }
    return nil
}

/// Safety check 1 + 2 for a decided element: the shuffled-tree consistency
/// check, then the high-risk naming check. A weak second pick of the same
/// control can still go to the planner if the high-risk check passes.
func safetyQuestion(
    index: Int, element: Element, model: any Model, modelElements: [ModelElement],
    args: ActArgs, note: inout String?, timings: inout Timings
) throws -> (question: String, requiresAnswer: Bool, isDisputed: Bool)? {
    guard !args.noSafetyCheck else { return nil }
    // Safety check 1: the shuffled-tree consistency check.
    let safetyStarted = DispatchTime.now()
    let shuffled = try model.decideShuffled(modelElements, task: args.task, shortlist: args.shortlist)
    timings.safetyMs = elapsedMsPublic(safetyStarted)
    let question = "Did you mean \(element.label)? Reply yes or no."
    if shuffled.index != index {
        let other = shuffled.index.flatMap { $0 < modelElements.count ? modelElements[$0].label : nil }
        let note0 = "safety: the shuffled tree disagreed (picked \(other ?? "?") p = \(rustDoubleString(shuffled.p)))"
        note = note.map { "\($0); \(note0)" } ?? note0
        return (question, true, true)
    }
    // Safety check 2: a high-risk label the request never names.
    if isHighRisk(element) && !requestNamesElement(task: args.task, element: element) {
        let note0 = "safety: \(element.label) is high-risk and the request does not name it"
        note = note.map { "\($0); \(note0)" } ?? note0
        return (question, true, false)
    }
    if shuffled.p < args.threshold {
        noteAppend(&note, "safety: the shuffled tree was unsure (p = \(rustDoubleString(shuffled.p)))")
        return (question, false, false)
    }
    return nil
}

/// Fingerprint of a walked tree: tells whether the screen changed between a
/// speculative decide and the moment its result is consumed (round 10).
public func treeFingerprint(_ elements: [Element]) -> String {
    elements.map { "\($0.id)\u{1f}\($0.role)\u{1f}\($0.label)\u{1f}\($0.on.map(String.init) ?? "")" }.joined(separator: "\u{1e}")
}

/// Bring a model decision made on an earlier tree up to date with the screen
/// as it is now: the element is found again by identity (never by its
/// positional id), its coordinates are refreshed and the safety checks run
/// against the new tree. `nil` when the element is gone or ambiguous - the
/// caller decides again.
public func refreshDecision(
    _ decision: Decision, freshElements: [Element], args: ActArgs,
    model: inout (any Model)?, timings: inout Timings
) throws -> Decision? {
    guard let element = decision.element else { return decision }
    let top = screenCandidates(freshElements, task: args.task).top
    guard case .found(let current) = relocate(element, in: top),
        let index = top.firstIndex(where: { $0.id == current.id })
    else { return nil }
    if model == nil {
        model = try spawnModel(
            model: args.model, litertLib: args.litertLib, dispatchDir: args.dispatchDir
        )
    }
    let modelElements = top.map { ModelElement(role: $0.role, label: $0.label) }
    var refreshed = decision
    let question = try safetyQuestion(
        index: index, element: current, model: model!,
        modelElements: modelElements, args: args, note: &refreshed.note, timings: &timings
    )
    refreshed.follow(current)
    if question != nil { refreshed.needsConfirmation = true }
    return refreshed
}

/// Append a story line to the decision note.
func noteAppend(_ note: inout String?, _ text: String) {
    note = note.map { "\($0); \(text)" } ?? text
}

/// Fallback 1 for an unsure router: score the frontmost app's keymap
/// descriptions with the same likelihood scoring as element picks; a
/// description winning at the threshold becomes the keystroke. `nil` when
/// nothing clears it - the caller then tries the element fallback.
func keymapFallback(
    _ model: any Model, args: ActArgs, keymap: Keymap?, frontApp: FrontAppInfo?,
    note: inout String?, timings: inout Timings
) throws -> Decision? {
    let table = keymap ?? Keymap(
        browsers: [], commands: [:], descriptions: [:], path: URL(fileURLWithPath: "/nonexistent")
    )
    let candidates = shortcutCandidates(keymap: table, frontApp: frontApp)
    guard !candidates.isEmpty else { return nil }
    let shortcutElements = candidates.map { ModelElement(role: "Shortcut", label: $0.description) }
    let decision = try model.decideShortcuts(shortcutElements, task: args.task, shortlist: nil)
    timings.decideMs = decision.decideMs
    guard let index = decision.index, index < candidates.count,
          decision.p >= args.threshold
    else {
        noteAppend(&note, "keymap fallback: answered none with p = \(rustDoubleString(decision.p))")
        return nil
    }
    let candidate = candidates[index]
    var result = baseDecision(
        task: args.task, stage: .model, element: nil, click: nil,
        p: decision.p, timings: timings, note: note
    )
    noteAppend(
        &note,
        "keymap fallback: \(candidate.command) -> \(candidate.combo.keys) at p = \(rustDoubleString(decision.p))"
    )
    result.actions = [.press(candidate.combo)]
    return result
}

/// Fallback 2 for an unsure router: the element decision under the strict
/// gate. A click is accepted only when the request is navigation/selection
/// type - or the element's label states the operation verb - the pick clears
/// the threshold, and both safety checks pass. A related element that the
/// verification conversation then says does not perform the request asks
/// instead of clicking.
func elementFallback(
    _ model: any Model, args: ActArgs, elements: [Element], modelElements: [ModelElement],
    note: inout String?, timings: inout Timings
) throws -> Decision? {
    let decision = try decideElement(model, args: args, elements: modelElements, timings: &timings)
    guard let index = decision.index, index < elements.count else {
        noteAppend(&note, "element fallback: answered none with p = \(rustDoubleString(decision.p))")
        return nil
    }
    let element = elements[index]
    // The strict gate: an operation verb ("send", "empty", "delete") clicks
    // an element only when its label states the operation itself.
    if !isSelectionRequest(args.task), !labelStatesOperation(element.label) {
        noteAppend(&note, "element fallback: \(element.label) does not state the operation")
        return nil
    }
    guard decision.p >= args.threshold else {
        noteAppend(
            &note,
            "element fallback: picked \(element.label) with p = \(rustDoubleString(decision.p)) (threshold \(rustDoubleString(args.threshold)))"
        )
        return nil
    }
    let askQuestion = try safetyQuestion(
        index: index, element: element, model: model, modelElements: modelElements,
        args: args, note: &note, timings: &timings
    )
    let (x, y) = element.center
    var result = baseDecision(
        task: args.task, stage: .model, element: element,
        click: Click(x: x, y: y), p: decision.p, timings: timings, note: note
    )
    if let askQuestion {
        result.askForClarification(askQuestion.question, requiresAnswer: askQuestion.requiresAnswer, isDisputed: askQuestion.isDisputed)
        return result
    }
    // Verification: does clicking this element perform the request?
    let verifyStarted = DispatchTime.now()
    let verification = try model.verify(label: element.label, role: element.role, task: args.task)
    timings.verifyMs = elapsedMsPublic(verifyStarted)
    if verification.pYes >= args.threshold {
        noteAppend(
            &note,
            "element fallback verified: clicking \(element.label) performs the request (p = \(rustDoubleString(verification.pYes)))"
        )
        result.actions = [.click(element: element, x: x, y: y)]
    } else {
        noteAppend(
            &note,
            "element fallback: verification said no for \(element.label) (p = \(rustDoubleString(verification.pYes)))"
        )
        // Clicking New Note can start "create a note that says hello"
        // without performing the whole request. Let the planner try.
        result.actions = [.ask(question: "Did you mean \(element.label)? Reply yes or no.")]
    }
    return result
}

// ---------------------------------------------------------------------------
// The unsure-router fallbacks: selection vs operation verbs
// ---------------------------------------------------------------------------

/// Verbs that ask for navigation or selection: the strict element fallback
/// accepts a related element for these ("show me a map" -> Maps).
public let SELECTION_VERBS: Set<String> = [
    "show", "go", "open", "select", "pick", "choose", "click", "tap",
    "focus", "switch", "view", "bring", "reveal",
]

/// Operation verbs: the request acts on an object. The fallback clicks a
/// related element only when the element's label states the operation itself
/// ("share the page" -> a "Share" button that states it).
public let OPERATION_VERBS: Set<String> = [
    "send", "empty", "delete", "remove", "quit", "close", "exit", "buy",
    "pay", "purchase", "submit", "share", "move", "rename", "archive",
    "unarchive", "forward", "reply", "compose", "clear", "reset", "erase",
    "mark", "duplicate", "export", "import", "attach", "print", "order",
    "checkout", "transfer", "publish", "post", "turn", "play", "accept",
]

/// True when the request's first word asks for navigation or selection
/// ("show me a map", "open the third search result", a bare noun phrase)
/// rather than an operation on an object ("send a message", "empty the
/// trash").
public func isSelectionRequest(_ task: String) -> Bool {
    let first = words(task).first ?? ""
    if SELECTION_VERBS.contains(first) { return true }
    if OPERATION_VERBS.contains(first) { return false }
    return true
}

/// True when the element's label states one of the operation verbs itself
/// ("Empty Trash" for "empty the trash", "Share" for "share the page").
public func labelStatesOperation(_ label: String) -> Bool {
    let labelWords = Set(words(label))
    return OPERATION_VERBS.contains { labelWords.contains($0) }
}

/// Verbs whose requests express a keyboard-style intent: when both unsure-
/// router fallbacks pass, the keystroke wins for these ("go to the previous
/// page", "clear the calculator"); the click wins otherwise.
public let KEYBOARD_VERBS: Set<String> = [
    "go", "back", "forward", "switch", "reload", "undo", "redo",
    "zoom", "scroll", "press", "find", "clear", "reset",
]

/// True when the request's first word asks for a keyboard-style intent.
public func isKeyboardIntent(_ task: String) -> Bool {
    KEYBOARD_VERBS.contains(words(task).first ?? "")
}

// ---------------------------------------------------------------------------
// Field targeting and the typing payload gate
// ---------------------------------------------------------------------------

/// Nouns that name a field: a mention, never text to type.
public let FIELD_NOUNS: Set<String> = ["field", "box", "bar", "url", "address", "search"]

/// Typing verbs whose object is the payload to type.
public let TYPING_VERB_PREFIXES = ["type ", "write ", "enter ", "fill in ", "fill out ", "input ", "search for ", "look up "]

/// A search request ("search for an iPhone", "look up flights"): typed into
/// the page's own search box when there is one, then submitted.
public func isSearchRequest(_ task: String) -> Bool {
    let lowered = Language.inEnglish(task.trimmingCharacters(in: .whitespacesAndNewlines)).lowercased()
    return lowered.hasPrefix("search for ") || lowered.hasPrefix("look up ")
}

/// The query a search request types: dictation's trailing punctuation and a
/// leading article dropped ("an iPhone." -> "iPhone").
public func searchQuery(_ payload: String) -> String {
    var query = payload.trimmingCharacters(in: .whitespacesAndNewlines)
    while let last = query.last, ".,!?;:".contains(last) { query.removeLast() }
    for article in ["a ", "an ", "the "] where query.lowercased().hasPrefix(article) {
        let rest = String(query.dropFirst(article.count)).trimmingCharacters(in: .whitespaces)
        if !rest.isEmpty { query = rest }
        break
    }
    return query
}

/// Browser address bars by their AX labels (Safari, Chrome, Firefox, Arc,
/// Edge): a search request prefers the page's own search box over these.
let ADDRESS_BAR_LABELS: Set<String> = [
    "smart search field", "address and search bar", "search or enter address",
    "search google or enter address",
    "search with google or enter address", "address bar", "search or type a url",
    "search or type url", "search or enter website name",
]

/// Words that mark a site's search box, across the languages sites use.
let SEARCH_FIELD_WORDS: Set<String> = [
    "search", "szukaj", "wyszukaj", "suche", "suchen", "buscar", "busca",
    "rechercher", "recherche", "cerca", "cercare", "pesquisar", "pesquisa",
    "zoeken", "sök", "søg", "hledat", "поиск", "найти", "検索", "搜索", "검색",
]

/// True when the label names a browser address bar, including Firefox's
/// "Search with <Engine> or enter address" phrasing for any default engine.
func isAddressBarLabel(_ label: String) -> Bool {
    let plain = plainText(label)
    if ADDRESS_BAR_LABELS.contains(plain) { return true }
    return plain.hasPrefix("search ") && plain.hasSuffix(" or enter address")
}

/// The page's own search box: the first enabled text field that is not the
/// browser's address bar and whose label reads as a search box.
public func searchFieldTarget(_ elements: [Element]) -> Element? {
    elements.first { element in
        guard element.enabled, isTextField(element.role),
            !isAddressBarLabel(element.label)
        else { return false }
        let labelWords = Set(plainText(element.label).split(separator: " ").map(String.init))
        return !labelWords.isDisjoint(with: SEARCH_FIELD_WORDS)
    }
}

/// True when the phrase only mentions a field ("the URL box", "address bar",
/// "search field") rather than carrying text to type.
public func isFieldMention(_ phrase: String) -> Bool {
    let phraseWords = Set(words(phrase))
    return !phraseWords.isDisjoint(with: FIELD_NOUNS)
}

/// The explicit typing payload of a request: quoted text anywhere in it, or
/// the object of a typing verb (`type X`, `write X`, `enter X`, `fill in X`,
/// `search for X` into a known field). `nil` when the request carries no text
/// to type - the type route then focuses a field or asks instead of inventing
/// text.
public func typingPayload(_ task: String) -> String? {
    if let quoted = quotedString(task), !quoted.isEmpty { return quoted }
    let trimmed = Language.inEnglish(task.trimmingCharacters(in: .whitespacesAndNewlines))
    let lowered = trimmed.lowercased()
    for prefix in TYPING_VERB_PREFIXES {
        guard lowered.hasPrefix(prefix) else { continue }
        let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
        guard !rest.isEmpty else { return nil }
        // "type hello into the notes field": the tail names the target field.
        var head = rest
        for separator in [" into ", " in "] {
            if let range = rest.range(of: separator, options: .caseInsensitive) {
                head = String(rest[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                break
            }
        }
        guard !head.isEmpty else { return nil }
        if isFieldMention(head) { return nil }
        return head
    }
    return nil
}

/// Roles a typing or focus request can land in.
public func isTextField(_ role: String) -> Bool {
    role == "AXTextField" || role == "AXTextArea" || role == "AXSearchField" || role == "AXComboBox"
}

/// The field a typing or focus request lands in: the text-role element whose
/// label shares the most words with the task (ties: tree order); else the
/// first ordinary text field in the tree, falling back to a combobox and
/// finally a browser's address bar. The word "field" itself says nothing about
/// which one.
public func fieldTarget(_ elements: [Element], task: String) -> Element? {
    let taskWords = Set(words(task))
    var best: (score: Int, index: Int)?
    for (index, element) in elements.enumerated() where element.enabled && isTextField(element.role) {
        let shared = words(element.label).filter { taskWords.contains($0) }
        let telling = shared.filter { !["field", "box", "bar"].contains($0) }.count
        let isAddressBar = isAddressBarLabel(element.label)
        let penalty = telling == 0 ? (isAddressBar ? 2 : (element.role == "AXComboBox" ? 1 : 0)) : 0
        let score = telling * 2 - penalty
        if let best, score <= best.score { continue }
        best = (score, index)
    }
    if let best { return elements[best.index] }
    return elements.first { $0.enabled && isTextField($0.role) }
}

// ---------------------------------------------------------------------------
// The press route's shortcut scoring
// ---------------------------------------------------------------------------

/// One keymap shortcut as a scoring candidate: the command, its combination,
/// and the natural phrasing the request is scored against.
public struct ShortcutCandidate {
    public var command: String
    public var combo: KeyCombo
    public var description: String
}

/// The frontmost app's keymap entries as shortcut candidates, in sorted
/// command order. A request for a shortcut is scored against these like
/// element labels; `none` is the decide call's own out.
public func shortcutCandidates(keymap: Keymap, frontApp: FrontAppInfo?) -> [ShortcutCandidate] {
    let table = keymap.table(bundleId: frontApp?.bundleId)
    var result: [ShortcutCandidate] = []
    for name in table.keys.sorted() {
        guard let combo = table[name], let description = keymap.description(of: name) else { continue }
        result.append(ShortcutCandidate(command: name, combo: combo, description: description))
    }
    return result
}

// ---------------------------------------------------------------------------
// The answer route's tree text
// ---------------------------------------------------------------------------

/// The tree-text answer route accepts tree text below this many characters of
/// labels, and the route fails rather than falling back to a live capture.
public let TREE_ANSWER_MIN_CHARS = 120
/// Answer conversations cap here: about 40 words of plain text. The model was
/// tuned with "at most 60 words"; asking for 40 gave shorter answers, and no
/// new mistakes, on the screens compared for #29.
public let TREE_ANSWER_MAX_OUTPUT_TOKENS = 72

/// When the first text of a reply arrived; it does so on the model's thread.
private final class FirstTextClock: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: Double?

    var ms: Double? { lock.withLock { stored } }
    func note(_ ms: Double) { lock.withLock { stored = stored ?? ms } }
}

/// The answer route's prompt. It says whose data the screen shows and to answer
/// from the screen: without that, "What reminders do I have?" got "I do not
/// have access to your personal reminders" with the reminders in the list.
func treeAnswerPrompt(_ elements: [Element], question: String) -> String {
    var prompt = "<|turn>system\n"
    prompt += "You answer one request about a screen from its element list.\n"
    prompt += "The screen shows the user's own data.\n"
    prompt += "Screen: \(answerSummary(elements))\n"
    prompt += "Request: \(question)\n"
    prompt += "Answer from the screen in at most 40 words of plain text. Nothing else.\n"
    prompt += "<turn|>\n"
    return prompt
}

/// Answer one request from the tree text: one generate call over the
/// elements' summary, no screenshot. Throws when the tree carries too little
/// text; the caller then falls back to a vision answer or asks.
func treeTextAnswer(
    _ elements: [Element], question: String, model: any Model, progress: ReplyProgress? = nil
) throws -> AnswerResult {
    let totalChars = elements.reduce(0) { $0 + $1.label.count }
    guard totalChars >= TREE_ANSWER_MIN_CHARS else {
        throw GliderError(
            "answer route: the tree carries \(totalChars) chars of labels, below the \(TREE_ANSWER_MIN_CHARS) needed to answer from text"
        )
    }
    let prompt = treeAnswerPrompt(elements, question: listQuestion(question, on: elements) ?? question)
    let started = DispatchTime.now()
    let first = FirstTextClock()
    let text = try model.generate(prompt, maxTokens: TREE_ANSWER_MAX_OUTPUT_TOKENS) { text in
        first.note(elapsedMsPublic(started))
        progress?(text)
    }
    let totalMs = elapsedMsPublic(started)
    return AnswerResult(text: text, firstTokenMs: first.ms ?? totalMs, totalMs: totalMs)
}

/// Run the cascade for one task. A warm model (batch mode) is passed in and
/// prepared as soon as the tree is known; `nil` spawns one from `args` on the
/// first task that reaches the model stage.
public func cascadeRun(_ args: ActArgs, model: inout (any Model)?) throws -> Decision {
    var args = args
    args.task = CustomWords.apply(args.task)
    let totalStarted = DispatchTime.now()
    var timings = Timings()

    // Tree: live AX walk or a tree file.
    var elements: [Element]
    var liveFront: (name: String, pid: Int32)?
    let treeStarted = DispatchTime.now()
    if let treeFile = args.treeFile {
        elements = try parseTreeFile(treeFile)
        timings.axWalkMs = elapsedMsPublic(treeStarted)
    } else {
        let tree = try liveTree()
        elements = tree.elements
        liveFront = tree.app
        timings.axWalkMs = tree.walkMs
    }
    let walked = elements
    // The decide prompt addresses at most 51 single-token ids.
    if elements.count > maxModelIds {
        let screen = screenCandidates(elements, task: args.task)
        elements = screen.top
        args.overflow = screen.overflow
    }
    let frontApp = frontAppInfo(args: args, live: liveFront)
    if let pid = liveFront?.pid {
        if let decision = cascadeRules(
            args, elements: elements, frontApp: frontApp, timings: &timings, totalStarted: totalStarted
        ) { return decision }
        if let decision = menuDecision(
            args.task, screen: walked, frontApp: frontApp, timings: timings, totalStarted: totalStarted,
            menus: { closedMenuCommands(pid: pid) }
        ) { return decision }
    }
    return try cascadeDecide(
        args, elements: elements, frontApp: frontApp,
        model: &model, timings: &timings, totalStarted: totalStarted
    )
}

/// The stages that need no model: instant layer, rule match, display,
/// creation and search requests, app implication and follow-up context.
/// `nil` when the request needs the model. Callers that may still be loading
/// the model run this first, so an instant command never waits for it.
public func cascadeRules(
    _ args: ActArgs, elements: [Element], frontApp: FrontAppInfo?,
    timings: inout Timings, totalStarted: DispatchTime
) -> Decision? {
    var args = args
    args.task = CustomWords.apply(args.task)
    var note: String?
    return ruleStages(
        args, phrase: requestPhrase(args.task), elements: elements, frontApp: frontApp,
        keymap: try? Keymap.load(), note: &note, timings: &timings, totalStarted: totalStarted
    )
}

/// The request's match phrase; the request itself when normalizing leaves
/// nothing.
private func requestPhrase(_ task: String) -> String {
    let phrase = normalizePhrase(task)
    return phrase.isEmpty ? task.trimmingCharacters(in: .whitespacesAndNewlines) : phrase
}

private func ruleStages(
    _ args: ActArgs, phrase: String, elements: [Element], frontApp: FrontAppInfo?,
    keymap: Keymap?, note: inout String?, timings: inout Timings, totalStarted: DispatchTime
) -> Decision? {
    // Stage 0: the instant layer - grammar, keymap and app index, no model.
    let instantStarted = DispatchTime.now()
    if !args.skipInstant, let plan = instantPlan(args, elements: elements, keymap: keymap, frontApp: frontApp) {
        timings.ruleMs = elapsedMsPublic(instantStarted)
        var decision = baseDecision(
            task: args.task, stage: .rule, element: nil, click: nil, p: nil,
            timings: timings, note: plan.note
        )
        decision.actions = plan.steps
        decision.continues = plan.continues
        if case .click(let element, let x, let y)? = plan.steps.first {
            decision.element = element
            decision.click = Click(x: x, y: y)
        }
        var finished = finish(decision, totalStarted: totalStarted, frontApp: frontApp)
        if let confirmation = plan.confirmation {
            finished.needsConfirmation = confirmation
        }
        return finished
    }

    // Stage 1: rule match, no model.
    let matches = ruleMatches(elements, phrase: phrase)
    timings.ruleMs = elapsedMsPublic(instantStarted)
    if matches.count == 1 {
        let element = elements[matches[0]]
        let (x, y) = element.center
        var decision = baseDecision(
            task: args.task, stage: .rule, element: element,
            click: Click(x: x, y: y), p: 1.0, timings: timings, note: note
        )
        decision.actions = [.click(element: element, x: x, y: y)]
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }
    if matches.count > 1 {
        note = "rule match ambiguous (\(matches.count) elements labelled \(debugQuote(phrase)))"
    }
    // Stage 1a: a display request naming something on screen. "show me
    // the Apple menu" clicks the one menu-bar item with that title (a menu
    // is shown by opening it; the model and vision grounding are both
    // unreliable on the menu bar). "show me Google Event" points at the one
    // element labelled so, or whose label starts so (Calendar's "Google
    // Event. Starts on …") - guidance, like "where is X", not a click.
    let displayMenu = matches.isEmpty ? displayMenuMatch(elements, task: args.task) : nil
    let displayIndex = displayMenu ?? (matches.isEmpty ? displayElementMatch(elements, task: args.task) : nil)
    if let index = displayIndex {
        let element = elements[index]
        let (x, y) = element.center
        var decision = baseDecision(
            task: args.task, stage: .rule, element: element,
            click: Click(x: x, y: y), p: 1.0, timings: timings,
            note: displayMenu != nil
                ? "rule: display request for the \(element.label) menu"
                : "rule: display request for \(debugQuote(element.label))"
        )
        decision.actions = displayMenu != nil
            ? [.click(element: element, x: x, y: y)]
            // Labelled with the request's words: Calendar's AX label is a
            // whole sentence ("Google Event. Starts on …").
            : [.point(element: element, x: x, y: y, target: displayTarget(args.task) ?? element.label)]
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }

    // Stage 1a': a creation request ("compose a new message") clicks the
    // one "New X" control on screen (Mail's New Message).
    if matches.isEmpty, displayIndex == nil, let index = creationMatch(elements, task: args.task) {
        let element = elements[index]
        let (x, y) = element.center
        var decision = baseDecision(
            task: args.task, stage: .rule, element: element,
            click: Click(x: x, y: y), p: 1.0, timings: timings,
            note: "rule: creation request for \(debugQuote(element.label))"
        )
        decision.actions = [.click(element: element, x: x, y: y)]
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }

    // Stage 1a'': a search request on a page with its own search box types
    // the query there and submits it, whatever the router would pick
    // ("look up X" otherwise drifts to Find).
    if matches.isEmpty, displayIndex == nil, isSearchRequest(args.task),
        let field = searchFieldTarget(elements), let payload = typingPayload(args.task) {
        var decision = baseDecision(
            task: args.task, stage: .rule, element: field,
            click: Click(x: field.center.x, y: field.center.y), p: 1.0, timings: timings,
            note: "rule: search in \(debugQuote(field.label))"
        )
        decision.actions = [
            .type(text: searchQuery(payload), into: field),
            .press(KeyCombo(modifiers: [], key: "return")),
        ]
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }

    // Stage 1b: app implication (round 11). The request names or implies an
    // app that is not frontmost: open it first. The front app's keyword
    // rules already ran in the instant layer; the router keeps the rest.
    if let plan = impliedAppPlan(args.task, elements: elements, frontApp: frontApp) {
        var decision = baseDecision(
            task: args.task, stage: .rule, element: nil, click: nil, p: 1.0,
            timings: timings, note: plan.note
        )
        decision.actions = plan.steps
        decision.continues = plan.continues
        // "Add milk to my reminders": opening Reminders is only the start.
        if case .open? = plan.steps.first { decision.isFirstPart = true }
        if case .click(let element, let x, let y)? = plan.steps.first {
            decision.element = element
            decision.click = Click(x: x, y: y)
        }
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }

    // Stage 1c: follow-up context (round 11). Within the window, a request
    // that refers back resolves against the previous decision and this tree.
    // Of "give it a star and open the issues" this is the first part; in "open the
    // invoice and forward it" the first part does not refer back at all.
    let parts = goalParts(args.task, payload: typingPayload(args.task))
    if let context = args.followUp, context.ageMs <= FOLLOW_UP_WINDOW_MS, let part = parts.first,
        let steps = followUpPlan(context, task: part, elements: elements, frontApp: frontApp) {
        var decision = baseDecision(
            task: args.task, stage: .rule, element: nil, click: nil, p: 1.0,
            timings: timings,
            note: "follow-up: refers back to \(debugQuote(context.task)) \(Int(context.ageMs)) ms ago"
        )
        decision.actions = steps
        decision.isFirstPart = parts.count > 1
        if case .click(let element, let x, let y)? = steps.first {
            decision.element = element
            decision.click = Click(x: x, y: y)
        }
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }

    return nil
}

/// The cascade from the tree down: instant layer, rule match, router and the
/// route turns. `cascadeRun` walks the tree first; a session hands over its
/// own walk and target.
public func cascadeDecide(
    _ args: ActArgs, elements: [Element], frontApp: FrontAppInfo?,
    model: inout (any Model)?, timings: inout Timings, totalStarted: DispatchTime
) throws -> Decision {
    if let decision = switchDecision(args, elements: elements + args.overflow, frontApp: frontApp, timings: timings) {
        return finish(decision, totalStarted: totalStarted, frontApp: frontApp)
    }
    var decision = try decideStages(
        args, elements: elements, frontApp: frontApp, model: &model, timings: &timings,
        totalStarted: totalStarted
    )
    guard decision.stage == .model, case .click(let picked, _, _)? = decision.actions.first else { return decision }
    switch settleTwin(picked, in: elements + args.overflow, task: args.task) {
    case .settled(let element):
        decision.follow(element)
        // "Turn off the startup sound" with "Play sound on startup" off.
        if let wanted = goalParts(args.task, payload: nil).first.flatMap(switchRequest), isSwitch(element),
            element.on == wanted.on {
            decision.actions = [.answer(text: alreadySet(element))]
            decision.needsConfirmation = false
        }
    case .ambiguous(let count):
        decision.askForClarification(twinQuestion(picked, count: count))
        decision.needsConfirmation = false
        noteAppend(&decision.note, "\(count) controls are called \(picked.label)")
    }
    return decision
}

/// A request for a switch that is on screen needs no model: the switch says
/// whether there is anything to do.
private func switchDecision(
    _ args: ActArgs, elements: [Element], frontApp: FrontAppInfo?, timings: Timings
) -> Decision? {
    let parts = withSharedSwitchVerb(goalParts(args.task, payload: nil))
    guard let wanted = parts.first.flatMap(switchRequest),
        let element = switchNamed(wanted, in: elements, done: [], appName: frontApp?.name), element.enabled
    else { return nil }
    var decision = baseDecision(
        task: args.task, stage: .rule, element: element,
        click: Click(x: element.center.x, y: element.center.y), p: nil, timings: timings,
        note: "switch is \(element.on == true ? "on" : "off")"
    )
    if element.on != wanted.on {
        decision.actions = [.click(element: element, x: element.center.x, y: element.center.y)]
        // The live loop looks whether it switched, and goes on.
        decision.isFirstPart = true
    } else if parts.count == 1 {
        decision.actions = [.answer(text: alreadySet(element))]
    } else {
        // Nothing to do for this part; the live loop goes on with the rest.
        decision.actions = [.decline(reason: alreadySet(element))]
    }
    return decision
}

private func decideStages(
    _ args: ActArgs, elements: [Element], frontApp: FrontAppInfo?,
    model: inout (any Model)?, timings: inout Timings, totalStarted: DispatchTime
) throws -> Decision {
    var args = args
    args.task = CustomWords.apply(args.task)
    var note: String?
    let phrase = requestPhrase(args.task)
    let keymap = try? Keymap.load()

    // Stages 0-1: no model, and no model preparation either - an instant
    // command must not pay a prefill it never uses.
    if let decision = ruleStages(
        args, phrase: phrase, elements: elements, frontApp: frontApp, keymap: keymap,
        note: &note, timings: &timings, totalStarted: totalStarted
    ) {
        return decision
    }
    let modelElements = elements.map { ModelElement(role: $0.role, label: $0.label) }

    // Stages 2–3: the local model (started only when needed).
    if model == nil {
        model = try spawnModel(
            model: args.model, litertLib: args.litertLib, dispatchDir: args.dispatchDir
        )
    }
    let activeModel = model!
    timings.loadMs = try activeModel.ensureReady()
    // Base tree prefill is deferred until `.click` or `elementFallback` so
    // non-click routes never pay a wasted prefill.

    // Stage 2: the router - one short call, then the route's turn.
    let summary = routerSummary(elements)
    let routerStarted = DispatchTime.now()
    do {
        _ = try activeModel.prepareRouter(appName: frontApp?.name, summary: summary)
        let routeDecision = try activeModel.route(args.task)
        timings.routeMs = elapsedMsPublic(routerStarted)
        let route = routeDecision.route
        note = note.map {
            "\($0); router: \(route?.rawValue ?? "?") p = \(rustDoubleString(routeDecision.p))"
        } ?? "router: \(route?.rawValue ?? "?") p = \(rustDoubleString(routeDecision.p))"

        guard let route, routeDecision.p >= args.routeThreshold else {
            // A question is answered, never clicked: "What emails do I have?"
            // must not open the inbox it asks about.
            if asksToBeTold(args.task) {
                return try routeTurn(
                    .answer, activeModel, args: args, elements: elements,
                    modelElements: modelElements, phrase: phrase, summary: summary,
                    note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
                )
            }
            // The router is unsure between routes: run both fallbacks - the
            // keymap description scoring and the strict element decision -
            // and take the one that clears the threshold. When both pass, a
            // keyboard-style intent prefers the keystroke; otherwise the
            // click wins.
            var keyboard: Decision?
            var click: Decision?
            if let decision = try keymapFallback(
                activeModel, args: args, keymap: keymap, frontApp: frontApp,
                note: &note, timings: &timings
            ) {
                keyboard = decision
            }
            if let decision = try elementFallback(
                activeModel, args: args, elements: elements, modelElements: modelElements,
                note: &note, timings: &timings
            ) {
                click = decision
            }
            var fallback: Decision?
            if let keyboard, let click {
                fallback = isKeyboardIntent(args.task) ? keyboard : click
            } else {
                fallback = keyboard ?? click
            }
            if var fallback {
                // The fallbacks appended their notes to `note` after building
                // their decisions; carry the accumulated note onto the winner.
                fallback.note = note
                fallback.route = route?.rawValue
                return finish(fallback, totalStarted: totalStarted, frontApp: frontApp)
            }
            // Only a click: "play the video" is no reason to search for a point.
            if Language.clickTarget(args.task) != nil, looksAtScreen(args, route: .decline) {
                var looked = try routeTurn(
                    .click, activeModel, args: args, elements: elements, modelElements: modelElements,
                    phrase: phrase, summary: summary, note: note, timings: &timings,
                    frontApp: frontApp, totalStarted: totalStarted,
                    skipElementDecide: true
                )
                switch looked.actions.first {
                case .clickPoint?:
                    looked.needsConfirmation = true
                    return looked
                case .click?:
                    return looked
                default:
                    if looked.requiresAnswer || looked.visionSkipped { return looked }
                }
            }
            var result = baseDecision(
                task: args.task, stage: .model, element: nil, click: nil, p: nil,
                timings: timings, note: note
            )
            result.route = route?.rawValue
            result.actions = [.ask(question: unsureQuestion(args.task))]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        return try routeTurn(
            route, activeModel, args: args, elements: elements,
            modelElements: modelElements, phrase: phrase, summary: summary,
            note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
        )
    } catch {
        // A failed route falls back to the ask step, not a harness failure.
        timings.routeMs = elapsedMsPublic(routerStarted)
        let failure = "router failed (\(error))"
        note = note.map { "\($0); \(failure)" } ?? failure
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.actions = [.ask(question: unsureQuestion(args.task))]
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    }
}

/// The route's turn: the click route decides against the tree (with the two
/// safety checks and the vision fallback); every other route produces its
/// step from one short model call.
func routeTurn(
    _ route: Route, _ model: any Model, args: ActArgs, elements: [Element],
    modelElements: [ModelElement], phrase: String, summary: String, note: String?,
    timings: inout Timings, frontApp: FrontAppInfo?, totalStarted: DispatchTime,
    skipElementDecide: Bool = false
) throws -> Decision {
    var note = note
    func ask(_ question: String) -> Decision {
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.route = route.rawValue
        result.actions = [.ask(question: question)]
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    }

    switch route {
    case .click:
        let primaryDecision: ModelDecision?
        if skipElementDecide {
            primaryDecision = nil
        } else {
            primaryDecision = try decideElement(model, args: args, elements: modelElements, timings: &timings)
        }
        if primaryDecision == nil || primaryDecision?.index == nil || (primaryDecision?.p ?? 0) < args.threshold,
            let found = try overflowPick(model, args: args, note: &note, timings: &timings) {
            let (x, y) = found.element.center
            var result = baseDecision(
                task: args.task, stage: .model, element: found.element,
                click: Click(x: x, y: y), p: found.p, timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.click(element: found.element, x: x, y: y)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        if let decision = primaryDecision {
            if let index = decision.index, decision.p >= args.threshold, index < elements.count {
                let element = elements[index]
                let askQuestion = try safetyQuestion(
                    index: index, element: element, model: model, modelElements: modelElements,
                    args: args, note: &note, timings: &timings
                )
                let (x, y) = element.center
                var result = baseDecision(
                    task: args.task, stage: .model, element: element,
                    click: Click(x: x, y: y), p: decision.p, timings: timings, note: note
                )
                result.route = route.rawValue
                if let askQuestion {
                    result.askForClarification(askQuestion.question, requiresAnswer: askQuestion.requiresAnswer, isDisputed: askQuestion.isDisputed)
                } else {
                    result.actions = [.click(element: element, x: x, y: y)]
                }
                return finish(result, totalStarted: totalStarted, frontApp: frontApp)
            }
            // Below the threshold, or no element: the request must name a visible
            // target for vision grounding to take over.
            if let index = decision.index {
                note = note.map {
                    "\($0); model stage: picked \(elements[index].label) with p = \(rustDoubleString(decision.p)) (threshold \(rustDoubleString(args.threshold)))"
                } ?? "model stage: picked \(elements[index].label) with p = \(rustDoubleString(decision.p)) (threshold \(rustDoubleString(args.threshold)))"
            } else {
                note = note.map {
                    "\($0); model stage: answered none with p = \(rustDoubleString(decision.p))"
                } ?? "model stage: answered none with p = \(rustDoubleString(decision.p))"
            }
        }
        if looksAtScreen(args, route: .click), !args.noVision {
            let source = try visionSource(args: args, timings: &timings)
            let groundKey = try VisionCache.key(imagePath: source.path, target: phrase)
            let point: GroundPoint
            if let cached = args.visionCache?.ground(groundKey) {
                // The screen region is unchanged: reuse the grounding.
                point = cached
            } else if let written = try writtenTarget(
                phrase, source: source, timings: &timings,
                model: model, task: args.task, threshold: args.threshold
            ) {
                point = written
                args.visionCache?.storeGround(groundKey, point)
            } else if !namesVisibleTarget(args.task) {
                // Only its text was worth a look: a guessed point is not.
                if let dir = source.captureDir { try? FileManager.default.removeItem(at: dir) }
                return ask("Which element did you mean?")
            } else {
                let groundStarted = DispatchTime.now()
                do {
                    point = try model.ground(image: source.path, target: phrase)
                } catch {
                    // A ground the model refuses to answer is a miss, not a failure.
                    let failure = "vision stage: ground failed (\(error))"
                    note = note.map { "\($0); \(failure)" } ?? failure
                    if let dir = source.captureDir { try? FileManager.default.removeItem(at: dir) }
                    return finish(
                        baseDecision(task: args.task, stage: .none, element: nil, click: nil, p: nil, timings: timings, note: note),
                        totalStarted: totalStarted
                    )
                }
                timings.groundMs = elapsedMsPublic(groundStarted)
                args.visionCache?.storeGround(groundKey, point)
            }
            let local = gridToPoints(y: point.y, x: point.x, width: source.display.0, height: source.display.1)
            let clickX = source.origin.0 + local.x
            let clickY = source.origin.1 + local.y
            var result = baseDecision(
                task: args.task, stage: .vision, element: nil,
                click: Click(x: clickX, y: clickY), p: nil, timings: timings, note: note
            )
            // What is there, not what was said: "remove it" may be "Delete".
            let picked = point.raw.hasPrefix(PICKED_TEXT) ? String(point.raw.dropFirst(PICKED_TEXT.count)) : nil
            result.vision = VisionInfo(
                image: source.path, target: phrase, y: point.y, x: point.x, raw: point.raw,
                displayWidth: source.display.0, displayHeight: source.display.1
            )
            result.route = route.rawValue
            result.actions = [.clickPoint(x: clickX, y: clickY, target: picked ?? phrase)]
            if let dir = source.captureDir { try? FileManager.default.removeItem(at: dir) }
            var found = finish(result, totalStarted: totalStarted, frontApp: frontApp)
            if picked != nil { found.needsConfirmation = true }
            return found
        }
        var missed = ask("Which element did you mean?")
        missed.visionSkipped = args.noVision && looksAtScreen(args, route: .click)
        return missed
    case .press:
        if case .single(.press(let combo))? = parseRequest(args.task) {
            // "Zoom in" the grammar missed but the router recognized: the
            // grammar's press already covers "press 7" and "cmd+t".
            var result = baseDecision(
                task: args.task, stage: .model, element: nil, click: nil, p: nil,
                timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.press(combo)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        // Natural phrasings ("go to the previous page", "make the text
        // larger"): score the front app's keymap descriptions with the same
        // likelihood scoring as element picks, accepted at the threshold.
        let keymap = (try? Keymap.load()) ?? Keymap(browsers: [], commands: [:], descriptions: [:], path: URL(fileURLWithPath: "/nonexistent"))
        let candidates = shortcutCandidates(keymap: keymap, frontApp: frontApp)
        if !candidates.isEmpty {
            let shortcutElements = candidates.map { ModelElement(role: "Shortcut", label: $0.description) }
            let shortcutDecision = try model.decideShortcuts(shortcutElements, task: args.task, shortlist: nil)
            timings.decideMs = shortcutDecision.decideMs
            if let index = shortcutDecision.index, index < candidates.count,
               shortcutDecision.p >= args.threshold
            {
                let candidate = candidates[index]
                var result = baseDecision(
                    task: args.task, stage: .model, element: nil, click: nil,
                    p: shortcutDecision.p, timings: timings, note: note
                )
                result.route = route.rawValue
                result.actions = [.press(candidate.combo)]
                return finish(result, totalStarted: totalStarted, frontApp: frontApp)
            }
            note = note.map {
                "\($0); shortcuts: answered none with p = \(rustDoubleString(shortcutDecision.p))"
            } ?? "shortcuts: answered none with p = \(rustDoubleString(shortcutDecision.p))"
        }
        let reply = try model.generate(routePrompt(route, task: args.task, summary: summary), maxTokens: 24)
        if let combo = keyComboFromReply(reply), requestAllows(combo, task: args.task) {
            var result = baseDecision(
                task: args.task, stage: .model, element: nil, click: nil, p: nil,
                timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.press(combo)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        return ask(words(args.task).contains { ["press", "hit", "push", "key", "keys"].contains($0) }
            ? "Which keys?" : unsureQuestion(args.task))
    case .type:
        // Typing: the payload gate and the field target. A request that only
        // mentions a field ("focus the search field") carries no text to
        // type: fall back to the click route (focus the field) or ask.
        // "Berlin in the city field": the request says which field. Typing
        // into another one is worse than asking.
        if let named = fieldAwareParts(args.task, payload: nil).lazy.compactMap(namedFieldText).first {
            guard let field = fieldNamed(named.field, in: elements) else {
                return ask("I don't see one field called \(named.field). Which field did you mean?")
            }
            var result = baseDecision(
                task: args.task, stage: .model, element: field,
                click: Click(x: field.center.x, y: field.center.y), p: nil, timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.type(text: named.text, into: field)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        if let payload = typingPayload(args.task) {
            // A search types the query into the page's own search box when
            // it has one (Amazon's, not Safari's address bar) and submits it.
            let search = isSearchRequest(args.task)
            let target = (search ? searchFieldTarget(elements) : nil)
                ?? fieldTarget(elements, task: args.task)
            var result = baseDecision(
                task: args.task, stage: .model, element: target,
                click: target.map { Click(x: $0.center.x, y: $0.center.y) },
                p: nil, timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = search
                ? [.type(text: searchQuery(payload), into: target), .press(KeyCombo(modifiers: [], key: "return"))]
                : [.type(text: payload, into: target)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        // No payload: focus a field only when the request names one
        // ("put the cursor in the address bar"); "send a message" names no
        // field and must not land a click in whatever field comes first.
        if isFieldMention(args.task), let target = fieldTarget(elements, task: args.task) {
            var result = baseDecision(
                task: args.task, stage: .model, element: target,
                click: Click(x: target.center.x, y: target.center.y),
                p: nil, timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.click(element: target, x: target.center.x, y: target.center.y)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        return ask("Which field did you mean?")
    case .scroll:
        var direction: Direction?
        for word in words(args.task) where word == "up" || word == "down" {
            direction = Direction(rawValue: word) ?? direction
        }
        if direction == nil {
            let reply = try model.generate(routePrompt(route, task: args.task, summary: summary), maxTokens: 24)
            for word in words(reply) where word == "up" || word == "down" {
                direction = Direction(rawValue: word) ?? direction
            }
        }
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.route = route.rawValue
        if let direction {
            result.actions = [.scroll(direction: direction, amount: 1, at: nil)]
        } else {
            return ask("Scroll up or down?")
        }
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    case .open:
        // The open route may only produce `open` when the request has an
        // open-type verb; "close/quit/exit <app>" quits instead.
        guard let (verb, rest) = openVerbPrefix(args.task) else {
            // A display request the router mis-routed to open ("show me the
            // X"): turn it into a screen action — the click route, whose
            // vision grounding can click targets AX cannot label such as the
            // Apple menu — instead of asking which app was meant.
            if let target = displayTarget(args.task) {
                return try routeTurn(
                    .click, model, args: args, elements: elements,
                    modelElements: modelElements, phrase: normalizePhrase(target),
                    summary: summary, note: note, timings: &timings,
                    frontApp: frontApp, totalStarted: totalStarted
                )
            }
            let request = withoutPoliteOpening(args.task)
            for prefix in QUIT_VERB_PREFIXES where request.lowercased().hasPrefix(prefix) {
                let name = withoutPoliteEnding(String(request.dropFirst(prefix.count)))
                let steps = quitSteps(for: name, frontApp: frontApp)
                guard !steps.isEmpty else { break }
                var result = baseDecision(
                    task: args.task, stage: .model, element: nil, click: nil, p: nil,
                    timings: timings, note: note
                )
                result.route = route.rawValue
                result.actions = steps
                return finish(result, totalStarted: totalStarted, frontApp: frontApp)
            }
            let said = Language.appRequest(in: args.task).flatMap { request in
                request.verb == .open ? AppIndex.shared.resolveHeard(request.name).singleApp : nil
            }
            if let app = said ?? appToOpen(in: args.task) {
                var result = baseDecision(
                    task: args.task, stage: .model, element: nil, click: nil, p: nil,
                    timings: timings, note: note
                )
                result.route = route.rawValue
                result.actions = [.open(app: app)]
                return finish(result, totalStarted: totalStarted, frontApp: frontApp)
            }
            // "What notes do I have?" names no app to open: the router took
            // the notes for the app. Tell what the screen shows.
            if asksToBeTold(args.task) {
                return try routeTurn(
                    .answer, model, args: args, elements: elements,
                    modelElements: modelElements, phrase: phrase, summary: summary,
                    note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
                )
            }
            // "Learn piano" names no app, but may name a control on the screen.
            // Only one the model is sure of: a guessed point is not.
            var here = args
            here.noVision = true
            let found = try routeTurn(
                .click, model, args: here, elements: elements,
                modelElements: modelElements, phrase: phrase, summary: summary,
                note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
            )
            if case .click? = found.actions.first { return found }
            return ask("Which app did you mean?")
        }
        var names = openNameTokens(rest)
        if names.isEmpty { names = [rest] }
        if names.count == 1, screenHasTranslatedName(names[0], elements: elements) {
            return try routeTurn(
                .click, model, args: args, elements: elements,
                modelElements: modelElements, phrase: normalizePhrase(withoutPoliteEnding(names[0])),
                summary: summary, note: note, timings: &timings,
                frontApp: frontApp, totalStarted: totalStarted
            )
        }
        var apps: [AppRef] = []
        var firstUnresolved: String?
        for name in names {
            switch AppIndex.shared.resolveHeard(name) {
            case .found(let app):
                apps.append(app)
            case .ambiguous(let candidates):
                apps.append(candidates[0])
                firstUnresolved = name
            case .none:
                firstUnresolved = name
            }
        }
        if firstUnresolved != nil {
            let reply = try model.generate(routePrompt(route, task: args.task, summary: summary), maxTokens: 24)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if case .found(let app) = AppIndex.shared.resolve(reply) {
                if apps.isEmpty { apps = [app] } else { apps[0] = app }
                firstUnresolved = nil
            }
        }
        let _ = verb
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.route = route.rawValue
        if firstUnresolved == nil, !apps.isEmpty {
            result.actions = apps.map { .open(app: $0) }
        } else if asksToBeTold(args.task) {
            return try routeTurn(
                .answer, model, args: args, elements: elements,
                modelElements: modelElements, phrase: phrase, summary: summary,
                note: note, timings: &timings, frontApp: frontApp, totalStarted: totalStarted
            )
        } else {
            return ask(unsureQuestion(args.task))
        }
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    case .answer:
        // Answer from the tree text first (faster, no image); a live capture
        // only when the tree carries too little text.
        if let answer = try? treeTextAnswer(
            elements + args.overflow, question: args.task, model: model, progress: args.answerProgress
        ) {
            timings.answerMs = answer.totalMs
            timings.firstTextMs = elapsedMsPublic(totalStarted) - answer.totalMs + answer.firstTokenMs
            var result = baseDecision(
                task: args.task, stage: .model, element: nil, click: nil, p: nil,
                timings: timings, note: note
            )
            result.route = route.rawValue
            result.actions = [.answer(text: answer.text)]
            return finish(result, totalStarted: totalStarted, frontApp: frontApp)
        }
        guard !args.noVision else {
            var blind = ask("What is on this page?")
            blind.visionSkipped = true
            return blind
        }
        let source = try visionSource(args: args, timings: &timings)
        let answerKey = try VisionCache.key(imagePath: source.path, target: args.task)
        let answer: AnswerResult
        if let cached = args.visionCache?.answer(answerKey) {
            // The screen region is unchanged: reuse the answer.
            answer = cached
        } else {
            answer = try model.answer(image: source.path, question: args.task, progress: args.answerProgress)
            timings.answerMs = answer.totalMs
            timings.firstTextMs = elapsedMsPublic(totalStarted) - answer.totalMs + answer.firstTokenMs
            args.visionCache?.storeAnswer(answerKey, answer)
        }
        if let dir = source.captureDir { try? FileManager.default.removeItem(at: dir) }
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.route = route.rawValue
        result.actions = [.answer(text: answer.text)]
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    case .decline:
        // The router reads the tree only and declines what the tree lacks.
        // An explicit "click the …" still deserves a look at the elements
        // and at the screen itself. The router may be right that it is not
        // there, so a point found this way is always confirmed first.
        if looksAtScreen(args, route: .decline) {
            var looked = try routeTurn(
                .click, model, args: args, elements: elements, modelElements: modelElements,
                phrase: phrase, summary: summary, note: note, timings: &timings,
                frontApp: frontApp, totalStarted: totalStarted
            )
            switch looked.actions.first {
            case .clickPoint?:
                looked.needsConfirmation = true
                return looked
            case .click?:
                return looked
            default:
                // A speculation without vision must not pass for the answer.
                if looked.requiresAnswer || looked.visionSkipped { return looked }
            }
        }
        let reason = try model.generate(routePrompt(route, task: args.task, summary: summary), maxTokens: 24)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        var result = baseDecision(
            task: args.task, stage: .model, element: nil, click: nil, p: nil,
            timings: timings, note: note
        )
        result.route = route.rawValue
        result.actions = [.decline(reason: reason.isEmpty ? "Nothing on this screen matches \(phrase)." : reason)]
        return finish(result, totalStarted: totalStarted, frontApp: frontApp)
    case .ask:
        return ask(unsureQuestion(args.task))
    }
}

/// Monotonic elapsed-ms helper shared with the model layer.
public func elapsedMsPublic(_ started: DispatchTime) -> Double {
    Double(DispatchTime.now().uptimeNanoseconds - started.uptimeNanoseconds) / 1_000_000
}

/// Rust's `Display` for f64: the shortest round-trip representation.
public func rustDoubleString(_ value: Double) -> String {
    String(value)
}

/// Rust's `{:?}` for a string: quoted, with escapes.
public func debugQuote(_ text: String) -> String {
    var out = "\""
    for character in text {
        switch character {
        case "\"": out += "\\\""
        case "\\": out += "\\\\"
        case "\n": out += "\\n"
        case "\r": out += "\\r"
        case "\t": out += "\\t"
        default: out.append(character)
        }
    }
    out += "\""
    return out
}

// ---------------------------------------------------------------------------
// Model-stage helpers
// ---------------------------------------------------------------------------

/// `decide` prepares the prefix for the actual candidates. Preparing the
/// full tree first would duplicate the work and evict a cached shortlist.
private func decideElement(
    _ model: any Model, args: ActArgs, elements: [ModelElement], timings: inout Timings
) throws -> ModelDecision {
    let decision = try model.decide(elements, task: args.task, shortlist: args.shortlist)
    timings.prepareMs = (timings.prepareMs ?? 0) + decision.prefillMs
    timings.decideMs = decision.decideMs
    return decision
}

public func words(_ text: String) -> [String] {
    String(text.lowercased().map { character -> Character in
        character.isLetter || character.isNumber ? character : " "
    })
    .split(separator: " ", omittingEmptySubsequences: true)
    .map(String.init)
}

/// The elements the decide prompt can address: the best-ranked
/// `maxModelIds`, ids reassigned.
public func shortlist(_ elements: [Element], task: String) -> [Element] {
    screenCandidates(elements, task: task).top
}

func baseDecision(
    task: String, stage: Stage, element: Element?, click: Click?, p: Double?,
    timings: Timings, note: String?
) -> Decision {
    Decision(
        task: task, stage: stage, element: element, click: click, p: p,
        needsConfirmation: false, timings: timings, vision: nil, note: note
    )
}

/// The question an empty ask falls back to (round 11b): an ask must carry a
/// question the user can answer, so the ask names the request itself instead
/// of proposing nothing.
func askQuestion(task: String) -> String {
    let phrase = normalizePhrase(task)
    return phrase.isEmpty
        ? "What did you mean?"
        : unsureQuestion(task)
}

func finish(
    _ decision: Decision, totalStarted: DispatchTime, frontApp: FrontAppInfo? = nil
) -> Decision {
    var decision = decision
    // Round 11b: an ask with an empty question proposes nothing the user can
    // answer - a request that lost its words used to reach the ask route
    // with an empty phrase. The ask names the request itself instead.
    if case .ask(let question)? = decision.actions.first,
        question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    {
        decision.actions[0] = .ask(question: askQuestion(task: decision.task))
    }
    if let action = decision.actions.first {
        if case .type(let text, _) = action, isDeniedTypedText(text) {
            decision.actions = [.decline(reason: "I won't type that command.")]
            decision.needsConfirmation = false
        } else {
            decision.needsConfirmation = needsConfirmationAction(
                task: decision.task, action: action, frontAppName: frontApp?.name, bundleId: frontApp?.bundleId,
                focused: focusedField(), dialog: openDialogText()
            )
        }
    } else {
        let label = decision.element?.label ?? ""
        decision.needsConfirmation = needsConfirmation(task: decision.task, label: label)
    }
    decision.timings.totalMs = elapsedMsPublic(totalStarted)
    return decision
}
