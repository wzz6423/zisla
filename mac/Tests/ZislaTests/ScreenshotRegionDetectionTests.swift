import AppKit
import Foundation
import Testing

@testable import Zisla

@MainActor
@Suite(.serialized)
struct ScreenshotRegionDetectionTests {
    @Test
    func normalizedBoxesBecomeTopOriginImageCoordinatesAndClipAtEdges() throws {
        let size = CGSize(width: 200, height: 100)
        let rect = try #require(ScreenshotDetectedRegionGeometry.imageRect(
            from: CGRect(x: 0.2, y: 0.5, width: 0.4, height: 0.2), imageSize: size
        ))
        #expect(abs(rect.minX - 40) < 0.001)
        #expect(abs(rect.minY - 30) < 0.001)
        #expect(abs(rect.width - 80) < 0.001)
        #expect(abs(rect.height - 20) < 0.001)
        let clipped = try #require(ScreenshotDetectedRegionGeometry.imageRect(
            from: CGRect(x: -0.25, y: 0.8, width: 0.5, height: 0.4), imageSize: size
        ))
        #expect(clipped.minX == 0 && clipped.minY == 0)
        #expect(abs(clipped.maxX - 50) < 0.001)
        #expect(abs(clipped.maxY - 20) < 0.001)
    }

    @Test
    func invalidAndEmptyInputDoesNotCreateCandidates() {
        let size = CGSize(width: 200, height: 100)
        for box in [CGRect.zero, CGRect(x: 2, y: 2, width: 1, height: 1),
                    CGRect(x: CGFloat.nan, y: 0, width: 1, height: 1),
                    CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 1)] {
            #expect(ScreenshotDetectedRegionGeometry.imageRect(from: box, imageSize: size) == nil)
        }
        #expect(ScreenshotDetectedRegionGeometry.imageRect(
            from: CGRect(x: 0, y: 0, width: 1, height: 1),
            imageSize: CGSize(width: -1, height: 20)
        ) == nil)
        #expect(ScreenshotDetectedRegionGeometry.regions(from: [], imageSize: size).isEmpty)
        #expect(ScreenshotDetectedRegionGeometry.regions(
            from: [.init(text: " \n ", boundingBox: CGRect(x: 0, y: 0, width: 1, height: 1))],
            imageSize: size
        ).isEmpty)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: .zero, in: []) == nil)
    }

    @Test
    func textLinesAndParagraphsRemainSeparateAcrossColumnsHeadingsAndLargeGaps() {
        let size = CGSize(width: 1000, height: 1000)
        let fragments: [ScreenshotRecognizedFragment] = [
            fragment("Heading", top: 30, left: 20, width: 500, height: 40),
            fragment("Left first", top: 100, left: 20, width: 280),
            fragment("Right first", top: 100, left: 600, width: 280),
            fragment("Left second", top: 128, left: 20, width: 270),
            fragment("Right second", top: 128, left: 600, width: 270),
            fragment("Separate note", top: 250, left: 20, width: 270),
        ]
        let regions = ScreenshotDetectedRegionGeometry.regions(from: Array(fragments.reversed()), imageSize: size)
        #expect(regions.filter { $0.kind == .text }.count == fragments.count)
        let paragraphs = regions.filter { $0.kind == .paragraph }
        #expect(paragraphs.count == 2)
        #expect(Set(paragraphs.map(\.text)) == ["Left first\nLeft second", "Right first\nRight second"])
        #expect(paragraphs.allSatisfy { $0.rect.width < 300 && $0.rect.height < 60 })
    }

    @Test
    func wrappedLinksWinOverTextWithoutClaimingWhitespace() throws {
        let container = ScreenshotDetectedRegion(rect: CGRect(x: 0, y: 0, width: 200, height: 100), text: "", kind: .rectangle)
        let line = ScreenshotDetectedRegion(rect: CGRect(x: 10, y: 10, width: 180, height: 20), text: "Visit example.org", kind: .text)
        let link = ScreenshotDetectedRegion(rect: CGRect(x: 70, y: 10, width: 100, height: 20), text: "example.org", kind: .link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 90, y: 20), in: [container, line, link]) == link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 20, y: 20), in: [container, line, link]) == line)
        let duplicate = ScreenshotDetectedRegion(rect: link.rect, text: link.text)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 90, y: 20), in: [duplicate, link]) == link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 300, y: 200), in: [container, line, link]) == nil)
        let rows = [CGRect(x: 160, y: 10, width: 30, height: 20), CGRect(x: 10, y: 32, width: 180, height: 20)]
        let wrapped = ScreenshotDetectedRegion(rect: rows[0].union(rows[1]), text: "https://example.org", kind: .link, rows: rows)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 175, y: 20), in: [container, line, wrapped]) == wrapped)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 50, y: 20), in: [container, line, wrapped]) == line)
    }

    @Test
    func dragBetweenRecognizedRowsFollowsReadingOrderInEitherDirection() throws {
        let rows = [CGRect(x: 10, y: 10, width: 160, height: 18), CGRect(x: 10, y: 34, width: 135, height: 18),
                    CGRect(x: 10, y: 58, width: 150, height: 18)]
        let paragraph = ScreenshotDetectedRegion(rect: rows.reduce(CGRect.null) { $0.union($1) }, text: "First\nMiddle\nLast", kind: .paragraph, rows: rows)
        let start = CGPoint(x: 72, y: 17)
        let end = CGPoint(x: 98, y: 66)
        let selected = try #require(ScreenshotDetectedRegionGeometry.dragRows(from: start, to: end, in: [paragraph]))
        #expect(selected == [CGRect(x: 72, y: 10, width: 98, height: 18), rows[1], CGRect(x: 10, y: 58, width: 88, height: 18)])
        #expect(ScreenshotDetectedRegionGeometry.dragRows(from: end, to: start, in: [paragraph]) == selected)
        #expect(ScreenshotDetectedRegionGeometry.dragRows(from: start, to: CGPoint(x: 98, y: 17), in: [paragraph]) == nil)
        #expect(ScreenshotDetectedRegionGeometry.dragRows(from: start, to: CGPoint(x: 218, y: 66), in: [paragraph]) == nil)
        let outline = ScreenshotRegionOutline.path(for: selected)
        #expect(outline.contains(CGPoint(x: 98, y: 29)))
        #expect(!outline.contains(CGPoint(x: 55, y: 18)))
        #expect(!outline.contains(CGPoint(x: 130, y: 66)))
        #expect(!ScreenshotRegionOutline.path(for: selected, cornerRadius: 8).contains(CGPoint(x: 73, y: 11)))
    }

    @Test
    func singleLineDragKeepsParagraphContextForLaterEndpointExpansion() throws {
        let glyphRows = (0..<3).map { row in
            (0..<6).map { column in CGRect(x: 20 + column * 12, y: 20 + row * 24, width: 10, height: 16) }
        }
        let lineRows = glyphRows.map { $0.reduce(CGRect.null) { $0.union($1) } }
        let line = ScreenshotDetectedRegion(rect: lineRows[0], text: "First", textRows: [glyphRows[0]])
        let paragraph = ScreenshotDetectedRegion(rect: lineRows.reduce(CGRect.null) { $0.union($1) },
                                                 text: "First\nSecond\nThird", kind: .paragraph, rows: lineRows, textRows: glyphRows)
        let start = CGPoint(x: 32, y: 28)
        let end = CGPoint(x: 66, y: 28)
        let selection = try #require(ScreenshotDetectedRegionGeometry.dragTextSelection(from: start, to: end, in: [line, paragraph]))
        #expect(selection.rows == glyphRows)
        #expect(selection.start == 1 && selection.end == 4)
        #expect(ScreenshotDetectedRegionGeometry.dragTextSelection(from: end, to: start, in: [line, paragraph]) == selection)
        #expect(ScreenshotDetectedRegionGeometry.dragTextSelection(from: start, to: start, in: [line, paragraph]) == nil)
        #expect(ScreenshotDetectedRegionGeometry.dragTextSelection(from: start, to: CGPoint(x: 200, y: 28), in: [line, paragraph]) == nil)
        let clicked = try #require(ScreenshotDetectedRegionGeometry.textSelection(for: line, in: [line, paragraph]))
        #expect(clicked.rows == glyphRows && clicked.start == 0 && clicked.end == 6)
        let rectangle = ScreenshotDetectedRegion(rect: line.rect, text: "", kind: .rectangle)
        #expect(ScreenshotDetectedRegionGeometry.textSelection(for: rectangle, in: [paragraph]) == nil)
    }

    @Test
    func nonoverlappingRowsDoNotConnectAcrossUnselectedWhitespace() {
        let rows = [CGRect(x: 100, y: 10, width: 40, height: 18), CGRect(x: 10, y: 34, width: 40, height: 18)]
        let outline = ScreenshotRegionOutline.path(for: rows)
        #expect(outline.contains(CGPoint(x: 120, y: 20)))
        #expect(outline.contains(CGPoint(x: 30, y: 42)))
        #expect(!outline.contains(CGPoint(x: 74, y: 30)))
    }

    @Test
    func wrappedURLSpansStopBeforeUnrelatedTextAndDoNotMergeAdjacentLinks() throws {
        let rows = ["Prefix ［https://", "www.example.org/news/europe-", "ai-lab/］", "https://example.net/guide/", "well-being follows"]
        let group = rows.enumerated().map { index, text in
            ScreenshotDetectedRegion(rect: CGRect(x: 20, y: 20 + index * 25, width: text.count * 10, height: 20), text: text)
        }
        let detector = try NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let links = ScreenshotDetectedRegionGeometry.links(in: group, detector: detector) { line, range in
            CGRect(x: line.rect.minX + CGFloat(line.text.distance(from: line.text.startIndex, to: range.lowerBound)) * 10,
                   y: line.rect.minY, width: CGFloat(line.text[range].count) * 10, height: 20)
        }
        #expect(links.map(\.text) == ["https://www.example.org/news/europe-ai-lab/", "https://example.net/guide/"])
        #expect(links.map { $0.rows.count } == [3, 1])
        #expect(links.first?.rows.first?.minX == 100)
    }

    @Test
    func productionVisionRetainsTheFirstAndLastLineOfAWrappedURL() async throws {
        let image = try syntheticImage(wrappedURL: true)
        let size = CGSize(width: image.width, height: image.height)
        let regions = try await ScreenshotRegionDetection.detect(image, imageSize: size, operation: ScreenshotRecognitionOperation())
        let link = try #require(regions.first { $0.kind == .link && $0.rows.count == 3 })
        #expect(link.text == "https://www.example.org/news/europe-ai-lab/")
        #expect(link.rows[0].minX > link.rows[1].minX + 100)
        #expect(link.rows[2].maxX < link.rows[1].maxX - 100)
    }

    @Test
    func longSparseScreenshotsRetainEveryIndependentTextRegion() {
        let fragments = (0..<2000).map { index in
            ScreenshotRecognizedFragment(text: "Row \(index)", boundingBox: CGRect(
                x: 0.1, y: 1 - CGFloat(index + 1) / 2000, width: 0.5, height: 0.0002
            ))
        }
        let regions = ScreenshotDetectedRegionGeometry.regions(
            from: fragments, imageSize: CGSize(width: 1000, height: 100_000)
        )
        #expect(regions.count == fragments.count)
        #expect(regions.allSatisfy { $0.kind == .text })
        #expect(Set(regions.map(\.text)) == Set(fragments.map(\.text)))
    }

    @Test
    func productionVisionRecognizesTextLinksAndRectangularCards() async throws {
        let image = try syntheticImage()
        let size = CGSize(width: image.width, height: image.height)
        let regions = try await ScreenshotRegionDetection.detect(image, imageSize: size, operation: ScreenshotRecognitionOperation())
        let line = try #require(regions.first { $0.kind == .text && $0.text.contains("Visit") })
        let link = try #require(regions.first { $0.kind == .link && $0.text.contains("example.org") })
        #expect(line.rect.contains(CGPoint(x: link.rect.midX, y: link.rect.midY)), "The detected link must occupy its actual text line")
        #expect(link.rect.width < line.rect.width, "A link embedded in a sentence must not claim the entire line")
        let boundaries = try #require(line.textRows?.first)
        #expect(boundaries.count > 3, "Vision must retain multiple actual text boundaries, rather than splitting a line evenly")
        #expect(zip(boundaries, boundaries.dropFirst()).allSatisfy { $0 != $1 && $0.minX <= $1.minX })
        #expect(regions.contains { $0.kind == .text && $0.text.contains("Region Detection 2468") })
        #expect(regions.contains { $0.kind == .rectangle && $0.rect.contains(CGPoint(x: 800, y: 420)) },
                "A visible rectangular card must be offered as an image region")
        #expect(regions.allSatisfy { CGRect(origin: .zero, size: size).contains($0.rect) })
    }

    @Test
    func productionVisionRetainsChineseTextBoundaries() async throws {
        let size = CGSize(width: 800, height: 160)
        let context = try #require(CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
                                             bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                             bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        CGRect(origin: .zero, size: size).fill()
        "智能选择文字范围".draw(at: CGPoint(x: 30, y: 50), withAttributes: [
            .font: NSFont.systemFont(ofSize: 48), .foregroundColor: NSColor.black,
        ])
        let regions = try await ScreenshotRegionDetection.detect(try #require(context.makeImage()), imageSize: size,
                                                                 operation: ScreenshotRecognitionOperation())
        let line = try #require(regions.first { $0.kind == .text && $0.text.contains("文字") })
        let glyphs = try #require(line.textRows?.first)
        #expect(glyphs.count >= 4)
        #expect(zip(glyphs, glyphs.dropFirst()).allSatisfy { $0 != $1 && $0.minX <= $1.minX })
        let selection = try #require(ScreenshotDetectedRegionGeometry.dragTextSelection(
            from: CGPoint(x: glyphs[1].minX, y: line.rect.midY),
            to: CGPoint(x: glyphs[glyphs.count - 2].maxX, y: line.rect.midY), in: regions
        ))
        #expect(selection.start == 1 && selection.end == glyphs.count - 1)
    }

    @Test
    func cancelledOperationDoesNotPublishVisionResults() async throws {
        let operation = ScreenshotRecognitionOperation()
        operation.cancel()
        do {
            _ = try await ScreenshotRegionDetection.detect(try syntheticImage(), imageSize: CGSize(width: 1200, height: 600), operation: operation)
            Issue.record("A cancelled region request must throw CancellationError")
        } catch is CancellationError {
        }
    }

    @Test
    func invalidImageSizeReturnsNoRegions() async throws {
        let image = try syntheticImage()
        let regions = try await ScreenshotRegionDetection.detect(
            image, imageSize: CGSize(width: CGFloat.infinity, height: 100), operation: ScreenshotRecognitionOperation()
        )
        #expect(regions.isEmpty)
    }

    private func fragment(_ text: String, top: CGFloat, left: CGFloat, width: CGFloat, height: CGFloat = 20) -> ScreenshotRecognizedFragment {
        ScreenshotRecognizedFragment(text: text, boundingBox: CGRect(
            x: left / 1000, y: 1 - (top + height) / 1000, width: width / 1000, height: height / 1000
        ))
    }

    private func syntheticImage(wrappedURL: Bool = false) throws -> CGImage {
        let size = CGSize(width: 1200, height: 600)
        let context = try #require(CGContext(
            data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8,
            bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        NSColor.white.setFill()
        NSRect(origin: .zero, size: size).fill()
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedSystemFont(ofSize: 36, weight: .regular), .foregroundColor: NSColor.black,
        ]
        "Region Detection 2468".draw(at: CGPoint(x: 30, y: 510), withAttributes: attributes)
        if wrappedURL {
            let lines = ["Read this source: [https://", "www.example.org/news/europe-", "ai-lab/]", "Next source"]
            for (index, line) in lines.enumerated() {
                line.draw(at: CGPoint(x: 30, y: 430 - index * 45), withAttributes: attributes)
            }
        } else {
            "Visit https://example.org/docs now".draw(at: CGPoint(x: 30, y: 430), withAttributes: attributes)
        }
        let card = NSBezierPath(rect: CGRect(x: 650, y: 60, width: 450, height: 240))
        NSColor.black.setStroke()
        card.lineWidth = 6
        card.stroke()
        return try #require(context.makeImage())
    }
}
