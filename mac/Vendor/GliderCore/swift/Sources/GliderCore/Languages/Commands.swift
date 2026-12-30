import Foundation

// ---------------------------------------------------------------------------
// Commands in another language
//
// Grammar.swift and the routes after it read English: "open", "scroll down",
// "type". A language that puts the verb first, as English does, brings its
// words here, each under the English it stands for. Only those words change:
// the name of an app or text to type stays as it was said.
//
// "abre Notas" is "open Notas", "baja un poco" is "scroll down a bit".
// ---------------------------------------------------------------------------

struct CommandWords: Sendable {
    /// Before a request: "por favor", "puedes".
    var openings: [String] = []
    /// After it: "por favor", "gracias".
    var endings: [String] = []
    /// A whole request, to the English for it.
    private(set) var whole: [String: String] = [:]
    /// What a request starts with, to the English for it, the longest first.
    /// Each ends in a space.
    private(set) var starts: [(said: String, english: String)] = []
    /// What a request starts and ends with, around something else: "busca …
    /// en esta página" is "find … on this page".
    private(set) var around: [(start: String, end: String, english: (start: String, end: String))] = []
    /// What starts like a command and is none: "escribe en la barra" names a
    /// field, it is not text to type.
    private var unchanged: [String] = []
    /// Words for a field. What names one after a command stays as it was
    /// said too: "escribe hola en el campo de notas" is not all text to type.
    private var fields: Set<String> = []
    /// "Y": what joins two requests. The rules take them apart at "and" only,
    /// so "abre Safari y busca gatos" stays as it was said.
    private var joiners: Set<String> = []
    /// Opening an app and something else are taken apart all the same: "otwórz
    /// Safari i wyszukaj koty" is "open Safari and search for koty".
    private var opensThenGoesOn = false
    /// A language that writes words together: commands attach to their object
    /// and no space separates a joiner from the next verb ("打开Safari并搜索猫").
    private let attaches: Bool
    /// What stands for two things, which is a mistake in the lists.
    private(set) var repeated: [String] = []
    /// The first word of everything above: a request that starts with none
    /// of them is not looked at any further.
    private var firstWords: Set<String> = []
    /// The ones a second request starts with: "busca", and not the "la" of
    /// "la siguiente pestaña".
    private var verbs: Set<String> = []
    /// The commands about a name or a key. After the others comes text, where
    /// "y" is a word like any other: "busca sal y pimienta".
    private static let aboutNames: Set<String> = [
        "open ", "open my ", "go to ", "switch to ", "close ", "quit ", "press ",
    ]

    init() { attaches = false }

    /// `whole` and `starts` go by the English: "scroll down": ["baja", "bajar"].
    /// `around`: the English start and end, and what is said for each.
    init(
        openings: [String], endings: [String], whole: [String: [String]], starts: [String: [String]],
        around: [(english: (start: String, end: String), starts: [String], ends: [String])] = [],
        unchanged: [String] = [], fields: [String] = [], joiners: [String] = [],
        opensThenGoesOn: Bool = false, attaches: Bool = false
    ) {
        self.openings = openings
        self.endings = endings
        self.attaches = attaches
        for (english, said) in whole {
            for phrase in said {
                if self.whole.updateValue(english, forKey: phrase) != nil { repeated.append(phrase) }
            }
        }
        var startPairs: [(said: String, english: String)] = []
        for (english, said) in starts {
            for phrase in said {
                startPairs.append((said: attaches ? phrase : phrase + " ", english: english + " "))
            }
        }
        self.starts = startPairs.sorted { $0.said.count > $1.said.count }
        repeated += Dictionary(grouping: startPairs) { $0.said }.filter { $0.value.count > 1 }.keys
        var aroundPairs: [(start: String, end: String, english: (start: String, end: String))] = []
        for entry in around {
            let english = (start: entry.english.start + " ", end: " " + entry.english.end)
            for start in entry.starts {
                for end in entry.ends {
                    aroundPairs.append((
                        start: attaches ? start : start + " ",
                        end: attaches ? end : " " + end,
                        english: english
                    ))
                }
            }
        }
        self.around = aroundPairs.sorted { $0.start.count + $0.end.count > $1.start.count + $1.end.count }
        self.unchanged = unchanged.map { attaches ? $0 : $0 + " " }
        self.fields = Set(fields)
        self.joiners = Set(joiners)
        self.opensThenGoesOn = opensThenGoesOn
        let said = Array(self.whole.keys) + startPairs.map { $0.said } + aroundPairs.map { $0.start }
        firstWords = Set(said.compactMap { $0.split(separator: " ").first.map(String.init) })
        verbs = Set(self.whole.keys.filter { !$0.contains(" ") })
            .union(startPairs.compactMap { $0.said.split(separator: " ").first.map(String.init) })
    }

    /// Every verb before every object: "cierra", "cerrar" and "la pestaña",
    /// "esta pestaña". An empty object is the verb alone.
    static func each(_ verbs: [String], _ objects: [String]) -> [String] {
        verbs.flatMap { verb in objects.map { $0.isEmpty ? verb : verb + " " + $0 } }
    }

    /// The request in the English the rules read, or nil when it starts with
    /// no command of this language.
    func english(for request: String) -> String? {
        guard !whole.isEmpty || !starts.isEmpty else { return nil }
        var text = request.precomposedStringWithCanonicalMapping
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "¿¡")))
        if attaches {
            let sortedOpenings = openings.sorted { $0.count > $1.count }
            while let opening = sortedOpenings.first(where: {
                text.lowercased().hasPrefix($0) && text.count > $0.count
            }) {
                text = String(text.dropFirst(opening.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        let lowered = text.lowercased()
        // What follows a command is cut out of `text` by its place in `lowered`.
        guard lowered.count == text.count else { return nil }
        let plain = withoutEndings(lowered)
        if !attaches {
            guard let first = plain.split(separator: " ", maxSplits: 1).first, firstWords.contains(String(first)) else { return nil }
        }
        if attaches {
            let compact = plain.replacingOccurrences(of: " ", with: "")
            if let english = whole[compact] ?? whole[plain] { return english }
            if unchanged.contains(where: { plain.hasPrefix($0) }) { return nil }
        } else {
            if let english = whole[plain] { return english }
            if unchanged.contains(where: (plain + " ").hasPrefix) { return nil }
        }
        let cleanText = String(text.prefix(plain.count))
        for pair in around where plain.hasPrefix(pair.start) && plain.hasSuffix(pair.end) {
            let middle = cleanText.dropFirst(pair.start.count).prefix(max(0, plain.count - pair.start.count - pair.end.count))
            guard !middle.trimmingCharacters(in: .whitespaces).isEmpty else { continue }
            guard !asksForMore(String(middle), afterName: false) else { return nil }
            return pair.english.start + String(middle) + pair.english.end
        }
        guard let start = starts.first(where: { plain.hasPrefix($0.said) }) else { return nil }
        let rest = text.dropFirst(start.said.count)
        guard !rest.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        if opensThenGoesOn, start.english == "open ", let (name, more) = nameAndMore(String(rest)) {
            return "open " + name + " and " + (english(for: more) ?? more)
        }
        if attaches {
            guard !fields.contains(where: { rest.contains($0) }) else { return nil }
        } else {
            guard fields.isDisjoint(with: words(String(rest))) else { return nil }
        }
        guard !asksForMore(String(rest), afterName: Self.aboutNames.contains(start.english)) else { return nil }
        return start.english + String(rest)
    }

    /// True when a second request follows the object of a command: "… y busca
    /// gatos", "…, pulsa Intro". After a name, whatever follows "y" is one.
    private func asksForMore(_ rest: String, afterName: Bool) -> Bool {
        let said = rest.lowercased().split(separator: " ").map(String.init)
        let spaced = zip(said, said.dropFirst()).contains { before, word in
            let joined = joiners.contains(before)
            if joined, afterName { return true }
            return (joined || before.last.map { ",.;".contains($0) } == true)
                && verbs.contains(word.trimmingCharacters(in: .punctuationCharacters))
        }
        if spaced { return true }
        guard attaches else { return false }
        // Words are written together: find a joiner and a command verb right after it.
        let lowered = rest.lowercased()
        for joiner in joiners where lowered.contains(joiner) {
            var search = lowered[...]
            while let range = search.range(of: joiner) {
                let after = search[range.upperBound...].trimmingCharacters(in: .whitespaces)
                if verbs.contains(where: { after.hasPrefix($0) }) { return true }
                search = search[range.upperBound...]
            }
        }
        return false
    }

    /// "Safari i wyszukaj koty", "Safari, a potem wyszukaj koty": the name, and
    /// what else is asked for.
    private func nameAndMore(_ rest: String) -> (name: String, more: String)? {
        let said = rest.split(separator: " ").map(String.init)
        let plain = said.map { $0.lowercased().trimmingCharacters(in: .punctuationCharacters) }
        guard let end = said.indices.dropFirst().first(where: { index in
            joiners.contains(plain[index]) || (said[index - 1].last == "," && verbs.contains(plain[index]))
        }), let next = plain[end...].firstIndex(where: { !joiners.contains($0) })
        else { return nil }
        let name = said[..<end].joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: ", "))
        return name.isEmpty ? nil : (name, said[next...].joined(separator: " "))
    }

    /// Without the punctuation and the polite words after it. Nothing is
    /// taken off the front, so a place in the result is a place in the text.
    private func withoutEndings(_ lowered: String) -> String {
        func trimmed(_ text: Substring) -> Substring {
            var text = text
            while let last = text.last, last.isWhitespace || ".,!?。！？".contains(last) { text = text.dropLast() }
            return text
        }
        var rest = trimmed(lowered[...])
        while let ending = endings.first(where: {
            attaches ? rest.hasSuffix($0) && rest.count > $0.count : rest.hasSuffix(" " + $0)
        }) {
            rest = trimmed(rest.dropLast(ending.count))
        }
        return String(rest)
    }
}

/// A request to be shown one control. Leave a second action to the planner.
struct PointWords: Sendable {
    let before: [String]
    let endings: [String]
    let joiners: Set<String>

    func target(in text: String) -> String? {
        guard let prefix = before.first(where: { text.hasPrefix($0 + " ") }) else { return nil }
        var target = withoutPoliteEnding(String(text.dropFirst(prefix.count)))
        let plain = target.replacingOccurrences(of: "’", with: "'")
        if let ending = endings.first(where: { plain.hasSuffix(" " + $0) }) {
            target = withoutPoliteEnding(String(target.dropLast(ending.count)))
        }
        guard !target.isEmpty, joiners.isDisjoint(with: words(target)),
            !target.contains(where: { ",;!?".contains($0) }), !target.contains(". ")
        else { return nil }
        return target
    }
}

extension Language {
    /// Not an app: like "show me the calendar", "montre-moi le calendrier" may
    /// open one, and is left to the model.
    public static func pointTarget(_ request: String) -> String? {
        let text = request.lowercased()
        guard let target = all.lazy.compactMap({ $0.pointing?.target(in: text) }).first,
            AppIndex.shared.named(target) == nil
        else { return nil }
        return target
    }

    /// The request with a command of another language in the English the
    /// rules read: "abre Safari" is "open Safari". A request that starts with
    /// no such command, an English one too, comes back as it is.
    static func inEnglish(_ request: String) -> String {
        all.lazy.compactMap { $0.commands.english(for: request) }.first ?? request
    }

    /// The polite words of every language but English, for Phrasing.swift.
    static let politeOpenings = all.flatMap(\.commands.openings)
    static let politeEndings = all.flatMap(\.commands.endings)
}
