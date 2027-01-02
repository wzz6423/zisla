import Darwin
import Foundation

public struct MarkdownVaultRenderedPreview: Equatable, Sendable {
    public let html: String
    public let codeBlocks: [String]

    public init(html: String, codeBlocks: [String]) {
        self.html = html
        self.codeBlocks = codeBlocks
    }
}

public enum MarkdownVaultPreviewHTML {
    private static let allowedLinkSchemes: Set<String> = ["http", "https", "mailto"]
    private static let calloutKinds: Set<String> = ["note", "tip", "important", "warning", "caution", "info", "quote"]

    public static func render(
        body: String,
        vaultRootURL: URL? = nil,
        noteRelativePath: String? = nil,
        bodyLineOffset: Int = 0,
        isDark: Bool = true,
        emptyPlaceholder: String = "",
        copyLabel: String = "Copy"
    ) -> MarkdownVaultRenderedPreview {
        let canonicalVaultRoot = vaultRootURL.flatMap { canonicalDirectoryPath(for: $0) }
        let normalized = body
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        var context = RenderContext(
            canonicalVaultRoot: canonicalVaultRoot,
            noteRelativePath: noteRelativePath,
            bodyLineOffset: bodyLineOffset,
            copyLabel: copyLabel
        )
        let footnotes = collectFootnotes(from: lines)
        let filteredLines = footnotes.remainingLines
        let renderedBody = renderBlocks(lines: filteredLines, lineNumbers: footnotes.lineNumbers, context: &context)

        let trimmed = normalized.trimmingCharacters(in: .whitespacesAndNewlines)
        var finalBody: String
        if trimmed.isEmpty {
            finalBody = emptyPlaceholder.isEmpty
                ? "<div class=\"folio-empty\"></div>"
                : "<p class=\"folio-empty\">\(escapeHTML(emptyPlaceholder))</p>"
        } else {
            finalBody = renderedBody
        }

        if !footnotes.definitions.isEmpty {
            let items = footnotes.definitions.map { def in
                let id = sanitizeFootnoteID(def.id)
                let html = renderInline(def.text, context: &context)
                return "<li id=\"folio-fn-\(id)\">\(html)</li>"
            }.joined(separator: "\n")
            finalBody += "\n<section class=\"folio-footnotes\"><hr><ol>\(items)</ol></section>"
        }

        let html = document(wrapping: finalBody, isDark: isDark)
        return MarkdownVaultRenderedPreview(html: html, codeBlocks: context.codeBlocks)
    }

    // MARK: - Context

    private struct RenderContext {
        let canonicalVaultRoot: String?
        let noteRelativePath: String?
        let bodyLineOffset: Int
        let copyLabel: String
        var headingCount = 0
        var codeBlocks: [String] = []
    }

    private struct FootnoteDefinition {
        let id: String
        let text: String
    }

    private struct ExtractedFootnotes {
        let remainingLines: [String]
        let lineNumbers: [Int]
        let definitions: [FootnoteDefinition]
    }

    private enum ColumnAlignment: String {
        case left
        case center
        case right
    }

    // MARK: - Footnotes

    private static func collectFootnotes(from lines: [String]) -> ExtractedFootnotes {
        var remaining: [String] = []
        var lineNumbers: [Int] = []
        var definitions: [FootnoteDefinition] = []
        var activeFence: Character?
        var activeFenceCount = 0

        for (index, line) in lines.enumerated() {
            if let fence = updateFence(line: line, activeFence: &activeFence, activeFenceCount: &activeFenceCount),
               fence {
                remaining.append(line)
                lineNumbers.append(index)
                continue
            }
            if activeFence == nil,
               let match = firstMatch(pattern: #"^\[\^([A-Za-z0-9_-]+)\]:[ \t]*(.*)$"#, in: line) {
                definitions.append(FootnoteDefinition(id: match[1], text: match[2]))
                continue
            }
            remaining.append(line)
            lineNumbers.append(index)
        }
        return ExtractedFootnotes(remainingLines: remaining, lineNumbers: lineNumbers, definitions: definitions)
    }

    // MARK: - Block Rendering

    private static func renderBlocks(
        lines: [String],
        lineNumbers: [Int],
        context: inout RenderContext,
        allowTaskToggle: Bool = true
    ) -> String {
        var htmlParts: [String] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                index += 1
                continue
            }

            if let fence = parseFenceOpen(line) {
                var codeLines: [String] = []
                index += 1
                while index < lines.count {
                    if isFenceClose(lines[index], marker: fence.marker, minCount: fence.count) {
                        index += 1
                        break
                    }
                    codeLines.append(lines[index])
                    index += 1
                }
                let rawCode = codeLines.joined(separator: "\n")
                let blockIndex = context.codeBlocks.count
                context.codeBlocks.append(rawCode)
                let langLabel = fence.language.map { escapeHTML($0) } ?? ""
                let highlighted = highlightCode(rawCode, language: fence.language)
                htmlParts.append(
                    """
                    <div class="folio-code"><div class="folio-code-head"><span class="folio-lang">\(langLabel)</span><a class="folio-copy" href="folio-copy://code/\(blockIndex)">\(escapeHTML(context.copyLabel))</a></div><pre><code>\(highlighted)</code></pre></div>
                    """
                )
                continue
            }

            if let math = collectDisplayMath(lines: lines, from: index) {
                htmlParts.append("<div class=\"folio-math-block\">\(escapeHTML(math.content))</div>")
                index = math.nextIndex
                continue
            }

            if isHorizontalRule(trimmed) {
                htmlParts.append("<hr>")
                index += 1
                continue
            }

            if let heading = parseATXHeading(line) {
                let id = "folio-h-\(context.headingCount)"
                context.headingCount += 1
                let inner = renderInline(heading.text, context: &context)
                htmlParts.append("<h\(heading.level) id=\"\(id)\">\(inner)</h\(heading.level)>")
                index += 1
                continue
            }

            if let standaloneImage = renderStandaloneImage(trimmed, context: &context) {
                htmlParts.append("<figure>\(standaloneImage)</figure>")
                index += 1
                continue
            }

            if let table = collectTable(lines: lines, from: index) {
                let headCells = table.headers.enumerated().map { col, cell in
                    let align = table.alignments.indices.contains(col) ? table.alignments[col].rawValue : "left"
                    return "<th style=\"text-align:\(align)\">\(renderInline(cell, context: &context))</th>"
                }.joined()
                let bodyRows = table.rows.map { row in
                    let cells = (0..<table.headers.count).map { col in
                        let value = col < row.count ? row[col] : ""
                        let align = table.alignments.indices.contains(col) ? table.alignments[col].rawValue : "left"
                        return "<td style=\"text-align:\(align)\">\(renderInline(value, context: &context))</td>"
                    }.joined()
                    return "<tr>\(cells)</tr>"
                }.joined()
                htmlParts.append("<div class=\"folio-table-wrap\"><table><thead><tr>\(headCells)</tr></thead><tbody>\(bodyRows)</tbody></table></div>")
                index = table.nextIndex
                continue
            }

            if isBlockquoteLine(line) {
                var quoteLines: [String] = []
                var quoteLineNumbers: [Int] = []
                while index < lines.count, isBlockquoteLine(lines[index]) {
                    quoteLines.append(stripBlockquotePrefix(lines[index]))
                    quoteLineNumbers.append(lineNumbers[index])
                    index += 1
                }
                if let callout = parseCallout(firstLine: quoteLines[0]) {
                    let innerLines = Array(quoteLines.dropFirst())
                    let innerNumbers = Array(quoteLineNumbers.dropFirst())
                    let innerHTML = innerLines.isEmpty
                        ? ""
                        : renderBlocks(lines: innerLines, lineNumbers: innerNumbers, context: &context, allowTaskToggle: allowTaskToggle)
                    htmlParts.append(
                        "<div class=\"folio-callout folio-callout-\(callout.kind)\"><div class=\"folio-callout-title\">\(escapeHTML(callout.title))</div>\(innerHTML)</div>"
                    )
                } else {
                    let innerHTML = renderBlocks(lines: quoteLines, lineNumbers: quoteLineNumbers, context: &context, allowTaskToggle: allowTaskToggle)
                    htmlParts.append("<blockquote>\(innerHTML)</blockquote>")
                }
                continue
            }

            if parseListItem(line) != nil {
                var listItems: [(item: ListItem, sourceLine: Int)] = []
                while index < lines.count, let item = parseListItem(lines[index]) {
                    listItems.append((item, lineNumbers[index]))
                    index += 1
                }
                htmlParts.append(renderList(items: listItems, context: &context, allowTaskToggle: allowTaskToggle))
                continue
            }

            var paragraphLines: [String] = []
            while index < lines.count {
                let candidate = lines[index]
                let candidateTrimmed = candidate.trimmingCharacters(in: .whitespaces)
                if candidateTrimmed.isEmpty { break }
                if index > 0, !paragraphLines.isEmpty, isBlockStart(candidate, lines: lines, at: index) {
                    break
                }
                paragraphLines.append(candidateTrimmed)
                index += 1
            }
            let renderedParagraph = paragraphLines
                .map { renderInline($0, context: &context) }
                .joined(separator: "<br>")
            htmlParts.append("<p>\(renderedParagraph)</p>")
        }

        return htmlParts.joined(separator: "\n")
    }

    private struct ListItem {
        let indent: Int
        let ordered: Bool
        let checked: Bool?
        let content: String
    }

    private static func parseListItem(_ line: String) -> ListItem? {
        if let match = firstMatch(pattern: #"^([ \t]*)[-*+][ \t]+\[([ xX])\](?:[ \t]+(.*))?$"#, in: line) {
            let indent = visualIndent(match[1])
            let checked = match[2].lowercased() == "x"
            return ListItem(indent: indent, ordered: false, checked: checked, content: match[3])
        }
        if let match = firstMatch(pattern: #"^([ \t]*)[-*+][ \t]+(.*)$"#, in: line) {
            return ListItem(indent: visualIndent(match[1]), ordered: false, checked: nil, content: match[2])
        }
        if let match = firstMatch(pattern: #"^([ \t]*)\d+[.)][ \t]+(.*)$"#, in: line) {
            return ListItem(indent: visualIndent(match[1]), ordered: true, checked: nil, content: match[2])
        }
        return nil
    }

    private static func renderList(
        items: [(item: ListItem, sourceLine: Int)],
        context: inout RenderContext,
        allowTaskToggle: Bool
    ) -> String {
        var html = ""
        var stack: [(indent: Int, ordered: Bool)] = []

        for entry in items {
            let item = entry.item
            if let top = stack.last, item.indent > top.indent {
                let tag = item.ordered ? "ol" : "ul"
                html += "<\(tag)>"
                stack.append((item.indent, item.ordered))
            } else {
                while let top = stack.last, item.indent < top.indent {
                    html += top.ordered ? "</ol>" : "</ul>"
                    stack.removeLast()
                }
                if let top = stack.last {
                    if top.ordered != item.ordered {
                        html += top.ordered ? "</ol>" : "</ul>"
                        stack.removeLast()
                        html += item.ordered ? "<ol>" : "<ul>"
                        stack.append((item.indent, item.ordered))
                    }
                } else {
                    html += item.ordered ? "<ol>" : "<ul>"
                    stack.append((item.indent, item.ordered))
                }
            }

            let inline = renderInline(item.content, context: &context)
            if let checked = item.checked {
                let lineNumber = context.bodyLineOffset + entry.sourceLine
                let boxClass = checked ? "folio-task is-checked" : "folio-task"
                let itemClass = checked ? "folio-task-item is-done" : "folio-task-item"
                let mark = checked ? "&#10003;" : ""
                if allowTaskToggle {
                    html += "<li class=\"\(itemClass)\"><a class=\"\(boxClass)\" href=\"folio-task://toggle/\(lineNumber)\">\(mark)</a><span class=\"folio-task-text\">\(inline)</span></li>"
                } else {
                    html += "<li class=\"\(itemClass)\"><span class=\"\(boxClass)\">\(mark)</span><span class=\"folio-task-text\">\(inline)</span></li>"
                }
            } else {
                html += "<li>\(inline)</li>"
            }
        }

        while let top = stack.popLast() {
            html += top.ordered ? "</ol>" : "</ul>"
        }
        return html
    }

    private static func isBlockStart(_ line: String, lines: [String], at index: Int) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if parseFenceOpen(line) != nil { return true }
        if trimmed.hasPrefix("$$") { return true }
        if isHorizontalRule(trimmed) { return true }
        if parseATXHeading(line) != nil { return true }
        if isBlockquoteLine(line) { return true }
        if parseListItem(line) != nil { return true }
        if isStandaloneImageSyntax(trimmed) { return true }
        if index + 1 < lines.count, line.contains("|"), parseTableDelimiter(lines[index + 1]) != nil {
            return true
        }
        return false
    }

    private static func visualIndent(_ whitespace: String) -> Int {
        var total = 0
        for ch in whitespace {
            total += (ch == "\t") ? 4 : 1
        }
        return total
    }

    // MARK: - Math, Tables, Callouts, Headings

    private static func collectDisplayMath(lines: [String], from start: Int) -> (content: String, nextIndex: Int)? {
        let trimmed = lines[start].trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("$$") else { return nil }
        let afterOpen = String(trimmed.dropFirst(2))
        if let close = afterOpen.range(of: "$$") {
            let content = String(afterOpen[..<close.lowerBound]).trimmingCharacters(in: .whitespaces)
            return (content, start + 1)
        }
        var collected: [String] = []
        if !afterOpen.isEmpty { collected.append(afterOpen) }
        var index = start + 1
        while index < lines.count {
            let line = lines[index]
            let lineTrimmed = line.trimmingCharacters(in: .whitespaces)
            if lineTrimmed.hasSuffix("$$") {
                let beforeClose = String(lineTrimmed.dropLast(2)).trimmingCharacters(in: .whitespaces)
                if !beforeClose.isEmpty { collected.append(beforeClose) }
                return (collected.joined(separator: "\n"), index + 1)
            }
            collected.append(line)
            index += 1
        }
        return nil
    }

    private struct TableData {
        let headers: [String]
        let alignments: [ColumnAlignment]
        let rows: [[String]]
        let nextIndex: Int
    }

    private static func collectTable(lines: [String], from start: Int) -> TableData? {
        guard start + 1 < lines.count, lines[start].contains("|"),
              let alignments = parseTableDelimiter(lines[start + 1])
        else {
            return nil
        }
        let headers = splitTableRow(lines[start])
        guard !headers.isEmpty, headers.count == alignments.count else { return nil }
        var rows: [[String]] = []
        var index = start + 2
        while index < lines.count {
            let rowLine = lines[index]
            let trimmed = rowLine.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty, rowLine.contains("|") else { break }
            rows.append(splitTableRow(rowLine))
            index += 1
        }
        return TableData(headers: headers, alignments: alignments, rows: rows, nextIndex: index)
    }

    private static func parseTableDelimiter(_ line: String) -> [ColumnAlignment]? {
        let cells = splitTableRow(line)
        guard !cells.isEmpty else { return nil }
        var alignments: [ColumnAlignment] = []
        for rawCell in cells {
            let cell = rawCell.trimmingCharacters(in: .whitespaces)
            guard cell.count >= 1 else { return nil }
            let startsColon = cell.hasPrefix(":")
            let endsColon = cell.hasSuffix(":")
            var core = cell
            if startsColon { core.removeFirst() }
            if endsColon, !core.isEmpty { core.removeLast() }
            guard !core.isEmpty, core.allSatisfy({ $0 == "-" }) else { return nil }
            if startsColon && endsColon {
                alignments.append(.center)
            } else if endsColon {
                alignments.append(.right)
            } else {
                alignments.append(.left)
            }
        }
        return alignments
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("|") { trimmed.removeFirst() }
        if trimmed.hasSuffix("|"), !trimmed.hasSuffix("\\|") { trimmed.removeLast() }
        var cells: [String] = []
        var current = ""
        var escaped = false
        for char in trimmed {
            if escaped {
                current.append(char)
                escaped = false
            } else if char == "\\" {
                escaped = true
            } else if char == "|" {
                cells.append(current.trimmingCharacters(in: .whitespaces))
                current = ""
            } else {
                current.append(char)
            }
        }
        if escaped { current.append("\\") }
        cells.append(current.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private static func parseCallout(firstLine: String) -> (kind: String, title: String)? {
        guard let match = firstMatch(
            pattern: #"^\[!([A-Za-z]+)\][+-]?(?:[ \t]+(.*))?$"#,
            in: firstLine.trimmingCharacters(in: .whitespaces)
        ) else {
            return nil
        }
        let kind = match[1].lowercased()
        guard calloutKinds.contains(kind) else { return nil }
        let customTitle = match[2].trimmingCharacters(in: .whitespaces)
        let title = customTitle.isEmpty ? match[1].uppercased() : customTitle
        return (kind, title)
    }

    private static func isBlockquoteLine(_ line: String) -> Bool {
        line.drop(while: { $0 == " " || $0 == "\t" }).hasPrefix(">")
    }

    private static func stripBlockquotePrefix(_ line: String) -> String {
        var rest = line.drop(while: { $0 == " " || $0 == "\t" })
        if rest.first == ">" {
            rest.removeFirst()
            if rest.first == " " { rest.removeFirst() }
        }
        return String(rest)
    }

    private static func parseATXHeading(_ line: String) -> (level: Int, text: String)? {
        guard let match = firstMatch(pattern: #"^ {0,3}(#{1,6})[ \t]+(.+?)(?:[ \t]+#+)?[ \t]*$"#, in: line) else {
            return nil
        }
        return (match[1].count, match[2])
    }

    private static func isHorizontalRule(_ trimmed: String) -> Bool {
        let compact = trimmed.filter { $0 != " " && $0 != "\t" }
        guard compact.count >= 3, let marker = compact.first, marker == "-" || marker == "*" || marker == "_" else {
            return false
        }
        return compact.allSatisfy { $0 == marker }
    }

    private static func parseFenceOpen(_ line: String) -> (marker: Character, count: Int, language: String?)? {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        guard let first = trimmed.first, first == "`" || first == "~" else { return nil }
        let count = trimmed.prefix(while: { $0 == first }).count
        guard count >= 3 else { return nil }
        let info = trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces)
        if first == "`", info.contains("`") { return nil }
        let lang = info.split(whereSeparator: \.isWhitespace).first.map(String.init)
        return (first, count, lang)
    }

    private static func isFenceClose(_ line: String, marker: Character, minCount: Int) -> Bool {
        let trimmed = line.drop(while: { $0 == " " || $0 == "\t" })
        guard trimmed.first == marker else { return false }
        let count = trimmed.prefix(while: { $0 == marker }).count
        guard count >= minCount else { return false }
        return trimmed.dropFirst(count).trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func updateFence(line: String, activeFence: inout Character?, activeFenceCount: inout Int) -> Bool? {
        if let active = activeFence {
            if isFenceClose(line, marker: active, minCount: activeFenceCount) {
                activeFence = nil
                activeFenceCount = 0
                return true
            }
            return nil
        }
        if let open = parseFenceOpen(line) {
            activeFence = open.marker
            activeFenceCount = open.count
            return true
        }
        return false
    }

    // MARK: - Inline Rendering & Image Vault Containment

    private static func isStandaloneImageSyntax(_ trimmed: String) -> Bool {
        firstMatch(pattern: #"^!\[\[[^\]]+\]\]$"#, in: trimmed) != nil
            || firstMatch(pattern: #"^!\[[^\[\]]*\]\([^)]+\)$"#, in: trimmed) != nil
    }

    private static func renderStandaloneImage(_ trimmed: String, context: inout RenderContext) -> String? {
        if let embed = firstMatch(pattern: #"^!\[\[([^\]]+)\]\]$"#, in: trimmed) {
            return renderVaultImageEmbed(inner: embed[1], context: context)
        }
        if let match = firstMatch(pattern: #"^!\[([^\[\]]*)\]\(((?=[^)])[^()]*(?:\([^()]*\)[^()]*)*)\)$"#, in: trimmed) {
            return renderImageTag(rawURL: match[2].trimmingCharacters(in: .whitespaces), alt: match[1], context: context)
        }
        return nil
    }

    private static func renderInline(_ text: String, context: inout RenderContext) -> String {
        var result = escapeHTML(text)
        var placeholders: [(token: String, html: String)] = []
        let nonce = UUID().uuidString.replacingOccurrences(of: "-", with: "")
        func stash(_ html: String) -> String {
            let token = "%%FOLIO\(nonce)_\(placeholders.count)%%"
            placeholders.append((token, html))
            return token
        }

        // 1. Inline code spans (supports single or double backticks).
        result = MarkdownRegexReplacement.replace(result, pattern: "`([^`]+)`") { match in
            stash("<code>\(match[1])</code>")
        }

        // 2. Inline math $...$ (avoids currency amounts with leading/trailing spaces).
        result = MarkdownRegexReplacement.replace(
            result,
            pattern: #"(?<!\\|\$)\$(?!\s)([^$\n]+?)(?<!\s)\$(?!\$|\d)"#
        ) { match in
            stash("<span class=\"folio-math\">\(match[1])</span>")
        }

        // 3. Obsidian image embeds ![[image.png|alt]].
        result = MarkdownRegexReplacement.replace(result, pattern: #"!\[\[([^\]]+)\]\]"#) { match in
            stash(renderVaultImageEmbed(inner: unescapeHTML(match[1]), context: context))
        }

        // 4. Standard images ![alt](url).
        let urlPattern = #"(?=[^)])[^()]*(?:\([^()]*\)[^()]*)*"#
        result = MarkdownRegexReplacement.replace(result, pattern: #"!\[([^\[\]]*)\]\((\#(urlPattern))\)"#) { match in
            let alt = unescapeHTML(match[1])
            let rawURL = unescapeHTML(match[2]).trimmingCharacters(in: .whitespaces)
            return stash(renderImageTag(rawURL: rawURL, alt: alt, context: context))
        }

        // 5. Standard Markdown links [text](url); style the label inline before stashing the entire anchor
        // so bare-URL autolinking never nests another <a> inside an existing link label.
        result = MarkdownRegexReplacement.replace(result, pattern: #"\[([^\[\]]+)\]\((\#(urlPattern))\)"#) { match in
            let label = applyInlineFormatting(match[1])
            let rawURL = unescapeHTML(match[2]).trimmingCharacters(in: .whitespaces)
            guard isSafeLinkURL(rawURL) else { return label }
            return stash("<a href=\"\(attributeEscape(rawURL))\">\(label)</a>")
        }

        // 6. Obsidian wikilinks [[target|alias]].
        result = MarkdownRegexReplacement.replace(result, pattern: #"\[\[([^\]\n]+)\]\]"#) { match in
            let rawInner = unescapeHTML(match[1])
            let parts = rawInner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
            let targetWithAnchor = String(parts[0])
            let target = targetWithAnchor
                .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)[0]
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let display = parts.count > 1 ? String(parts[1]) : targetWithAnchor
            guard !target.isEmpty else { return escapeHTML(display) }
            let encoded = percentEncodePathSegment(target)
            return stash("<a class=\"folio-wiki\" href=\"folio-wiki://open/\(encoded)\">\(escapeHTML(display))</a>")
        }

        // 7. Footnote references [^id].
        result = MarkdownRegexReplacement.replace(result, pattern: #"\[\^([A-Za-z0-9_-]+)\]"#) { match in
            let id = sanitizeFootnoteID(match[1])
            return stash("<sup class=\"folio-fn-ref\"><a href=\"#folio-fn-\(id)\">[\(escapeHTML(match[1]))]</a></sup>")
        }

        // 8. Bare https:// and http:// autolinks.
        result = MarkdownRegexReplacement.replace(result, pattern: #"(?<![="'])\b(https?://[^\s<>\[\]]+)"#) { match in
            var raw = match[1]
            var trailing = ""
            while let last = raw.last, ".,;:!?)".contains(last) {
                trailing.insert(last, at: trailing.startIndex)
                raw.removeLast()
            }
            let unescaped = unescapeHTML(raw)
            guard isSafeLinkURL(unescaped), !unescaped.isEmpty else { return match[0] }
            return "\(stash("<a href=\"\(attributeEscape(unescaped))\">\(escapeHTML(unescaped))</a>"))\(trailing)"
        }

        // 9. Inline emphasis, strikethrough, and highlight.
        result = applyInlineFormatting(result)

        for entry in placeholders.reversed() {
            result = result.replacingOccurrences(of: entry.token, with: entry.html)
        }
        return result
    }

    private static func applyInlineFormatting(_ input: String) -> String {
        var result = input
        result = MarkdownRegexReplacement.replace(result, pattern: #"==([^=\n]+)=="#) { "<mark>\($0[1])</mark>" }
        result = MarkdownRegexReplacement.replace(result, pattern: #"\*\*([^*]+)\*\*"#) { "<strong>\($0[1])</strong>" }
        result = MarkdownRegexReplacement.replace(result, pattern: #"__([^_]+)__"#) { "<strong>\($0[1])</strong>" }
        result = MarkdownRegexReplacement.replace(result, pattern: #"\*([^*]+)\*"#) { "<em>\($0[1])</em>" }
        result = MarkdownRegexReplacement.replace(
            result,
            pattern: #"(?<![\p{L}\p{N}])_([^_]+)_(?![\p{L}\p{N}])"#
        ) { "<em>\($0[1])</em>" }
        result = MarkdownRegexReplacement.replace(result, pattern: #"~~([^~]+)~~"#) { "<del>\($0[1])</del>" }
        return result
    }

    private static func renderVaultImageEmbed(inner: String, context: RenderContext) -> String {
        let parts = inner.split(separator: "|", maxSplits: 1, omittingEmptySubsequences: false)
        let rawTarget = String(parts[0]).trimmingCharacters(in: .whitespacesAndNewlines)
        let alt = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : rawTarget
        guard let vaultRoot = context.canonicalVaultRoot, !rawTarget.isEmpty else {
            return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
        }

        var candidatePaths: [String] = []
        if let noteDir = noteDirectoryPath(vaultRoot: vaultRoot, noteRelativePath: context.noteRelativePath) {
            candidatePaths.append((noteDir as NSString).appendingPathComponent(rawTarget))
        }
        candidatePaths.append((vaultRoot as NSString).appendingPathComponent(rawTarget))

        for candidate in candidatePaths {
            if let safePath = resolveContainedRegularFile(candidate: candidate, vaultRoot: vaultRoot),
               let tag = inlineSafeImage(path: safePath, alt: alt) {
                return tag
            }
        }
        return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
    }

    private static func renderImageTag(rawURL: String, alt: String, context: RenderContext) -> String {
        let lowered = rawURL.lowercased()
        if lowered.hasPrefix("https://") || lowered.hasPrefix("http://") {
            return "<img src=\"\(attributeEscape(rawURL))\" alt=\"\(attributeEscape(alt))\">"
        }
        guard let vaultRoot = context.canonicalVaultRoot,
              !rawURL.isEmpty,
              !rawURL.contains("\0")
        else {
            return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
        }

        let candidate: String
        if lowered.hasPrefix("file://") {
            guard let url = URL(string: rawURL), url.isFileURL else {
                return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
            }
            candidate = url.path(percentEncoded: false)
        } else if rawURL.hasPrefix("/") {
            candidate = rawURL.removingPercentEncoding ?? rawURL
        } else if rawURL.hasPrefix("~") || rawURL.contains(":") {
            // Reject home-relative paths and unknown URL schemes inside vault notes.
            return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
        } else {
            let decoded = rawURL.removingPercentEncoding ?? rawURL
            guard !decoded.contains("\0") else {
                return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
            }
            let baseDir = noteDirectoryPath(vaultRoot: vaultRoot, noteRelativePath: context.noteRelativePath) ?? vaultRoot
            candidate = (baseDir as NSString).appendingPathComponent(decoded)
        }

        guard let safePath = resolveContainedRegularFile(candidate: candidate, vaultRoot: vaultRoot),
              let tag = inlineSafeImage(path: safePath, alt: alt)
        else {
            return "<span class=\"folio-img-missing\">\(escapeHTML(alt))</span>"
        }
        return tag
    }

    private static func inlineSafeImage(path: String, alt: String) -> String? {
        let rawTag = "<img src=\"\(attributeEscape(path))\" alt=\"\(attributeEscape(alt))\">"
        let inlined = MarkdownImageInliner.inlineLocalImages(in: rawTag)
        // Never emit a raw filesystem path into HTML when inlining fails or exceeds size limits.
        guard inlined.contains("src=\"data:") else { return nil }
        return inlined
    }

    private static func noteDirectoryPath(vaultRoot: String, noteRelativePath: String?) -> String? {
        guard let noteRelativePath, !noteRelativePath.isEmpty else { return vaultRoot }
        let full = (vaultRoot as NSString).appendingPathComponent(noteRelativePath)
        return (full as NSString).deletingLastPathComponent
    }

    private static func canonicalDirectoryPath(for url: URL) -> String? {
        guard url.isFileURL else { return nil }
        let rawPath = url.path(percentEncoded: false)
        guard !rawPath.isEmpty, !rawPath.contains("\0"),
              let resolved = realpath(rawPath, nil)
        else { return nil }
        defer { free(resolved) }
        var info = stat()
        let canonical = String(cString: resolved)
        guard lstat(canonical, &info) == 0, (info.st_mode & S_IFMT) == S_IFDIR else { return nil }
        return canonical
    }

    private static func resolveContainedRegularFile(candidate: String, vaultRoot: String) -> String? {
        guard !candidate.isEmpty, !candidate.contains("\0"),
              let resolved = realpath(candidate, nil)
        else { return nil }
        defer { free(resolved) }
        let canonical = String(cString: resolved)
        let rootPrefix = vaultRoot.hasSuffix("/") ? vaultRoot : "\(vaultRoot)/"
        guard canonical.hasPrefix(rootPrefix) else { return nil }
        var info = stat()
        guard lstat(canonical, &info) == 0, (info.st_mode & S_IFMT) == S_IFREG else { return nil }
        return canonical
    }

    // MARK: - Lightweight Offline Syntax Highlighting

    private static let codeKeywords: Set<String> = [
        "func", "let", "var", "struct", "class", "enum", "protocol", "extension", "import",
        "return", "if", "else", "guard", "for", "while", "switch", "case", "default", "break",
        "continue", "try", "catch", "throw", "throws", "async", "await", "true", "false", "nil",
        "null", "undefined", "const", "function", "export", "from", "def", "lambda", "with",
        "as", "in", "is", "not", "and", "or", "None", "True", "False", "fn", "pub", "mut",
        "impl", "match", "use", "type", "interface", "select", "where", "insert", "update",
        "delete", "create", "table", "public", "private", "internal", "static", "self", "Self",
    ]

    private static func highlightCode(_ raw: String, language: String?) -> String {
        let lang = language?.lowercased() ?? ""
        let hashComments = ["py", "python", "sh", "bash", "zsh", "shell", "yaml", "yml", "rb", "ruby", "toml"].contains(lang)
        let dashComments = ["sql", "lua", "haskell"].contains(lang)
        let chars = Array(raw)
        var out = ""
        out.reserveCapacity(raw.utf8.count + 32)
        var i = 0

        while i < chars.count {
            let ch = chars[i]
            // Line comment //, #, or --
            if ch == "/", i + 1 < chars.count, chars[i + 1] == "/" {
                let start = i
                while i < chars.count, chars[i] != "\n" { i += 1 }
                out += "<span class=\"tok-c\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            if ch == "/", i + 1 < chars.count, chars[i + 1] == "*" {
                let start = i
                i += 2
                while i < chars.count {
                    if chars[i] == "*", i + 1 < chars.count, chars[i + 1] == "/" {
                        i += 2
                        break
                    }
                    i += 1
                }
                out += "<span class=\"tok-c\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            if hashComments, ch == "#" {
                let start = i
                while i < chars.count, chars[i] != "\n" { i += 1 }
                out += "<span class=\"tok-c\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            if dashComments, ch == "-", i + 1 < chars.count, chars[i + 1] == "-" {
                let start = i
                while i < chars.count, chars[i] != "\n" { i += 1 }
                out += "<span class=\"tok-c\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            // String literals "..." or '...'
            if ch == "\"" || ch == "'" {
                let quote = ch
                let start = i
                i += 1
                while i < chars.count {
                    if chars[i] == "\\", i + 1 < chars.count {
                        i += 2
                        continue
                    }
                    if chars[i] == quote {
                        i += 1
                        break
                    }
                    if chars[i] == "\n" { break }
                    i += 1
                }
                out += "<span class=\"tok-s\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            // Numbers
            if ch.isNumber {
                let start = i
                while i < chars.count, chars[i].isNumber || chars[i] == "." || chars[i] == "_" || chars[i] == "x" || chars[i] == "X" {
                    i += 1
                }
                out += "<span class=\"tok-n\">\(escapeHTML(String(chars[start..<i])))</span>"
                continue
            }
            // Identifiers & keywords
            if ch.isLetter || ch == "_" {
                let start = i
                while i < chars.count, chars[i].isLetter || chars[i].isNumber || chars[i] == "_" {
                    i += 1
                }
                let word = String(chars[start..<i])
                if codeKeywords.contains(word) || codeKeywords.contains(word.lowercased()) {
                    out += "<span class=\"tok-k\">\(escapeHTML(word))</span>"
                } else {
                    out += escapeHTML(word)
                }
                continue
            }
            out += escapeHTML(String(ch))
            i += 1
        }
        return out
    }

    // MARK: - Escaping & Utilities

    private static func isSafeLinkURL(_ rawURL: String) -> Bool {
        let normalized = rawURL.lowercased()
        if normalized.hasPrefix("#") { return true }
        guard let colonIndex = normalized.firstIndex(of: ":") else { return false }
        let scheme = String(normalized[..<colonIndex])
        return allowedLinkSchemes.contains(scheme)
    }

    private static func escapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func unescapeHTML(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&amp;", with: "&")
    }

    private static func attributeEscape(_ string: String) -> String {
        string
            .replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
    }

    private static func sanitizeFootnoteID(_ id: String) -> String {
        String(id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "_" || $0 == "-" })
    }

    private static func percentEncodePathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#[]@!$&'()*+,;=")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? ""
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

    // MARK: - HTML Shell

    private static func document(wrapping body: String, isDark: Bool) -> String {
        let fg = isDark ? "rgba(255,255,255,0.92)" : "rgba(24,24,27,0.94)"
        let fgMuted = isDark ? "rgba(255,255,255,0.62)" : "rgba(63,63,70,0.72)"
        let fgFaint = isDark ? "rgba(255,255,255,0.42)" : "rgba(113,113,122,0.72)"
        let border = isDark ? "rgba(255,255,255,0.14)" : "rgba(0,0,0,0.12)"
        let surface = isDark ? "rgba(255,255,255,0.06)" : "rgba(0,0,0,0.04)"
        let surfaceStrong = isDark ? "rgba(255,255,255,0.10)" : "rgba(0,0,0,0.07)"
        let accent = isDark ? "#59adff" : "#0a66e0"
        let markBg = isDark ? "rgba(250,204,21,0.28)" : "rgba(250,204,21,0.42)"
        let kw = isDark ? "#ff7ab2" : "#ad1d61"
        let str = isDark ? "#ff9f7f" : "#b83b1c"
        let num = isDark ? "#d9bfff" : "#5b21b6"
        let com = isDark ? "rgba(255,255,255,0.42)" : "rgba(82,82,91,0.68)"
        let scheme = isDark ? "dark" : "light"

        let style = """
        <style>
          \(ThinScrollChrome.webStyle)
          :root { color-scheme: \(scheme); }
          * { box-sizing: border-box; }
          body {
            background: transparent;
            color: \(fg);
            font: 13px/1.62 -apple-system, BlinkMacSystemFont, "SF Pro Text", system-ui, sans-serif;
            margin: 0;
            padding: 12px 14px 18px;
            word-wrap: break-word;
            overflow-wrap: break-word;
          }
          h1 { font-size: 20px; font-weight: 700; margin: 12px 0 6px; line-height: 1.28; }
          h2 { font-size: 16.5px; font-weight: 650; margin: 12px 0 5px; line-height: 1.32; padding-bottom: 3px; border-bottom: 1px solid \(border); }
          h3 { font-size: 14.5px; font-weight: 600; margin: 10px 0 4px; }
          h4, h5, h6 { font-size: 13px; font-weight: 600; margin: 8px 0 4px; color: \(fgMuted); }
          h1:first-child, h2:first-child, h3:first-child { margin-top: 2px; }
          p { margin: 5px 0; }
          a { color: \(accent); text-decoration: none; }
          a:hover { text-decoration: underline; }
          a.folio-wiki { border-bottom: 1px dashed \(accent); }
          code {
            background: \(surfaceStrong);
            padding: 1px 4.5px;
            border-radius: 4px;
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 11.5px;
          }
          mark { background: \(markBg); color: inherit; padding: 0 2px; border-radius: 3px; }
          .folio-code {
            margin: 8px 0;
            background: \(surface);
            border: 1px solid \(border);
            border-radius: 8px;
            overflow: hidden;
          }
          .folio-code-head {
            display: flex;
            align-items: center;
            justify-content: space-between;
            padding: 3px 9px;
            font-size: 10px;
            color: \(fgFaint);
            border-bottom: 1px solid \(border);
            background: \(surface);
          }
          .folio-lang { text-transform: uppercase; letter-spacing: 0.04em; font-weight: 600; }
          .folio-copy { color: \(fgMuted); font-weight: 500; text-decoration: none; }
          .folio-copy:hover { color: \(accent); text-decoration: none; }
          .folio-code pre {
            margin: 0;
            padding: 9px 11px;
            overflow-x: auto;
            font-family: ui-monospace, "SF Mono", Menlo, monospace;
            font-size: 11.5px;
            line-height: 1.5;
          }
          .folio-code pre code { background: none; padding: 0; font-size: inherit; }
          .tok-k { color: \(kw); font-weight: 500; }
          .tok-s { color: \(str); }
          .tok-n { color: \(num); }
          .tok-c { color: \(com); font-style: italic; }
          blockquote {
            border-left: 3px solid \(border);
            margin: 7px 0;
            padding: 3px 0 3px 11px;
            color: \(fgMuted);
          }
          .folio-callout {
            margin: 8px 0;
            padding: 8px 11px;
            border-radius: 8px;
            border-left: 3px solid #3b82f6;
            background: rgba(59,130,246,\(isDark ? "0.12" : "0.08"));
          }
          .folio-callout-title {
            font-size: 11px;
            font-weight: 700;
            letter-spacing: 0.03em;
            margin-bottom: 3px;
            color: #3b82f6;
          }
          .folio-callout-tip { border-left-color: #10b981; background: rgba(16,185,129,\(isDark ? "0.12" : "0.08")); }
          .folio-callout-tip .folio-callout-title { color: #10b981; }
          .folio-callout-important { border-left-color: #a855f7; background: rgba(168,85,247,\(isDark ? "0.12" : "0.08")); }
          .folio-callout-important .folio-callout-title { color: #a855f7; }
          .folio-callout-warning { border-left-color: #f59e0b; background: rgba(245,158,11,\(isDark ? "0.14" : "0.09")); }
          .folio-callout-warning .folio-callout-title { color: #f59e0b; }
          .folio-callout-caution { border-left-color: #ef4444; background: rgba(239,68,68,\(isDark ? "0.14" : "0.09")); }
          .folio-callout-caution .folio-callout-title { color: #ef4444; }
          .folio-callout-quote { border-left-color: \(fgFaint); background: \(surface); }
          .folio-callout-quote .folio-callout-title { color: \(fgMuted); }
          .folio-table-wrap {
            margin: 8px 0;
            overflow-x: auto;
            border: 1px solid \(border);
            border-radius: 7px;
          }
          table { border-collapse: collapse; width: 100%; font-size: 12px; }
          th, td {
            border-bottom: 1px solid \(border);
            border-right: 1px solid \(border);
            padding: 5px 9px;
            vertical-align: top;
            overflow-wrap: anywhere;
          }
          th:last-child, td:last-child { border-right: none; }
          tr:last-child td { border-bottom: none; }
          th { background: \(surfaceStrong); font-weight: 600; }
          tr:nth-child(even) td { background: \(surface); }
          ul, ol { padding-left: 20px; margin: 5px 0; }
          li { margin: 2px 0; }
          .folio-task-item {
            list-style: none;
            margin-left: -18px;
            display: flex;
            align-items: flex-start;
            gap: 7px;
          }
          .folio-task {
            flex: 0 0 13px;
            width: 13px;
            height: 13px;
            margin-top: 4px;
            border-radius: 3.5px;
            border: 1.25px solid \(isDark ? "rgba(255,255,255,0.42)" : "rgba(0,0,0,0.32)");
            display: inline-flex;
            align-items: center;
            justify-content: center;
            font-size: 9.5px;
            line-height: 1;
            color: #fff;
            text-decoration: none;
          }
          .folio-task:hover { border-color: \(accent); text-decoration: none; }
          .folio-task.is-checked { background: \(accent); border-color: \(accent); }
          .folio-task-item.is-done .folio-task-text { color: \(fgMuted); text-decoration: line-through; }
          .folio-math {
            font-family: "STIXGeneral", "Times New Roman", Georgia, serif;
            font-style: italic;
            padding: 0 2px;
          }
          .folio-math-block {
            margin: 8px 0;
            padding: 8px 12px;
            border-radius: 7px;
            background: \(surface);
            font-family: "STIXGeneral", "Times New Roman", Georgia, serif;
            font-style: italic;
            text-align: center;
            overflow-x: auto;
          }
          img { max-width: 100%; border-radius: 8px; margin: 4px 0; display: block; }
          figure { margin: 8px 0; }
          .folio-img-missing {
            display: inline-block;
            font-size: 11px;
            color: \(fgFaint);
            background: \(surface);
            border: 1px dashed \(border);
            border-radius: 5px;
            padding: 2px 7px;
          }
          .folio-footnotes { margin-top: 16px; font-size: 11.5px; color: \(fgMuted); }
          .folio-fn-ref a { font-size: 10px; }
          hr { border: none; border-top: 1px solid \(border); margin: 10px 0; }
          .folio-empty { color: \(fgFaint); font-style: italic; }
        </style>
        """
        return """
        <!DOCTYPE html>
        <html>
        <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <meta http-equiv="Content-Security-Policy" content="default-src 'none'; img-src data: https: http:; style-src 'unsafe-inline'; base-uri 'none'; form-action 'none'">
        \(style)
        </head>
        <body>\(body)</body>
        </html>
        """
    }
}
