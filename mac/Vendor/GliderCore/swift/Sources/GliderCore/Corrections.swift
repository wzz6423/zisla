import Foundation

// ---------------------------------------------------------------------------
// Corrections — "open Safari, actually open Notes" is a request for Notes
//
// People correct themselves in the middle of a sentence. The rules read a
// request from its start, so they acted on the part that was taken back. This
// runs before them and leaves only what the speaker settled on; earlier steps
// ("open Mail and click Reply, no, Forward") stay.
//
// The words that announce a correction are ordinary words too ("windows with
// no tabs", "what it actually costs"). They count only after a pause, or right
// before a new command, and never inside text to be typed or sent.
// ---------------------------------------------------------------------------

private struct SpokenWord {
    /// Lowercased, without the punctuation around it.
    var core: String
    /// The speaker paused after it: it ends in punctuation.
    var pauses: Bool
    var range: Range<String.Index>
}

private func spokenWords(_ text: String) -> [SpokenWord] {
    var result: [SpokenWord] = []
    for part in text.split(whereSeparator: \.isWhitespace) {
        let core = part.lowercased().replacingOccurrences(of: "\u{2019}", with: "'")
            .trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if core.isEmpty {
            // A dash standing alone is a pause.
            if !result.isEmpty { result[result.count - 1].pauses = true }
            continue
        }
        let last = part.last!
        result.append(SpokenWord(
            core: core, pauses: ",.;:!?\u{2026}\u{2014}\u{2013}-".contains(last), range: part.startIndex..<part.endIndex
        ))
    }
    return result
}

/// Longest first. `clear`: no one says it in a command for another reason.
private let correctionMarkers: [(words: [String], clear: Bool)] = [
    (["no", "i", "meant"], true), (["no", "i", "mean"], true),
    (["no", "wait"], true), (["wait", "no"], true), (["no", "actually"], true), (["actually", "no"], true),
    (["no", "sorry"], true), (["sorry", "no"], true),
    (["scratch", "that"], false), (["i", "meant"], false), (["i", "mean"], false),
    (["actually"], false), (["sorry"], false), (["wait"], false), (["no"], false),
]

private let correctionVerbs = SELECTION_VERBS.union(OPERATION_VERBS).union(KEYBOARD_VERBS).union([
    "type", "write", "enter", "search", "launch", "start", "hit", "push", "pull", "copy", "paste", "cut", "save",
    "mute", "unmute", "pause", "hide", "minimize", "maximize", "create", "make", "add", "set", "download",
    "install", "find", "look", "read", "check", "enable", "disable", "double-click", "right-click",
])

/// Verbs whose object is a control: "click Next, no, Back" is a click on Back.
private let pointingVerbs: Set<String> = [
    "click", "tap", "press", "hit", "push", "select", "choose", "pick", "double-click", "right-click",
]

/// What belongs to a verb and is kept with it: "switch to Mail, no, Notes".
private let verbParticles: [String: Set<String>] = [
    "switch": ["to"], "go": ["to"], "click": ["on"], "tap": ["on"], "turn": ["on", "off"], "open": ["up"],
    "bring": ["up"], "pull": ["up"], "show": ["me"], "search": ["for"], "look": ["for", "at"],
]

/// The words after these are someone's text, not a command.
private let literalVerbs: Set<String> = ["type", "write", "enter", "dictate", "say", "reply", "tell", "message", "text", "remind"]
private let literalOpeners: Set<String> = ["saying", "says", "called", "named", "titled"]

private let questionWords: Set<String> = [
    "what", "what's", "how", "why", "who", "when", "where", "which", "is", "are", "was", "does", "do", "did",
    "explain", "describe", "summarize",
]

/// "windows with no tabs", "say no", "click No".
private let beforePlainNo: Set<String> = [
    "with", "is", "are", "was", "has", "have", "had", "there's", "there", "say", "says", "said", "or", "of", "the",
    "in", "on", "to", "from", "for", "that",
]

private let calledOff: Set<String> = [
    "stop", "cancel", "never mind", "nevermind", "forget it", "forget that", "don't", "nothing", "stop it", "cancel that",
]

private func marker(at index: Int, in words: [SpokenWord]) -> (length: Int, clear: Bool)? {
    for (marker, clear) in correctionMarkers where index + marker.count <= words.count {
        if zip(marker, words[index...]).allSatisfy({ $0 == $1.core }) { return (marker.count, clear) }
    }
    return nil
}

/// Skips "no", "oh", "wait" and the like before what is really wanted.
private func skipMarkers(from start: Int, in words: [SpokenWord]) -> Int {
    var index = start
    while index < words.count {
        if let next = marker(at: index, in: words), next.clear || words[index + next.length - 1].pauses {
            index += next.length
        } else if ["oh", "um", "uh", "make"].contains(words[index].core), index + 1 < words.count {
            guard words[index].core == "make" else { index += 1; continue }
            // "Open Mail, no, make that Notes."
            guard ["that", "it"].contains(words[index + 1].core), index + 2 < words.count else { return index }
            index += 2
        } else {
            return index
        }
    }
    return index
}

/// Where text that must stay as spoken begins; `words.count` when nowhere.
private func literalStart(_ words: [SpokenWord]) -> Int {
    var opensStep = true
    for (index, word) in words.enumerated() {
        if literalOpeners.contains(word.core) { return index }
        if opensStep, literalVerbs.contains(word.core), !word.pauses { return index }
        opensStep = word.pauses || ["and", "then", "please", "you"].contains(word.core)
            || (opensStep && ["can", "could", "would", "okay", "ok", "so"].contains(word.core))
    }
    return words.count
}

private func isInQuotes(_ index: String.Index, of text: String) -> Bool {
    let before = text[..<index]
    return before.filter { $0 == "\"" }.count % 2 == 1
        || before.filter { $0 == "\u{201C}" }.count > before.filter { $0 == "\u{201D}" }.count
}

/// The first place where the speaker takes something back.
private func firstCorrection(_ words: [SpokenWord], in text: String) -> Range<Int>? {
    let literal = literalStart(words)
    guard words.count > 1 else { return nil }
    for index in 1..<words.count {
        guard index <= literal, let (length, clear) = marker(at: index, in: words) else { continue }
        let end = index + length
        let next = end < words.count ? words[end] : nil
        let paused = words[index - 1].pauses
        let command = next.map { correctionVerbs.contains($0.core) } ?? false
        if words[index].core == "no", !clear, !paused, beforePlainNo.contains(words[index - 1].core) { continue }
        // Without a pause a new command has to follow, and be more than a word.
        guard clear || paused || (command && end + 1 < words.count) else { continue }
        // "Click No": nothing was asked for yet that could be taken back.
        if index == 1, correctionVerbs.contains(words[0].core), !(paused && command),
            pointingVerbs.contains(words[0].core) || words[0].core == "open" { continue }
        if questionWords.contains(words[0].core), !(paused && command) { continue }
        if isInQuotes(words[index].range.lowerBound, of: text) { continue }
        return index..<end
    }
    return nil
}

/// The request without what the speaker took back; the same text when nothing was.
public func withoutCorrectedPart(_ text: String) -> String {
    var current = text
    if let rest = leadingCorrection(text), !["no", "wait"].contains(spokenWords(text).first?.core ?? "") {
        current = rest
    }
    // "Open Mail, no, Notes, actually Calendar."
    for _ in 0..<4 {
        guard let next = applyFirstCorrection(current) else { break }
        current = next
    }
    return current
}

private func applyFirstCorrection(_ text: String) -> String? {
    let words = spokenWords(text)
    guard let found = firstCorrection(words, in: text) else { return nil }
    let start = skipMarkers(from: found.upperBound, in: words)
    guard start < words.count else { return nil }
    var end = words.count
    if words[end - 1].core == "instead", end - 1 > start { end -= 1 }
    let wanted = Array(words[start..<end])
    func spoken(_ range: Range<Int>) -> String {
        range.isEmpty ? "" : String(text[words[range.lowerBound].range.lowerBound..<words[range.upperBound - 1].range.upperBound])
    }
    let replacement = spoken(start..<end)
    if calledOff.contains(wanted.map(\.core).joined(separator: " ")) { return replacement }

    // The step that is taken back is the last one before the correction.
    var step = 0
    for index in stride(from: found.lowerBound - 1, to: 0, by: -1)
    where correctionVerbs.contains(words[index].core)
        && (words[index - 1].pauses || ["and", "then"].contains(words[index - 1].core)) {
        step = index
        break
    }
    let earlier = spoken(0..<step)
    func joined(_ last: String) -> String { earlier.isEmpty ? last : earlier + " " + last }

    guard let verb = (step..<min(step + 4, found.lowerBound)).first(where: { correctionVerbs.contains(words[$0].core) })
    else { return joined(replacement) }
    let isPointing = pointingVerbs.contains(words[verb].core)
    if correctionVerbs.contains(wanted[0].core), wanted.count > 1 || !isPointing { return joined(replacement) }

    // "Turn Wi-Fi on, no, off."
    if wanted.count == 1, ["on", "off"].contains(wanted[0].core),
        let toggle = (step..<found.lowerBound).last(where: { ["on", "off"].contains(words[$0].core) }) {
        let parts = [spoken(step..<toggle), wanted[0].core, spoken(toggle + 1..<found.lowerBound)]
        return joined(withoutPause(parts.filter { !$0.isEmpty }.joined(separator: " ")))
    }
    var kept = verb + 1
    if kept < found.lowerBound, verbParticles[words[verb].core]?.contains(words[kept].core) == true,
        words[kept].core != wanted[0].core { kept += 1 }
    return joined(withoutPause(spoken(step..<kept)) + " " + replacement)
}

private func withoutPause(_ text: String) -> String {
    text.trimmingCharacters(in: CharacterSet(charactersIn: ",.;:!?\u{2026}\u{2014}\u{2013}- "))
}

/// What follows an opening "no, …" or "actually, …"; nil when the text does
/// not open with a correction or nothing follows it.
public func leadingCorrection(_ text: String) -> String? {
    let words = spokenWords(text)
    guard let (length, clear) = marker(at: 0, in: words), length < words.count else { return nil }
    guard clear || words[length - 1].pauses || correctionVerbs.contains(words[length].core)
        || words[0].core == "actually"
    else { return nil }
    let start = skipMarkers(from: length, in: words)
    guard start < words.count else { return nil }
    var rest = String(text[words[start].range.lowerBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
    if words.last?.core == "instead", words.count - 1 > start {
        rest = withoutPause(String(text[words[start].range.lowerBound..<words[words.count - 1].range.lowerBound]))
    }
    return rest
}

/// "Open Safari, actually …": the speaker is about to say something else.
public func endsInCorrection(_ text: String) -> Bool {
    let words = spokenWords(text)
    guard words.count > 1 else { return false }
    for index in max(1, words.count - 3)..<words.count {
        guard let (length, clear) = marker(at: index, in: words), index + length == words.count else { continue }
        // Without a pause "open the page that works, no" is still one, but
        // "click No" and "what does it cost, actually" are finished.
        if questionWords.contains(words[0].core) || literalStart(words) < index { return false }
        return clear || (words[index - 1].pauses && words[index].core != "no")
    }
    return false
}
