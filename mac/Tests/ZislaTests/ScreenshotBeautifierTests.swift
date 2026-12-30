import AppKit
import CoreGraphics
import Foundation
import ImageIO
import SwiftUI
import Testing
import UniformTypeIdentifiers
import ZislaCore
@testable import ZislaKit

@testable import Zisla

@MainActor
struct ScreenshotBeautifierTests {
    @Test
    func styleSanitizesOutOfRangeAndNonFiniteValues() {
        let dirty = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .solid(ScreenshotBeautifierRGB(red: -1, green: 2.5, blue: .nan)),
            padding: 999,
            cornerRadius: -8,
            shadowIntensity: .infinity,
            showsWindowChrome: true,
            windowChromeStyle: .dark,
            aspectRatio: .ratio16x9,
            insetBorder: false
        )
        let clean = dirty.sanitized()
        #expect(clean.padding == ScreenshotBeautifierStyle.paddingRange.upperBound)
        #expect(clean.cornerRadius == ScreenshotBeautifierStyle.cornerRadiusRange.lowerBound)
        #expect(clean.shadowIntensity == ScreenshotBeautifierStyle.default.shadowIntensity)
        #expect(clean.backdrop == .solid(ScreenshotBeautifierRGB(red: 0, green: 1, blue: 0)))
        #expect(clean.showsWindowChrome)
        #expect(clean.windowChromeStyle == .dark)
        #expect(clean.aspectRatio == .ratio16x9)
        #expect(!clean.insetBorder)
    }

    @Test(arguments: ScreenshotBeautifierAspectRatio.allCases)
    func layoutAppliesPaddingChromeAndAspectRatio(ratio: ScreenshotBeautifierAspectRatio) throws {
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            padding: 40,
            showsWindowChrome: true,
            aspectRatio: ratio
        )
        let layout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 200, height: 100),
            pixelWidth: 400,
            pixelHeight: 200,
            style: style
        ))
        #expect(layout.pixelScale == 2)
        #expect(layout.cardRect.size == CGSize(width: 200, height: 100 + ScreenshotBeautifierStyle.windowChromeHeight))
        #expect(layout.imageRect.size == CGSize(width: 200, height: 100))
        #expect(layout.chromeRect?.height == ScreenshotBeautifierStyle.windowChromeHeight)
        #expect(abs(layout.cardRect.midX - layout.canvasSize.width / 2) < 0.001)
        #expect(abs(layout.cardRect.midY - layout.canvasSize.height / 2) < 0.001)
        #expect(layout.cardRect.minX >= 40 - 0.001)
        #expect(layout.cardRect.minY >= 40 - 0.001)
        if let expectedRatio = ratio.numericValue {
            let actualRatio = layout.canvasSize.width / layout.canvasSize.height
            #expect(abs(actualRatio - expectedRatio) < 0.001)
        } else {
            #expect(layout.canvasSize == CGSize(width: 280, height: 100 + ScreenshotBeautifierStyle.windowChromeHeight + 80))
        }
        #expect(layout.outputPixelWidth == Int((layout.canvasSize.width * 2).rounded()))
        #expect(layout.outputPixelHeight == Int((layout.canvasSize.height * 2).rounded()))
    }

    @Test
    func layoutRejectsInvalidDimensionsAndCapsHugeScrollingScreenshots() throws {
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: .zero, pixelWidth: 100, pixelHeight: 100, style: .default
        ) == nil)
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: CGFloat.nan, height: 100), pixelWidth: 100, pixelHeight: 100, style: .default
        ) == nil)
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 100, height: 100), pixelWidth: 0, pixelHeight: 100, style: .default
        ) == nil)

        let style = ScreenshotBeautifierStyle(isEnabled: true, padding: 48)
        let tall = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 720, height: 10_000),
            pixelWidth: 1_440,
            pixelHeight: 20_000,
            style: style
        ))
        #expect(tall.outputPixelWidth <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(tall.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(tall.outputPixelWidth * tall.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputPixels)
        let expectedRatio = tall.canvasSize.width / tall.canvasSize.height
        let actualRatio = CGFloat(tall.outputPixelWidth) / CGFloat(tall.outputPixelHeight)
        #expect(abs(actualRatio - expectedRatio) < 0.01)

        let wideArea = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 6_000, height: 6_000),
            pixelWidth: 6_000,
            pixelHeight: 6_000,
            style: ScreenshotBeautifierStyle(isEnabled: true, padding: 160)
        ))
        #expect(wideArea.outputPixelWidth * wideArea.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputPixels)
        #expect(wideArea.outputPixelWidth == wideArea.outputPixelHeight)
    }

    @Test
    func rendererDrawsCappedOutputBackdropTrafficLightsShadowAndInsetBorder() throws {
        let transparentSource = try solidCGImage(width: 120, height: 80, r: 0, g: 0, b: 0, a: 0)
        let solidBackdrop = ScreenshotBeautifierRGB(red: 0.1, green: 0.5, blue: 0.9)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .solid(solidBackdrop),
            padding: 30,
            cornerRadius: 10,
            shadowIntensity: 1.0,
            showsWindowChrome: true,
            windowChromeStyle: .dark,
            aspectRatio: .auto,
            insetBorder: true
        )
        let output = try #require(ScreenshotBeautifierRenderer.render(
            image: transparentSource,
            pointSize: CGSize(width: 120, height: 80),
            style: style
        ))
        #expect(output.image.width == 180)
        #expect(output.image.height == 168)

        let bitmap = NSBitmapImageRep(cgImage: output.image)
        // Outer corner shows the solid backdrop color without shadow darkening.
        let corner = try rgb(bitmap, x: 2, y: 2)
        #expect(corner.b > corner.r + 0.5)

        // Shadow darkens the backdrop directly beneath the framed card.
        let shadowPixel = try rgb(bitmap, x: 90, y: 146)
        #expect(shadowPixel.b < corner.b - 0.1)

        // Transparent screenshot center stays un-darkened because shadow clips outside cardPath.
        let centerPixel = try rgb(bitmap, x: 90, y: 100)
        #expect(abs(centerPixel.b - corner.b) < 0.05)

        // First traffic-light dot inside the dark chrome bar is red (#FF5F57).
        let redDot = try rgb(bitmap, x: 50, y: 44)
        #expect(redDot.r > 0.85 && redDot.g < 0.5 && redDot.b < 0.5)

        // Light chrome bar has bright neutral surface (#F3F3F5).
        var lightStyle = style
        lightStyle.windowChromeStyle = .light
        lightStyle.shadowIntensity = 0
        lightStyle.insetBorder = false
        let lightOutput = try #require(ScreenshotBeautifierRenderer.render(
            image: transparentSource,
            pointSize: CGSize(width: 120, height: 80),
            style: lightStyle
        ))
        let lightBitmap = NSBitmapImageRep(cgImage: lightOutput.image)
        let lightBar = try rgb(lightBitmap, x: 130, y: 44)
        #expect(lightBar.r > 0.9 && lightBar.g > 0.9 && lightBar.b > 0.9)

        // Inset border brightens the left edge of the card when enabled compared with disabled.
        let noShadowBorderOn = try #require(ScreenshotBeautifierRenderer.render(
            image: try solidCGImage(width: 120, height: 80, r: 0, g: 0, b: 0, a: 1),
            pointSize: CGSize(width: 120, height: 80),
            style: ScreenshotBeautifierStyle(
                isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 0, green: 0, blue: 0)),
                padding: 20, cornerRadius: 0, shadowIntensity: 0, insetBorder: true
            )
        ))
        let noShadowBorderOff = try #require(ScreenshotBeautifierRenderer.render(
            image: try solidCGImage(width: 120, height: 80, r: 0, g: 0, b: 0, a: 1),
            pointSize: CGSize(width: 120, height: 80),
            style: ScreenshotBeautifierStyle(
                isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 0, green: 0, blue: 0)),
                padding: 20, cornerRadius: 0, shadowIntensity: 0, insetBorder: false
            )
        ))
        let edgeOn = try rgb(NSBitmapImageRep(cgImage: noShadowBorderOn.image), x: 20, y: 60)
        let edgeOff = try rgb(NSBitmapImageRep(cgImage: noShadowBorderOff.image), x: 20, y: 60)
        #expect(edgeOn.r > edgeOff.r + 0.25)

        // Explicit small cap scales down output pixels while preserving aspect ratio.
        let capped = try #require(ScreenshotBeautifierRenderer.render(
            image: transparentSource,
            pointSize: CGSize(width: 120, height: 80),
            style: style,
            maxDimension: 90,
            maxPixels: 100_000
        ))
        #expect(max(capped.image.width, capped.image.height) <= 90)
    }

    @Test
    func rendererHandlesNonRGBAndPreservesRGBColorSpaces() throws {
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .gradient(.sunset),
            padding: 16
        )

        // Indexed palette PNG -> falls back to RGB (sRGB).
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAMAAACeL25MAAAABlBMVEX///8AAP94wDzzAAAADklEQVR4nGNgYARCVAIAAGAACZs7M4MAAAAASUVORK5CYII="
        let indexedData = try #require(Data(base64Encoded: base64))
        let indexedSource = try #require(CGImageSourceCreateWithData(indexedData as CFData, nil))
        let indexed = try #require(CGImageSourceCreateImageAtIndex(indexedSource, 0, nil))
        let indexedOut = try #require(ScreenshotBeautifierRenderer.render(
            image: indexed, pointSize: CGSize(width: 4, height: 4), style: style
        ))
        #expect(indexedOut.image.colorSpace?.model == .rgb)

        // CMYK -> falls back to RGB (sRGB).
        let cmykBytes = Data(repeating: 0, count: 4 * 4 * 4)
        let cmykProvider = try #require(CGDataProvider(data: cmykBytes as CFData))
        let cmyk = try #require(CGImage(
            width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceCMYK(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: cmykProvider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        let cmykOut = try #require(ScreenshotBeautifierRenderer.render(
            image: cmyk, pointSize: CGSize(width: 4, height: 4), style: style
        ))
        #expect(cmykOut.image.colorSpace?.model == .rgb)

        // Monochrome/grayscale -> falls back to RGB (sRGB) and keeps colored backdrop pixels.
        let grayBytes = Data(repeating: 0xFF, count: 16 * 16)
        let grayProvider = try #require(CGDataProvider(data: grayBytes as CFData))
        let gray = try #require(CGImage(
            width: 16, height: 16, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 16,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
            provider: grayProvider,
            decode: nil, shouldInterpolate: false, intent: .defaultIntent
        ))
        let grayOut = try #require(ScreenshotBeautifierRenderer.render(
            image: gray, pointSize: CGSize(width: 16, height: 16), style: style
        ))
        #expect(grayOut.image.colorSpace?.model == .rgb)
        let grayCorner = try rgb(NSBitmapImageRep(cgImage: grayOut.image), x: 2, y: 2)
        #expect(grayCorner.r > grayCorner.b + 0.2)

        // Display P3 and sRGB stay preserved.
        for name in [CGColorSpace.sRGB, CGColorSpace.displayP3] {
            let space = try #require(CGColorSpace(name: name))
            let bytes = Data(repeating: 0xFF, count: 4 * 4 * 4)
            let rgbProvider = try #require(CGDataProvider(data: bytes as CFData))
            let rgbImage = try #require(CGImage(
                width: 4, height: 4, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: 16,
                space: space,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: rgbProvider,
                decode: nil, shouldInterpolate: false, intent: .defaultIntent
            ))
            let rgbOut = try #require(ScreenshotBeautifierRenderer.render(
                image: rgbImage, pointSize: CGSize(width: 4, height: 4), style: style
            ))
            #expect(rgbOut.image.colorSpace?.name == name)
        }
    }

    @Test
    func customBackdropRejectsSymlinksNonFilesOversizedAndInvalidDataAndFallsBackSafely() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-beautifier-backdrop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let greenImage = try solidCGImage(width: 24, height: 24, r: 0.1, g: 0.85, b: 0.2, a: 1)
        let validURL = dir.appendingPathComponent("valid.png")
        try writePNG(greenImage, to: validURL)

        let symlinkURL = dir.appendingPathComponent("link.png")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: validURL)

        let corruptURL = dir.appendingPathComponent("corrupt.png")
        try Data("not an image".utf8).write(to: corruptURL)

        let emptyURL = dir.appendingPathComponent("empty.png")
        try Data().write(to: emptyURL)

        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: "") == .failure(.invalidPath))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: "relative/path.png") == .failure(.invalidPath))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: dir.path) == .failure(.notRegularFile))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: symlinkURL.path) == .failure(.symlinkRejected))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: validURL.path, maxBytes: 10) == .failure(.fileTooLarge))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: emptyURL.path) == .failure(.invalidImage))
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: corruptURL.path) == .failure(.invalidImage))

        guard case .success(let loaded) = ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: validURL.path) else {
            Issue.record("Expected valid PNG backdrop to load")
            return
        }
        #expect(loaded.width == 24 && loaded.height == 24)

        let source = try solidCGImage(width: 40, height: 30, r: 1, g: 1, b: 1, a: 1)
        let validRendered = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 40, height: 30),
            style: ScreenshotBeautifierStyle(isEnabled: true, backdrop: .image(path: validURL.path), padding: 20)
        ))
        let validCorner = try rgb(NSBitmapImageRep(cgImage: validRendered.image), x: 2, y: 2)
        #expect(validCorner.g > validCorner.r + 0.4)

        // Symlink and corrupt paths fall back cleanly to the default aurora gradient.
        let expectedFallback = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 40, height: 30),
            style: ScreenshotBeautifierStyle(isEnabled: true, backdrop: .gradient(.aurora), padding: 20)
        ))
        for badPath in [symlinkURL.path, corruptURL.path] {
            let fallback = try #require(ScreenshotBeautifierRenderer.render(
                image: source,
                pointSize: CGSize(width: 40, height: 30),
                style: ScreenshotBeautifierStyle(isEnabled: true, backdrop: .image(path: badPath), padding: 20)
            ))
            let a = try rgb(NSBitmapImageRep(cgImage: fallback.image), x: 2, y: 2)
            let b = try rgb(NSBitmapImageRep(cgImage: expectedFallback.image), x: 2, y: 2)
            #expect(abs(a.r - b.r) < 0.01 && abs(a.g - b.g) < 0.01 && abs(a.b - b.b) < 0.01)
        }
    }

    @Test
    func legacyMetadataAndEditableStashDecodeCleanlyAndRoundTripBeautifierStyle() throws {
        // 1. Legacy ShelfScreenshotMetadata JSON without beautifierStyle.
        let legacyJSON = """
        {
          "source": { "capturedAt": 0 },
          "isLongScreenshot": false,
          "initialCaptureRect": [[0, 0], [100, 80]],
          "captureRect": [[0, 0], [100, 80]],
          "pixelWidth": 100,
          "pixelHeight": 80
        }
        """
        let decodedLegacy = try JSONDecoder().decode(ShelfScreenshotMetadata.self, from: Data(legacyJSON.utf8))
        #expect(decodedLegacy.beautifierStyle == nil)

        // 2. Round-trip through ShelfScreenshotDatabase SQLite storage.
        let dbDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-beautifier-db-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dbDir) }
        let db = ShelfScreenshotDatabase(directory: dbDir)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .gradient(.ocean),
            padding: 64,
            cornerRadius: 18,
            shadowIntensity: 0.7,
            showsWindowChrome: true,
            windowChromeStyle: .dark,
            aspectRatio: .ratio16x9,
            insetBorder: false
        )
        let id = UUID()
        let png = try pngData(solidCGImage(width: 20, height: 10, r: 0.5, g: 0.5, b: 0.5, a: 1))
        var metadata = decodedLegacy
        metadata.beautifierStyle = style
        try db.insert(ShelfScreenshotRecord(id: id, addedAt: Date(timeIntervalSince1970: 10), shelfOrder: 0, metadata: metadata, png: png))
        let loaded = try db.record(id: id)
        #expect(loaded.metadata.beautifierStyle == style)

        // 3. Legacy EditableState plist missing beautifierStyle decodes as disabled default.
        struct LegacyEditableState: Codable {
            let sourcePNG: Data
            let sdrPNG: Data?
            let imageSize: CGSize
            let annotations: [ScreenshotAnnotation]
            let nextNumber: Int
            let hasExtractedImage: Bool
            let cornerRadius: CGFloat
            let preservesHDR: Bool
        }
        let legacyEncoder = PropertyListEncoder()
        legacyEncoder.outputFormat = .binary
        let legacyEditData = try legacyEncoder.encode(LegacyEditableState(
            sourcePNG: png,
            sdrPNG: nil,
            imageSize: CGSize(width: 20, height: 10),
            annotations: [],
            nextNumber: 1,
            hasExtractedImage: false,
            cornerRadius: 0,
            preservesHDR: false
        ))
        let legacyModel = try ScreenshotEditorModel(editData: legacyEditData, isLongScreenshot: false)
        #expect(legacyModel.beautifierStyle == .default)
        #expect(!legacyModel.beautifierStyle.isEnabled)
        #expect(legacyModel.renderedImage().size == CGSize(width: 20, height: 10))

        // 4. Current editable stash round-trips beautifierStyle and renders beautified export.
        legacyModel.setBeautifierStyle(style)
        let roundTrippedData = try legacyModel.editableStashData()
        let restoredModel = try ScreenshotEditorModel(editData: roundTrippedData, isLongScreenshot: false)
        #expect(restoredModel.beautifierStyle == style)
        let exportedPNG = try #require(restoredModel.pngData(requireCompleteRendering: true))
        let exportedRep = try #require(NSBitmapImageRep(data: exportedPNG))
        let expectedLayout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 20, height: 10), pixelWidth: 20, pixelHeight: 10, style: style
        ))
        #expect(exportedRep.pixelsWide == expectedLayout.outputPixelWidth)
        #expect(exportedRep.pixelsHigh == expectedLayout.outputPixelHeight)
    }

    @Test
    func undoRedoGroupsContinuousAdjustmentsAndRestoresDisabledDefault() throws {
        let source = NSImage(cgImage: try solidCGImage(width: 100, height: 60, r: 0.2, g: 0.3, b: 0.4, a: 1),
                             size: CGSize(width: 100, height: 60))
        let model = ScreenshotEditorModel(image: source)
        #expect(!model.beautifierStyle.isEnabled)
        #expect(!model.canUndo)

        // Idle adjustment does not pollute undo history.
        model.beginBeautifierAdjustment()
        model.setBeautifierStyle(.default)
        model.endBeautifierAdjustment()
        #expect(!model.canUndo)

        // Continuous drag groups into one undo step.
        model.beginBeautifierAdjustment()
        model.setBeautifierStyle(ScreenshotBeautifierStyle(isEnabled: true, padding: 20))
        model.setBeautifierStyle(ScreenshotBeautifierStyle(isEnabled: true, padding: 40))
        model.setBeautifierStyle(ScreenshotBeautifierStyle(isEnabled: true, padding: 60))
        model.endBeautifierAdjustment()
        #expect(model.beautifierStyle.padding == 60)
        #expect(model.renderedImage().size == CGSize(width: 220, height: 180))

        model.undo()
        #expect(model.beautifierStyle == .default)
        #expect(!model.canUndo)
        #expect(model.canRedo)
        #expect(model.renderedImage().size == CGSize(width: 100, height: 60))

        model.redo()
        #expect(model.beautifierStyle.isEnabled)
        #expect(model.beautifierStyle.padding == 60)

        // Discrete edit adds a separate undo entry.
        var chromeStyle = model.beautifierStyle
        chromeStyle.showsWindowChrome = true
        model.setBeautifierStyle(chromeStyle)
        model.undo()
        #expect(!model.beautifierStyle.showsWindowChrome)
        #expect(model.beautifierStyle.padding == 60)
    }

    @Test
    func previewFrameMapsImageCoordinatesConsistentlyWithRendererLayout() throws {
        let style = ScreenshotBeautifierStyle(isEnabled: true, padding: 50, showsWindowChrome: true, aspectRatio: .ratio16x9)
        let preview = try #require(ScreenshotBeautifierCanvasMath.previewFrame(
            imageSize: CGSize(width: 200, height: 100),
            pixelWidth: 200,
            pixelHeight: 100,
            style: style,
            in: CGRect(x: 0, y: 0, width: 600, height: 400),
            frozenAt: nil,
            zoom: 1,
            offset: .zero
        ))
        let expectedWidth = preview.layout.imageRect.width * preview.frameGeometry.scale
        let expectedHeight = preview.layout.imageRect.height * preview.frameGeometry.scale
        #expect(abs(preview.imageRect.width - expectedWidth) < 0.001)
        #expect(abs(preview.imageRect.height - expectedHeight) < 0.001)
        #expect(preview.cardRect.minY < preview.imageRect.minY)
        #expect(abs(preview.imageGeometry.scale - preview.frameGeometry.scale) < 0.001)
    }

    @Test
    func shadowParametersAndBackdropPreviewRenderVisibleExteriorShadowWithoutDarkeningCard() throws {
        #expect(ScreenshotBeautifierCanvasMath.shadowParameters(
            for: ScreenshotBeautifierStyle(isEnabled: true, shadowIntensity: 0),
            scale: 1
        ) == nil)
        #expect(ScreenshotBeautifierCanvasMath.shadowParameters(
            for: ScreenshotBeautifierStyle(isEnabled: true, shadowIntensity: -0.5),
            scale: 1
        ) == nil)
        let params = try #require(ScreenshotBeautifierCanvasMath.shadowParameters(
            for: ScreenshotBeautifierStyle(isEnabled: true, shadowIntensity: 1.0),
            scale: 0.5
        ))
        #expect(abs(params.colorOpacity - 0.54) < 0.0001)
        #expect(abs(params.radius - 15) < 0.0001)
        #expect(abs(params.offsetY - 12) < 0.0001)

        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .solid(ScreenshotBeautifierRGB(red: 0.9, green: 0.9, blue: 0.9)),
            padding: 40,
            cornerRadius: 12,
            shadowIntensity: 1.0,
            showsWindowChrome: false,
            aspectRatio: .auto,
            insetBorder: false
        )
        let preview = try #require(ScreenshotBeautifierCanvasMath.previewFrame(
            imageSize: CGSize(width: 120, height: 80),
            pixelWidth: 120,
            pixelHeight: 80,
            style: style,
            in: CGRect(x: 0, y: 0, width: 200, height: 160),
            frozenAt: nil,
            zoom: 1,
            offset: .zero
        ))
        let renderer = ImageRenderer(
            content: ScreenshotBeautifierBackdropPreview(preview: preview, style: style, backdropImage: nil)
                .frame(width: 200, height: 160, alignment: .topLeading)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let corner = try rgb(bitmap, x: 2, y: 2)
        let beneathCard = try rgb(bitmap, x: 100, y: 132)
        let cardCenter = try rgb(bitmap, x: 100, y: 80)
        #expect(corner.r > 0.85)
        #expect(beneathCard.r < corner.r - 0.15, "Preview shadow must cast visibly instead of fading out")
        #expect(abs(cardCenter.r - corner.r) < 0.05, "Card interior must remain clear for translucent screenshots")
    }

    @Test
    func windowChromeWithRoundedScreenshotCornersExportsWithoutTopSeamHoles() throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 120, height: 80, r: 0.0, g: 0.3, b: 1.0, a: 1.0),
            size: CGSize(width: 120, height: 80)
        )
        let model = ScreenshotEditorModel(image: source)
        model.setCornerRadius(24)

        let roundedChrome = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .solid(ScreenshotBeautifierRGB(red: 1, green: 0, blue: 0)),
            padding: 30,
            cornerRadius: 12,
            shadowIntensity: 0,
            showsWindowChrome: true,
            windowChromeStyle: .light,
            aspectRatio: .auto,
            insetBorder: false
        )
        model.setBeautifierStyle(roundedChrome)
        let roundedData = try #require(model.pngData(requireCompleteRendering: true))
        let roundedBitmap = try #require(NSBitmapImageRep(data: roundedData))
        // Outer card corner shows the red backdrop because the outer card is rounded.
        let outerCorner = try rgb(roundedBitmap, x: 30, y: 30)
        #expect(outerCorner.r > 0.8 && outerCorner.b < 0.2)
        // Screenshot top corners directly under the 28pt chrome bar stay solid blue with no seam holes.
        let underChromeLeft = try rgb(roundedBitmap, x: 30, y: 58)
        let underChromeRight = try rgb(roundedBitmap, x: 149, y: 58)
        #expect(underChromeLeft.b > 0.8 && underChromeLeft.r < 0.2)
        #expect(underChromeRight.b > 0.8 && underChromeRight.r < 0.2)

        var squareChrome = roundedChrome
        squareChrome.cornerRadius = 0
        model.setBeautifierStyle(squareChrome)
        let squareData = try #require(model.pngData(requireCompleteRendering: true))
        let squareBitmap = try #require(NSBitmapImageRep(data: squareData))
        let bottomLeft = try rgb(squareBitmap, x: 30, y: 137)
        let topRightUnderChrome = try rgb(squareBitmap, x: 149, y: 58)
        #expect(bottomLeft.b > 0.8 && bottomLeft.r < 0.2)
        #expect(topRightUnderChrome.b > 0.8 && topRightUnderChrome.r < 0.2)
    }

    @Test
    func smartExtractionUndoPreservesBeautifierStyle() async throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 80, height: 60, r: 0.2, g: 0.6, b: 0.8, a: 1),
            size: CGSize(width: 80, height: 60)
        )
        let model = ScreenshotEditorModel(image: source)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            backdrop: .gradient(.sunset),
            padding: 32,
            showsWindowChrome: true
        )
        model.setBeautifierStyle(style)

        let task = model.selectExtractionMode(.foreground) { image, _ in image }
        await task?.value
        #expect(model.hasExtractedImage)
        #expect(model.beautifierStyle == style)

        model.undo()
        #expect(!model.hasExtractedImage)
        #expect(model.beautifierStyle == style)
    }

    @Test
    func backdropLimitIs64MiBAndHandlesMADesktopPlistsAndWallpaperFallback() throws {
        #expect(ScreenshotBeautifierRenderer.maxBackdropFileBytes == 64 * 1024 * 1024)
        #expect(ScreenshotBeautifierRenderer.maxBackdropFileBytes > 26_284_797)

        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-beautifier-madesktop-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let assetURL = dir.appendingPathComponent("asset.png")
        try writePNG(solidCGImage(width: 16, height: 12, r: 0.2, g: 0.7, b: 0.9, a: 1), to: assetURL)

        let symlinkURL = dir.appendingPathComponent("asset-link.png")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: assetURL)

        func writePlist(_ dict: [String: Any], named name: String) throws -> URL {
            let url = dir.appendingPathComponent(name)
            let data = try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
            try data.write(to: url, options: .atomic)
            return url
        }

        let validMA = try writePlist(["thumbnailPath": assetURL.path], named: "valid.madesktop")
        guard case .success(let loaded) = ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: validMA.path) else {
            Issue.record("Expected valid .madesktop thumbnailPath to load")
            return
        }
        #expect(loaded.width == 16 && loaded.height == 12)

        let symlinkTargetMA = try writePlist(["thumbnailPath": symlinkURL.path], named: "symlink-target.madesktop")
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: symlinkTargetMA.path) == .failure(.symlinkRejected))

        let missingKeyMA = try writePlist(["mobileAssetID": "Aerial"], named: "missing-key.madesktop")
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: missingKeyMA.path) == .failure(.unsupportedDynamicWallpaper))

        let relativeMA = try writePlist(["thumbnailPath": "relative.png"], named: "relative.madesktop")
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: relativeMA.path) == .failure(.unsupportedDynamicWallpaper))

        let nestedMA = try writePlist(["thumbnailPath": validMA.path], named: "nested.madesktop")
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: nestedMA.path) == .failure(.unsupportedDynamicWallpaper))

        let missingAssetMA = try writePlist(["thumbnailPath": dir.appendingPathComponent("absent.png").path], named: "absent.madesktop")
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: missingAssetMA.path) == .failure(.unsupportedDynamicWallpaper))

        let maDir = dir.appendingPathComponent("folder.madesktop", isDirectory: true)
        try FileManager.default.createDirectory(at: maDir, withIntermediateDirectories: true)
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: maDir.path) == .failure(.unsupportedDynamicWallpaper))

        let maSymlink = dir.appendingPathComponent("link.madesktop")
        try FileManager.default.createSymbolicLink(at: maSymlink, withDestinationURL: validMA)
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: maSymlink.path) == .failure(.symlinkRejected))

        let oversizedMA = dir.appendingPathComponent("huge.madesktop")
        try Data(repeating: 0x20, count: Int(ScreenshotBeautifierRenderer.maxMADesktopPlistBytes) + 1).write(to: oversizedMA)
        #expect(ScreenshotBeautifierRenderer.validateAndLoadBackdrop(at: oversizedMA.path) == .failure(.fileTooLarge))

        let preferredScreen = NSScreen.screens.first
        let expectedURL = URL(fileURLWithPath: "/tmp/preferred.png")
        let fallbackURL = URL(fileURLWithPath: "/tmp/fallback.png")
        var queried: [ObjectIdentifier] = []
        let resolvedPreferred = ScreenshotBeautifierCanvasMath.desktopWallpaperURL(
            for: preferredScreen,
            fallbackScreen: nil,
            lookup: {
                queried.append(ObjectIdentifier($0))
                return expectedURL
            }
        )
        #expect(resolvedPreferred == expectedURL)
        #expect(queried == (preferredScreen.map { [ObjectIdentifier($0)] } ?? []))

        let resolvedFallback = ScreenshotBeautifierCanvasMath.desktopWallpaperURL(
            for: nil,
            fallbackScreen: preferredScreen,
            lookup: { _ in fallbackURL }
        )
        #expect(resolvedFallback == (preferredScreen == nil ? nil : fallbackURL))
    }

    @Test
    func debouncedAdjustmentGroupsColorPickerAndCancelsStaleBackdropLoads() async throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 80, height: 60, r: 0.4, g: 0.4, b: 0.4, a: 1),
            size: CGSize(width: 80, height: 60)
        )
        let model = ScreenshotEditorModel(image: source)
        final class SleepGateQueue: @unchecked Sendable {
            private let lock = NSLock()
            private var continuations: [CheckedContinuation<Void, Error>] = []

            func append(_ continuation: CheckedContinuation<Void, Error>) {
                lock.withLock { continuations.append(continuation) }
            }

            func waitForCount(_ count: Int) async {
                while !lock.withLock({ continuations.count >= count }) {
                    await Task.yield()
                }
            }

            func resume(at index: Int, throwing error: Error? = nil) {
                let continuation = lock.withLock { continuations[index] }
                if let error {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume()
                }
            }
        }

        let gates = SleepGateQueue()
        let fakeSleep: @Sendable (Duration) async throws -> Void = { _ in
            try await withCheckedThrowingContinuation { continuation in
                gates.append(continuation)
            }
        }

        let red = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 1, green: 0, blue: 0)))
        let green = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 0, green: 1, blue: 0)))
        let blue = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 0, green: 0, blue: 1)))
        let yellow = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotBeautifierRGB(red: 1, green: 1, blue: 0)))

        model.setBeautifierStyleDebounced(red, sleep: fakeSleep)
        await gates.waitForCount(1)
        model.setBeautifierStyleDebounced(green, sleep: fakeSleep)
        await gates.waitForCount(2)
        model.setBeautifierStyleDebounced(blue, sleep: fakeSleep)
        await gates.waitForCount(3)

        gates.resume(at: 0, throwing: CancellationError())
        gates.resume(at: 1, throwing: CancellationError())
        await Task.yield()

        // While debounce has not elapsed, all 3 ticks remain in one undo group.
        model.undo()
        #expect(model.beautifierStyle == .default)
        model.redo()
        #expect(model.beautifierStyle == blue)

        // Start a new debounced drag and let its sleep finish so the next discrete edit gets its own undo entry.
        model.setBeautifierStyleDebounced(green, sleep: fakeSleep)
        await gates.waitForCount(4)
        gates.resume(at: 2)
        gates.resume(at: 3)
        for _ in 0..<10 { await Task.yield() }
        model.setBeautifierStyle(yellow)
        model.undo()
        #expect(model.beautifierStyle == green)

        // Verify generation cancellation drops a stale backdrop decode that completes after a newer selection.
        let gateA = DispatchSemaphore(value: 0)
        let gateB = DispatchSemaphore(value: 0)
        let enteredA = DispatchSemaphore(value: 0)
        let imgA = try solidCGImage(width: 10, height: 10, r: 1, g: 0, b: 0, a: 1)
        let imgB = try solidCGImage(width: 10, height: 10, r: 0, g: 1, b: 0, a: 1)
        model.beautifierBackdropLoader = { path in
            if path.hasSuffix("a.png") {
                enteredA.signal()
                gateA.wait()
                return .success(imgA)
            }
            if path.hasSuffix("b.png") {
                gateB.wait()
                return .success(imgB)
            }
            return .failure(.unsupportedDynamicWallpaper)
        }
        let taskA = model.applyBeautifierBackdrop(at: "/tmp/a.png", failureKey: "无法读取桌面壁纸")
        // Ensure A is actively blocked off the main actor before starting B.
        await withCheckedContinuation { continuation in
            DispatchQueue.global().async {
                enteredA.wait()
                continuation.resume()
            }
        }
        let taskB = model.applyBeautifierBackdrop(at: "/tmp/b.png", failureKey: "无法读取桌面壁纸")
        gateB.signal()
        await taskB.value
        #expect(model.beautifierStyle.backdrop == .image(path: "/tmp/b.png"))

        gateA.signal()
        await taskA.value
        #expect(model.beautifierStyle.backdrop == .image(path: "/tmp/b.png"))
        let loadedRep = NSBitmapImageRep(cgImage: try #require(model.beautifierBackdropImage?.cgImage(forProposedRect: nil, context: nil, hints: nil)))
        let loadedPixel = try rgb(loadedRep, x: 5, y: 5)
        #expect(loadedPixel.g > 0.9 && loadedPixel.r < 0.1)

        // Verify dynamic wallpaper error sets the specific localized status message without clobbering the current backdrop.
        let taskDynamic = model.applyBeautifierBackdrop(at: "/tmp/aerial.madesktop", failureKey: "无法读取桌面壁纸")
        await taskDynamic.value
        #expect(model.statusMessage == AppLocalization.text("动态或航拍壁纸暂不支持直接读取，请选择静态图片"))
        #expect(model.beautifierStyle.backdrop == .image(path: "/tmp/b.png"))
    }

    @Test
    func cachedImageCGImageUpdatesWhenImageChanges() throws {
        let first = NSImage(
            cgImage: try solidCGImage(width: 100, height: 60, r: 0.2, g: 0.3, b: 0.4, a: 1),
            size: CGSize(width: 100, height: 60)
        )
        let model = ScreenshotEditorModel(image: first)
        #expect(model.imagePixelSize == (100, 60))
        #expect(model.cachedImageCGImage?.width == 100)

        let second = NSImage(
            cgImage: try solidCGImage(width: 200, height: 120, r: 0.8, g: 0.2, b: 0.1, a: 1),
            size: CGSize(width: 100, height: 60)
        )
        model.image = second
        #expect(model.imagePixelSize == (200, 120))
        #expect(model.cachedImageCGImage?.width == 200)
    }

    private func solidCGImage(width: Int, height: Int, r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) throws -> CGImage {
        let context = try #require(CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ))
        context.setFillColor(red: r, green: g, blue: b, alpha: a)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return try #require(context.makeImage())
    }

    private func writePNG(_ image: CGImage, to url: URL) throws {
        try pngData(image).write(to: url, options: .atomic)
    }

    private func pngData(_ image: CGImage) throws -> Data {
        let data = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        #expect(CGImageDestinationFinalize(destination))
        return data as Data
    }

    private func rgb(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
    }
}
