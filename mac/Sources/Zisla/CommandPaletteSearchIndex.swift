import Foundation
import ZislaCore

struct CommandPaletteSearchIndex {
    private struct Vocabulary {
        let localized: Set<String>
        let pinyin: Set<String>
    }

    private struct Entry {
        let command: CommandPaletteCommand
        let title: String
        let localizedTitles: Set<String>
        let aliases: Set<String>
        let pinyin: Set<String>

        func score(terms: [String], phrase: String, compact: String) -> Int? {
            if title == phrase { return 10 * terms.count }
            if localizedTitles.contains(phrase) { return 9 * terms.count }
            if aliases.contains(phrase) { return 8 * terms.count }
            if pinyin.contains(compact) { return 7 * terms.count }

            var score = 0
            for term in terms {
                if title.hasPrefix(term) {
                    score += 6
                } else if title.contains(term) {
                    score += 5
                } else if localizedTitles.contains(where: { $0.contains(term) }) {
                    score += 4
                } else if aliases.contains(where: { $0.contains(term) }) || Self.isSubsequence(term, of: title) {
                    score += 3
                } else if pinyin.contains(where: { $0.contains(term) }) {
                    score += 2
                } else if localizedTitles.contains(where: { Self.isSubsequence(term, of: $0) })
                    || aliases.contains(where: { Self.isSubsequence(term, of: $0) }) {
                    score += 1
                } else {
                    return nil
                }
            }
            return score
        }

        private static func isSubsequence(_ term: String, of field: String) -> Bool {
            var characters = term.makeIterator()
            var next = characters.next()
            for character in field where character == next {
                next = characters.next()
                if next == nil { return true }
            }
            return false
        }
    }

    private let entries: [Entry]
    private let locale: Locale

    init(_ commands: [CommandPaletteCommand], locale: Locale) {
        self.locale = locale
        var vocabulary: [String: Vocabulary] = [:]

        func forms(for key: String) -> Vocabulary {
            if let cached = vocabulary[key] { return cached }
            let localized = [key] + AppLanguage.allCases.map { AppLocalization.string(key, language: $0) }
            let chinese = Set([key,
                               AppLocalization.string(key, language: .simplifiedChinese),
                               AppLocalization.string(key, language: .traditionalChinese)])
            let forms = Vocabulary(localized: Set(localized.map { Self.normalize($0, locale: locale) }),
                                   pinyin: Set(chinese.flatMap { Self.pinyin(for: $0, locale: locale) }))
            vocabulary[key] = forms
            return forms
        }

        entries = commands.map { command in
            let titleForms = command.titleKey.map { forms(for: $0) }
            let aliasForms = command.aliases.map { forms(for: $0) }
            let titlePinyin = titleForms?.pinyin ?? Set(Self.pinyin(for: command.title, locale: locale))
            return Entry(
                command: command,
                title: Self.normalize(command.title, locale: locale),
                localizedTitles: titleForms?.localized ?? [],
                aliases: Set(aliasForms.flatMap(\.localized) + [Self.normalize(command.detail, locale: locale)]),
                pinyin: titlePinyin.union(aliasForms.flatMap(\.pinyin))
            )
        }
    }

    func results(matching query: String) -> [CommandPaletteCommand] {
        let terms = Self.normalize(query, locale: locale).split(whereSeparator: \.isWhitespace).map(String.init)
        guard !terms.isEmpty else { return entries.map(\.command) }
        let phrase = terms.joined(separator: " ")
        let compact = terms.joined()
        let matches = entries.enumerated().compactMap { index, entry -> (index: Int, score: Int)? in
            guard let score = entry.score(terms: terms, phrase: phrase, compact: compact) else { return nil }
            return (index, score)
        }
        return matches.sorted {
            $0.score == $1.score ? $0.index < $1.index : $0.score > $1.score
        }.map { entries[$0.index].command }
    }

    private static func normalize(_ text: String, locale: Locale) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: locale)
    }

    private static func pinyin(for text: String, locale: Locale) -> [String] {
        guard let latin = text.applyingTransform(.mandarinToLatin, reverse: false), latin != text else { return [] }
        let syllables = normalize(latin, locale: locale).split { !$0.isLetter && !$0.isNumber }
        guard !syllables.isEmpty else { return [] }
        return [syllables.joined(), String(syllables.compactMap(\.first))]
    }
}
