import Foundation

// ---------------------------------------------------------------------------
// Which elements of a large screen the model sees, and finding one again
//
// The decide prompt addresses 51 elements; a walk collects up to 400. The
// ranking puts the likely targets first - by shared words, by words that
// mean the same on a button ("sign out" / "Log Off"), then by what can be
// acted on - and the rest stays available as overflow for the click route.
// ---------------------------------------------------------------------------

/// Words that name the same control. Each group is one concept.
private let controlSynonyms: [Set<String>] = [
    ["sign", "log", "login", "logout", "signin", "signout"],
    ["out", "off", "logout", "signout"],
    ["delete", "remove", "trash", "discard", "erase", "bin"],
    ["settings", "preferences", "options", "configuration"],
    ["search", "find", "lookup"],
    ["send", "submit"],
    ["new", "create", "add", "compose"],
    ["close", "dismiss"],
    ["edit", "modify", "change", "rename"],
    ["photo", "picture", "image"],
    ["mail", "email", "message", "messages"],
    ["reload", "refresh"],
    ["buy", "purchase", "checkout", "order"],
    ["cart", "basket", "bag"],
    ["next", "continue", "proceed", "forward"],
    ["previous", "back"],
    ["ok", "accept", "agree", "allow", "confirm"],
    ["cancel", "decline", "reject", "deny"],
    ["profile", "account"],
    ["download", "downloads", "save"],
    ["play", "resume"],
    ["pause", "stop"],
    ["favorite", "favourite", "star", "like", "bookmark"],
    ["help", "support"],
    ["share", "export"],
]

private let synonymGroups: [String: Set<Int>] = {
    var groups: [String: Set<Int>] = [:]
    for (index, group) in controlSynonyms.enumerated() {
        for word in group { groups[word, default: []].insert(index) }
    }
    return groups
}()

/// Words that carry no target: they match half of any screen.
let rankingStopWords: Set<String> = STOP_WORDS.union([
    "to", "of", "in", "on", "for", "and", "it", "me", "this", "that", "with", "is", "at",
    "please", "click", "press", "tap",
])

/// How well a label answers the request's words: shared words first, then
/// words with the same meaning, then shared stems ("receipts" / "Receipt 2").
func labelScore(_ label: String, taskWords: Set<String>) -> Int {
    var score = 0
    for word in Set(words(label)) where !rankingStopWords.contains(word) {
        if taskWords.contains(word) {
            score += 10
        } else if let groups = synonymGroups[word],
            taskWords.contains(where: { !(synonymGroups[$0]?.isDisjoint(with: groups) ?? true) }) {
            score += 6
        } else if word.count >= 2, !word.allSatisfy(\.isASCII),
            taskWords.contains(where: { $0.contains(word) }) {
            score += 8
        } else if word.count >= 4,
            taskWords.contains(where: { $0.count >= 4 && ($0.hasPrefix(word) || word.hasPrefix($0)) }) {
            score += 3
        }
    }
    return score
}

/// Rank a screen for one request. `top` fits the decide prompt with ids
/// reassigned; `overflow` is everything else, still ranked. Fields get a
/// small bonus: a typing or search request rarely names the field it needs.
public func screenCandidates(
    _ elements: [Element], task: String
) -> (top: [Element], overflow: [Element]) {
    let ids = elementIds()
    guard elements.count > maxModelIds else {
        return (withIds(elements, ids), [])
    }
    var taskWords = Set(words(task)).subtracting(rankingStopWords)
    if let target = Language.clickTarget(task) {
        taskWords.formUnion(Set(words(target)).subtracting(rankingStopWords))
    }
    let displays = activeDisplays()
    let ranked = elements.enumerated().map { index, element in
        let center = element.center
        var placed = element
        placed.walkIndex = index
        let onScreen = displays.isEmpty
            || displays.contains { $0.contains(x: center.x, y: center.y) }
        return (
            index: index,
            score: labelScore(element.label, taskWords: taskWords)
                + (element.enabled && isTextField(element.role) ? 2 : 0),
            usable: (element.enabled ? 1 : 0) + (onScreen ? 1 : 0),
            element: placed
        )
    }.sorted { a, b in
        if a.score != b.score { return a.score > b.score }
        if a.usable != b.usable { return a.usable > b.usable }
        return a.index < b.index
    }.map(\.element)
    return (
        withIds(Array(ranked.prefix(maxModelIds)), ids),
        Array(ranked.dropFirst(maxModelIds))
    )
}

private func withIds(_ elements: [Element], _ ids: [String]) -> [Element] {
    elements.enumerated().map { position, element in
        var element = element
        if position < ids.count { element.id = ids[position] }
        return element
    }
}

/// How many further screens of 51 the click route scores after a miss.
let maxOverflowBatches = 3
/// An overflow pick comes from scoring more candidates, so more chances to
/// be wrong: it needs more than the session's own threshold.
let overflowThreshold = 0.8

/// Score the rest of a large screen in batches. A pick must clear the higher
/// threshold, both safety checks and the verification question; anything
/// less stays a miss.
func overflowPick(
    _ model: any Model, args: ActArgs, note: inout String?, timings: inout Timings
) throws -> (element: Element, p: Double)? {
    let ids = elementIds()
    for batch in 0..<maxOverflowBatches {
        let slice = args.overflow.dropFirst(batch * maxModelIds).prefix(maxModelIds)
        if slice.isEmpty { return nil }
        let elements = withIds(Array(slice), ids)
        let modelElements = elements.map { ModelElement(role: $0.role, label: $0.label) }
        let decision = try model.decide(modelElements, task: args.task, shortlist: nil)
        timings.decideMs = (timings.decideMs ?? 0) + decision.prefillMs + decision.decideMs
        guard let index = decision.index, index < elements.count,
            decision.p >= max(args.threshold, overflowThreshold)
        else { continue }
        let element = elements[index]
        if try safetyQuestion(
            index: index, element: element, model: model, modelElements: modelElements,
            args: args, note: &note, timings: &timings
        ) != nil { continue }
        guard let verified = try? model.verify(
            label: element.label, role: element.role, task: args.task
        ), verified.pYes >= 0.5 else { continue }
        noteAppend(&note, "large screen: found \(element.label) in batch \(batch + 2)")
        return (element, decision.p)
    }
    return nil
}

// ---------------------------------------------------------------------------
// Controls with the same name
//
// The model sees roles and labels, so "Add to Cart" beside every product is
// one choice to it and it takes the first. The row tells them apart: the
// request names the product, and the button next to that label is meant.
// ---------------------------------------------------------------------------

enum TwinChoice {
    /// The control to use; the picked one when nothing shares its name.
    case settled(Element)
    /// This many share the name and the request does not say which.
    case ambiguous(Int)
}

/// How far a control is from a label: the empty space between them, plus how
/// far it sits off the label's line. In a tight list the next row's button is
/// only a few points further away, but half a row off the line.
private func distance(_ a: Element, _ b: Element) -> Double {
    let dx = max(0, max(a.x - (b.x + b.width), b.x - (a.x + a.width)))
    let dy = max(0, max(a.y - (b.y + b.height), b.y - (a.y + a.height)))
    return (dx * dx + dy * dy).squareRoot() + abs(a.center.y - b.center.y) / 2
}

private func overlapsColumn(_ a: Element, _ b: Element) -> Bool { a.x < b.x + b.width && b.x < a.x + a.width }

/// Cards side by side: both buttons are on one line, about equally far from
/// the name, but only one of them is in its column.
private func isOnlyOneInColumn(_ best: Element, over next: Element, for row: Element) -> Bool {
    overlapsColumn(best, row) && !overlapsColumn(next, row)
        && abs(best.center.y - next.center.y) < min(best.height, next.height) / 2
}

/// The twins by how well they fit a label, the best first. In a list of cards
/// each name stands above its own button, and may well be closer to the button
/// of the card before: unless that one is much closer, the next one down is
/// meant.
private func ranked(_ twins: [Element], for row: Element) -> [(index: Int, distance: Double)] {
    var near = twins.indices.map { (index: $0, distance: distance(twins[$0], row)) }.sorted { $0.distance < $1.distance }
    func sharesColumn(_ twin: Element) -> Bool { overlapsColumn(twin, row) }
    let first = twins[near[0].index]
    guard first.y + first.height <= row.y, sharesColumn(first),
        let below = near.firstIndex(where: { twins[$0.index].y >= row.y + row.height && sharesColumn(twins[$0.index]) }),
        near[0].distance * 2 > near[below].distance
    else { return near }
    let own = near.remove(at: below)
    // The buttons above are out; only another one below can compete.
    return [own] + near.filter { twins[$0.index].y >= row.y }
}

/// Less than this between the two nearest controls is a guess.
private let twinMargin = 8.0

/// "Archive the email" with both an Archive mailbox and an Archive button:
/// the request starts with the command, so the button is meant.
private func commandNamed(like picked: Element, in elements: [Element], task: String) -> Element {
    let label = words(picked.label)
    guard picked.role != "AXButton", label.count == 1, OPERATION_VERBS.contains(label[0]),
        goalParts(task, payload: nil).contains(where: { words($0).first == label[0] })
    else { return picked }
    let buttons = elements.filter { $0.enabled && $0.role == "AXButton" && $0.label == picked.label }
    return buttons.count == 1 ? buttons[0] : picked
}

func settleTwin(_ picked: Element, in elements: [Element], task: String) -> TwinChoice {
    let picked = commandNamed(like: picked, in: elements, task: task)
    let twins = elements.filter { $0.enabled && $0.role == picked.role && $0.label == picked.label }
    guard twins.count > 1 else { return .settled(picked) }
    // "Reminder" is on half the controls of Reminders and names no row.
    let wanted = Set(words(task)).subtracting(words(picked.label))
        .subtracting(rankingStopWords).subtracting(kindWords)
    let scored = elements.filter { $0.label != picked.label && !$0.role.hasPrefix("AXMenu") }.map { element in
        (element: element, score: Set(words(element.label)).intersection(wanted).count)
    }
    guard let best = scored.map(\.score).max(), best > 0 else { return .ambiguous(twins.count) }
    var choice: (index: Int, row: Element)?
    for (row, _) in scored.filter({ $0.score == best }) {
        let near = ranked(twins, for: row)
        // Equally close to two of them, or two rows that point at different
        // ones: the request does not say.
        guard near.count == 1 || near[1].distance - near[0].distance >= twinMargin
                || isOnlyOneInColumn(twins[near[0].index], over: twins[near[1].index], for: row),
            choice.map({ $0.index == near[0].index }) ?? true
        else { return .ambiguous(twins.count) }
        choice = (near[0].index, row)
    }
    guard let choice else { return .ambiguous(twins.count) }
    var element = twins[choice.index]
    element.context = choice.row.label
    return .settled(element)
}

// ---------------------------------------------------------------------------
// Finding a decided element again on a newer tree
// ---------------------------------------------------------------------------

public enum Relocation: Sendable {
    /// The same control, with its current frame.
    case found(Element)
    /// Several controls look like it and none is where it was.
    case ambiguous
    case missing
}

/// How far a control may shift and still be recognized by place when others
/// share its role and label.
public let relocateTolerance = 20.0

/// Find `target` on `elements`: the identical live element, else the one at
/// (nearly) the same place, else the only one with its role and label - a
/// layout shift moves a control without changing which one it is.
public func relocate(_ target: Element, in elements: [Element]) -> Relocation {
    let candidates = elements.filter { $0.role == target.role && $0.label == target.label }
    guard !candidates.isEmpty else { return .missing }
    func found(_ element: Element) -> Relocation {
        var element = element
        element.context = target.context
        return .found(element)
    }
    if let ref = target.ref,
        let same = candidates.first(where: { $0.ref?.isSame(as: ref) == true }) {
        return found(same)
    }
    func distance(_ element: Element) -> Double {
        let a = element.center, b = target.center
        return ((a.x - b.x) * (a.x - b.x) + (a.y - b.y) * (a.y - b.y)).squareRoot()
    }
    let nearest = candidates.min { distance($0) < distance($1) }!
    if candidates.count == 1 || distance(nearest) <= relocateTolerance { return found(nearest) }
    return .ambiguous
}

/// Find the very control `target` is, for a caller that chose it by its id:
/// another one of the same name, or one that took its place, will not do.
public func relocateExactly(_ target: Element, in elements: [Element]) -> Relocation {
    let same = elements.filter { element in
        guard element.role == target.role else { return false }
        if let ref = target.ref {
            // A field without a name is called by what is in it.
            return element.ref?.isSame(as: ref) == true
                && (element.label == target.label || fieldRoles.contains(element.role))
        }
        return element.label == target.label
            && hypot(element.center.x - target.center.x, element.center.y - target.center.y) <= relocateTolerance
    }
    guard let first = same.first else { return .missing }
    return same.count == 1 || target.ref != nil ? .found(first) : .ambiguous
}

extension Decision {
    /// Move the decision to its element's current frame.
    public mutating func follow(_ current: Element) {
        guard let old = element else { return }
        element = current
        click = Click(x: current.center.x, y: current.center.y)
        actions = actions.map { $0.retargeted(from: old, to: current) }
    }
}

extension PlannedAction {
    /// The element this action lands on, when it has one.
    public var targetElement: Element? {
        switch self {
        case .click(let element, _, _): return element
        case .type(_, let into): return into
        case .scroll(_, _, let at): return at
        case .drag(_, let element): return element
        case .point(let element, _, _, _): return element
        default: return nil
        }
    }

    /// The same action on the target's current element and coordinates.
    public func retargeted(to element: Element) -> PlannedAction {
        let (x, y) = element.center
        switch self {
        case .click: return .click(element: element, x: x, y: y)
        case .type(let text, .some): return .type(text: text, into: element)
        case .scroll(let direction, let amount, .some):
            return .scroll(direction: direction, amount: amount, at: element)
        case .drag(let lines, _): return .drag(lines: lines, on: element)
        case .point(.some, _, _, let target):
            return .point(element: element, x: x, y: y, target: target)
        default: return self
        }
    }

    /// Retarget only when the action lands on `old`.
    func retargeted(from old: Element, to new: Element) -> PlannedAction {
        guard let target = targetElement, target.role == old.role, target.label == old.label,
            target.x == old.x, target.y == old.y
        else { return self }
        return retargeted(to: new)
    }
}
