import Foundation

// ---------------------------------------------------------------------------
// WakePhrase: "Hey Skyfall, open Safari"
//
// Looked for in the transcript, only at its start: in the middle of a
// sentence the name is just being talked about. Parakeet writes it right for
// English voices nearly always; with an accent or in noise it comes out as
// "Skifal", "Spy Fall" or "Sky Paul", so after a greeting two letters may be
// off.
// ---------------------------------------------------------------------------

/// What the speech engine makes of "hey", too.
private let wakeGreetings: Set<String> = ["hey", "hay", "hi", "hello", "ok", "okay", "a", "ey", "eh"]
/// Heard for "hey" in noise. They count only before the name written right.
private let nearGreetings: Set<String> = ["they", "pay", "day"]
/// Said before getting to the point.
private let wakeHesitations: Set<String> = ["um", "uh", "so", "well", "oh"]
private let wakeName = "skyfall"

/// What was said after the wake phrase, "" when nothing was; nil when `text`
/// does not begin with it. `nameAlone`: "Skyfall, open Safari" counts as well.
public func afterWakePhrase(_ text: String, nameAlone: Bool = false) -> String? {
    var words: [(word: String, start: String.Index, end: String.Index)] = []
    var index = text.startIndex
    while index < text.endIndex, words.count < 5 {
        guard text[index].isLetter else {
            index = text.index(after: index)
            continue
        }
        let end = text[index...].firstIndex { !$0.isLetter && $0 != "'" && $0 != "\u{2019}" } ?? text.endIndex
        words.append((text[index..<end].lowercased(), index, end))
        index = end
    }
    var at = 0
    while at < words.count, wakeHesitations.contains(words[at].word) { at += 1 }
    var greeted = false
    if at < words.count, wakeGreetings.contains(words[at].word) {
        greeted = true
        at += 1
    } else if at + 1 < words.count, nearGreetings.contains(words[at].word), words[at + 1].word == wakeName {
        greeted = true
        at += 1
    }
    guard greeted || nameAlone, at < words.count else { return nil }
    let end: String.Index
    // "Hey Sky, call Mom" is for someone else.
    let isOneName = greeted && at + 1 < words.count
        && text[words[at].end..<words[at + 1].start].allSatisfy(\.isWhitespace)
    if soundsLikeName(words[at].word, greeted: greeted) {
        end = words[at].end
    } else if isOneName, soundsLikeName(words[at].word + words[at + 1].word, greeted: true) {
        end = words[at + 1].end
    } else {
        return nil
    }
    return String(text[end...].drop { !$0.isLetter && !$0.isNumber })
}

private func soundsLikeName(_ word: String, greeted: Bool) -> Bool {
    word == wakeName || (
        word.hasPrefix(greeted ? "s" : "sk") && word.count >= 6 && editDistance(word, wakeName) <= 2
    )
}
