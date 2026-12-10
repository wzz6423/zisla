import AppKit
import Foundation
import Testing

@testable import Zisla

@MainActor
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
    func smallestCandidateWinsAndLinksWinEqualBounds() throws {
        let container = ScreenshotDetectedRegion(rect: CGRect(x: 0, y: 0, width: 200, height: 100), text: "", kind: .rectangle)
        let line = ScreenshotDetectedRegion(rect: CGRect(x: 10, y: 10, width: 180, height: 20), text: "Visit example.org", kind: .text)
        let link = ScreenshotDetectedRegion(rect: CGRect(x: 70, y: 10, width: 100, height: 20), text: "example.org", kind: .link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 90, y: 20), in: [container, line, link]) == link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 20, y: 20), in: [container, line, link]) == line)
        let duplicate = ScreenshotDetectedRegion(rect: link.rect, text: link.text)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 90, y: 20), in: [duplicate, link]) == link)
        #expect(ScreenshotDetectedRegionGeometry.preferredRegion(at: CGPoint(x: 300, y: 200), in: [container, line, link]) == nil)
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
        #expect(regions.contains { $0.kind == .text && $0.text.contains("Region Detection 2468") })
        #expect(regions.contains { $0.kind == .rectangle && $0.rect.contains(CGPoint(x: 800, y: 420)) },
                "A visible rectangular card must be offered as an image region")
        #expect(regions.allSatisfy { CGRect(origin: .zero, size: size).contains($0.rect) })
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

    private func syntheticImage() throws -> CGImage {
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
        "Visit https://example.org/docs now".draw(at: CGPoint(x: 30, y: 430), withAttributes: attributes)
        let card = NSBezierPath(rect: CGRect(x: 650, y: 60, width: 450, height: 240))
        NSColor.black.setStroke()
        card.lineWidth = 6
        card.stroke()
        return try #require(context.makeImage())
    }
}
