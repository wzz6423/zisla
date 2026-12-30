import Foundation

/// Words to look for in a label, a request or a dialog's message.
///
/// Languages differ in how a word can be found. Where words stand apart and
/// keep their form, `words` finds them whole: "post" is not in "postpone".
/// Where endings are attached (Korean "삭제해줘") or nothing separates words
/// (Japanese, Chinese), `parts` finds them inside a longer one, and `except`
/// names the longer words that mean something else.
struct WordList: Sendable {
    /// The whole text.
    var exact: [String] = []
    /// The first word of the text.
    var first: [String] = []
    /// Whole words or phrases the text begins with.
    var openings: [String] = []
    /// Whole words or phrases, anywhere.
    var words: [String] = []
    /// Anywhere, also inside a longer word.
    var parts: [String] = []
    /// Taken out of the text before `parts` are looked for.
    var except: [String] = []

    var entries: [String] { exact + first + openings + words + parts + except }
    var isEmpty: Bool { exact.isEmpty && first.isEmpty && openings.isEmpty && words.isEmpty && parts.isEmpty }

    /// Every entry is lowercase, with a space for anything but letters and
    /// digits: "don t save".
    func matches(_ text: NormalizedText) -> Bool {
        let text = text.value
        if exact.contains(text) { return true }
        if !first.isEmpty, let word = text.split(separator: " ").first, first.contains(String(word)) { return true }
        if openings.contains(where: { "\(text) ".hasPrefix("\($0) ") }) { return true }
        if !words.isEmpty {
            let padded = " \(text) "
            if words.contains(where: { padded.contains(" \($0) ") }) { return true }
        }
        guard parts.contains(where: text.contains) else { return false }
        let rest = except.reduce(text) { $0.replacingOccurrences(of: $1, with: " ") }
        return parts.contains(where: rest.contains)
    }

    func matches(_ text: String) -> Bool { matches(NormalizedText(text)) }
}

/// Lowercase letters and digits, one space for everything between them. File
/// names can spell "é" and "한" in several pieces: here they are one letter.
struct NormalizedText {
    let value: String

    init(_ text: String) {
        value = String(text.precomposedStringWithCanonicalMapping.lowercased().map { character -> Character in
            character.isLetter || character.isNumber ? character : " "
        })
        .split(separator: " ", omittingEmptySubsequences: true)
        .joined(separator: " ")
    }
}
