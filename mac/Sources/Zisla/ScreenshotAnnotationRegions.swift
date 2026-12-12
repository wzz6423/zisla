import CoreGraphics
import Foundation

struct ScreenshotDetectedRegion: Identifiable, Equatable, Sendable {
    enum Kind: Sendable {
        case text
        case paragraph
        case link
        case rectangle
    }

    let id: UUID
    let rect: CGRect
    let text: String
    let kind: Kind
    let rows: [CGRect]
    var textRows: [[CGRect]]?

    init(id: UUID = UUID(), rect: CGRect, text: String, kind: Kind = .text, rows: [CGRect] = [], textRows: [[CGRect]]? = nil) {
        self.id = id
        self.rect = rect
        self.text = text
        self.kind = kind
        self.rows = rows.isEmpty ? [rect] : rows
        self.textRows = textRows
    }
}

struct ScreenshotTextSelection: Codable, Equatable, Sendable {
    var rows: [[CGRect]]
    var start: Int
    var end: Int
    var padding: CGSize
    var clipBounds: CGRect?

    init?(rows: [[CGRect]], start: Int, end: Int, padding: CGSize = .zero, clipBounds: CGRect? = nil) {
        guard clipBounds.map(Self.isValidRect) ?? true, !rows.isEmpty, rows.allSatisfy({ row in
            !row.isEmpty && row.allSatisfy { glyph in
                Self.isValidRect(glyph) && (clipBounds.map { Self.isValidRect(glyph.intersection($0)) } ?? true)
            }
        }), start >= 0, end > start, end <= rows.reduce(0, { $0 + $1.count }),
              padding.width.isFinite, padding.height.isFinite, padding.width >= 0, padding.height >= 0 else { return nil }
        self.rows = rows
        self.start = start
        self.end = end
        self.padding = padding
        self.clipBounds = clipBounds
    }

    private static func isValidRect(_ rect: CGRect) -> Bool {
        rect.minX.isFinite && rect.minY.isFinite && rect.width.isFinite && rect.height.isFinite && rect.width > 0 && rect.height > 0
    }

    private enum CodingKeys: String, CodingKey { case rows, start, end, padding, clipBounds }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard let selection = try Self(
            rows: container.decode([[CGRect]].self, forKey: .rows),
            start: container.decode(Int.self, forKey: .start),
            end: container.decode(Int.self, forKey: .end),
            padding: container.decode(CGSize.self, forKey: .padding),
            clipBounds: container.decodeIfPresent(CGRect.self, forKey: .clipBounds)
        ) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid screenshot text selection"))
        }
        self = selection
    }

    var selectedRows: [CGRect] {
        var offset = 0
        return rows.compactMap { row in
            defer { offset += row.count }
            let selected = row.enumerated().compactMap { index, rect in
                (start..<end).contains(offset + index) ? rect : nil
            }
            let bounds = selected.reduce(CGRect.null) { $0.union($1) }
            return bounds.isNull ? nil : bounds
        }
    }

    var outlineRows: [CGRect] {
        selectedRows.map { $0.insetBy(dx: -padding.width, dy: -padding.height).intersection(clipBounds ?? .infinite) }
    }

    mutating func rebase(from source: CGRect = CGRect(x: 0, y: 0, width: 1, height: 1), to bounds: CGRect) {
        let scaleX = source.width / bounds.width
        let scaleY = source.height / bounds.height
        let transform = CGAffineTransform(a: scaleX, b: 0, c: 0, d: scaleY,
                                          tx: (source.minX - bounds.minX) / bounds.width,
                                          ty: (source.minY - bounds.minY) / bounds.height)
        rows = rows.map { row in row.map { $0.applying(transform) } }
        padding = CGSize(width: padding.width * scaleX, height: padding.height * scaleY)
        clipBounds = clipBounds?.applying(transform)
    }

    func boundary(at point: CGPoint) -> Int {
        let rowIndex = rows.indices.min { left, right in
            abs(rows[left][0].midY - point.y) < abs(rows[right][0].midY - point.y)
        }!
        let row = rows[rowIndex]
        let index = row.indices.min {
            max(row[$0].minX - point.x, point.x - row[$0].maxX, 0)
                < max(row[$1].minX - point.x, point.x - row[$1].maxX, 0)
        }!
        return rows[..<rowIndex].reduce(0) { $0 + $1.count } + index + (point.x < row[index].midX ? 0 : 1)
    }
}

enum ScreenshotDetectedRegionGeometry {
    static func regions(from fragments: [ScreenshotRecognizedFragment], imageSize: CGSize) -> [ScreenshotDetectedRegion] {
        regions(from: textGroups(from: fragments, imageSize: imageSize))
    }

    static func textGroups(from fragments: [ScreenshotRecognizedFragment], imageSize: CGSize) -> [[ScreenshotDetectedRegion]] {
        let lines = fragments.compactMap { fragment -> ScreenshotDetectedRegion? in
            guard !fragment.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  let rect = imageRect(from: fragment.boundingBox, imageSize: imageSize) else { return nil }
            return ScreenshotDetectedRegion(rect: rect, text: fragment.text)
        }.sorted {
            if $0.rect.minY == $1.rect.minY { return $0.rect.minX < $1.rect.minX }
            return $0.rect.minY < $1.rect.minY
        }

        var groups: [[ScreenshotDetectedRegion]] = []
        var activeGroups: [Int] = []
        for line in lines {
            activeGroups.removeAll { index in
                let previous = groups[index].last!.rect
                return line.rect.minY - previous.maxY > previous.height / 0.7 * 0.8
            }
            let matching = activeGroups.filter { index in
                let previous = groups[index].last!.rect
                let height = max(previous.height, line.rect.height)
                let heightRatio = min(previous.height, line.rect.height) / height
                let verticalGap = line.rect.minY - previous.maxY
                let overlap = min(previous.maxX, line.rect.maxX) - max(previous.minX, line.rect.minX)
                let aligned = abs(previous.minX - line.rect.minX) <= height
                    || overlap >= min(previous.width, line.rect.width) * 0.6
                return heightRatio >= 0.7 && aligned && verticalGap >= -height * 0.25 && verticalGap <= height * 0.8
            }.min { left, right in
                abs(groups[left].last!.rect.maxY - line.rect.minY)
                    < abs(groups[right].last!.rect.maxY - line.rect.minY)
            }
            guard let matching else {
                groups.append([line])
                activeGroups.append(groups.count - 1)
                continue
            }
            groups[matching].append(line)
        }

        return groups
    }

    static func regions(from groups: [[ScreenshotDetectedRegion]]) -> [ScreenshotDetectedRegion] {
        groups.flatMap { group in
            guard group.count > 1 else { return group }
            let rows = group.map(\.rect)
            return group + [ScreenshotDetectedRegion(
                rect: rows.reduce(.null) { $0.union($1) },
                text: group.map(\.text).joined(separator: "\n"),
                kind: .paragraph,
                rows: rows,
                textRows: group.allSatisfy { $0.textRows != nil } ? group.flatMap { $0.textRows! } : nil
            )]
        }
    }

    static func textSelection(for region: ScreenshotDetectedRegion, in regions: [ScreenshotDetectedRegion]) -> ScreenshotTextSelection? {
        guard region.kind != .rectangle else { return nil }
        let container = regions.first { candidate in
            candidate.kind == .paragraph && region.rows.allSatisfy { selected in
                candidate.rows.contains { $0.insetBy(dx: -1, dy: -1).contains(selected) }
            }
        } ?? region
        let source = container.textRows != nil ? container : regions.first { candidate in
            candidate.kind == .text && region.rows.count == 1 && candidate.rect.insetBy(dx: -1, dy: -1).contains(region.rect)
        } ?? region
        guard let rows = source.textRows,
              var selection = ScreenshotTextSelection(rows: rows, start: 0, end: rows.reduce(0, { $0 + $1.count })) else { return nil }
        let first = region.rows[0]
        let last = region.rows[region.rows.count - 1]
        selection.start = selection.boundary(at: CGPoint(x: first.minX, y: first.midY))
        selection.end = selection.boundary(at: CGPoint(x: last.maxX, y: last.midY))
        return selection.start < selection.end ? selection : nil
    }

    static func dragTextSelection(from start: CGPoint, to end: CGPoint, in regions: [ScreenshotDetectedRegion]) -> ScreenshotTextSelection? {
        let textRegions = regions.filter { $0.kind == .paragraph } + regions.filter { $0.kind == .text }
        for region in textRegions {
            guard let glyphRows = region.textRows,
                  region.rows.contains(where: { $0.insetBy(dx: -4, dy: -3).contains(start) }),
                  region.rows.contains(where: { $0.insetBy(dx: -4, dy: -3).contains(end) }),
                  var selection = ScreenshotTextSelection(rows: glyphRows, start: 0, end: glyphRows.reduce(0, { $0 + $1.count })) else { continue }
            let first = selection.boundary(at: start)
            let last = selection.boundary(at: end)
            guard first != last else { return nil }
            selection.start = min(first, last)
            selection.end = max(first, last)
            return selection
        }
        return nil
    }

    static func dragRows(from start: CGPoint, to end: CGPoint, in regions: [ScreenshotDetectedRegion]) -> [CGRect]? {
        for region in regions where region.kind == .paragraph {
            guard let startIndex = region.rows.firstIndex(where: { $0.insetBy(dx: -4, dy: -3).contains(start) }),
                  let endIndex = region.rows.firstIndex(where: { $0.insetBy(dx: -4, dy: -3).contains(end) }),
                  startIndex != endIndex else { continue }
            let first = min(startIndex, endIndex)
            let last = max(startIndex, endIndex)
            let lowerX = startIndex == first ? start.x : end.x
            let upperX = startIndex == first ? end.x : start.x
            return (first...last).compactMap { index in
                let row = region.rows[index]
                let minX = index == first ? max(row.minX, lowerX) : row.minX
                let maxX = index == last ? min(row.maxX, upperX) : row.maxX
                guard maxX > minX else { return nil }
                return CGRect(x: minX, y: row.minY, width: maxX - minX, height: row.height)
            }
        }
        return nil
    }

    static func links(
        in group: [ScreenshotDetectedRegion],
        detector: NSDataDetector,
        bounds: (ScreenshotDetectedRegion, Range<String.Index>) -> CGRect?
    ) -> [ScreenshotDetectedRegion] {
        var joined = ""
        var offset = 0
        var continuesPreviousLink = false
        let ranges = group.enumerated().map { index, line in
            let continues = index > 0 && continuesLink(
                from: group[index - 1].text, to: line.text, continuing: continuesPreviousLink
            )
            if index > 0, !continues {
                joined.append(" ")
                offset += 1
            }
            continuesPreviousLink = continues && !line.text.trimmingCharacters(in: .whitespaces).contains(where: \.isWhitespace)
            let range = NSRange(location: offset, length: line.text.utf16.count)
            joined.append(line.text)
            offset += range.length
            return range
        }
        return detector.matches(in: joined, range: NSRange(location: 0, length: offset)).compactMap { match in
            guard let range = Range(match.range, in: joined) else { return nil }
            let rows = zip(group, ranges).compactMap { line, lineRange -> CGRect? in
                let portion = NSIntersectionRange(match.range, lineRange)
                guard portion.length > 0 else { return nil }
                if portion == lineRange { return line.rect }
                let local = NSRange(location: portion.location - lineRange.location, length: portion.length)
                guard let localRange = Range(local, in: line.text) else { return nil }
                return bounds(line, localRange)
            }
            guard !rows.isEmpty else { return nil }
            return ScreenshotDetectedRegion(
                rect: rows.reduce(.null) { $0.union($1) }, text: String(joined[range]), kind: .link, rows: rows
            )
        }
    }

    private static func continuesLink(from previous: String, to next: String, continuing: Bool) -> Bool {
        guard let tail = previous.split(whereSeparator: \.isWhitespace).last,
              let head = next.split(whereSeparator: \.isWhitespace).first,
              let last = tail.last, let first = head.first,
              !"]）)]］}>、。，,;；!?".contains(last),
              !head.contains("://"),
              first.isASCII, first.isLetter || first.isNumber || "/%?&#=_-".contains(first) else { return false }
        if tail.hasSuffix("://") { return head.contains(".") }
        let linkLikeTail = continuing || tail.contains("://") || tail.lowercased().contains("www.")
        let nextIsPathLike = head.contains(where: { "/%?&=#".contains($0) })
        let nextHasProse = next.split(whereSeparator: \.isWhitespace).count > 1
        return linkLikeTail && ("/%?&=#".contains(first) || ("/-%?&=#_".contains(last) && (nextIsPathLike || !nextHasProse)))
    }

    static func imageRect(from normalizedBox: CGRect, imageSize: CGSize) -> CGRect? {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              normalizedBox.origin.x.isFinite, normalizedBox.origin.y.isFinite,
              normalizedBox.width.isFinite, normalizedBox.height.isFinite,
              normalizedBox.width > 0, normalizedBox.height > 0 else { return nil }
        let box = normalizedBox.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        guard !box.isNull, box.width > 0, box.height > 0 else { return nil }
        return CGRect(
            x: box.minX * imageSize.width,
            y: (1 - box.maxY) * imageSize.height,
            width: box.width * imageSize.width,
            height: box.height * imageSize.height
        )
    }

    static func preferredRegion(at point: CGPoint, in regions: [ScreenshotDetectedRegion]) -> ScreenshotDetectedRegion? {
        regions.lazy.filter { $0.rect.contains(point) && $0.rows.contains(where: { $0.contains(point) }) }.min { left, right in
            if (left.kind == .link) != (right.kind == .link) { return left.kind == .link }
            let leftArea = left.rect.width * left.rect.height
            let rightArea = right.rect.width * right.rect.height
            return leftArea < rightArea
        }
    }
}

enum ScreenshotRegionOutline {
    static func path(for rows: [CGRect], cornerRadius: CGFloat = 0) -> CGPath {
        let path = CGMutablePath()
        guard let first = rows.first else { return path }
        var connected = [first]
        for row in rows.dropFirst() {
            let previous = connected[connected.count - 1]
            if min(previous.maxX, row.maxX) <= max(previous.minX, row.minX) {
                append(connected, cornerRadius: cornerRadius, to: path)
                connected.removeAll(keepingCapacity: true)
            }
            connected.append(row)
        }
        append(connected, cornerRadius: cornerRadius, to: path)
        return path
    }

    private static func append(_ rows: [CGRect], cornerRadius: CGFloat, to path: CGMutablePath) {
        let first = rows[0]
        if rows.count == 1 {
            let radius = ScreenshotRoundedCornerGeometry.clampedRadius(cornerRadius, in: first.size)
            if radius == 0 { path.addRect(first) }
            else { path.addRoundedRect(in: first, cornerWidth: radius, cornerHeight: radius) }
            return
        }
        let last = rows[rows.count - 1]
        let transitions = zip(rows, rows.dropFirst()).map { upper, lower in
            min(max((upper.maxY + lower.minY) / 2, upper.midY), lower.midY)
        }
        var corners = [CGPoint(x: first.minX, y: first.minY), CGPoint(x: first.maxX, y: first.minY)]
        for (index, boundary) in transitions.enumerated() where rows[index].maxX != rows[index + 1].maxX {
            corners.append(CGPoint(x: rows[index].maxX, y: boundary))
            corners.append(CGPoint(x: rows[index + 1].maxX, y: boundary))
        }
        corners += [CGPoint(x: last.maxX, y: last.maxY), CGPoint(x: last.minX, y: last.maxY)]
        for index in transitions.indices.reversed() where rows[index].minX != rows[index + 1].minX {
            corners.append(CGPoint(x: rows[index + 1].minX, y: transitions[index]))
            corners.append(CGPoint(x: rows[index].minX, y: transitions[index]))
        }
        path.move(to: CGPoint(x: (first.minX + first.maxX) / 2, y: first.minY))
        for offset in 1...corners.count {
            let corner = corners[offset % corners.count]
            let previous = corners[offset - 1]
            let next = corners[(offset + 1) % corners.count]
            let radius = min(cornerRadius, hypot(corner.x - previous.x, corner.y - previous.y) / 2,
                             hypot(corner.x - next.x, corner.y - next.y) / 2)
            if radius > 0 { path.addArc(tangent1End: corner, tangent2End: next, radius: radius) }
            else { path.addLine(to: corner) }
        }
        path.closeSubpath()
    }
}
