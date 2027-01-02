import Foundation

public enum MarkdownFormatAction: CaseIterable, Sendable {
    case heading1
    case heading2
    case heading3
    case bold
    case italic
    case strikethrough
    case inlineCode
    case codeBlock
    case blockquote
    case callout
    case bulletList
    case numberedList
    case taskList
    case table
    case link
    case wikilink
    case frontmatter
}

public struct MarkdownEditResult: Equatable, Sendable {
    public let text: String
    public let selectionRange: NSRange

    public init(text: String, selectionRange: NSRange) {
        self.text = text
        self.selectionRange = selectionRange
    }
}

public enum MarkdownVaultEditorLogic {
    public static func apply(
        _ action: MarkdownFormatAction,
        to text: String,
        selection: NSRange,
        frontmatterTemplate: String = MarkdownVaultService.defaultFrontmatterTemplate,
        now: Date = Date()
    ) -> MarkdownEditResult {
        let ns = text as NSString
        let clamped = clamp(selection, in: ns.length)

        switch action {
        case .heading1:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "# ", replacesHeading: true)
        case .heading2:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "## ", replacesHeading: true)
        case .heading3:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "### ", replacesHeading: true)
        case .bold:
            return toggleInlineWrapper(text: text, selection: clamped, marker: "**")
        case .italic:
            return toggleInlineWrapper(text: text, selection: clamped, marker: "*")
        case .strikethrough:
            return toggleInlineWrapper(text: text, selection: clamped, marker: "~~")
        case .inlineCode:
            return toggleInlineWrapper(text: text, selection: clamped, marker: "`")
        case .codeBlock:
            return wrapCodeBlock(text: text, selection: clamped)
        case .blockquote:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "> ", replacesHeading: false)
        case .callout:
            return insertCallout(text: text, selection: clamped)
        case .bulletList:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "- ", replacesHeading: false)
        case .numberedList:
            return toggleNumberedList(text: text, selection: clamped)
        case .taskList:
            return toggleLinePrefix(text: text, selection: clamped, prefix: "- [ ] ", replacesHeading: false)
        case .table:
            return insertTableTemplate(text: text, selection: clamped)
        case .link:
            return insertLink(text: text, selection: clamped)
        case .wikilink:
            return toggleInlineWrapper(text: text, selection: clamped, open: "[[", close: "]]")
        case .frontmatter:
            return insertFrontmatter(text: text, selection: clamped, template: frontmatterTemplate, now: now)
        }
    }

    public static func smartEnter(in text: String, selection: NSRange) -> MarkdownEditResult? {
        let ns = text as NSString
        let clamped = clamp(selection, in: ns.length)
        guard clamped.length == 0 else { return nil }

        let lineRange = ns.lineRange(for: NSRange(location: clamped.location, length: 0))
        var lineText = ns.substring(with: lineRange)
        while lineText.hasSuffix("\n") || lineText.hasSuffix("\r") {
            lineText.removeLast()
        }

        // Skip continuation inside fenced code blocks.
        let beforeText = ns.substring(to: lineRange.location)
        if isInsideCodeFence(beforeText) || isFenceLine(lineText) {
            return nil
        }

        let contentEndInLine = lineRange.location + (lineText as NSString).length
        let caretAtEnd = clamped.location == contentEndInLine

        if let match = firstMatch(
            pattern: #"^([ \t]*)([-*+])[ \t]+\[[ xX]\][ \t]*(.*)$"#,
            in: lineText
        ) {
            let indent = match[1]
            let bullet = match[2]
            let rest = match[3]
            if rest.trimmingCharacters(in: .whitespaces).isEmpty && caretAtEnd {
                return replace(ns, range: NSRange(location: lineRange.location, length: (lineText as NSString).length), with: indent)
            }
            let insertion = "\n\(indent)\(bullet) [ ] "
            return insert(ns, at: clamped.location, text: insertion)
        }

        if let match = firstMatch(
            pattern: #"^([ \t]*)(\d+)([.)])[ \t]+(.*)$"#,
            in: lineText
        ) {
            let indent = match[1]
            let number = Int(match[2]) ?? 1
            let delimiter = match[3]
            let rest = match[4]
            if rest.trimmingCharacters(in: .whitespaces).isEmpty && caretAtEnd {
                return replace(ns, range: NSRange(location: lineRange.location, length: (lineText as NSString).length), with: indent)
            }
            let insertion = "\n\(indent)\(number + 1)\(delimiter) "
            return insert(ns, at: clamped.location, text: insertion)
        }

        if let match = firstMatch(
            pattern: #"^([ \t]*)([-*+])[ \t]+(.*)$"#,
            in: lineText
        ) {
            let indent = match[1]
            let bullet = match[2]
            let rest = match[3]
            if rest.trimmingCharacters(in: .whitespaces).isEmpty && caretAtEnd {
                return replace(ns, range: NSRange(location: lineRange.location, length: (lineText as NSString).length), with: indent)
            }
            let insertion = "\n\(indent)\(bullet) "
            return insert(ns, at: clamped.location, text: insertion)
        }

        if let match = firstMatch(
            pattern: #"^([ \t]*>+[ \t]?)(.*)$"#,
            in: lineText
        ) {
            let prefix = match[1]
            let rest = match[2]
            if rest.trimmingCharacters(in: .whitespaces).isEmpty && caretAtEnd {
                return replace(ns, range: NSRange(location: lineRange.location, length: (lineText as NSString).length), with: "")
            }
            let nextPrefix: String
            if rest.range(
                of: #"^\[!(?:NOTE|TIP|IMPORTANT|WARNING|CAUTION|INFO|QUOTE)\][+-]?"#,
                options: [.regularExpression, .caseInsensitive]
            ) != nil {
                nextPrefix = prefix.hasSuffix(" ") ? prefix : "\(prefix) "
            } else {
                nextPrefix = prefix
            }
            return insert(ns, at: clamped.location, text: "\n\(nextPrefix)")
        }

        return nil
    }

    public static func lineStartLocation(forLine lineIndex: Int, in text: String) -> Int? {
        guard lineIndex >= 0 else { return nil }
        let ns = text as NSString
        var currentLine = 0
        var offset = 0
        while offset <= ns.length {
            if currentLine == lineIndex {
                return offset
            }
            if offset == ns.length {
                return nil
            }
            let lineRange = ns.lineRange(for: NSRange(location: offset, length: 0))
            let nextOffset = lineRange.location + lineRange.length
            guard nextOffset > offset else { return nil }
            offset = nextOffset
            currentLine += 1
        }
        return nil
    }

    // MARK: - Helpers

    private static func clamp(_ range: NSRange, in length: Int) -> NSRange {
        let loc = max(0, min(range.location, length))
        let maxLen = max(0, length - loc)
        let len = max(0, min(range.length, maxLen))
        return NSRange(location: loc, length: len)
    }

    private static func toggleInlineWrapper(text: String, selection: NSRange, marker: String) -> MarkdownEditResult {
        toggleInlineWrapper(text: text, selection: selection, open: marker, close: marker)
    }

    private static func toggleInlineWrapper(
        text: String,
        selection: NSRange,
        open: String,
        close: String
    ) -> MarkdownEditResult {
        let ns = text as NSString
        let openLen = (open as NSString).length
        let closeLen = (close as NSString).length
        let selected = ns.substring(with: selection)

        if selection.length >= openLen + closeLen,
           selected.hasPrefix(open),
           selected.hasSuffix(close) {
            let inner = (selected as NSString).substring(
                with: NSRange(location: openLen, length: selection.length - openLen - closeLen)
            )
            let updated = ns.replacingCharacters(in: selection, with: inner)
            return MarkdownEditResult(
                text: updated,
                selectionRange: NSRange(location: selection.location, length: (inner as NSString).length)
            )
        }

        if selection.location >= openLen, selection.location + selection.length + closeLen <= ns.length {
            let before = ns.substring(with: NSRange(location: selection.location - openLen, length: openLen))
            let after = ns.substring(with: NSRange(location: selection.location + selection.length, length: closeLen))
            if before == open, after == close {
                let outerRange = NSRange(
                    location: selection.location - openLen,
                    length: selection.length + openLen + closeLen
                )
                let updated = ns.replacingCharacters(in: outerRange, with: selected)
                return MarkdownEditResult(
                    text: updated,
                    selectionRange: NSRange(location: selection.location - openLen, length: selection.length)
                )
            }
        }

        let replacement = "\(open)\(selected)\(close)"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: selection.location + openLen, length: selection.length)
        )
    }

    private static func toggleLinePrefix(
        text: String,
        selection: NSRange,
        prefix: String,
        replacesHeading: Bool
    ) -> MarkdownEditResult {
        let ns = text as NSString
        let lineRange = ns.lineRange(for: selection)
        let block = ns.substring(with: lineRange)
        let lines = splitPreservingNewlines(block)
        let allHavePrefix = lines.allSatisfy { $0.body.hasPrefix(prefix) }

        let transformed = lines.map { line -> String in
            var body = line.body
            if allHavePrefix {
                body.removeFirst(prefix.count)
            } else {
                if replacesHeading,
                   let headingRange = body.range(of: #"^#{1,6}[ \t]+"#, options: .regularExpression) {
                    body.removeSubrange(headingRange)
                }
                body = prefix + body
            }
            return body + line.ending
        }.joined()

        let updated = ns.replacingCharacters(in: lineRange, with: transformed)
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: lineRange.location, length: (transformed as NSString).length - trailingNewlineLength(in: transformed))
        )
    }

    private static func toggleNumberedList(text: String, selection: NSRange) -> MarkdownEditResult {
        let ns = text as NSString
        let lineRange = ns.lineRange(for: selection)
        let block = ns.substring(with: lineRange)
        let lines = splitPreservingNewlines(block)
        let allNumbered = lines.allSatisfy {
            $0.body.range(of: #"^\d+[.)][ \t]+"#, options: .regularExpression) != nil
        }

        let transformed = lines.enumerated().map { index, line -> String in
            var body = line.body
            if allNumbered {
                if let range = body.range(of: #"^\d+[.)][ \t]+"#, options: .regularExpression) {
                    body.removeSubrange(range)
                }
            } else {
                body = "\(index + 1). " + body
            }
            return body + line.ending
        }.joined()

        let updated = ns.replacingCharacters(in: lineRange, with: transformed)
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: lineRange.location, length: (transformed as NSString).length - trailingNewlineLength(in: transformed))
        )
    }

    private static func wrapCodeBlock(text: String, selection: NSRange) -> MarkdownEditResult {
        let ns = text as NSString
        let selected = ns.substring(with: selection)
        let leading = (selection.location > 0 && ns.character(at: selection.location - 1) != 0x0A) ? "\n" : ""
        let trailing = (selection.location + selection.length < ns.length && ns.character(at: selection.location + selection.length) != 0x0A) ? "\n" : ""
        let replacement = "\(leading)```\n\(selected)\n```\(trailing)"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        let innerStart = selection.location + (leading as NSString).length + 4
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: innerStart, length: (selected as NSString).length)
        )
    }

    private static func insertCallout(text: String, selection: NSRange) -> MarkdownEditResult {
        let ns = text as NSString
        let selected = ns.substring(with: selection)
        let header = "> [!NOTE]\n> "
        let leading = (selection.location > 0 && ns.character(at: selection.location - 1) != 0x0A) ? "\n" : ""
        let body = selected.replacingOccurrences(of: "\n", with: "\n> ")
        let replacement = "\(leading)\(header)\(body)"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        let bodyStart = selection.location + (leading as NSString).length + (header as NSString).length
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: bodyStart, length: (body as NSString).length)
        )
    }

    private static func insertTableTemplate(text: String, selection: NSRange) -> MarkdownEditResult {
        let ns = text as NSString
        let leading = (selection.location > 0 && ns.character(at: selection.location - 1) != 0x0A) ? "\n\n" : ""
        let table = "| Column 1 | Column 2 | Column 3 |\n| --- | --- | --- |\n| Cell 1 | Cell 2 | Cell 3 |\n"
        let replacement = "\(leading)\(table)"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        let firstHeaderStart = selection.location + (leading as NSString).length + 2
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: firstHeaderStart, length: 8)
        )
    }

    private static func insertLink(text: String, selection: NSRange) -> MarkdownEditResult {
        let ns = text as NSString
        let selected = ns.substring(with: selection)
        let isURL = selected.lowercased().hasPrefix("https://") || selected.lowercased().hasPrefix("http://")
        if isURL {
            let replacement = "[](\(selected))"
            let updated = ns.replacingCharacters(in: selection, with: replacement)
            return MarkdownEditResult(text: updated, selectionRange: NSRange(location: selection.location + 1, length: 0))
        }
        if selected.isEmpty {
            let replacement = "[](https://)"
            let updated = ns.replacingCharacters(in: selection, with: replacement)
            return MarkdownEditResult(text: updated, selectionRange: NSRange(location: selection.location + 1, length: 0))
        }
        let replacement = "[\(selected)](url)"
        let updated = ns.replacingCharacters(in: selection, with: replacement)
        let urlOffset = selection.location + 1 + (selected as NSString).length + 2
        return MarkdownEditResult(text: updated, selectionRange: NSRange(location: urlOffset, length: 3))
    }

    private static func insertFrontmatter(
        text: String,
        selection: NSRange,
        template: String,
        now: Date
    ) -> MarkdownEditResult {
        if text.hasPrefix("---\n") || text.hasPrefix("---\r\n") {
            return MarkdownEditResult(text: text, selectionRange: selection)
        }
        let trimmed = template.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return MarkdownEditResult(text: text, selectionRange: selection)
        }
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .current
        formatter.dateFormat = "yyyy-MM-dd"
        let rendered = trimmed
            .replacingOccurrences(of: "{{title}}", with: "Untitled")
            .replacingOccurrences(of: "{{date}}", with: formatter.string(from: now))
        let prefix = "\(rendered)\n\n"
        let prefixLen = (prefix as NSString).length
        return MarkdownEditResult(
            text: prefix + text,
            selectionRange: NSRange(location: selection.location + prefixLen, length: selection.length)
        )
    }

    private static func insert(_ ns: NSString, at location: Int, text insertion: String) -> MarkdownEditResult {
        let updated = ns.replacingCharacters(in: NSRange(location: location, length: 0), with: insertion)
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: location + (insertion as NSString).length, length: 0)
        )
    }

    private static func replace(_ ns: NSString, range: NSRange, with replacement: String) -> MarkdownEditResult {
        let updated = ns.replacingCharacters(in: range, with: replacement)
        return MarkdownEditResult(
            text: updated,
            selectionRange: NSRange(location: range.location + (replacement as NSString).length, length: 0)
        )
    }

    private static func splitPreservingNewlines(_ block: String) -> [(body: String, ending: String)] {
        var result: [(String, String)] = []
        var body = ""
        var index = block.startIndex
        while index < block.endIndex {
            let char = block[index]
            if char == "\r\n" || char == "\n" || char == "\r" {
                result.append((body, String(char)))
                body = ""
            } else {
                body.append(char)
            }
            index = block.index(after: index)
        }
        if !body.isEmpty || result.isEmpty {
            result.append((body, ""))
        }
        return result
    }

    private static func trailingNewlineLength(in text: String) -> Int {
        if text.hasSuffix("\r\n") { return 2 }
        if text.hasSuffix("\n") || text.hasSuffix("\r") { return 1 }
        return 0
    }

    private static func firstMatch(pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text))
        else {
            return nil
        }
        let ns = text as NSString
        return (0..<match.numberOfRanges).map { idx in
            let range = match.range(at: idx)
            return range.location == NSNotFound ? "" : ns.substring(with: range)
        }
    }

    private static func isInsideCodeFence(_ text: String) -> Bool {
        var activeFence: Character?
        var activeFenceCount = 0
        for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
            guard let first = trimmed.first, first == "`" || first == "~" else { continue }
            let count = trimmed.prefix(while: { $0 == first }).count
            if let fence = activeFence {
                if first == fence, count >= activeFenceCount,
                   trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces).isEmpty {
                    activeFence = nil
                    activeFenceCount = 0
                }
            } else if count >= 3 {
                activeFence = first
                activeFenceCount = count
            }
        }
        return activeFence != nil
    }

    private static func isFenceLine(_ line: String) -> Bool {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        guard let first = trimmed.first, first == "`" || first == "~" else { return false }
        return trimmed.prefix(while: { $0 == first }).count >= 3
    }
}
