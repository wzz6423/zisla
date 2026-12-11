import AppKit
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import PDFKit
import Testing
import UniformTypeIdentifiers
@testable import ZislaKit

struct PDFWatermarkTests {
    @Test(arguments: [ImageWatermarkLayout.single, .tiled])
    func textWatermarksKeepEveryPageSearchableAndUseTheRequestedColor(layout: ImageWatermarkLayout) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let original = try Data(contentsOf: fixture.source)
        let options = ImageWatermarkOptions(content: .text("COPY"), opacity: 0.5, scale: 0.25,
                                            position: .topLeft, color: "#FF0000", layout: layout)
        try PDFProcessingService().addWatermark(to: fixture.source, options: options, outputURL: fixture.output)
        let pdf = try #require(PDFDocument(url: fixture.output))
        #expect(pdf.pageCount == 2)
        for index in 0..<pdf.pageCount {
            let page = try #require(pdf.page(at: index))
            #expect(page.string?.contains("Original body") == true)
            #expect(page.string?.contains("COPY") == true)
            #expect(page.annotations.isEmpty)
            let pixels = try fixture.pixels(at: index)
            let containsRequestedColor = stride(from: 0, to: pixels.count, by: 4).contains { offset in
                let red = pixels[offset]
                let green = pixels[offset + 1]
                let blue = pixels[offset + 2]
                return red > 240 && (100...200).contains(green) && green == blue
            }
            #expect(containsRequestedColor)
            if layout == .tiled {
                #expect((page.string?.components(separatedBy: "COPY").count ?? 0) > 3)
            }
        }
        #expect(try Data(contentsOf: fixture.source) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).sorted() == ["output.pdf", "source.pdf"])
    }

    @Test(arguments: ImageWatermarkPosition.allCases, [UTType.png, .tiff, .gif, .bmp])
    func imageWatermarksFollowTheSamePhysicalPositionsAsImageTools(position: ImageWatermarkPosition, format: UTType) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let image = try fixture.watermarkImage(type: format)
        let imageBefore = try Data(contentsOf: image)
        try PDFProcessingService().addWatermark(to: fixture.source,
                                                options: .init(content: .image(image), opacity: 0.5, scale: 0.2, position: position), outputURL: fixture.output)
        let sample: (Int, Int)
        switch position {
        case .center: sample = (100, 60)
        case .topLeft: sample = (23, 13)
        case .topRight: sample = (177, 13)
        case .bottomLeft: sample = (23, 107)
        case .bottomRight: sample = (177, 107)
        }
        for index in 0..<2 {
            let bytes = try fixture.pixels(at: index)
            let offset = (sample.1 * 200 + sample.0) * 4
            #expect(bytes[offset] == 255 && abs(Int(bytes[offset + 1]) - 127) <= 1 && abs(Int(bytes[offset + 2]) - 127) <= 1)
        }
        #expect(try Data(contentsOf: image) == imageBefore)
    }

    @Test
    func tiledImageSpacingRotationAndScaleChangeTheExportedMarks() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let image = try fixture.watermarkImage()
        var results: [[UInt8]] = []
        for (index, values) in [(0.15, 0.0, 0.1), (0.15, 0.0, 0.4), (0.15, 45.0, 0.1), (0.35, 0.0, 0.1)].enumerated() {
            let output = fixture.root.appendingPathComponent("variant-\(index).pdf")
            try PDFProcessingService().addWatermark(to: fixture.source,
                                                    options: .init(content: .image(image), opacity: 1, scale: values.0,
                                                                   layout: .tiled, rotationDegrees: values.1, spacing: values.2), outputURL: output)
            results.append(try fixture.pixels(url: output))
        }
        let redCount = { (pixels: [UInt8]) in stride(from: 0, to: pixels.count, by: 4).filter { pixels[$0] > 240 && pixels[$0 + 1] < 20 }.count }
        #expect(redCount(results[0]) > redCount(results[1]))
        #expect(results[0] != results[2])
        #expect(results[0] != results[3])
    }

    @Test(arguments: [0, 90, 180, 270], [CGPoint(x: 10, y: 20), CGPoint(x: -10, y: -20)])
    func rotatedCroppedPagesKeepTheirOriginalGeometryAndBody(rotation: Int, origin: CGPoint) throws {
        let mediaBox = CGRect(origin: origin, size: CGSize(width: 200, height: 120))
        let secondBox = CGRect(x: 0, y: 0, width: 300, height: 180)
        let fixture = try Fixture(mediaBox: mediaBox, secondBox: secondBox)
        defer { fixture.remove() }
        let source = try #require(PDFDocument(url: fixture.source))
        let first = try #require(source.page(at: 0))
        first.setBounds(CGRect(x: origin.x + 10, y: origin.y + 10, width: 160, height: 100), for: .cropBox)
        first.rotation = rotation
        let link = PDFAnnotation(bounds: CGRect(x: 60, y: 40, width: 40, height: 20), forType: .link, withProperties: nil)
        link.url = URL(string: "https://example.test/source")
        first.addAnnotation(link)
        source.documentAttributes = [AnyHashable(PDFDocumentAttribute.titleAttribute): "Source title"]
        let modified = fixture.root.appendingPathComponent("modified.pdf")
        try #require(source.write(to: modified))
        let image = try fixture.watermarkImage()
        try PDFProcessingService().addWatermark(to: modified,
                                                options: .init(content: .image(image), opacity: 1, scale: 0.2, position: .topLeft), outputURL: fixture.output)
        let output = try #require(PDFDocument(url: fixture.output))
        #expect(output.page(at: 0)?.rotation == rotation)
        #expect(output.page(at: 0)?.bounds(for: .cropBox) == first.bounds(for: .cropBox))
        #expect(output.page(at: 0)?.bounds(for: .mediaBox) == first.bounds(for: .mediaBox))
        #expect(output.page(at: 0)?.string?.contains("Original body") == true)
        #expect(output.page(at: 0)?.annotations.first?.url == link.url)
        #expect(output.page(at: 1)?.bounds(for: .mediaBox) == secondBox)
        #expect(output.documentAttributes?[AnyHashable(PDFDocumentAttribute.titleAttribute)] as? String == "Source title")
        let pixels = try fixture.pixels(visible: true)
        let visibleWidth = rotation == 90 || rotation == 270 ? 100 : 160
        let redOffset = (8 * visibleWidth + 12) * 4
        #expect(pixels[redOffset] > 240 && pixels[redOffset + 1] < 10 && pixels[redOffset + 2] < 10)
        let containsBlueBody = stride(from: 0, to: pixels.count, by: 4).contains { offset in
            pixels[offset] < 10 && pixels[offset + 1] < 10 && pixels[offset + 2] > 240
        }
        #expect(containsBlueBody)
    }

    @Test(arguments: [CGRect(x: 0, y: 0, width: 1_200, height: 1_400),
                      CGRect(x: -1_200, y: -1_400, width: 1_200, height: 1_400)])
    func bodyOutsideDefaultPageBoundsSurvivesWatermarkExport(mediaBox: CGRect) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        var bounds = mediaBox
        let context = try #require(CGContext(fixture.source as CFURL, mediaBox: &bounds, nil))
        context.beginPDFPage(nil)
        let marker = CGRect(x: mediaBox.minX + 850, y: mediaBox.minY + 1_000, width: 100, height: 100)
        context.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0, 0, 1, 1])!)
        context.fill(marker)
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Original body", attributes: [
            .font: NSFont.systemFont(ofSize: 20), .foregroundColor: NSColor.black,
        ]))
        context.textPosition = CGPoint(x: marker.minX, y: marker.minY - 40)
        CTLineDraw(line, context)
        context.endPDFPage()
        context.closePDF()
        try PDFProcessingService().addWatermark(to: fixture.source,
                                                options: .init(content: .text("COPY"), color: "#FF0000"), outputURL: fixture.output)
        let document = try #require(PDFDocument(url: fixture.output))
        let page = try #require(document.page(at: 0))
        #expect(page.bounds(for: .mediaBox) == mediaBox)
        #expect(page.string?.contains("Original body") == true)
        let rendered = try fixture.pixels(visible: true)
        #expect(stride(from: 0, to: rendered.count, by: 4).contains { offset in
            rendered[offset] < 10 && rendered[offset + 1] < 10 && rendered[offset + 2] > 240
        })
    }

    @Test(arguments: ["empty", "opacity", "scale", "color", "rotation", "spacing", "broken image"])
    func invalidWatermarksFailWithoutCreatingAnOutputOrChangingInputs(fault: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let original = try Data(contentsOf: fixture.source)
        var options = ImageWatermarkOptions(content: .text("COPY"))
        switch fault {
        case "empty": options.content = .text(" \n")
        case "opacity": options.opacity = .nan
        case "scale": options.scale = 0
        case "color": options.color = "not a color"
        case "rotation": options.rotationDegrees = .infinity
        case "spacing": options.spacing = -0.1
        default:
            let image = fixture.root.appendingPathComponent("broken.png")
            try Data("broken image".utf8).write(to: image)
            options.content = .image(image)
        }
        #expect(throws: (any Error).self) {
            try PDFProcessingService().addWatermark(to: fixture.source, options: options, outputURL: fixture.output)
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.output.path))
        #expect(try Data(contentsOf: fixture.source) == original)
    }

    @Test(arguments: [1, 2, 4])
    func cancellationDoesNotPublishAPartialPDFOrLeaveStagingFiles(stopAt: Int) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let original = try Data(contentsOf: fixture.source)
        let probe = Probe(actionAt: stopAt) { throw CancellationError() }
        #expect(throws: CancellationError.self) {
            try PDFProcessingService().addWatermark(to: fixture.source, options: .init(content: .text("COPY")),
                                                    outputURL: fixture.output, checkCancellation: probe.check)
        }
        #expect(try Data(contentsOf: fixture.source) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path) == ["source.pdf"])
    }

    @Test
    func existingAndRacingOutputsArePreserved() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let data = Data("existing file".utf8)
        let options = ImageWatermarkOptions(content: .text("COPY"))
        try data.write(to: fixture.output)
        #expect(throws: PDFProcessingError.outputAlreadyExists(fixture.output)) {
            try PDFProcessingService().addWatermark(to: fixture.source, options: options, outputURL: fixture.output)
        }
        #expect(try Data(contentsOf: fixture.output) == data)
        #expect(throws: PDFProcessingError.outputMatchesInput(fixture.source)) {
            try PDFProcessingService().addWatermark(to: fixture.source, options: options, outputURL: fixture.source)
        }
        try FileManager.default.removeItem(at: fixture.output)
        let probe = Probe(actionAt: 4) { try data.write(to: fixture.output) }
        #expect(throws: (any Error).self) {
            try PDFProcessingService().addWatermark(to: fixture.source, options: options,
                                                    outputURL: fixture.output, checkCancellation: probe.check)
        }
        #expect(try Data(contentsOf: fixture.output) == data)
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.root.path).sorted() == ["output.pdf", "source.pdf"])
    }

    private struct Fixture {
        let root: URL
        var source: URL { root.appendingPathComponent("source.pdf") }
        var output: URL { root.appendingPathComponent("output.pdf") }

        init(mediaBox: CGRect = CGRect(x: 0, y: 0, width: 200, height: 120), secondBox: CGRect? = nil) throws {
            root = FileManager.default.temporaryDirectory.appendingPathComponent("pdf-watermark-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
            var bounds = mediaBox
            let context = try #require(CGContext(source as CFURL, mediaBox: &bounds, nil))
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: "Original body", attributes: [
                .font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.black,
            ]))
            for index in 0..<2 {
                var box = index == 1 ? secondBox ?? mediaBox : mediaBox
                context.beginPDFPage([kCGPDFContextMediaBox as String: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary)
                context.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0, 0, 1, 1])!)
                context.fill(CGRect(x: 30, y: 80, width: 10, height: 10))
                context.textPosition = CGPoint(x: 60, y: 45)
                CTLineDraw(line, context)
                context.endPDFPage()
            }
            context.closePDF()
        }

        func watermarkImage(type: UTType = .png) throws -> URL {
            let url = root.appendingPathComponent("mark." + type.preferredFilenameExtension!)
            let image = try #require(ImageWatermarkTests.Pixels.solid(width: 20, height: 10, red: 255)
                .copy(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!))
            let destination = try #require(CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil))
            CGImageDestinationAddImage(destination, image, nil)
            try #require(CGImageDestinationFinalize(destination))
            return url
        }

        func pixels(url: URL? = nil, at index: Int = 0, visible: Bool = false) throws -> [UInt8] {
            let pdf = try #require(CGPDFDocument((url ?? output) as CFURL))
            let page = try #require(pdf.page(at: index + 1))
            let crop = page.getBoxRect(.cropBox)
            let sideways = page.rotationAngle == 90 || page.rotationAngle == 270
            let width = visible ? Int(sideways ? crop.height : crop.width) : 200
            let height = visible ? Int(sideways ? crop.width : crop.height) : 120
            let bounds = CGRect(x: 0, y: 0, width: width, height: height)
            let context = try #require(CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                                 bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                                 bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue))
            context.setFillColor(CGColor(gray: 1, alpha: 1))
            context.fill(bounds)
            if visible { context.concatenate(page.getDrawingTransform(.cropBox, rect: bounds, rotate: 0, preserveAspectRatio: true)) }
            context.drawPDFPage(page)
            let data = try #require(context.data)
            return Array(UnsafeBufferPointer(start: data.assumingMemoryBound(to: UInt8.self), count: width * height * 4))
        }

        func remove() { try? FileManager.default.removeItem(at: root) }
    }

    private final class Probe: @unchecked Sendable {
        let actionAt: Int
        let action: @Sendable () throws -> Void
        private let lock = NSLock()
        private var count = 0
        init(actionAt: Int, action: @escaping @Sendable () throws -> Void) { self.actionAt = actionAt; self.action = action }
        func check() throws {
            if lock.withLock({ count += 1; return count == actionAt }) { try action() }
        }
    }
}
