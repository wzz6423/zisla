import AppKit
import Foundation
import Testing

@testable import Zisla

@MainActor
struct ScreenshotRegionAnnotationTests {
    @Test
    func rectangleRadiusIsClampedToItsShorterEdgeAndRejectsNonfiniteValues() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 12, y: 14, width: 30, height: 20)
        )
        model.add(rectangle)

        model.applySelectedStyle(to: rectangle.id, cornerRadius: 500)
        #expect(model.annotations.first?.cornerRadius == 10)

        model.applySelectedStyle(to: rectangle.id, cornerRadius: .nan)
        #expect(model.annotations.first?.cornerRadius == 0)
        model.applySelectedStyle(to: rectangle.id, cornerRadius: -30)
        #expect(model.annotations.first?.cornerRadius == 0)
    }

    @Test
    func rectangleRadiusAndCommentUndoAndRedoAsAnnotationEdits() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 12, y: 14, width: 30, height: 20)
        )
        model.add(rectangle)

        model.applySelectedStyle(to: rectangle.id, cornerRadius: 7)
        model.applySelectedStyle(to: rectangle.id, text: "Check this area")
        #expect(model.annotations.first?.cornerRadius == 7)
        #expect(model.annotations.first?.text == "Check this area")

        model.undo()
        #expect(model.annotations.first?.cornerRadius == 7)
        #expect(model.annotations.first?.text.isEmpty == true)
        model.undo()
        #expect(model.annotations.first?.cornerRadius == nil)

        model.redo()
        #expect(model.annotations.first?.cornerRadius == 7)
        model.redo()
        #expect(model.annotations.first?.text == "Check this area")
    }

    @Test
    func editableStashReadsAnnotationsWithoutTheOptionalCornerRadiusField() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 10, y: 10, width: 30, height: 24),
            text: "Legacy comment"
        ))
        let original = try #require(model.annotations.first)
        let stashData = try model.editableStashData()
        var propertyList = try #require(
            PropertyListSerialization.propertyList(from: stashData, format: nil) as? [String: Any]
        )
        var annotations = try #require(propertyList["annotations"] as? [[String: Any]])
        for index in annotations.indices { annotations[index].removeValue(forKey: "cornerRadius") }
        propertyList["annotations"] = annotations
        let legacyData = try PropertyListSerialization.data(fromPropertyList: propertyList, format: .binary, options: 0)

        let restored = try ScreenshotEditorModel(editData: legacyData, isLongScreenshot: false)
        #expect(restored.annotations.count == 1)
        #expect(restored.annotations.first?.id == original.id)
        #expect(restored.annotations.first?.rect == original.rect)
        #expect(restored.annotations.first?.text == "Legacy comment")
        #expect(restored.annotations.first?.cornerRadius == nil)
    }

    @Test
    func roundedRectangleRendersCurvedCornersWithoutChangingSourcePixels() throws {
        let source = try solidImage(width: 80, height: 60)
        let original = try #require(source.cgImage(forProposedRect: nil, context: nil, hints: nil))
        let model = ScreenshotEditorModel(image: source)
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 20, y: 15, width: 40, height: 30),
            color: ScreenshotRGBA(red: 1, green: 0, blue: 0),
            lineWidth: 4,
            cornerRadius: 12
        )
        model.add(rectangle)

        let rendered = try #require(model.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(isRed(try #require(pixel(in: rendered, atTopOrigin: CGPoint(x: 40, y: 15)))))
        #expect(!isRed(try #require(pixel(in: rendered, atTopOrigin: CGPoint(x: 20, y: 15)))))
        #expect(!isRed(try #require(pixel(in: rendered, atTopOrigin: CGPoint(x: 21, y: 16)))))
        #expect(isRed(try #require(pixel(in: rendered, atTopOrigin: CGPoint(x: 20, y: 30)))))

        #expect(pixel(in: original, atTopOrigin: CGPoint(x: 40, y: 15))?.0 == 255)
        #expect(model.image === source)
    }

    @Test
    func commentBubbleIsClampedToImageAndRendersWithItsRectangle() throws {
        let imageSize = CGSize(width: 120, height: 80)
        let source = try solidImage(width: Int(imageSize.width), height: Int(imageSize.height))
        let model = ScreenshotEditorModel(image: source)
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 112, y: 56, width: 16, height: 20),
            text: "Source",
            color: ScreenshotRGBA(red: 0.8, green: 0.1, blue: 0.1)
        )
        model.add(rectangle)

        let frame = ScreenshotRegionCommentLayout.frame(for: rectangle.text, below: rectangle.rect, in: imageSize)
        #expect(frame.minX >= 0 && frame.maxX <= imageSize.width)
        #expect(frame.minY >= 0 && frame.maxY <= imageSize.height)
        #expect(frame.maxY < rectangle.rect.minY, "The comment must move above a selection at the bottom edge")

        let output = try #require(model.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        let fillPoint = CGPoint(x: frame.minX + 4, y: frame.midY)
        let fill = try #require(pixel(in: output, atTopOrigin: fillPoint))
        #expect(fill.0 > fill.1 * 2 && fill.0 > fill.2 * 2)
        #expect(model.annotations.first?.text == "Source")
    }

    @Test
    func rotatedCommentExportsOnTheSameSideAsTheTopOriginPreview() throws {
        let imageSize = CGSize(width: 300, height: 240)
        let model = ScreenshotEditorModel(image: try solidImage(width: 300, height: 240))
        let annotation = ScreenshotAnnotation(
            kind: .rectangle, rect: CGRect(x: 140, y: 70, width: 40, height: 40),
            text: "Review", color: ScreenshotRGBA(red: 1, green: 0, blue: 0), rotation: .pi / 2
        )
        model.add(annotation)
        let frame = ScreenshotRegionCommentLayout.frame(for: annotation.text, below: annotation.rect, in: imageSize)
        let sample = CGPoint(x: frame.minX + 4, y: frame.midY)
        let center = CGPoint(x: annotation.rect.midX, y: annotation.rect.midY)
        let visible = ScreenshotAnnotationGeometry.rotatedPoint(sample, around: center, by: .pi / 2)
        let opposite = ScreenshotAnnotationGeometry.rotatedPoint(sample, around: center, by: -.pi / 2)
        let output = try #require(model.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(isRed(try #require(pixel(in: output, atTopOrigin: visible))))
        #expect(!isRed(try #require(pixel(in: output, atTopOrigin: opposite))))
    }

    private func solidImage(width: Int, height: Int) throws -> NSImage {
        let context = try #require(CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return NSImage(cgImage: try #require(context.makeImage()), size: CGSize(width: width, height: height))
    }

    private func pixel(in image: CGImage, atTopOrigin point: CGPoint) -> (UInt8, UInt8, UInt8, UInt8)? {
        let x = Int(point.x)
        let y = image.height - 1 - Int(point.y)
        guard x >= 0, y >= 0, x < image.width, y < image.height,
              let context = CGContext(
                  data: nil,
                  width: 1,
                  height: 1,
                  bitsPerComponent: 8,
                  bytesPerRow: 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else { return nil }
        context.draw(image, in: CGRect(x: -x, y: -y, width: image.width, height: image.height))
        guard let bytes = context.data?.assumingMemoryBound(to: UInt8.self) else { return nil }
        return (bytes[0], bytes[1], bytes[2], bytes[3])
    }

    private func isRed(_ pixel: (UInt8, UInt8, UInt8, UInt8)) -> Bool {
        pixel.0 > 220 && pixel.1 < 60 && pixel.2 < 60 && pixel.3 > 220
    }
}
