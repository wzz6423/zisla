import AppKit
import Foundation
import SwiftUI

enum AgentChatMarkdown {
    struct ListItem: Equatable, Sendable {
        let depth: Int
        let number: Int?
        let text: String
    }

    enum Block: Equatable, Sendable {
        case heading(level: Int, text: String)
        case paragraph(text: String)
        case bulletList(items: [ListItem])
        case orderedList(items: [ListItem])
        case blockquote(lines: [String])
        case codeBlock(language: String?, content: String)
        case table(header: [String], rows: [[String]])
        case image(url: String, alt: String)
        case horizontalRule
    }

    private struct Palette {
        let body: NSColor
        let secondary: NSColor
        let codeBackground: NSColor
        let link: NSColor

        init(colorScheme: ColorScheme) {
            if colorScheme == .dark {
                body = .white.withAlphaComponent(0.92)
                secondary = .white.withAlphaComponent(0.62)
                codeBackground = .white.withAlphaComponent(0.09)
                link = NSColor(calibratedRed: 0.45, green: 0.72, blue: 1.0, alpha: 1)
            } else {
                body = .labelColor
                secondary = .secondaryLabelColor
                codeBackground = .black.withAlphaComponent(0.055)
                link = .linkColor
            }
        }
    }

    static func isSafeLink(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased() else { return false }
        return scheme == "http" || scheme == "https" || scheme == "mailto"
    }

    static func parse(_ source: String) -> [Block] {
        let lines = source
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        var blocks: [Block] = []
        var index = 0

        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                index += 1
                continue
            }
            if let fence = fenceInfo(line) {
                let (content, next) = collectCodeBlock(lines: lines, from: index + 1, marker: fence.marker)
                blocks.append(.codeBlock(language: fence.language, content: content))
                index = next
                continue
            }
            if isHorizontalRule(line) {
                blocks.append(.horizontalRule)
                index += 1
                continue
            }
            if let heading = headingInfo(line) {
                blocks.append(.heading(level: heading.level, text: heading.text))
                index += 1
                continue
            }
            if let image = imageInfo(line) {
                blocks.append(.image(url: image.url, alt: image.alt))
                index += 1
                continue
            }
            if let table = collectTableIfPresent(lines: lines, from: index) {
                blocks.append(.table(header: table.header, rows: table.rows))
                index = table.next
                continue
            }
            if line.trimmingCharacters(in: .whitespaces).hasPrefix(">") {
                let (quoteLines, next) = collectBlockquote(lines: lines, from: index)
                blocks.append(.blockquote(lines: quoteLines))
                index = next
                continue
            }
            if bulletItemInfo(line) != nil {
                let (items, next) = collectList(lines: lines, from: index, ordered: false)
                blocks.append(.bulletList(items: items))
                index = next
                continue
            }
            if orderedItemInfo(line) != nil {
                let (items, next) = collectList(lines: lines, from: index, ordered: true)
                blocks.append(.orderedList(items: items))
                index = next
                continue
            }
            let (text, next) = collectParagraph(lines: lines, from: index)
            blocks.append(.paragraph(text: text))
            index = next
        }
        return blocks
    }

    @MainActor
    private static let renderCache: NSCache<NSString, NSAttributedString> = {
        let cache = NSCache<NSString, NSAttributedString>()
        cache.countLimit = 128
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()
    @MainActor
    private(set) static var cacheHits = 0

    @MainActor
    static func clearRenderCache() {
        renderCache.removeAllObjects()
        cacheHits = 0
    }

    @MainActor
    static func attributedString(
        from source: String,
        colorScheme: ColorScheme,
        baseFontSize: CGFloat = NSFont.systemFontSize,
        cacheResult: Bool = true
    ) -> NSAttributedString {
        let key = "\(colorScheme == .dark ? "d" : "l"):\(Int(baseFontSize * 2)):\(source.utf8.count):\(source)" as NSString
        if let cached = renderCache.object(forKey: key) {
            cacheHits &+= 1
            return cached
        }
        let blocks = parse(source)
        guard !blocks.isEmpty else { return NSAttributedString() }
        let palette = Palette(colorScheme: colorScheme)
        let output = NSMutableAttributedString()

        for (index, block) in blocks.enumerated() {
            if index > 0 {
                output.append(NSAttributedString(string: "\n"))
            }
            let isLast = index == blocks.count - 1
            output.append(render(
                block,
                isFirst: index == 0,
                isLast: isLast,
                baseFontSize: baseFontSize,
                palette: palette
            ))
        }
        let immutable = NSAttributedString(attributedString: output)
        if cacheResult {
            renderCache.setObject(immutable, forKey: key, cost: source.utf8.count * 4)
        }
        return immutable
    }

    // MARK: - Block parsing

    private static func collectParagraph(lines: [String], from start: Int) -> (String, Int) {
        var collected: [String] = []
        var index = start
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { break }
            if index > start {
                if isBlockStart(line) { break }
                if line.contains("|"), index + 1 < lines.count, isTableDelimiter(lines[index + 1]) {
                    break
                }
            }
            collected.append(line)
            index += 1
        }
        // Preserve soft line breaks inside chat messages rather than collapsing lines with spaces.
        return (collected.joined(separator: "\n"), index)
    }

    private static func collectList(
        lines: [String],
        from start: Int,
        ordered: Bool
    ) -> ([ListItem], Int) {
        var items: [ListItem] = []
        var index = start
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty { break }
            if ordered {
                guard let info = orderedItemInfo(line) else { break }
                items.append(ListItem(depth: info.depth, number: info.number, text: normalizeTaskPrefix(info.text)))
            } else {
                guard let info = bulletItemInfo(line) else { break }
                items.append(ListItem(depth: info.depth, number: nil, text: normalizeTaskPrefix(info.text)))
            }
            index += 1
        }
        return (items, index)
    }

    private static func collectBlockquote(lines: [String], from start: Int) -> ([String], Int) {
        var collected: [String] = []
        var index = start
        while index < lines.count {
            let trimmed = lines[index].trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix(">") else { break }
            var body = String(trimmed.dropFirst())
            if body.hasPrefix(" ") { body.removeFirst() }
            collected.append(body)
            index += 1
        }
        return (collected, index)
    }

    private static func collectCodeBlock(
        lines: [String],
        from start: Int,
        marker: String
    ) -> (String, Int) {
        var collected: [String] = []
        var index = start
        while index < lines.count {
            let line = lines[index]
            if isClosingFence(line, matching: marker) {
                return (collected.joined(separator: "\n"), index + 1)
            }
            collected.append(line)
            index += 1
        }
        return (collected.joined(separator: "\n"), index)
    }

    private static func isBlockStart(_ line: String) -> Bool {
        fenceInfo(line) != nil
            || isHorizontalRule(line)
            || headingInfo(line) != nil
            || imageInfo(line) != nil
            || isTableDelimiter(line)
            || line.trimmingCharacters(in: .whitespaces).hasPrefix(">")
            || bulletItemInfo(line) != nil
            || orderedItemInfo(line) != nil
    }

    private static func fenceInfo(_ line: String) -> (marker: String, language: String?)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let ch = trimmed.first, ch == "`" || ch == "~" else { return nil }
        let marker = String(trimmed.prefix { $0 == ch })
        guard marker.count >= 3 else { return nil }
        let language = trimmed.dropFirst(marker.count).trimmingCharacters(in: .whitespaces)
        return (marker, language.isEmpty ? nil : language)
    }

    private static func isClosingFence(_ line: String, matching marker: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let ch = marker.first, trimmed.first == ch else { return false }
        let closing = trimmed.prefix { $0 == ch }
        guard closing.count >= marker.count else { return false }
        return trimmed.dropFirst(closing.count).trimmingCharacters(in: .whitespaces).isEmpty
    }

    private static func isHorizontalRule(_ line: String) -> Bool {
        let stripped = line.replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\t", with: "")
        guard stripped.count >= 3, let first = stripped.first,
              first == "-" || first == "*" || first == "_" else { return false }
        return stripped.allSatisfy { $0 == first }
    }

    private static func headingInfo(_ line: String) -> (level: Int, text: String)? {
        var trimmed = line.trimmingCharacters(in: .whitespaces)
        var level = 0
        while trimmed.hasPrefix("#") {
            level += 1
            trimmed.removeFirst()
            guard level <= 6 else { return nil }
        }
        guard level > 0, trimmed.hasPrefix(" ") else { return nil }
        return (level, trimmed.trimmingCharacters(in: .whitespaces))
    }

    private static func imageInfo(_ line: String) -> (url: String, alt: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("!"),
              let open = trimmed.firstIndex(of: "["),
              let close = trimmed.firstIndex(of: "]"),
              open == trimmed.index(after: trimmed.startIndex),
              open < close else { return nil }
        let afterClose = trimmed.index(after: close)
        guard afterClose < trimmed.endIndex, trimmed[afterClose] == "(" else { return nil }
        let alt = String(trimmed[trimmed.index(after: open)..<close])
        var depth = 0
        var endParen: String.Index?
        var cursor = afterClose
        while cursor < trimmed.endIndex {
            switch trimmed[cursor] {
            case "(": depth += 1
            case ")":
                depth -= 1
                if depth == 0 {
                    endParen = cursor
                }
            default: break
            }
            if endParen != nil { break }
            cursor = trimmed.index(after: cursor)
        }
        guard let endParen, trimmed.index(after: endParen) == trimmed.endIndex else { return nil }
        var url = String(trimmed[trimmed.index(after: afterClose)..<endParen]).trimmingCharacters(in: .whitespaces)
        if let quoteStart = url.firstIndex(of: "\""),
           let quoteEnd = url.lastIndex(of: "\""), quoteStart < quoteEnd {
            url = String(url[..<quoteStart]).trimmingCharacters(in: .whitespaces)
        }
        return (url, alt)
    }

    private static func collectTableIfPresent(
        lines: [String],
        from start: Int
    ) -> (header: [String], rows: [[String]], next: Int)? {
        guard start + 1 < lines.count,
              lines[start].contains("|"),
              isTableDelimiter(lines[start + 1]) else { return nil }
        let header = splitTableRow(lines[start])
        guard !header.isEmpty else { return nil }
        var rows: [[String]] = []
        var index = start + 2
        while index < lines.count {
            let line = lines[index]
            if line.trimmingCharacters(in: .whitespaces).isEmpty || !line.contains("|") { break }
            rows.append(splitTableRow(line))
            index += 1
        }
        return (header, rows, index)
    }

    private static func isTableDelimiter(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") else { return false }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return false }
        return cells.allSatisfy { cell in
            var marker = cell.trimmingCharacters(in: .whitespaces)
            if marker.hasPrefix(":") { marker.removeFirst() }
            if marker.hasSuffix(":") { marker.removeLast() }
            return marker.count >= 3 && marker.allSatisfy { $0 == "-" }
        }
    }

    private static func splitTableRow(_ line: String) -> [String] {
        var row = line.trimmingCharacters(in: .whitespaces)
        if row.hasPrefix("|") { row.removeFirst() }
        if row.hasSuffix("|") { row.removeLast() }
        return row
            .split(separator: "|", omittingEmptySubsequences: false)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func leadingIndentDepth(_ line: String) -> Int {
        var spaces = 0
        for ch in line {
            if ch == " " {
                spaces += 1
            } else if ch == "\t" {
                spaces += 2
            } else {
                break
            }
        }
        return min(spaces / 2, 4)
    }

    private static func bulletItemInfo(_ line: String) -> (depth: Int, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard let first = trimmed.first, first == "-" || first == "*" || first == "+" else { return nil }
        let rest = trimmed.dropFirst()
        guard rest.first == " " || rest.first == "\t" else { return nil }
        return (leadingIndentDepth(line), String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    private static func orderedItemInfo(_ line: String) -> (depth: Int, number: Int, text: String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        var digits = ""
        for ch in trimmed {
            if ch.isNumber {
                digits.append(ch)
            } else {
                break
            }
        }
        guard !digits.isEmpty, digits.count <= 9, let number = Int(digits) else { return nil }
        let afterDigits = trimmed.dropFirst(digits.count)
        guard let delimiter = afterDigits.first, delimiter == "." || delimiter == ")" else { return nil }
        let rest = afterDigits.dropFirst()
        guard rest.first == " " || rest.first == "\t" else { return nil }
        return (leadingIndentDepth(line), number, String(rest.dropFirst()).trimmingCharacters(in: .whitespaces))
    }

    private static func normalizeTaskPrefix(_ text: String) -> String {
        if text.hasPrefix("[ ] ") || text == "[ ]" {
            let remainder = text.dropFirst(3).trimmingCharacters(in: .whitespaces)
            return "☐ " + remainder
        }
        if text.lowercased().hasPrefix("[x] ") || text.lowercased() == "[x]" {
            let remainder = text.dropFirst(3).trimmingCharacters(in: .whitespaces)
            return "☑ " + remainder
        }
        return text
    }

    // MARK: - AppKit rendering

    private static func render(
        _ block: Block,
        isFirst: Bool,
        isLast: Bool,
        baseFontSize: CGFloat,
        palette: Palette
    ) -> NSAttributedString {
        switch block {
        case let .heading(level, text):
            let size: CGFloat
            let weight: NSFont.Weight
            switch level {
            case 1: size = baseFontSize + 5; weight = .bold
            case 2: size = baseFontSize + 3; weight = .bold
            case 3: size = baseFontSize + 1.5; weight = .semibold
            default: size = baseFontSize; weight = .semibold
            }
            let style = paragraphStyle(
                lineSpacing: 3,
                paragraphSpacingBefore: isFirst ? 0 : (level <= 2 ? 10 : 6),
                paragraphSpacing: isLast ? 0 : 6
            )
            return inlineAttributedString(
                text,
                baseFont: .systemFont(ofSize: size, weight: weight),
                color: palette.body,
                palette: palette,
                paragraphStyle: style
            )

        case let .paragraph(text):
            let style = paragraphStyle(lineSpacing: 4, paragraphSpacing: isLast ? 0 : 8)
            return inlineAttributedString(
                text,
                baseFont: .systemFont(ofSize: baseFontSize),
                color: palette.body,
                palette: palette,
                paragraphStyle: style
            )

        case let .bulletList(items):
            return renderList(items: items, ordered: false, isLastBlock: isLast, baseFontSize: baseFontSize, palette: palette)

        case let .orderedList(items):
            return renderList(items: items, ordered: true, isLastBlock: isLast, baseFontSize: baseFontSize, palette: palette)

        case let .blockquote(lines):
            let result = NSMutableAttributedString()
            let style = paragraphStyle(lineSpacing: 4, paragraphSpacing: isLast ? 0 : 8)
            style.firstLineHeadIndent = 6
            style.headIndent = 18
            for (index, line) in lines.enumerated() {
                if index > 0 { result.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: style])) }
                result.append(NSAttributedString(
                    string: "▎ ",
                    attributes: [
                        .font: NSFont.systemFont(ofSize: baseFontSize),
                        .foregroundColor: palette.secondary,
                        .paragraphStyle: style,
                    ]
                ))
                result.append(inlineAttributedString(
                    line,
                    baseFont: .systemFont(ofSize: baseFontSize),
                    color: palette.secondary,
                    palette: palette,
                    paragraphStyle: style
                ))
            }
            return result

        case let .codeBlock(language, content):
            let result = NSMutableAttributedString()
            let codeFont = NSFont.monospacedSystemFont(ofSize: max(11, baseFontSize - 1), weight: .regular)
            let style = paragraphStyle(lineSpacing: 3, paragraphSpacing: isLast ? 0 : 8)
            style.firstLineHeadIndent = 10
            style.headIndent = 10
            style.tailIndent = -10
            if let language, !language.isEmpty {
                let headerStyle = paragraphStyle(lineSpacing: 2, paragraphSpacing: 2)
                headerStyle.firstLineHeadIndent = 10
                headerStyle.headIndent = 10
                headerStyle.tailIndent = -10
                result.append(NSAttributedString(
                    string: language + "\n",
                    attributes: [
                        .font: NSFont.monospacedSystemFont(ofSize: max(10, baseFontSize - 2), weight: .medium),
                        .foregroundColor: palette.secondary,
                        .backgroundColor: palette.codeBackground,
                        .paragraphStyle: headerStyle,
                    ]
                ))
            }
            result.append(NSAttributedString(
                string: content,
                attributes: [
                    .font: codeFont,
                    .foregroundColor: palette.body,
                    .backgroundColor: palette.codeBackground,
                    .paragraphStyle: style,
                ]
            ))
            return result

        case let .table(header, rows):
            return renderTable(header: header, rows: rows, isLastBlock: isLast, baseFontSize: baseFontSize, palette: palette)

        case let .image(url, alt):
            let style = paragraphStyle(lineSpacing: 4, paragraphSpacing: isLast ? 0 : 8)
            return NSAttributedString(
                string: "🖼 " + (alt.isEmpty ? url : alt),
                attributes: [
                    .font: NSFont.systemFont(ofSize: baseFontSize),
                    .foregroundColor: palette.secondary,
                    .paragraphStyle: style,
                ]
            )

        case .horizontalRule:
            let style = paragraphStyle(lineSpacing: 2, paragraphSpacingBefore: 4, paragraphSpacing: isLast ? 0 : 8)
            return NSAttributedString(
                string: "────────────────────",
                attributes: [
                    .font: NSFont.systemFont(ofSize: max(10, baseFontSize - 1)),
                    .foregroundColor: palette.secondary.withAlphaComponent(0.45),
                    .paragraphStyle: style,
                ]
            )
        }
    }

    private static func renderList(
        items: [ListItem],
        ordered: Bool,
        isLastBlock: Bool,
        baseFontSize: CGFloat,
        palette: Palette
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let font = NSFont.systemFont(ofSize: baseFontSize)
        for (index, item) in items.enumerated() {
            let isLastItem = index == items.count - 1
            let style = paragraphStyle(lineSpacing: 4, paragraphSpacing: isLastItem ? (isLastBlock ? 0 : 8) : 4)
            let firstIndent = 6 + CGFloat(item.depth) * 14
            let hangingIndent = firstIndent + (ordered ? 22 : 14)
            style.firstLineHeadIndent = firstIndent
            style.headIndent = hangingIndent
            style.tabStops = [NSTextTab(textAlignment: .left, location: hangingIndent)]
            if index > 0 {
                result.append(NSAttributedString(string: "\n"))
            }
            let marker = ordered ? "\(item.number ?? (index + 1)).\t" : "•\t"
            result.append(NSAttributedString(
                string: marker,
                attributes: [
                    .font: font,
                    .foregroundColor: palette.secondary,
                    .paragraphStyle: style,
                ]
            ))
            result.append(inlineAttributedString(
                item.text,
                baseFont: font,
                color: palette.body,
                palette: palette,
                paragraphStyle: style
            ))
        }
        return result
    }

    private static func renderTable(
        header: [String],
        rows: [[String]],
        isLastBlock: Bool,
        baseFontSize: CGFloat,
        palette: Palette
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let columnCount = max(header.count, rows.map(\.count).max() ?? 1)
        let columnWidth: CGFloat = max(72, floor(360 / CGFloat(max(1, columnCount))))
        let stops = (1..<columnCount).map { NSTextTab(textAlignment: .left, location: CGFloat($0) * columnWidth) }

        func rowStyle(spacing: CGFloat) -> NSMutableParagraphStyle {
            let style = paragraphStyle(lineSpacing: 3, paragraphSpacing: spacing)
            style.tabStops = stops
            return style
        }

        let headerStyle = rowStyle(spacing: 3)
        let headerFont = NSFont.systemFont(ofSize: max(11, baseFontSize - 0.5), weight: .semibold)
        for col in 0..<columnCount {
            if col > 0 { result.append(NSAttributedString(string: "\t", attributes: [.paragraphStyle: headerStyle])) }
            let cell = col < header.count ? header[col] : ""
            result.append(inlineAttributedString(cell, baseFont: headerFont, color: palette.body, palette: palette, paragraphStyle: headerStyle))
        }

        let dividerStyle = rowStyle(spacing: 3)
        let dividerText = (0..<columnCount).map { _ in "────────" }.joined(separator: "\t")
        result.append(NSAttributedString(
            string: "\n" + dividerText,
            attributes: [
                .font: NSFont.systemFont(ofSize: max(9, baseFontSize - 2)),
                .foregroundColor: palette.secondary.withAlphaComponent(0.45),
                .paragraphStyle: dividerStyle,
            ]
        ))

        let bodyFont = NSFont.systemFont(ofSize: max(11, baseFontSize - 0.5))
        for (rowIndex, row) in rows.enumerated() {
            let isLastRow = rowIndex == rows.count - 1
            let style = rowStyle(spacing: isLastRow ? (isLastBlock ? 0 : 8) : 3)
            result.append(NSAttributedString(string: "\n", attributes: [.paragraphStyle: style]))
            for col in 0..<columnCount {
                if col > 0 { result.append(NSAttributedString(string: "\t", attributes: [.paragraphStyle: style])) }
                let cell = col < row.count ? row[col] : ""
                result.append(inlineAttributedString(cell, baseFont: bodyFont, color: palette.body, palette: palette, paragraphStyle: style))
            }
        }
        return result
    }

    private static func inlineAttributedString(
        _ source: String,
        baseFont: NSFont,
        color: NSColor,
        palette: Palette,
        paragraphStyle: NSParagraphStyle
    ) -> NSAttributedString {
        guard let parsed = try? AttributedString(
            markdown: source,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) else {
            return NSAttributedString(string: source, attributes: [
                .font: baseFont,
                .foregroundColor: color,
                .paragraphStyle: paragraphStyle,
            ])
        }
        let result = NSMutableAttributedString()
        for run in parsed.runs {
            let piece = String(parsed[run.range].characters)
            guard !piece.isEmpty else { continue }
            var font = baseFont
            let intent = run.inlinePresentationIntent ?? []
            if intent.contains(.code) {
                font = .monospacedSystemFont(ofSize: max(11, baseFont.pointSize - 1), weight: .regular)
            } else {
                if intent.contains(.stronglyEmphasized) {
                    font = NSFontManager.shared.convert(font, toHaveTrait: .boldFontMask)
                }
                if intent.contains(.emphasized) {
                    font = NSFontManager.shared.convert(font, toHaveTrait: .italicFontMask)
                }
            }
            var attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: color,
                .paragraphStyle: paragraphStyle,
            ]
            if intent.contains(.code) {
                attributes[.backgroundColor] = palette.codeBackground
            }
            if intent.contains(.strikethrough) {
                attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            }
            if let url = run.link, isSafeLink(url) {
                attributes[.link] = url
                attributes[.foregroundColor] = palette.link
                attributes[.underlineStyle] = NSUnderlineStyle.single.rawValue
            }
            result.append(NSAttributedString(string: piece, attributes: attributes))
        }
        return result
    }

    private static func paragraphStyle(
        lineSpacing: CGFloat,
        paragraphSpacingBefore: CGFloat = 0,
        paragraphSpacing: CGFloat = 0
    ) -> NSMutableParagraphStyle {
        let style = NSMutableParagraphStyle()
        style.lineSpacing = lineSpacing
        style.paragraphSpacingBefore = paragraphSpacingBefore
        style.paragraphSpacing = paragraphSpacing
        return style
    }
}
