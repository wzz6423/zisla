import Foundation

// ---------------------------------------------------------------------------
// CustomWords: user speech corrections, plus a few built-in mishearings
//
// Stored as `misheard = replacement` lines under Application Support.
// Applied to transcripts before the cascade sees them. Typing payloads are
// left alone.
// ---------------------------------------------------------------------------

public enum CustomWords {
    public static let maxEntries = 50
    public static let maxLength = 80
    public static let fileName = "custom-words.txt"

    /// Built-in corrections that do not need a user file.
    public static let builtIn: [(pattern: String, replacement: String)] = [
        ("archive.org", "arxiv.org"),
        ("archives.org", "arxiv.org"),
        ("archive dot org", "arxiv.org"),
    ]

    public static func fileURL(directory: URL? = nil) -> URL {
        let base = directory ?? FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        ).first!.appendingPathComponent("Skyfall")
        return base.appendingPathComponent(fileName)
    }

    public static func parse(_ raw: String) -> [String: String] {
        var out: [String: String] = [:]
        for line in raw.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty || trimmed.hasPrefix("#") { continue }
            guard let sep = separatorRange(in: trimmed) else { continue }
            let key = cap(String(trimmed[..<sep.lowerBound]))
            let value = cap(String(trimmed[sep.upperBound...]))
            guard !key.isEmpty, !value.isEmpty else { continue }
            if out[key] == nil, out.count >= maxEntries { break }
            out[key] = value
        }
        return out
    }

    public static func load(directory: URL? = nil) -> [String: String] {
        let url = fileURL(directory: directory)
        guard let raw = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        return parse(raw)
    }

    public static func save(_ words: [String: String], directory: URL? = nil) throws {
        let url = fileURL(directory: directory)
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let lines = words.keys.sorted().map { key in "\(key) = \(words[key] ?? "")" }
        try (lines.joined(separator: "\n") + (lines.isEmpty ? "" : "\n"))
            .write(to: url, atomically: true, encoding: .utf8)
    }

    /// Apply built-in and user corrections. `type …` payloads keep their words.
    public static func apply(_ text: String, user: [String: String]? = nil) -> String {
        let lowered = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if lowered.hasPrefix("type ") || lowered.hasPrefix("type in ") { return text }
        var result = text
        let internetArchive = lowered.contains("internet archive") || lowered.contains("wayback")
        if !internetArchive {
            for (pattern, replacement) in builtIn {
                result = replaceInsensitive(result, pattern: pattern, with: replacement)
            }
        }
        let table = user ?? load()
        for key in table.keys.sorted(by: { $0.count > $1.count }) {
            guard let value = table[key] else { continue }
            result = replaceInsensitive(result, pattern: key, with: value)
        }
        return result
    }

    private static func separatorRange(in line: String) -> Range<String.Index>? {
        if let range = line.range(of: "->") { return range }
        if let range = line.range(of: "=") { return range }
        return nil
    }

    private static func cap(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxLength))
    }

    /// Whole words only: "no" is not part of "now".
    private static func replaceInsensitive(_ text: String, pattern: String, with replacement: String) -> String {
        guard !pattern.isEmpty else { return text }
        var result = ""
        var copied = text.startIndex
        var search = text.startIndex
        while let range = text.range(of: pattern, options: .caseInsensitive, range: search..<text.endIndex) {
            let startsWord = range.lowerBound == text.startIndex
                || !isOneWord(text[text.index(before: range.lowerBound)], text[range.lowerBound])
            let endsWord = range.upperBound == text.endIndex
                || !isOneWord(text[text.index(before: range.upperBound)], text[range.upperBound])
            guard startsWord, endsWord else {
                search = text.index(after: range.lowerBound)
                continue
            }
            result += text[copied..<range.lowerBound] + replacement
            copied = range.upperBound
            search = range.upperBound
        }
        return result + text[copied...]
    }

    /// Whether no word ends between two neighboring characters. Languages that
    /// put no space between words, or endings right after a name (Korean),
    /// show no such place: there any place will do.
    private static func isOneWord(_ left: Character, _ right: Character) -> Bool {
        [left, right].allSatisfy { ($0.isLetter || $0.isNumber) && !isUnspaced($0) }
    }

    private static func isUnspaced(_ character: Character) -> Bool {
        guard let value = character.unicodeScalars.first?.value else { return false }
        // Thai to Myanmar, Hangul letters, Khmer, and the East Asian scripts.
        return (0x0E00...0x109F).contains(value) || (0x1100...0x11FF).contains(value)
            || (0x1780...0x17FF).contains(value) || (0x2E80...0xD7FF).contains(value)
            || (0x20000...0x3FFFF).contains(value)
    }
}
