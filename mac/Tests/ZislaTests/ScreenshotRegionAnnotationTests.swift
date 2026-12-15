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
    func rectangleRadiusUndoesAndRedoesAsAnAnnotationEdit() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let rectangle = ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 12, y: 14, width: 30, height: 20)
        )
        model.add(rectangle)

        model.applySelectedStyle(to: rectangle.id, cornerRadius: 7)
        #expect(model.annotations.first?.cornerRadius == 7)
        model.undo()
        #expect(model.annotations.first?.cornerRadius == nil)

        model.redo()
        #expect(model.annotations.first?.cornerRadius == 7)
    }

    @Test
    func editableStashReadsLegacyAnnotationsAndMissingRedactionFields() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        model.add(ScreenshotAnnotation(
            kind: .rectangle,
            rect: CGRect(x: 10, y: 10, width: 30, height: 24),
        ))
        let original = try #require(model.annotations.first)
        let stashData = try model.editableStashData()
        var propertyList = try #require(
            PropertyListSerialization.propertyList(from: stashData, format: nil) as? [String: Any]
        )
        var annotations = try #require(propertyList["annotations"] as? [[String: Any]])
        for index in annotations.indices {
            annotations[index].removeValue(forKey: "cornerRadius")
            annotations[index].removeValue(forKey: "redactionCategory")
        }
        propertyList["annotations"] = annotations
        propertyList.removeValue(forKey: "redaction")
        let legacyData = try PropertyListSerialization.data(fromPropertyList: propertyList, format: .binary, options: 0)

        let restored = try ScreenshotEditorModel(editData: legacyData, isLongScreenshot: false)
        #expect(restored.annotations.count == 1)
        #expect(restored.annotations.first?.id == original.id)
        #expect(restored.annotations.first?.rect == original.rect)
        #expect(restored.annotations.first?.text.isEmpty == true)
        #expect(restored.annotations.first?.cornerRadius == nil)
        let pixels = try #require(restored.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(pixel(in: pixels, atTopOrigin: CGPoint(x: 25, y: 45))?.1 == 255)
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

    @Test(arguments: [ScreenshotTool.rectangle, .highlighter])
    func steppedOutlineSurvivesStashingAndDoesNotExportInterveningEdges(tool: ScreenshotTool) throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 200, height: 120))
        model.tool = tool
        model.color = ScreenshotRGBA(red: 1, green: 0, blue: 0)
        model.highlighterShowsMarkers = false
        let rows = [CGRect(x: 75, y: 20, width: 105, height: 20),
                    CGRect(x: 20, y: 45, width: 130, height: 20),
                    CGRect(x: 20, y: 73, width: 90, height: 20)]
        let annotation = try #require(model.outlineAnnotation(in: rows))
        model.add(annotation)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        #expect(restored.annotations == [annotation])
        #expect(ScreenshotAnnotationGeometry.contains(CGPoint(x: 90, y: 30), in: annotation))
        #expect(!ScreenshotAnnotationGeometry.contains(CGPoint(x: 40, y: 30), in: annotation))
        let translated = ScreenshotAnnotationTransform.translated(annotation, by: CGSize(width: 5, height: 4))
        #expect(translated.outlineRows.first?.origin == CGPoint(x: 80, y: 24))

        let output = try #require(restored.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(pixel(in: output, atTopOrigin: CGPoint(x: 40, y: 30))?.1 == 255)
        #expect(pixel(in: output, atTopOrigin: CGPoint(x: 135, y: 85))?.1 == 255)
        if tool == .rectangle {
            #expect(isRed(try #require(pixel(in: output, atTopOrigin: CGPoint(x: 100, y: 20)))))
            #expect(isRed(try #require(pixel(in: output, atTopOrigin: CGPoint(x: 20, y: 54)))))
            #expect(pixel(in: output, atTopOrigin: CGPoint(x: 100, y: 42))?.1 == 255)
        } else {
            let tinted = try #require(pixel(in: output, atTopOrigin: CGPoint(x: 100, y: 42)))
            #expect(tinted.0 == 255 && (100...240).contains(tinted.1))
        }
    }

    @Test(arguments: [ScreenshotTool.rectangle, .highlighter])
    func textEndpointsSnapAcrossRowsAndKeepTheOtherEndpointAfterTransforms(tool: ScreenshotTool) throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 200, height: 120))
        model.tool = tool
        let glyphRows = (0..<3).map { row in
            (0..<6).map { column in CGRect(x: 20 + column * 12, y: 20 + row * 24, width: 10, height: 16) }
        }
        let selection = try #require(ScreenshotTextSelection(rows: glyphRows, start: 4, end: 14))
        let original = try #require(model.outlineAnnotation(in: selection.selectedRows, padding: 4, textSelection: selection))
        for angle in [CGFloat.zero, .pi / 3] {
            var annotation = ScreenshotAnnotationTransform.translated(original, by: CGSize(width: 8, height: 6))
            annotation = ScreenshotAnnotationTransform.scaled(annotation, by: 1.5)
            annotation.rotation = angle
            let metadata = try #require(annotation.textSelection)
            let oldEnd = try #require(annotation.outlineRows.last)
            let fixedEnd = ScreenshotAnnotationGeometry.rotatedPoint(CGPoint(x: oldEnd.maxX, y: oldEnd.maxY),
                                                                     around: CGPoint(x: annotation.rect.midX, y: annotation.rect.midY), by: angle)
            let glyph = metadata.rows[0][1]
            let target = CGPoint(x: annotation.rect.minX + glyph.minX * annotation.rect.width,
                                 y: annotation.rect.minY + glyph.midY * annotation.rect.height)
            let current = ScreenshotAnnotationGeometry.rotatedPoint(target, around: CGPoint(x: annotation.rect.midX, y: annotation.rect.midY), by: angle)
            let expanded = ScreenshotAnnotationGeometry.transform(annotation, handle: .textStart, from: .zero, to: current)
            #expect(expanded.textSelection?.start == 1 && expanded.textSelection?.end == 14)
            let expandedEnd = try #require(expanded.outlineRows.last)
            let actualEnd = ScreenshotAnnotationGeometry.rotatedPoint(CGPoint(x: expandedEnd.maxX, y: expandedEnd.maxY),
                                                                      around: CGPoint(x: expanded.rect.midX, y: expanded.rect.midY), by: angle)
            #expect(hypot(fixedEnd.x - actualEnd.x, fixedEnd.y - actualEnd.y) < 0.001,
                    "Moving the first endpoint must keep the rotated opposite endpoint fixed")
            let stableStart = try #require(expanded.outlineRows.first)
            let fixedStart = ScreenshotAnnotationGeometry.rotatedPoint(stableStart.origin, around: CGPoint(x: expanded.rect.midX, y: expanded.rect.midY), by: angle)
            let expandedMetadata = try #require(expanded.textSelection)
            let lastGlyph = expandedMetadata.rows[0][3]
            let shortTarget = CGPoint(x: expanded.rect.minX + lastGlyph.maxX * expanded.rect.width,
                                      y: expanded.rect.minY + lastGlyph.midY * expanded.rect.height)
            let shortCurrent = ScreenshotAnnotationGeometry.rotatedPoint(shortTarget, around: CGPoint(x: expanded.rect.midX, y: expanded.rect.midY), by: angle)
            let shortened = ScreenshotAnnotationGeometry.transform(expanded, handle: .textEnd, from: .zero, to: shortCurrent)
            #expect(shortened.textSelection?.start == 1 && shortened.textSelection?.end == 4)
            #expect(shortened.outlineRows.count == 1)
            let shortStart = try #require(shortened.outlineRows.first)
            let actualStart = ScreenshotAnnotationGeometry.rotatedPoint(shortStart.origin, around: CGPoint(x: shortened.rect.midX, y: shortened.rect.midY), by: angle)
            #expect(hypot(fixedStart.x - actualStart.x, fixedStart.y - actualStart.y) < 0.001)
            let previousAnnotations = model.annotations
            model.add(shortened)
            let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
            #expect(restored.annotations == model.annotations)
            #expect(try restored.renderedImage(requireCompleteRendering: true).size == model.image.size)
            model.undo()
            #expect(model.annotations == previousAnnotations)
            model.redo()
            #expect(model.annotations.last == shortened)
        }
    }

    @Test
    func endpointDragsClampToNonemptyTextAndRejectNonfiniteInput() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let glyphs = [CGRect(x: 1, y: 1, width: 10, height: 12), CGRect(x: 15, y: 1, width: 10, height: 12)]
        let selection = try #require(ScreenshotTextSelection(rows: [glyphs], start: 0, end: 2))
        let original = try #require(model.outlineAnnotation(in: selection.selectedRows, padding: 4, textSelection: selection))
        let shortened = ScreenshotAnnotationGeometry.transform(original, handle: .textStart, from: .zero,
                                                               to: CGPoint(x: 1000, y: 1000))
        #expect(shortened.textSelection?.start == 1 && shortened.textSelection?.end == 2)
        let expanded = ScreenshotAnnotationGeometry.transform(shortened, handle: .textStart, from: .zero,
                                                              to: CGPoint(x: -1000, y: -1000))
        #expect(expanded.textSelection?.start == 0 && expanded.textSelection?.end == 2)
        #expect(ScreenshotAnnotationGeometry.transform(original, handle: .textEnd, from: .zero,
                                                       to: CGPoint(x: CGFloat.nan, y: 0)) == original)
        model.add(expanded)
        let rendered = try #require(model.renderedImage(requireCompleteRendering: true)
            .cgImage(forProposedRect: nil, context: nil, hints: nil))
        #expect(rendered.width == 80 && rendered.height == 60,
                "Padding at an image edge must be clipped by the same export canvas as other annotation edits")
    }

    @Test
    func endpointDragsPreserveImageEdgeClippingAfterStashRestore() throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let glyphRows = [
            [CGRect(x: 1, y: 1, width: 10, height: 12), CGRect(x: 15, y: 1, width: 10, height: 12)],
            [CGRect(x: 55, y: 47, width: 10, height: 12), CGRect(x: 68, y: 47, width: 11, height: 12)],
        ]
        let detectedRows = [CGRect(x: 5, y: 1, width: 20, height: 12), CGRect(x: 55, y: 47, width: 20, height: 12)]
        let selection = try #require(ScreenshotTextSelection(rows: glyphRows, start: 0, end: 4))
        let original = try #require(model.outlineAnnotation(in: detectedRows, padding: 4, textSelection: selection))
        #expect(original.rect == CGRect(x: 0, y: 0, width: 80, height: 60))
        let shortened = ScreenshotAnnotationGeometry.transform(original, handle: .textEnd, from: .zero, to: CGPoint(x: 25, y: 7))
        #expect(shortened.textSelection?.end == 2)
        #expect(hypot(shortened.rect.minX, shortened.rect.minY) < 0.001)
        #expect(abs(shortened.rect.maxX - 29) < 0.001 && abs(shortened.rect.maxY - 15) < 0.001)

        model.add(shortened)
        let restored = try ScreenshotEditorModel(editData: model.editableStashData(), isLongScreenshot: false)
        let reopened = try #require(restored.annotations.first)
        let expanded = ScreenshotAnnotationGeometry.transform(reopened, handle: .textEnd, from: .zero, to: CGPoint(x: 79, y: 53))
        #expect(expanded.textSelection?.end == 4)
        #expect(abs(expanded.rect.maxX - 80) < 0.001 && abs(expanded.rect.maxY - 60) < 0.001)

        let lastRow = ScreenshotAnnotationGeometry.transform(expanded, handle: .textStart, from: .zero, to: CGPoint(x: 55, y: 53))
        #expect(lastRow.textSelection?.start == 2)
        #expect(abs(lastRow.rect.maxX - 80) < 0.001 && abs(lastRow.rect.maxY - 60) < 0.001)
    }

    @Test(arguments: ["empty", "empty-row", "negative-start", "empty-range", "past-end", "nonfinite", "negative-padding",
                      "nonfinite-glyph", "zero-glyph", "invalid-clip", "disjoint-clip", "empty-outline", "zero-rect"])
    func editableStashRejectsMalformedTextSelectionMetadata(fault: String) throws {
        let model = ScreenshotEditorModel(image: try solidImage(width: 80, height: 60))
        let row = CGRect(x: 10, y: 10, width: 30, height: 12)
        let selection = try #require(ScreenshotTextSelection(rows: [[row]], start: 0, end: 1))
        model.add(try #require(model.outlineAnnotation(in: [row], padding: 4, textSelection: selection)))
        var state = try #require(PropertyListSerialization.propertyList(from: model.editableStashData(), format: nil) as? [String: Any])
        var annotations = try #require(state["annotations"] as? [[String: Any]])
        var metadata = try #require(annotations[0]["textSelection"] as? [String: Any])
        switch fault {
        case "empty": metadata["rows"] = []
        case "empty-row": metadata["rows"] = [[]]
        case "negative-start": metadata["start"] = -1
        case "empty-range": metadata["end"] = metadata["start"]
        case "past-end": metadata["end"] = 2
        case "nonfinite": metadata["padding"] = [Double.nan, 0]
        case "nonfinite-glyph", "zero-glyph", "invalid-clip", "disjoint-clip":
            var corrupted = try #require(model.annotations[0].textSelection)
            switch fault {
            case "nonfinite-glyph": corrupted.rows[0][0] = CGRect(x: CGFloat.nan, y: 0, width: 1, height: 1)
            case "zero-glyph": corrupted.rows[0][0] = .zero
            case "invalid-clip": corrupted.clipBounds = CGRect(x: 0, y: 0, width: CGFloat.infinity, height: 1)
            default: corrupted.clipBounds = CGRect(x: 10, y: 10, width: 1, height: 1)
            }
            metadata = try #require(PropertyListSerialization.propertyList(from: PropertyListEncoder().encode(corrupted), format: nil) as? [String: Any])
        case "empty-outline": annotations[0]["relativeOutlineRows"] = []
        case "zero-rect":
            annotations[0]["rect"] = try PropertyListSerialization.propertyList(from: PropertyListEncoder().encode(CGRect.zero), format: nil)
        default: metadata["padding"] = [-1, 0]
        }
        annotations[0]["textSelection"] = metadata
        state["annotations"] = annotations
        let malformed = try PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0)
        #expect(throws: (any Error).self) { try ScreenshotEditorModel(editData: malformed, isLongScreenshot: false) }
        annotations[0].removeValue(forKey: "textSelection")
        annotations[0].removeValue(forKey: "relativeOutlineRows")
        state["annotations"] = annotations
        let legacy = try PropertyListSerialization.data(fromPropertyList: state, format: .binary, options: 0)
        let restored = try ScreenshotEditorModel(editData: legacy, isLongScreenshot: false)
        #expect(restored.annotations.count == 1 && restored.annotations[0].textSelection == nil)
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
