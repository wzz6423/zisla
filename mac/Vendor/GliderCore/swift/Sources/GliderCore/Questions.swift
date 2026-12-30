import Foundation

// ---------------------------------------------------------------------------
// Questions Glider asks, and what counts as an answer to them
//
// "Did you mean X?" names a control and takes a yes or a no. "There are 28 controls called X"
// takes the name next to the one that is meant: the answer picks the control,
// and the request that led to the question goes on with it.
// ---------------------------------------------------------------------------

/// A question that yes and no answer. Any other gets no such buttons.
public func isYesNoQuestion(_ question: String) -> Bool { question.hasPrefix("Did you mean ") }

/// For a request nothing fits: a yes would have nothing to act on.
func unsureQuestion(_ request: String) -> String {
    let request = request.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?")))
    return "I'm not sure what to do about \u{201C}\(request)\u{201D}. Can you say it another way?"
}

private let twinOpening = "controls called \u{201C}"
private let twinClosing = "\u{201D}. Say the name next to the one you mean."

func twinQuestion(_ element: Element, count: Int) -> String {
    "There are \(count) \(twinOpening)\(element.label)\(twinClosing)"
}

/// The name the controls share, when this is the question about them.
public func twinLabel(inQuestion question: String) -> String? {
    guard let start = question.range(of: twinOpening), question.hasSuffix(twinClosing) else { return nil }
    return String(question[start.upperBound...].dropLast(twinClosing.count))
}

/// Openings of a new request, beyond the verb sets of the cascade.
private let requestOpenings: Set<String> = [
    "add", "type", "write", "enter", "put", "create", "make", "search", "look", "launch", "start",
    "stop", "cancel", "set", "say", "tell", "remind", "summarize", "read", "copy", "paste", "save", "enable",
    "disable", "what", "who", "whose", "where", "when", "why", "how", "is", "are", "do", "does",
    "can", "could", "please", "hey",
]
/// Words of an answer that name nothing: "I meant the one from ...".
private let answerFiller: Set<String> = [
    "i", "mean", "meant", "want", "one", "by", "from", "with", "next", "near", "beside", "at", "s",
    "called", "named", "says", "is",
]

private func namingWords(_ answer: String) -> [String] {
    words(answer).filter { !rankingStopWords.contains($0) && !answerFiller.contains($0) }
}

/// "The Owala cup" names something; "open Safari" is a request of its own.
public func namesChoice(_ answer: String) -> Bool {
    guard let first = words(answer).first, !namingWords(answer).isEmpty else { return false }
    return !requestOpenings.contains(first) && !SELECTION_VERBS.contains(first)
        && !OPERATION_VERBS.contains(first) && !KEYBOARD_VERBS.contains(first)
        && parseRequest(answer) == nil
}

public enum TwinAnswer: Sendable {
    case chosen(Element)
    /// The answer fits none of them, or several.
    case unclear(question: String)
    /// The controls are no longer on screen.
    case gone
}

/// A yes accepts the proposed control, provided it is still there and
/// its name still identifies just one control.
public func confirmedControl(_ proposed: Element, in elements: [Element]) -> TwinAnswer {
    let matches = elements.filter { $0.enabled && $0.role == proposed.role && $0.label == proposed.label }
    if matches.count > 1 { return .unclear(question: twinQuestion(proposed, count: matches.count)) }
    guard case .found(let current) = relocateExactly(proposed, in: matches) else { return .gone }
    return .chosen(current)
}

/// The control called `label` that the answer names.
public func twinNamed(_ answer: String, label: String, in elements: [Element]) -> TwinAnswer {
    let twins = Dictionary(grouping: elements.filter { $0.enabled && $0.label == label }, by: \.role)
        .values.max { ($0.count, $1[0].role) < ($1.count, $0[0].role) } ?? []
    guard let first = twins.first, twins.count > 1 else { return .gone }
    switch settleTwin(first, in: elements, task: namingWords(answer).joined(separator: " ")) {
    case .settled(let element): return .chosen(element)
    case .ambiguous(let count): return .unclear(question: twinQuestion(first, count: count))
    }
}

/// The click an answer led to. `goesOn`: the request has more to it.
public func chosenDecision(_ element: Element, request: String, goesOn: Bool) -> Decision {
    let (x, y) = element.center
    var decision = Decision(
        task: request, stage: .rule, element: element, click: Click(x: x, y: y), p: 1.0,
        note: "the answer named \(element.context ?? element.label)",
        actions: [.click(element: element, x: x, y: y)]
    )
    decision.isFirstPart = goesOn || goalParts(request, payload: nil).count > 1
    return decision
}
