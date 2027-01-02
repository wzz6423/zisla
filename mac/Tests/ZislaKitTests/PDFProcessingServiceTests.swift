import AppKit
import CoreGraphics
import Foundation
import PDFKit
import Testing
@testable import ZislaKit

struct PDFProcessingServiceTests {
    @Test
    func inspectionReturnsDocumentMetadata() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        try writePDF(to: source, pageCount: 2)

        let summary = try PDFProcessingService().inspect(source)

        #expect(summary.pageCount == 2)
        #expect(summary.fileSize > 0)
        #expect(!summary.isLocked)
    }

    @Test
    func parsesPageRangesAndExportsDocumentText() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("source.txt")
        try writeTextPDF(to: source, text: "Zisla PDF text", pageCount: 3)
        let service = PDFProcessingService()

        #expect(try service.pageIndexes(in: source, matching: "3, 1-2, 1") == [2, 0, 1])
        // A Chinese keyboard produces these separators and digits; they must parse like their ASCII twins.
        #expect(try service.pageIndexes(in: source, matching: "３，１ - ２") == [2, 0, 1])
        #expect(throws: PDFProcessingError.invalidPageSelection("1-4")) {
            try service.pageIndexes(in: source, matching: "1-4")
        }
        try service.exportText(from: source, pageIndexes: [1], outputURL: output)

        let exported = try String(contentsOf: output, encoding: .utf8)
        #expect(exported.contains("Zisla PDF text"))
    }

    @Test
    func mergePreservesPageCountAndInputOrder() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let first = directory.appendingPathComponent("first.pdf")
        let second = directory.appendingPathComponent("second.pdf")
        let output = directory.appendingPathComponent("merged.pdf")
        try writePDF(to: first, pageCount: 1)
        try writePDF(to: second, pageCount: 2)

        try PDFProcessingService().merge([first, second], to: output)

        #expect(try PDFProcessingService().inspect(output).pageCount == 3)
    }

    @Test
    func exportAndRotateOnlyAffectsRequestedPages() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let exported = directory.appendingPathComponent("exported.pdf")
        let rotated = directory.appendingPathComponent("rotated.pdf")
        try writePDF(to: source, pageCount: 3)
        let service = PDFProcessingService()

        try service.exportPages(from: source, pageIndexes: [2, 0], to: exported)
        try service.rotate(exported, pageIndexes: [1], degrees: 90, to: rotated)

        let document = try #require(PDFDocument(url: rotated))
        #expect(document.pageCount == 2)
        #expect(document.page(at: 0)?.rotation == 0)
        #expect(document.page(at: 1)?.rotation == 90)
    }

    @Test
    func splitWritesEachRequestedPageGroup() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let firstOutput = directory.appendingPathComponent("part-1.pdf")
        let secondOutput = directory.appendingPathComponent("part-2.pdf")
        try writePDF(to: source, pageCount: 3)

        try PDFProcessingService().split(
            source,
            pageGroups: [[0], [1, 2]],
            outputURLs: [firstOutput, secondOutput]
        )

        #expect(try PDFProcessingService().inspect(firstOutput).pageCount == 1)
        #expect(try PDFProcessingService().inspect(secondOutput).pageCount == 2)
    }

    @Test
    func refusesToOverwriteInputOrExistingOutput() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let existing = directory.appendingPathComponent("existing.pdf")
        try writePDF(to: source, pageCount: 1)
        try writePDF(to: existing, pageCount: 1)
        let service = PDFProcessingService()

        #expect(throws: PDFProcessingError.outputMatchesInput(source)) {
            try service.exportPages(from: source, pageIndexes: [0], to: source)
        }
        #expect(throws: PDFProcessingError.outputAlreadyExists(existing)) {
            try service.exportPages(from: source, pageIndexes: [0], to: existing)
        }
    }

    @Test
    func splitRejectsDuplicateOutputsBeforeWritingFiles() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("part.pdf")
        try writePDF(to: source, pageCount: 2)

        #expect(throws: PDFProcessingError.duplicateOutput(output)) {
            try PDFProcessingService().split(
                source,
                pageGroups: [[0], [1]],
                outputURLs: [output, output]
            )
        }
        #expect(!FileManager.default.fileExists(atPath: output.path))
    }

    @Test
    func convertsImagesToPDFAndRendersPagesBackToPNG() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = directory.appendingPathComponent("source.png")
        let pdf = directory.appendingPathComponent("images.pdf")
        let renderedDirectory = directory.appendingPathComponent("rendered", isDirectory: true)
        try writePNG(to: image)
        let service = PDFProcessingService()

        try service.convertImagesToPDF([image], to: pdf)
        let rendered = try service.renderPages(from: pdf, to: renderedDirectory, dpi: 72)

        #expect(try service.inspect(pdf).pageCount == 1)
        #expect(rendered.count == 1)
        #expect(NSImage(contentsOf: rendered[0]) != nil)
    }

    @Test
    func textWatermarkWritesASeparatePDF() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("watermarked.pdf")
        try writePDF(to: source, pageCount: 2)

        try PDFProcessingService().addTextWatermark(
            to: source,
            watermark: PDFTextWatermark(text: "CONFIDENTIAL"),
            outputURL: output
        )

        #expect(try PDFProcessingService().inspect(output).pageCount == 2)
        #expect(FileManager.default.fileExists(atPath: source.path))
    }

    @Test
    func cropsOnlyTheRequestedPages() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("cropped.pdf")
        try writePDF(to: source, pageCount: 2)

        try PDFProcessingService().crop(
            source,
            pageIndexes: [1],
            to: CGRect(x: 20, y: 20, width: 160, height: 150),
            outputURL: output
        )

        let document = try #require(PDFDocument(url: output))
        #expect(document.page(at: 0)?.bounds(for: .cropBox) == CGRect(x: 0, y: 0, width: 200, height: 200))
        #expect(document.page(at: 1)?.bounds(for: .cropBox) == CGRect(x: 20, y: 20, width: 160, height: 150))
    }

    @Test
    func addsImageWatermarkAndPageNumbersToEveryPage() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let image = directory.appendingPathComponent("watermark.png")
        let imageWatermarked = directory.appendingPathComponent("image-watermarked.pdf")
        let numbered = directory.appendingPathComponent("numbered.pdf")
        try writePDF(to: source, pageCount: 2)
        try writePNG(to: image)
        let service = PDFProcessingService()

        try service.addImageWatermark(
            to: source,
            imageURL: image,
            position: .topTrailing,
            outputURL: imageWatermarked
        )
        try service.addPageNumbers(
            to: imageWatermarked,
            style: PDFPageNumberStyle(prefix: "Page ", position: .bottom),
            outputURL: numbered
        )

        #expect(try service.inspect(numbered).pageCount == 2)
        let firstPageText = try #require(PDFDocument(url: numbered)?.page(at: 0)?.string)
        let secondPageText = try #require(PDFDocument(url: numbered)?.page(at: 1)?.string)
        #expect(firstPageText.contains("Page 1"))
        #expect(secondPageText.contains("Page 2"))
    }

    @Test
    func protectsAndUnlocksPDFWithTheCorrectPassword() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let protected = directory.appendingPathComponent("protected.pdf")
        let unlocked = directory.appendingPathComponent("unlocked.pdf")
        try writePDF(to: source, pageCount: 1)
        let service = PDFProcessingService()

        try service.protect(
            source,
            with: PDFPasswordProtection(userPassword: "open-sesame", ownerPassword: "owner-secret"),
            outputURL: protected
        )

        let protectedDocument = try #require(PDFDocument(url: protected))
        #expect(protectedDocument.isEncrypted)
        #expect(protectedDocument.isLocked)
        let protectedSummary = try service.inspect(protected)
        #expect(protectedSummary.isEncrypted)
        #expect(protectedSummary.isLocked)
        #expect(throws: PDFProcessingError.incorrectPassword) {
            try service.unlock(protected, password: "incorrect", outputURL: unlocked)
        }

        try service.unlock(protected, password: "open-sesame", outputURL: unlocked)
        #expect(try service.inspect(unlocked).pageCount == 1)
    }

    @Test
    func ownerOnlyEncryptedPDFRejectsWrongPasswordAndUnlocksWithOwnerPassword() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let protected = directory.appendingPathComponent("owner-protected.pdf")
        let unlocked = directory.appendingPathComponent("unlocked.pdf")
        try writePDF(to: source, pageCount: 1)
        let service = PDFProcessingService()

        try service.protect(
            source,
            with: PDFPasswordProtection(userPassword: "", ownerPassword: "owner-secret"),
            outputURL: protected
        )

        let protectedDocument = try #require(PDFDocument(url: protected))
        #expect(protectedDocument.isEncrypted)
        #expect(!protectedDocument.isLocked)
        #expect(throws: PDFProcessingError.incorrectPassword) {
            try service.unlock(protected, password: "wrong-password", outputURL: unlocked)
        }
        #expect(!FileManager.default.fileExists(atPath: unlocked.path))

        try service.unlock(protected, password: "owner-secret", outputURL: unlocked)
        let unlockedSummary = try service.inspect(unlocked)
        #expect(unlockedSummary.pageCount == 1)
        #expect(!unlockedSummary.isEncrypted)
    }

    @Test
    func updatesStandardMetadataWithoutChangingTheInput() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("metadata.pdf")
        try writePDF(to: source, pageCount: 1)
        let service = PDFProcessingService()

        try service.updateMetadata(
            of: source,
            metadata: PDFDocumentMetadata(
                title: "Project Plan",
                author: "zisla",
                keywords: ["internal", "2026"]
            ),
            outputURL: output
        )

        let metadata = try service.metadata(for: output)
        #expect(metadata.title == "Project Plan")
        #expect(metadata.author == "zisla")
        #expect(metadata.keywords == ["internal", "2026"])
        #expect(try service.inspect(source).pageCount == 1)
    }

    @Test
    func pageCopyOperationsPreserveDocumentMetadata() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("exported.pdf")
        try writePDF(to: source, pageCount: 2)
        let document = try #require(PDFDocument(url: source))
        document.documentAttributes = [
            AnyHashable(PDFDocumentAttribute.titleAttribute): "Preserved title",
            AnyHashable(PDFDocumentAttribute.authorAttribute): "zisla",
        ]
        #expect(document.write(to: source))

        let service = PDFProcessingService()
        try service.exportPages(from: source, pageIndexes: [1], to: output)

        let metadata = try service.metadata(for: output)
        #expect(metadata.title == "Preserved title")
        #expect(metadata.author == "zisla")
    }

    @Test
    func overlaysPreserveNonZeroMediaBoxOriginContentAndOverlayVisibility() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let mediaBox = CGRect(x: 100, y: 200, width: 200, height: 200)
        let source = directory.appendingPathComponent("origin.pdf")
        let image = directory.appendingPathComponent("mark.png")
        let numbered = directory.appendingPathComponent("numbered.pdf")
        let textWatermarked = directory.appendingPathComponent("text-watermarked.pdf")
        let imageWatermarked = directory.appendingPathComponent("image-watermarked.pdf")
        try writeBlockPDF(to: source, mediaBox: mediaBox, block: CGRect(x: 180, y: 280, width: 40, height: 40))
        try writePNG(to: image)
        let service = PDFProcessingService()

        try service.addPageNumbers(
            to: source,
            style: PDFPageNumberStyle(prefix: "Page ", position: .bottom),
            outputURL: numbered
        )
        try service.addTextWatermark(
            to: source,
            watermark: PDFTextWatermark(text: "CONFIDENTIAL"),
            outputURL: textWatermarked
        )
        try service.addImageWatermark(
            to: source,
            imageURL: image,
            position: .topTrailing,
            outputURL: imageWatermarked
        )

        for output in [numbered, textWatermarked, imageWatermarked] {
            let document = try #require(PDFDocument(url: output))
            let page = try #require(document.page(at: 0))
            #expect(page.bounds(for: .mediaBox) == mediaBox)
            let pixels = try renderVisiblePixels(of: page)
            // Text watermark defaults to 0.22 black opacity across the centered blue block.
            let bluePixels = countPixels(in: pixels) { r, g, b in r < 20 && g < 20 && b > 180 }
            #expect((1500...1700).contains(bluePixels), "Expected ~1600 blue pixels for \(output.lastPathComponent), got \(bluePixels)")
        }

        let numberedPage = try #require(PDFDocument(url: numbered)?.page(at: 0))
        #expect(numberedPage.string?.contains("Page 1") == true)
        let textPage = try #require(PDFDocument(url: textWatermarked)?.page(at: 0))
        #expect(textPage.string?.contains("CONFIDENTIAL") == true)
        let imagePage = try #require(PDFDocument(url: imageWatermarked)?.page(at: 0))
        let imagePixels = try renderVisiblePixels(of: imagePage)
        // Image watermark defaults to 0.3 opacity, which composites red over white as light red.
        let redPixels = countPixels(in: imagePixels) { r, g, b in
            r > 220 && g < 210 && b < 210 && Int(r) - Int(g) > 30
        }
        #expect(redPixels > 50, "Expected visible red watermark pixels on non-zero origin page, got \(redPixels)")
    }

    @Test(arguments: [90, 270])
    func overlaysPreserveRotationAndAlignToVisiblePageBounds(rotation: Int) throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let mediaBox = CGRect(x: 0, y: 0, width: 400, height: 100)
        let source = directory.appendingPathComponent("rotated.pdf")
        let image = directory.appendingPathComponent("mark.png")
        let numbered = directory.appendingPathComponent("numbered.pdf")
        let textWatermarked = directory.appendingPathComponent("text-watermarked.pdf")
        let imageWatermarked = directory.appendingPathComponent("image-watermarked.pdf")
        try writeRotatedPDF(to: source, mediaBox: mediaBox, rotation: rotation)
        try writePNG(to: image)
        let service = PDFProcessingService()

        try service.addPageNumbers(
            to: source,
            style: PDFPageNumberStyle(prefix: "Page ", position: .bottom),
            outputURL: numbered
        )
        try service.addTextWatermark(
            to: source,
            watermark: PDFTextWatermark(text: "DRAFT", fontSize: 18, opacity: 0.8, rotationDegrees: 0),
            outputURL: textWatermarked
        )
        try service.addImageWatermark(
            to: source,
            imageURL: image,
            position: .bottom,
            scale: 0.4,
            opacity: 1,
            outputURL: imageWatermarked
        )

        for output in [numbered, textWatermarked, imageWatermarked] {
            let page = try #require(PDFDocument(url: output)?.page(at: 0))
            #expect(page.rotation == rotation, "Expected rotation \(rotation) for \(output.lastPathComponent), got \(page.rotation)")
            #expect(page.bounds(for: .mediaBox) == mediaBox)
        }

        let numberedPage = try #require(PDFDocument(url: numbered)?.page(at: 0))
        #expect(numberedPage.string?.contains("Page 1") == true)
        let numberedPixels = try renderVisiblePixels(of: numberedPage)
        try #require(numberedPixels.width == 100 && numberedPixels.height == 400)
        let darkBottomPixels = countPixels(
            in: numberedPixels,
            rows: 340..<400
        ) { r, g, b in r < 150 && g < 150 && b < 150 }
        #expect(darkBottomPixels > 10, "Expected page number ink near visible bottom edge, got \(darkBottomPixels)")

        let imagePage = try #require(PDFDocument(url: imageWatermarked)?.page(at: 0))
        let imagePixels = try renderVisiblePixels(of: imagePage)
        try #require(imagePixels.width == 100 && imagePixels.height == 400)
        let redBottomPixels = countPixels(
            in: imagePixels,
            rows: 320..<400
        ) { r, g, b in r > 180 && g < 100 && b < 100 }
        #expect(redBottomPixels > 100, "Expected image watermark near visible bottom edge, got \(redBottomPixels)")
    }

    @Test(arguments: [0, 90, 180, 270])
    func renderPagesAccountsForPageRotation(rotation: Int) throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let mediaBox = CGRect(x: 0, y: 0, width: 400, height: 100)
        let source = directory.appendingPathComponent("rotated.pdf")
        let outputDirectory = directory.appendingPathComponent("rendered", isDirectory: true)
        try writeRotatedPDF(to: source, mediaBox: mediaBox, rotation: rotation)

        let rendered = try PDFProcessingService().renderPages(
            from: source,
            to: outputDirectory,
            format: .png,
            dpi: 144
        )

        #expect(rendered.count == 1)
        let data = try Data(contentsOf: rendered[0])
        let bitmap = try #require(NSBitmapImageRep(data: data))
        let expectedWidth = rotation == 90 || rotation == 270 ? 200 : 800
        let expectedHeight = rotation == 90 || rotation == 270 ? 800 : 200
        #expect(bitmap.pixelsWide == expectedWidth, "Expected width \(expectedWidth) for rotation \(rotation), got \(bitmap.pixelsWide)")
        #expect(bitmap.pixelsHigh == expectedHeight, "Expected height \(expectedHeight) for rotation \(rotation), got \(bitmap.pixelsHigh)")
    }

    @Test
    func overlaysRejectInvalidInputAndPreserveExistingTargets() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let invalid = directory.appendingPathComponent("invalid.pdf")
        let image = directory.appendingPathComponent("mark.png")
        let existing = directory.appendingPathComponent("existing.pdf")
        let missingOutput = directory.appendingPathComponent("missing.pdf")
        try writePDF(to: source, pageCount: 1)
        try Data("not a pdf".utf8).write(to: invalid)
        try writePNG(to: image)
        let sentinel = Data("keep me".utf8)
        try sentinel.write(to: existing)
        let service = PDFProcessingService()

        #expect(throws: PDFProcessingError.invalidDocument(invalid)) {
            try service.addPageNumbers(to: invalid, outputURL: missingOutput)
        }
        #expect(throws: PDFProcessingError.invalidDocument(invalid)) {
            try service.addTextWatermark(to: invalid, watermark: PDFTextWatermark(text: "TEST"), outputURL: missingOutput)
        }
        #expect(throws: PDFProcessingError.invalidDocument(invalid)) {
            try service.addImageWatermark(to: invalid, imageURL: image, outputURL: missingOutput)
        }
        #expect(!FileManager.default.fileExists(atPath: missingOutput.path))

        #expect(throws: PDFProcessingError.outputAlreadyExists(existing)) {
            try service.addPageNumbers(to: source, outputURL: existing)
        }
        #expect(throws: PDFProcessingError.outputAlreadyExists(existing)) {
            try service.addTextWatermark(to: source, watermark: PDFTextWatermark(text: "TEST"), outputURL: existing)
        }
        #expect(throws: PDFProcessingError.outputAlreadyExists(existing)) {
            try service.addImageWatermark(to: source, imageURL: image, outputURL: existing)
        }
        #expect(throws: PDFProcessingError.outputMatchesInput(image)) {
            try service.addImageWatermark(to: source, imageURL: image, outputURL: image)
        }
        #expect(try Data(contentsOf: existing) == sentinel)
    }

    @Test(arguments: [1, 2, 4])
    func overlayFailureLeavesNoPartialOutputOrStagingDirectory(stopAt: Int) throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let output = directory.appendingPathComponent("output.pdf")
        try writePDF(to: source, pageCount: 2)
        let probe = CancellationProbe(actionAt: stopAt) { throw CancellationError() }

        #expect(throws: CancellationError.self) {
            try PDFProcessingService().writeOverlayPDF(
                to: source,
                outputURL: output,
                checkCancellation: probe.check
            ) { _, _, _ in }
        }

        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path) == ["source.pdf"])
    }

    @Test
    func overlayPreservesMetadataPageBoxesAndRacingOutput() throws {
        let directory = try makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let source = directory.appendingPathComponent("source.pdf")
        let modified = directory.appendingPathComponent("modified.pdf")
        let output = directory.appendingPathComponent("output.pdf")
        let raceOutput = directory.appendingPathComponent("race.pdf")
        let mediaBox = CGRect(x: 100, y: 200, width: 200, height: 200)
        let cropBox = CGRect(x: 120, y: 220, width: 160, height: 150)
        try writeBlockPDF(to: source, mediaBox: mediaBox, block: CGRect(x: 180, y: 280, width: 40, height: 40))
        let doc = try #require(PDFDocument(url: source))
        doc.documentAttributes = [AnyHashable(PDFDocumentAttribute.titleAttribute): "Overlay title"]
        let sourcePage = try #require(doc.page(at: 0))
        sourcePage.setBounds(cropBox, for: .cropBox)
        sourcePage.setBounds(CGRect(x: 110, y: 210, width: 180, height: 180), for: .bleedBox)
        sourcePage.setBounds(CGRect(x: 115, y: 215, width: 170, height: 170), for: .trimBox)
        sourcePage.setBounds(CGRect(x: 125, y: 225, width: 150, height: 140), for: .artBox)
        #expect(doc.write(to: modified))
        let checkModified = try #require(PDFDocument(url: modified))
        let checkModifiedPage = try #require(checkModified.page(at: 0))
        #expect(checkModified.documentAttributes?[AnyHashable(PDFDocumentAttribute.titleAttribute)] as? String == "Overlay title")
        #expect(checkModifiedPage.bounds(for: .mediaBox) == mediaBox)

        let service = PDFProcessingService()
        try service.addPageNumbers(to: modified, style: PDFPageNumberStyle(prefix: "Page "), outputURL: output)

        let result = try #require(PDFDocument(url: output))
        let resultPage = try #require(result.page(at: 0))
        #expect(try service.metadata(for: output).title == "Overlay title")
        #expect(resultPage.bounds(for: .mediaBox) == mediaBox)
        #expect(resultPage.bounds(for: .cropBox) == cropBox)
        #expect(resultPage.bounds(for: .bleedBox) == CGRect(x: 110, y: 210, width: 180, height: 180))
        #expect(resultPage.bounds(for: .trimBox) == CGRect(x: 115, y: 215, width: 170, height: 170))
        #expect(resultPage.bounds(for: .artBox) == CGRect(x: 125, y: 225, width: 150, height: 140))

        let sentinel = Data("racing target".utf8)
        let probe = CancellationProbe(actionAt: 3) { try sentinel.write(to: raceOutput) }
        #expect(throws: (any Error).self) {
            try service.writeOverlayPDF(to: modified, outputURL: raceOutput, checkCancellation: probe.check) { _, _, _ in }
        }
        #expect(try Data(contentsOf: raceOutput) == sentinel)
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).sorted() == ["modified.pdf", "output.pdf", "race.pdf", "source.pdf"])
    }
}

private final class CancellationProbe: @unchecked Sendable {
    private var calls = 0
    private let actionAt: Int
    private let action: @Sendable () throws -> Void

    init(actionAt: Int, action: @escaping @Sendable () throws -> Void) {
        self.actionAt = actionAt
        self.action = action
    }

    func check() throws {
        calls += 1
        if calls == actionAt {
            try action()
        }
    }
}

private struct RenderedPixels {
    let width: Int
    let height: Int
    let bytes: [UInt8]
}

private func writeBlockPDF(to url: URL, mediaBox: CGRect, block: CGRect) throws {
    var box = mediaBox
    guard let context = CGContext(url as CFURL, mediaBox: &box, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    let pageInfo = [
        kCGPDFContextMediaBox as String: Data(bytes: &box, count: MemoryLayout<CGRect>.size),
    ] as CFDictionary
    context.beginPDFPage(pageInfo)
    context.setFillColor(CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [0, 0, 1, 1])!)
    context.fill(block)
    context.endPDFPage()
    context.closePDF()
}

private func writeRotatedPDF(to url: URL, mediaBox: CGRect, rotation: Int) throws {
    let raw = url.deletingLastPathComponent().appendingPathComponent("raw-\(UUID().uuidString).pdf")
    defer { try? FileManager.default.removeItem(at: raw) }
    var box = mediaBox
    guard let context = CGContext(raw as CFURL, mediaBox: &box, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    context.beginPDFPage(nil)
    context.endPDFPage()
    context.closePDF()
    let document = try #require(PDFDocument(url: raw))
    document.page(at: 0)?.rotation = rotation
    #expect(document.write(to: url))
}

private func renderVisiblePixels(of page: PDFPage) throws -> RenderedPixels {
    let pageReference = try #require(page.pageRef)
    let cropBox = page.bounds(for: .cropBox)
    let normalized = ((page.rotation % 360) + 360) % 360
    let sideways = normalized == 90 || normalized == 270
    let width = max(1, Int((sideways ? cropBox.height : cropBox.width).rounded()))
    let height = max(1, Int((sideways ? cropBox.width : cropBox.height).rounded()))
    var bytes = [UInt8](repeating: 255, count: width * height * 4)
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
        guard let context = CGContext(
            data: buffer.baseAddress,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return false
        }
        context.setFillColor(CGColor(colorSpace: colorSpace, components: [1, 1, 1, 1])!)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let transform = pageReference.getDrawingTransform(
            .cropBox,
            rect: CGRect(x: 0, y: 0, width: width, height: height),
            rotate: 0,
            preserveAspectRatio: true
        )
        context.concatenate(transform)
        context.drawPDFPage(pageReference)
        return true
    }
    #expect(drawn)
    return RenderedPixels(width: width, height: height, bytes: bytes)
}

private func countPixels(
    in pixels: RenderedPixels,
    rows: Range<Int>? = nil,
    matching predicate: (UInt8, UInt8, UInt8) -> Bool
) -> Int {
    let rowRange = rows ?? 0..<pixels.height
    var count = 0
    for row in rowRange {
        for column in 0..<pixels.width {
            let offset = (row * pixels.width + column) * 4
            if predicate(pixels.bytes[offset], pixels.bytes[offset + 1], pixels.bytes[offset + 2]) {
                count += 1
            }
        }
    }
    return count
}

private func makeTemporaryDirectory() throws -> URL {
    let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent(UUID().uuidString, isDirectory: true)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    return directory
}

private func writePDF(to url: URL, pageCount: Int) throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 200)
    guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    for _ in 0..<pageCount {
        context.beginPDFPage(nil)
        context.endPDFPage()
    }
    context.closePDF()
}

private func writeTextPDF(to url: URL, text: String, pageCount: Int) throws {
    var mediaBox = CGRect(x: 0, y: 0, width: 200, height: 200)
    guard let context = CGContext(url as CFURL, mediaBox: &mediaBox, nil) else {
        throw CocoaError(.fileWriteUnknown)
    }
    let line = CTLineCreateWithAttributedString(NSAttributedString(
        string: text,
        attributes: [
            .font: NSFont.systemFont(ofSize: 14),
            .foregroundColor: NSColor.black,
        ]
    ))
    for _ in 0..<pageCount {
        context.beginPDFPage(nil)
        context.textPosition = CGPoint(x: 20, y: 100)
        CTLineDraw(line, context)
        context.endPDFPage()
    }
    context.closePDF()
}

private func writePNG(to url: URL) throws {
    let image = NSImage(size: NSSize(width: 120, height: 80))
    image.lockFocus()
    NSColor.systemRed.setFill()
    NSBezierPath(rect: NSRect(x: 0, y: 0, width: 120, height: 80)).fill()
    image.unlockFocus()
    guard let representation = NSBitmapImageRep(data: image.tiffRepresentation ?? Data()),
          let data = representation.representation(using: .png, properties: [:])
    else {
        throw CocoaError(.fileWriteUnknown)
    }
    try data.write(to: url, options: .atomic)
}
