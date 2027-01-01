import Foundation

// ---------------------------------------------------------------------------
// The live loop's planner
//
// After a live step the loop asks what comes next. The request is read as
// parts ("open mail" / "reply to the invoice"). Words settle what they can:
// a part is finished when the steps done cover it, a new item is created
// before it is filled in, a typed search is submitted. For the rest the
// model gets the part that is still open as a plain request, with the same
// decide prompt every click uses. It is trained on that prompt; asked in
// other words it answers "none".
// ---------------------------------------------------------------------------

public enum NextStep: Sendable {
    case click(Element)
    /// Text taken from the request, and its field when the request names one.
    case type(String, into: Element? = nil)
    case press(KeyCombo)
    case open(AppRef)
    /// Bring more of the list around this element into view.
    case scroll(Direction, at: Element)
    /// The request is finished.
    case complete
    /// The request leaves something open that only the person can say.
    case ask(String)
    /// It is not, or nobody can tell, and no step stands out.
    case stuck
}

public struct PlannedStep: Sendable {
    public var step: NextStep
    /// The model's probability; nil when a rule decided.
    public var p: Double?
}

/// Below this the pick is a guess, not a next step.
let nextStepThreshold = 0.5
/// Nothing is done yet that would vouch for the request, so a first pick has
/// to be surer than one in the middle of a task.
public let firstStepThreshold = 0.9

/// Phrases that mean the request carries text to type.
private let textCues = [
    "type", "write", "enter", "says", "saying", "say", "called", "named", "titled",
    "search", "look up", "find", "add", "remind", "fill", "put",
]
/// Requests whose typed text is committed with Return.
private let submitCues = ["search", "look up", "find", "add", "remind", "folder", "rename"]
private let creationWords: Set<String> = ["new", "add", "create", "make", "compose", "remind"]

/// Words that carry no part of the goal once a step has been taken: how the
/// request asks, not what it asks for.
private let askingWords: Set<String> = [
    "open", "show", "go", "get", "find", "look", "up", "check", "view", "see", "switch", "bring",
    "select", "choose", "pick", "launch", "start", "make", "create", "compose", "new", "write", "type",
    "enter", "put", "add", "search", "says", "saying", "say", "called", "named", "titled",
    "word", "text", "then", "after", "now", "about", "from", "into", "by", "or", "be", "i",
    "you", "can", "could", "please", "want", "need", "let", "web", "there", "its",
]
/// Kinds of things: "open the news page" is about "news".
let kindWords: Set<String> = [
    "page", "tab", "window", "app", "email", "mail", "message", "note", "reminder", "event",
    "repository", "repo", "link", "button", "item", "list", "file", "folder", "view", "screen",
    "website", "site", "one", "menu", "issue", "ticket", "article", "post", "document", "thread",
    "conversation", "photo", "picture", "video",
]
/// Verbs that name a control outright: only a click on it finishes the part.
private let clickVerbs: Set<String> = ["click", "tap", "press", "hit", "push", "select", "run"]

private func mentions(_ goal: String, _ cues: [String]) -> Bool {
    let padded = " " + words(goal).joined(separator: " ") + " "
    return cues.contains { padded.contains(" \($0) ") }
}

private func sameWord(_ a: String, _ b: String) -> Bool {
    if a == b { return true }
    // "receipts" / "receipt", "reminder" / "reminders"
    return min(a.count, b.count) >= 4 && (a.hasPrefix(b) || b.hasPrefix(a))
}

/// The app whose name has this very word. The index also matches loosely,
/// where "folder" finds a system helper called FolderActionsDispatcher.
private func appNamed(_ word: String) -> AppRef? {
    guard let app = AppIndex.shared.resolve(word).singleApp,
        words(app.name).contains(where: { $0 == word || $0 == word + "s" })
    else { return nil }
    return app
}

/// The goal's words no finished step accounts for.
func uncoveredWords(goal: String, done: [String], appName: String?) -> [String] {
    let covered = done.flatMap(words) + words(appName ?? "")
    return words(goal).filter { word in
        !rankingStopWords.contains(word) && !askingWords.contains(word)
            && !covered.contains { sameWord($0, word) }
    }
}

/// True when the steps done account for the whole request, by its words.
/// Strict on purpose: any other word left over goes to the model.
func isCovered(goal: String, done: [String], appName: String?) -> Bool {
    // The last step must itself be part of the request, or an unrelated
    // click could finish a request that is all filler words.
    guard let last = done.last, !last.hasPrefix("open ") || done.count == 1 else { return false }
    let goalWords = words(goal)
    let relevant = done.contains { step in
        words(step).dropFirst().contains { word in goalWords.contains { sameWord($0, word) } }
    }
    guard relevant else { return false }
    return uncoveredWords(goal: goal, done: done, appName: appName)
        .allSatisfy { word in
            // "notes" is a kind of thing, and an app still to be opened.
            kindWords.contains { sameWord($0, word) }
                && appNamed(word) == nil
        }
}

/// True when the part of the request that carries the text to type also asks
/// to submit it ("search for red shoes"). A "search" in another part does not
/// count: "type red shoes and click search" names a button.
private func submits(_ part: String, payload: String) -> Bool {
    mentions(part.replacingOccurrences(of: payload, with: " "), submitCues)
}

/// The text of a finished typing step.
private func typedText(_ step: String) -> String? {
    step.hasPrefix("type ") ? quotedString(step) : nil
}

/// A step on one of several controls with this name also says which one.
private func hasClicked(_ label: String, _ done: [String]) -> Bool {
    done.contains { $0 == "click \(label)" || $0.hasPrefix("click \(label) (") }
}

/// True when this step alone moved the window as `part` asks: with the macOS
/// command, or with a control of the app that says the same in its own words
/// ("Center Window" for "put the window in the middle").
private func movesWindow(_ step: String, _ part: String) -> Bool {
    guard step.hasPrefix("click "), let wanted = windowCommand(part)?.label else { return false }
    return hasClicked(wanted, [step]) || windowCommand(String(step.dropFirst(6)))?.label == wanted
        || (wanted == "Fill" && (hasClicked("Zoom", [step]) || hasClicked("Zoom Window", [step])))
        || isCovered(goal: part, done: [step], appName: nil)
}

private func hasTyped(_ text: String, _ done: [String]) -> Bool {
    done.contains { typedText($0) == text }
}

/// True when the steps done finish this part of the request.
func isFinished(part: String, payload: String?, done: [String], appName: String?) -> Bool {
    if let named = namedFieldText(part) { return hasTyped(named.text, done) }
    let mail = mailFieldTexts(part)
    if !mail.isEmpty {
        // The draft is there once its fields could be filled.
        guard mail.allSatisfy({ hasTyped($0.text, done) }) else { return false }
        guard let payload, part.contains(payload), !mail.contains(where: { $0.text == payload })
        else { return true }
    }
    if let payload, part.contains(payload) {
        guard let typed = done.lastIndex(where: { typedText($0) == payload }) else { return false }
        return !submits(part, payload: payload)
            || done[typed...].contains { $0.hasPrefix("press ") }
    }
    let partWords = words(part)
    if let verb = partWords.first, clickVerbs.contains(verb) {
        let named = partWords.dropFirst().filter { !rankingStopWords.contains($0) && !kindWords.contains($0) }
        if !named.isEmpty {
            return done.contains { step in
                step.hasPrefix("click ") && words(step).dropFirst().contains { word in
                    named.contains { sameWord($0, word) }
                }
            }
        }
    }
    // An app named in passing ("open mail") is done once it is in front.
    let front = words(appName ?? "")
    return (partWords.contains { front.contains($0) }
        && uncoveredWords(goal: part, done: done, appName: appName).isEmpty)
        || isCovered(goal: part, done: done, appName: appName)
}

private func wantsCreation(_ part: String) -> Bool {
    words(part).contains(where: creationWords.contains)
        || CREATION_VERBS.contains(words(part).first ?? "")
}

/// A control that makes something new, going by its label.
private func createsSomething(_ label: String) -> Bool {
    let labelWords = words(label)
    return labelWords.count >= 2 && ["new", "add", "create", "compose"].contains(labelWords[0])
}

private let undoingVerbs: Set<String> = [
    "close", "delete", "remove", "archive", "discard", "cancel", "erase", "trash", "clear", "reset",
    "unsubscribe", "block", "leave", "quit", "disconnect", "forget", "merge", "submit", "publish",
]

/// A command that ends or removes something the request does not mention.
/// With "issue" as the only word left to cover, "Close issue" fits best.
/// Risky ones are left to the confirmation: "get rid of this note" is Delete.
private func undoesSomething(_ element: Element, unasked goal: String) -> Bool {
    guard ["AXButton", "AXMenuItem"].contains(element.role), !isHighRisk(element), let verb = words(element.label).first,
        undoingVerbs.contains(verb)
    else { return false }
    return !words(goal).contains { sameWord($0, verb) }
}

/// Commands that Mac apps keep in the File menu when the window has no
/// button for them: "New Folder", "Rename".
private func fileMenuStep(_ elements: [Element], part: String, done: [String]) -> NextStep? {
    let partWords = words(part)
    let renames = partWords.first == "rename"
    guard renames || (wantsCreation(part) && partWords.contains("new")) else { return nil }
    let items = elements.filter { $0.role == "AXMenuItem" && $0.enabled }
    if !items.isEmpty {
        let hits = items.filter { item in
            let label = words(item.label)
            return renames ? label == ["rename"]
                : createsSomething(item.label) && label.dropFirst().allSatisfy(partWords.contains)
        }
        // Nothing here: do not leave the menu open.
        return hits.count == 1 ? .click(hits[0]) : .press(KeyCombo(modifiers: [], key: "escape"))
    }
    guard !done.contains("click File"),
        let menu = elements.first(where: { $0.role == "AXMenuBarItem" && $0.label == "File" })
    else { return nil }
    return .click(menu)
}

/// The control that creates what the goal wants to add ("Add Reminder" for
/// "add call mom to my reminders"), when it has not been used yet.
private func creationControl(_ elements: [Element], goal: String, done: [String]) -> Element? {
    let goalWords = words(goal)
    guard goalWords.contains(where: creationWords.contains) else { return nil }
    // "Write a new email" -> Mail's "New Message".
    if let index = creationMatch(elements, task: mailObject(goal)),
        !hasClicked(elements[index].label, done) { return elements[index] }
    return elements.first { element in
        let label = words(element.label)
        guard element.enabled, !isTextField(element.role), label.count >= 2, label.count <= 3,
            ["new", "add", "create", "compose"].contains(label[0])
        else { return false }
        return label.dropFirst().allSatisfy { word in goalWords.contains { sameWord($0, word) } }
            && !hasClicked(element.label, done)
    }
}

/// "write a new email to Dana with the subject Lunch" -> "write a new email".
private func mailObject(_ part: String) -> String {
    let cut = [" to ", " with ", " saying ", " that ", " called ", " about "]
        .compactMap { part.range(of: $0, options: .caseInsensitive)?.lowerBound }.min()
    return cut.map { String(part[..<$0]) } ?? part
}

func payloadPrompt(_ goal: String) -> String {
    """
    What exact words does this request want typed into a text field? Reply with only those words, or none.

    Request: Write a note that says red shoes
    Words: red shoes

    Request: Open the archive
    Words: none

    Request: Add water the lawn to my list
    Words: water the lawn

    Request: Search for Sam in my contacts
    Words: Sam

    Request: Reply to the budget email
    Words: none

    Request: \(goal)
    Words:
    """
}

/// The new name in "rename the budget file to Budget 2027".
private func renamed(_ goal: String) -> String? {
    guard let part = goalParts(goal, payload: nil).first(where: { words($0).first == "rename" }),
        let to = part.range(of: " to ", options: [.caseInsensitive, .backwards])
    else { return nil }
    return part[to.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D}' "))
}

/// One request's last answer to "what words should I type?". The live loop
/// uses it under the same lock as the model. Never reuse a screen decision.
public final class PlannerPayloadCache {
    fileprivate weak var model: (any Model)?
    fileprivate var last: (goal: String, asked: String, text: String?)?

    public init() {}
}

/// The text the goal wants typed; nil when it names none. The model only
/// points at it: text that is not in the request is dropped, not typed.
func goalPayload(
    _ goal: String, done: [String] = [], model: any Model, cache: PlannerPayloadCache? = nil
) throws -> String? {
    // "Click search" names a button, and "add one" was the button's label
    // when a click on it is already done: neither carries text.
    let clicked = done.filter { $0.hasPrefix("click ") }.flatMap(words)
    let typing = goalParts(goal, payload: nil).first { part in
        let partWords = words(part)
        return mentions(part, textCues) && !clickVerbs.contains(partWords.first ?? "")
            && !Set(partWords).subtracting(rankingStopWords).isSubset(of: clicked)
            && namedFieldText(part) == nil && windowCommand(part) == nil
    }
    if let new = renamed(goal) { return new }
    guard let typing else { return nil }
    if let quoted = quotedString(goal) { return quoted }
    // Ask only from the part that types on: "open the issues and find the
    // login bug" types "login bug".
    let asked = goal.range(of: typing).map { String(goal[$0.lowerBound...]) } ?? goal
    // Clicks can change which part carries text. Only reuse an answer
    // after selecting that part again, for the same request and model.
    if let last = cache?.last, cache?.model === model,
        last.goal.utf8.elementsEqual(goal.utf8), last.asked.utf8.elementsEqual(asked.utf8) {
        return last.text
    }
    let reply = try model.generate(payloadPrompt(asked), maxTokens: 32)
    let line = (reply.split(whereSeparator: \.isNewline).first.map(String.init) ?? "")
        .trimmingCharacters(in: CharacterSet(charactersIn: "\"\u{201C}\u{201D}'. "))
    // Keep the request's own spelling. Only an explicit "none" is a
    // reusable negative answer. Empty or invented text can be retried.
    let text: String?
    if line.lowercased() == "none" {
        text = nil
    } else {
        guard !line.isEmpty, let range = goal.range(of: line, options: [.caseInsensitive, .diacriticInsensitive])
        else { return nil }
        text = String(goal[range])
    }
    cache?.model = model
    cache?.last = (goal, asked, text)
    return text
}

/// The parts of a request, in order. A connector inside the text to type
/// ("milk and eggs") does not split it.
func goalParts(_ goal: String, payload: String?) -> [String] {
    var masked = goal
    if let payload, let range = masked.range(of: payload) {
        masked.replaceSubrange(range, with: String(repeating: "\u{1}", count: payload.count))
    }
    var parts = [masked]
    for connector in [" and then ", " then ", " and ", ", "] {
        parts = parts.flatMap { part -> [String] in
            var pieces: [String] = []
            var rest = part[...]
            while let range = rest.range(of: connector, options: .caseInsensitive) {
                pieces.append(String(rest[..<range.lowerBound]))
                rest = rest[range.upperBound...]
            }
            return pieces + [String(rest)]
        }
    }
    return parts.map { part in
        guard let payload, let start = part.firstIndex(of: "\u{1}"),
            let end = part.lastIndex(of: "\u{1}")
        else { return part }
        return part.replacingCharacters(in: start...end, with: payload)
    }
    .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " ,.!?")) }
    .filter { !$0.isEmpty }
}

/// The first part of "do this and then do that", nil when the request is not
/// put that way. Only an explicit "then" splits here: a bare "and" may join
/// one step's words.
public func leadingPart(_ request: String) -> String? {
    guard quotedString(request) == nil, words(request).first != "if" else { return nil }
    let cut = [" and then ", ", then ", " then "]
        .compactMap { request.range(of: $0, options: .caseInsensitive)?.lowerBound }.min()
    guard let cut else { return nil }
    let part = String(request[..<cut])
    return words(part).count >= 2 ? part : nil
}

/// The app a part asks to go to: "open notes", "go to calculator".
private func appToOpen(_ part: String, appName: String?, done: [String]) -> AppRef? {
    let partWords = words(part)
    for (before, word) in zip(partWords, partWords.dropFirst())
    where ["open", "launch", "start", "to"].contains(before) {
        let found = before == "to" ? appNamed(word) : AppIndex.shared.resolve(word).singleApp
        if let app = found, app.name != appName,
            !done.contains("open \(app.name)") {
            return app
        }
    }
    return nil
}

/// How to ask for a part. "Reply to the invoice" is two steps, and neither
/// the invoice row nor the Reply button is the whole of it: when the part
/// matches nothing, ask for its object first, and once that is open for
/// what is left ("reply").
private func phrasings(of part: String, done: [String], appName: String?) -> [String] {
    let all = uncoveredWords(goal: part, done: [], appName: appName)
    let left = uncoveredWords(goal: part, done: done, appName: appName)
    if left.isEmpty { return [part] }
    if left.count < all.count { return [part, left.joined(separator: " ")] }
    return left.count >= 2 ? [part, "open " + left.dropFirst().joined(separator: " ")] : [part]
}

/// Choose the next step of `goal` on this screen. `done` holds the finished
/// steps in history form ("click Send", `type "hello" into Body`).
/// `threshold` is what a pick of the model has to reach. `menus` reads the
/// app's closed menus.
public func planNextStep(
    goal: String, done: [String], elements: [Element], appName: String?, model: any Model,
    threshold: Double? = nil, payloadCache: PlannerPayloadCache? = nil, menus: () -> [Element] = { [] }
) throws -> PlannedStep {
    // Looking around is no progress: what it brings up has to be as clear as
    // a first step.
    let onlyLooked = done.allSatisfy(isExploring)
    let threshold = max(threshold ?? nextStepThreshold, onlyLooked && !done.isEmpty ? firstStepThreshold : 0)
    // Text that belongs to a named field is not the request's free text.
    let fieldTexts = fieldAwareParts(goal, payload: nil).flatMap { part in
        [namedFieldText(part)].compactMap { $0 } + mailFieldTexts(part)
    }.map(\.text)
    // Text already typed is in the history; no need to ask for it again.
    var payload = try done.compactMap(typedText).last { !fieldTexts.contains($0) }
        ?? goalPayload(goal, done: done, model: model, cache: payloadCache)
    if let text = payload, fieldTexts.contains(text) { payload = nil }
    let parts = withSharedSwitchVerb(fieldAwareParts(goal, payload: payload))
    // The same words may turn up again: "search for headphones and open the
    // wireless headphones" types them once, in the part that asks for it.
    let carrier = payload.flatMap { payload in
        parts.first { $0.contains(payload) && mentions($0, textCues + ["rename"]) }
            ?? parts.first { $0.contains(payload) }
    }
    func text(of part: String) -> String? { part == carrier ? payload : nil }
    if let payload, let carrier, done.last.flatMap(typedText) == payload, submits(carrier, payload: payload) {
        return PlannedStep(step: .press(KeyCombo(modifiers: [], key: "return")))
    }
    /// The same key can be asked for twice: "type A, press tab, type B, press
    /// tab" is done after two.
    func hasPressed(_ combo: KeyCombo, asOf index: Int) -> Bool {
        let asked = parts[...index].count { keyRequest($0) == combo }
        return done.count { $0 == "press \(combo.display)" } >= asked
    }
    /// So can the same move, for the windows of two apps. Each step counts for
    /// one part: in "click left and then move the window to the left" the
    /// first click on "Left" is not the move.
    func hasMoved(asOf index: Int) -> Bool {
        var steps = done.filter { $0.hasPrefix("click ") }
        for part in parts[..<index] {
            let own = steps.firstIndex { step in
                windowCommand(part) != nil ? movesWindow(step, part)
                    : isFinished(part: part, payload: text(of: part), done: [step], appName: nil)
            }
            if let own { steps.remove(at: own) }
        }
        return steps.contains { movesWindow($0, parts[index]) }
    }
    let open = parts.enumerated().filter { index, part in
        if let combo = keyRequest(part) { return !hasPressed(combo, asOf: index) }
        if windowCommand(part) != nil { return !hasMoved(asOf: index) }
        guard let wanted = switchRequest(part) else {
            // "Start Test" shares a word with "End Test". When a later
            // request names a button on screen, look for its own click.
            if index > 0, let target = Language.clickTarget(part) {
                let label = normalizeLabel(target)
                if elements.contains(where: { $0.enabled && $0.role == "AXButton" && normalizeLabel($0.label) == label }) {
                    return !hasClicked(label, done.map(normalizeLabel))
                }
            }
            return !isFinished(part: part, payload: text(of: part), done: done, appName: appName)
        }
        // The switch itself says whether it is done. Out of view, the history
        // does: it was switched, or left alone on the way to a later part.
        if let element = switchNamed(wanted, in: elements, done: done, appName: appName) {
            return element.on != wanted.on
        }
        return !hasSwitched(wanted, done) && !parts[(index + 1)...].contains { later in
            let own = words(later).filter { !words(part).contains($0) && !rankingStopWords.contains($0) }
            return done.contains { step in words(step).dropFirst().contains(where: own.contains) }
        }
    }.map(\.element)
    if open.isEmpty, !done.isEmpty || parts.contains(where: { switchRequest($0) != nil }) {
        return PlannedStep(step: .complete)
    }

    // What was just clicked is not offered again.
    let usable = elements.filter { $0.enabled && (!hasClicked($0.label, done) || isExploring("click \($0.label)")) }

    /// The "Maximize" of the app opened since is another one than the one clicked.
    func movesNextWindow(_ element: Element, _ part: String) -> Bool {
        guard element.enabled, movesWindow("click \(element.label)", part),
            let opened = done.lastIndex(where: { $0.hasPrefix("open ") })
        else { return false }
        return !hasClicked(element.label, Array(done[opened...]))
    }

    /// A click, on the right one of several controls with this name.
    func click(_ element: Element, p: Double? = nil) -> PlannedStep {
        switch settleTwin(element, in: elements, task: goal) {
        case .settled(let element): return PlannedStep(step: .click(element), p: p)
        case .ambiguous(let count): return PlannedStep(step: .ask(twinQuestion(element, count: count)), p: p)
        }
    }

    /// True for a part no step was done for yet, going by its words.
    func isUntouched(_ part: String) -> Bool {
        uncoveredWords(goal: part, done: done, appName: appName).count
            == uncoveredWords(goal: part, done: [], appName: appName).count
    }

    /// "Open the issue about X" is not "New issue", and nobody asked to send
    /// yet: such a pick has to be sure or named.
    func isUncalledFor(_ element: Element, p: Double, for part: String) -> Bool {
        // A title may start the same way: "Add dark mode" is a pull request
        // when the request asks for dark mode.
        if createsSomething(element.label), !wantsCreation(goal),
            Set(words(element.label).dropFirst()).intersection(uncoveredWords(goal: part, done: [], appName: appName)).count < 2 {
            return true
        }
        return undoesSomething(element, unasked: goal)
            || (isHighRisk(element) && !requestNamesElement(task: goal, element: element) && p < 0.9)
    }

    var weakest: Double?
    parts: for part in open {
        if let app = appToOpen(part, appName: appName, done: done) {
            return PlannedStep(step: .open(app))
        }
        // No control has to be found for a key.
        if let combo = keyRequest(part) { return PlannedStep(step: .press(combo)) }
        let wanted = switchRequest(part)
        if let wanted, let element = switchNamed(wanted, in: elements, done: done, appName: appName) {
            // One click is all it gets: if that did not switch it, another
            // one is a guess.
            guard element.enabled, !done.contains(where: { $0.hasPrefix("click \(element.label)") && $0.hasSuffix(switchNote(element)) })
            else { return PlannedStep(step: .stuck) }
            return PlannedStep(step: .click(element))
        }
        if let named = namedFieldText(part) {
            guard let field = fieldNamed(named.field, in: elements) else {
                return PlannedStep(step: .ask("I don't see one field called \(named.field). Which field did you mean?"))
            }
            return PlannedStep(step: .type(named.text, into: field))
        }
        for entry in mailFieldTexts(part) where !hasTyped(entry.text, done) {
            if let field = fieldNamed(entry.field, in: elements) {
                return PlannedStep(step: .type(entry.text, into: field))
            }
        }
        if words(part).first == "rename", !done.contains("click Rename"),
            done.contains(where: { $0.hasPrefix("click ") }),
            let step = fileMenuStep(elements, part: part, done: done) {
            return PlannedStep(step: step)
        }
        let renames = words(part).first == "rename" && !done.contains("click Rename")
        if let payload = text(of: part), !renames {
            // "find the wifi passwords" with that very row on screen.
            let named = Set(words(payload))
            if mentions(part, ["find", "look up"]), let row = usable.first(where: {
                !isTextField($0.role) && !words($0.label).isEmpty && named.isSuperset(of: words($0.label))
                    && words($0.label).count >= 2
            }) { return click(row) }
            if let control = creationControl(elements, goal: part, done: done) {
                return click(control)
            }
            if !done.contains(where: { $0.hasPrefix("click ") && createsSomething(String($0.dropFirst(6))) }),
                let step = fileMenuStep(elements, part: part, done: done) {
                return PlannedStep(step: step)
            }
            // The cursor is still in the last named field: the text itself
            // belongs in the large one.
            let body = done.compactMap(typedText).isEmpty
                ? nil : elements.first { $0.enabled && $0.role == "AXTextArea" }
            return PlannedStep(step: .type(payload, into: body))
        }
        if let control = creationControl(elements, goal: part, done: done) {
            return click(control)
        }
        if let command = menuCommand(part, screen: elements, menus: menus),
            windowCommand(part) != nil || !hasClicked(command.label, done) {
            return PlannedStep(step: .click(command))
        }
        let (offered, overflow) = screenCandidates(
            windowCommand(part) == nil ? usable
                : elements.filter { element in
                    usable.contains { $0.id == element.id } || movesNextWindow(element, part)
                },
            task: part
        )
        guard !offered.isEmpty else { continue }
        for task in phrasings(of: part, done: done, appName: appName) {
            let pick = try model.decide(
                offered.map { ModelElement(role: $0.role, label: $0.label) }, task: task, shortlist: nil
            )
            weakest = pick.p
            guard let index = pick.index, index < offered.count, pick.p >= threshold else { continue }
            let element = offered[index]
            if isUncalledFor(element, p: pick.p, for: part) { continue }
            if let wanted, isSwitch(element) {
                if isNegated(element, for: wanted) { continue }
                // Already as asked: that part is done.
                if element.on == wanted.on {
                    if part == open.last { return PlannedStep(step: .complete, p: pick.p) }
                    continue parts
                }
            }
            return click(element, p: pick.p)
        }
        // The rest of a large screen, with the checks a first step gets there.
        // That one was already looked for by the cascade.
        if !overflow.isEmpty, wanted == nil, windowCommand(part) == nil, !onlyLooked, isUntouched(part) {
            var args = ActArgs(
                task: part, treeFile: nil, image: nil, threshold: threshold, noVision: true, shortlist: nil,
                model: URL(fileURLWithPath: "/"), litertLib: nil, dispatchDir: nil // loaded already
            )
            args.overflow = overflow
            var note: String?
            var timings = Timings()
            if let found = try overflowPick(model, args: args, note: &note, timings: &timings),
                !isUncalledFor(found.element, p: found.p, for: part) {
                return click(found.element, p: found.p)
            }
        }
        // Nothing here for this part. If no step was taken yet it is still
        // ahead; otherwise the words may just differ, so try the next part.
        if onlyLooked { break }
    }
    // Look further for a part nothing was done for yet. One that is half
    // done is where it should be, and the words may just differ.
    if let part = open.first, switchRequest(part) != nil || isUntouched(part),
        let step = exploringStep(part: part, done: done, elements: usable, appName: appName) {
        return PlannedStep(step: step, p: weakest)
    }
    return PlannedStep(step: .stuck, p: weakest)
}
