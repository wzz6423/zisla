import Foundation

// ---------------------------------------------------------------------------
// Asking for a click
//
// "Click Save", "kliknij Zapisz", "저장 눌러줘": the words around what is to be
// clicked. A request in these words is worth a look at the text on the screen
// when nothing in the accessibility tree fits it.
//
// Only words for a click: "press" and its likes are said of keys as well.
// ---------------------------------------------------------------------------

struct ClickWords: Sendable {
    /// Before the target, the longest first: "click on", "click".
    var before: [String] = []
    /// After it: "눌러줘".
    var after: [String] = []
    /// Said before all of that: "请".
    var openings: [String] = []
    /// Attached to the target's end: "을".
    var endings: [String] = []
    /// What kind of control it is, which is not part of its name.
    var kinds: [String] = []
    /// False where words are written together: "点击保存".
    var spaced = true

    /// What the request asks to click, or nil when it does not ask for one.
    func target(in request: String) -> String? {
        var text = request.precomposedStringWithCanonicalMapping.lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?¡¿。！？")))
        for opening in openings where text.hasPrefix(opening) {
            text = trimmed(text.dropFirst(opening.count))
        }
        let gap = spaced ? " " : ""
        if let word = before.first(where: { text.hasPrefix($0 + gap) }) {
            text = trimmed(text.dropFirst(word.count))
        } else if let word = after.first(where: { text.hasSuffix(" " + $0) }) {
            text = trimmed(text.dropLast(word.count))
        } else {
            return nil
        }
        if let ending = endings.first(where: { text.hasSuffix($0) && text.count > $0.count + 1 }) {
            text = trimmed(text.dropLast(ending.count))
        }
        for kind in kinds {
            if text.hasPrefix(kind + gap), text.count > kind.count + 1 { text = trimmed(text.dropFirst(kind.count)) }
            if text.hasSuffix(gap + kind), text.count > kind.count + 1 { text = trimmed(text.dropLast(kind.count)) }
        }
        return text.isEmpty ? nil : text
    }

    private func trimmed(_ text: Substring) -> String { text.trimmingCharacters(in: .whitespaces) }
}

extension Language {
    /// What a request in any language asks to click: "저장 버튼을 눌러줘" is "저장".
    static func clickTarget(_ request: String) -> String? {
        all.lazy.compactMap { $0.clicks.target(in: request) }.first
    }
}
