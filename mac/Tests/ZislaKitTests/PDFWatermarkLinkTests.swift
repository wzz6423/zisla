import AppKit
import Foundation
import PDFKit
import Testing
@testable import ZislaKit

struct PDFWatermarkLinkTests {
    @Test(arguments: [LinkFormat.destination, .action, .nameTree, .legacyName], [0, 90, 180, 270])
    func internalLinksKeepTheirTargetAfterWatermarkExport(format: LinkFormat, rotation: Int) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pdf-watermark-links-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("source.pdf")
        let output = root.appendingPathComponent("output.pdf")
        try Self.linkedPDF(format: format, rotation: rotation).write(to: input)
        let original = try Data(contentsOf: input)
        let source = try #require(PDFDocument(url: input))
        let sourceLink = try #require(source.page(at: 0)?.annotations.first)
        let sourceDestination = try #require(sourceLink.destination)
        let sourceTarget = try #require(sourceDestination.page)
        #expect(source.index(for: sourceTarget) == 1)
        #expect(sourceDestination.point == CGPoint(x: 20, y: 90))
        #expect(sourceDestination.zoom == 1.5)

        try PDFProcessingService().addWatermark(to: input, options: .init(content: .text("COPY")), outputURL: output)

        let result = try #require(PDFDocument(url: output))
        #expect(result.pageCount == 2)
        for pageIndex in 0..<source.pageCount {
            let originalPage = try #require(source.page(at: pageIndex))
            let page = try #require(result.page(at: pageIndex))
            #expect(page.rotation == originalPage.rotation)
            #expect(page.bounds(for: .mediaBox) == originalPage.bounds(for: .mediaBox))
            #expect(page.bounds(for: .cropBox) == originalPage.bounds(for: .cropBox))
            #expect(page.annotations.count == originalPage.annotations.count)
            for (originalLink, outputLink) in zip(originalPage.annotations, page.annotations) {
                #expect(outputLink.bounds == originalLink.bounds)
                #expect(outputLink.contents == originalLink.contents)
                #expect(outputLink.url == originalLink.url)
                if let originalDestination = originalLink.destination {
                    let outputDestination = try #require(outputLink.destination)
                    let originalTarget = try #require(originalDestination.page)
                    let outputTarget = try #require(outputDestination.page)
                    #expect(outputTarget.document === result)
                    #expect(result.index(for: outputTarget) == source.index(for: originalTarget))
                    #expect(outputDestination.point == originalDestination.point)
                    #expect(outputDestination.zoom == originalDestination.zoom)
                }
            }
            #expect(page.string?.contains("Page \(pageIndex + 1)") == true)
            #expect(page.string?.contains("COPY") == true)
        }
        #expect(try Data(contentsOf: input) == original)
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == ["output.pdf", "source.pdf"])
    }

    @MainActor
    @Test
    func exportedImageWatermarkLinksNavigateInPDFView() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("pdf-watermark-view-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        let input = root.appendingPathComponent("source.pdf")
        let output = root.appendingPathComponent("output.pdf")
        let image = root.appendingPathComponent("mark.tiff")
        try Self.linkedPDF(format: .action, rotation: 90).write(to: input)
        let bitmap = NSBitmapImageRep(cgImage: try #require(ImageWatermarkTests.Pixels.solid(width: 8, height: 8, red: 255)
                .copy(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!)))
        try #require(bitmap.representation(using: .tiff, properties: [:])).write(to: image)
        try PDFProcessingService().addWatermark(to: input,
                                                options: .init(content: .image(image), layout: .tiled), outputURL: output)
        let document = try #require(PDFDocument(url: output))
        let view = PDFView(frame: CGRect(x: 0, y: 0, width: 600, height: 400))
        view.displayMode = .singlePage
        view.document = document
        let second = try #require(document.page(at: 1))
        let forward = try #require(document.page(at: 0)?.annotations.first?.destination)
        view.go(to: forward)
        #expect(view.currentPage === second)
        let backward = try #require(second.annotations.first?.destination)
        view.go(to: backward)
        #expect(view.currentPage === document.page(at: 0))
    }

    enum LinkFormat: Sendable {
        case destination, action, nameTree, legacyName
    }

    private static func linkedPDF(format: LinkFormat, rotation: Int) -> Data {
        let destinations = ["[4 0 R /XYZ 20 90 1.5]", "[4 0 R /XYZ 35 120 0.75]",
                            "[3 0 R /XYZ 50 100 2.25]", "[3 0 R /XYZ 40 95 1.25]"]
        let links = destinations.enumerated().map { index, destination in
            switch format {
            case .destination: "/Dest \(destination)"
            case .action: "/A << /S /GoTo /D \(destination) >>"
            case .nameTree: "/Dest (section-\(index))"
            case .legacyName: "/Dest /section-\(index)"
            }
        }
        let names: String
        switch format {
        case .nameTree:
            names = "/Names << /Dests << /Names [" + destinations.enumerated().map { index, destination in
                "(section-\(index)) \(destination)"
            }.joined(separator: " ") + "] >> >>"
        case .legacyName:
            names = "/Dests << " + destinations.enumerated().map { index, destination in
                "/section-\(index) \(destination)"
            }.joined(separator: " ") + " >>"
        default: names = ""
        }
        let contents = (1...2).map { "BT /F1 12 Tf 50 70 Td (Page \($0)) Tj ET" }
        let objects = [
            "<< /Type /Catalog /Pages 2 0 R \(names) >>",
            "<< /Type /Pages /Count 2 /Kids [3 0 R 4 0 R] >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [10 20 210 140] /CropBox [20 30 180 130] /Rotate \(rotation) /Contents 5 0 R /Resources << /Font << /F1 13 0 R >> >> /Annots [7 0 R 8 0 R 9 0 R 10 0 R 11 0 R] >>",
            "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 300 180] /Contents 6 0 R /Resources << /Font << /F1 13 0 R >> >> /Annots [12 0 R] >>",
            "<< /Length \(contents[0].utf8.count) >>\nstream\n\(contents[0])\nendstream",
            "<< /Length \(contents[1].utf8.count) >>\nstream\n\(contents[1])\nendstream",
            "<< /Type /Annot /Subtype /Link /Rect [20 40 70 60] \(links[0]) /Contents (Forward) >>",
            "<< /Type /Annot /Subtype /Link /Rect [80 40 130 60] \(links[1]) /Contents (Same target) >>",
            "<< /Type /Annot /Subtype /Link /Rect [20 90 70 110] \(links[2]) /Contents (Self) >>",
            "<< /Type /Annot /Subtype /Link /Rect [80 90 130 110] /A << /S /URI /URI (https://example.test/document) >> >>",
            "<< /Type /Annot /Subtype /Square /Rect [140 90 160 110] /Contents (Review mark) /C [1 1 0] >>",
            "<< /Type /Annot /Subtype /Link /Rect [20 40 70 60] \(links[3]) /Contents (Back) >>",
            "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>",
        ]
        var result = "%PDF-1.4\n"
        var offsets: [Int] = []
        for (index, object) in objects.enumerated() {
            offsets.append(result.utf8.count)
            result += "\(index + 1) 0 obj\n\(object)\nendobj\n"
        }
        let xref = result.utf8.count
        result += "xref\n0 \(objects.count + 1)\n0000000000 65535 f \n"
        for offset in offsets { result += String(format: "%010d 00000 n \n", offset) }
        result += "trailer\n<< /Size \(objects.count + 1) /Root 1 0 R >>\nstartxref\n\(xref)\n%%EOF\n"
        return Data(result.utf8)
    }
}
