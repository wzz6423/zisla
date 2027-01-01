import AppKit
import CoreGraphics
import Foundation
import ImageIO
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
            deviceModel: .iMac,
            finish: .midnight,
            backdrop: .solid(ScreenshotRGB(red: -1, green: 2.5, blue: .nan)),
            padding: 999,
            shadowIntensity: .infinity
        )
        let clean = dirty.sanitized()
        #expect(clean.padding == ScreenshotBeautifierStyle.paddingRange.upperBound)
        #expect(clean.shadowIntensity == ScreenshotBeautifierStyle.default.shadowIntensity)
        #expect(clean.backdrop == .solid(ScreenshotRGB(red: 0, green: 1, blue: 0)))
        #expect(clean.deviceModel == .iMac)
        #expect(clean.finish == .midnight)

        var negative = dirty
        negative.padding = -12
        negative.shadowIntensity = -0.5
        let clampedNegative = negative.sanitized()
        #expect(clampedNegative.padding == 0)
        #expect(clampedNegative.shadowIntensity == 0)
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func geometryInvariantsHoldAcrossAllDeviceModelsAndAspectRatios(device: ScreenshotMacDeviceModel) throws {
        #expect(NSImage(systemSymbolName: device.symbolName, accessibilityDescription: nil) != nil)

        let sizes: [(name: String, size: CGSize, expectsEdgeToEdge: Bool)] = [
            ("16:10", CGSize(width: 1_600, height: 1_000), true),
            ("16:9", CGSize(width: 1_600, height: 900), true),
            ("1:1", CGSize(width: 600, height: 600), false),
            ("ultraWide", CGSize(width: 2_400, height: 600), false),
            ("ultraTall", CGSize(width: 500, height: 1_600), false),
        ]

        let style = ScreenshotBeautifierStyle(isEnabled: true, deviceModel: device, padding: 48)
        for sample in sizes {
            let layout = try #require(ScreenshotBeautifierRenderer.layout(
                imageSize: sample.size,
                pixelWidth: Int(sample.size.width),
                pixelHeight: Int(sample.size.height),
                style: style
            ), "\(device.rawValue) \(sample.name)")

            let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize)
            #expect(rectContains(layout.screenViewportRect, layout.screenContentRect))
            #expect(rectContains(layout.lidRect, layout.screenViewportRect))
            #expect(rectContains(layout.deviceBounds, layout.lidRect))
            #expect(rectContains(canvasBounds, layout.deviceBounds))

            let viewportRatio = layout.screenViewportRect.width / layout.screenViewportRect.height
            #expect(viewportRatio >= device.screenAspectRange.lowerBound - 0.001)
            #expect(viewportRatio <= device.screenAspectRange.upperBound + 0.001)

            // Screenshot preserves its exact aspect ratio without distortion.
            #expect(abs(layout.screenContentRect.width - sample.size.width) < 0.001)
            #expect(abs(layout.screenContentRect.height - sample.size.height) < 0.001)
            #expect(abs(layout.screenContentRect.midX - layout.screenViewportRect.midX) < 0.001)
            #expect(abs(layout.screenContentRect.midY - layout.screenViewportRect.midY) < 0.001)

            if sample.expectsEdgeToEdge {
                #expect(abs(layout.screenContentRect.width - layout.screenViewportRect.width) < 0.001)
                #expect(abs(layout.screenContentRect.height - layout.screenViewportRect.height) < 0.001)
            } else {
                let letterboxed = layout.screenContentRect.width < layout.screenViewportRect.width - 0.5
                    || layout.screenContentRect.height < layout.screenViewportRect.height - 0.5
                #expect(letterboxed, "Expected letterbox/pillarbox for \(device.rawValue) \(sample.name)")
            }

            switch device {
            case .macBookPro:
                let notch = try #require(layout.notchRect)
                let base = try #require(layout.baseRect)
                #expect(rectContains(layout.screenViewportRect, notch))
                #expect(rectContains(layout.deviceBounds, base))
                #expect(layout.chinRect == nil && layout.standRect == nil && layout.footRect == nil)
            case .macBookAir:
                let base = try #require(layout.baseRect)
                #expect(layout.notchRect == nil)
                #expect(rectContains(layout.deviceBounds, base))
                #expect(layout.chinRect == nil && layout.standRect == nil && layout.footRect == nil)
            case .iMac:
                let chin = try #require(layout.chinRect)
                let stand = try #require(layout.standRect)
                let foot = try #require(layout.footRect)
                #expect(layout.notchRect == nil && layout.baseRect == nil)
                #expect(rectContains(layout.lidRect, chin))
                #expect(rectContains(layout.deviceBounds, stand))
                #expect(rectContains(layout.deviceBounds, foot))
            case .studioDisplay:
                let stand = try #require(layout.standRect)
                let foot = try #require(layout.footRect)
                #expect(layout.notchRect == nil && layout.baseRect == nil && layout.chinRect == nil)
                #expect(rectContains(layout.deviceBounds, stand))
                #expect(rectContains(layout.deviceBounds, foot))
            }

            // SwiftUI top-left rect maps consistently from CoreGraphics bottom-left rect.
            let swiftUI = layout.swiftUIImageRect
            #expect(abs(swiftUI.minX - layout.screenContentRect.minX) < 0.001)
            #expect(abs(swiftUI.minY - (layout.canvasSize.height - layout.screenContentRect.maxY)) < 0.001)
            #expect(swiftUI.size == layout.screenContentRect.size)
        }
    }

    @Test
    func layoutRejectsInvalidDimensionsAndCapsHugeOutputs() throws {
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: .zero, pixelWidth: 100, pixelHeight: 100, style: .default
        ) == nil)
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: CGFloat.nan, height: 100), pixelWidth: 100, pixelHeight: 100, style: .default
        ) == nil)
        #expect(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 100, height: 100), pixelWidth: 0, pixelHeight: 100, style: .default
        ) == nil)

        let tall = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 720, height: 10_000),
            pixelWidth: 1_440,
            pixelHeight: 20_000,
            style: ScreenshotBeautifierStyle(isEnabled: true, padding: 48)
        ))
        #expect(tall.outputPixelWidth <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(tall.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(tall.outputPixelWidth * tall.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputPixels)
        let expectedRatio = tall.canvasSize.width / tall.canvasSize.height
        let actualRatio = CGFloat(tall.outputPixelWidth) / CGFloat(tall.outputPixelHeight)
        #expect(abs(actualRatio - expectedRatio) < 0.01)

        let hugeSquare = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 6_000, height: 6_000),
            pixelWidth: 6_000,
            pixelHeight: 6_000,
            style: ScreenshotBeautifierStyle(isEnabled: true, padding: 160)
        ))
        #expect(hugeSquare.outputPixelWidth * hugeSquare.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputPixels)
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func rendererDrawsChassisAndTransparentCornersForEveryDeviceModel(device: ScreenshotMacDeviceModel) throws {
        let source = try solidCGImage(width: 640, height: 400, r: 0.08, g: 0.42, b: 0.96, a: 1)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: device,
            finish: .spaceBlack,
            backdrop: .transparent,
            padding: 48,
            shadowIntensity: 0.65
        )
        let output = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 640, height: 400),
            style: style
        ))
        let layout = output.layout
        let bitmap = NSBitmapImageRep(cgImage: output.image)
        let w = output.image.width
        let h = output.image.height

        // All four outer canvas corners remain fully transparent.
        for (x, y) in [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)] {
            let corner = try rgb(bitmap, x: x, y: y)
            #expect(corner.a == 0, "Expected alpha == 0 at (\(x), \(y)) for \(device.rawValue), got \(corner.a)")
        }

        // Screenshot center shows the blue image inside the display glass.
        let centerX = Int(layout.screenContentRect.midX.rounded())
        let centerY = Int((layout.canvasSize.height - layout.screenContentRect.midY).rounded())
        let center = try rgb(bitmap, x: centerX, y: centerY)
        #expect(center.a > 0.99 && center.b > 0.8 && center.r < 0.25)

        // Lower hardware assembly (base deck on MacBook; stand/foot on iMac & Studio Display) is opaque.
        let lowerRect = try #require(layout.baseRect ?? layout.footRect)
        let lowerX = Int(lowerRect.midX.rounded())
        let lowerY = Int((layout.canvasSize.height - lowerRect.midY).rounded())
        let lower = try rgb(bitmap, x: lowerX, y: lowerY)
        #expect(lower.a > 0.95, "Expected opaque hardware at lower assembly for \(device.rawValue)")

        // MacBook Pro notch sits dark at top-center of the screen viewport over the blue screenshot.
        if let notch = layout.notchRect {
            // Probe the notch wing rather than the center camera lens so disabling notch rendering fails.
            let notchX = Int((notch.minX + notch.width * 0.20).rounded())
            let notchY = Int((layout.canvasSize.height - (notch.minY + notch.height * 0.5)).rounded())
            let notchPixel = try rgb(bitmap, x: notchX, y: notchY)
            #expect(notchPixel.a > 0.95 && notchPixel.b < 0.35, "Expected dark camera notch on MacBook Pro")

            let besideNotchX = Int((notch.minX - 18).rounded())
            let besideNotch = try rgb(bitmap, x: besideNotchX, y: notchY)
            #expect(besideNotch.b > 0.8, "Expected blue screenshot content beside the notch")
        }

        // iMac signature light bezel sits bright directly above the screen viewport.
        if device == .iMac {
            let topBezelY = Int((layout.canvasSize.height - (layout.screenViewportRect.maxY + 6)).rounded())
            let topBezel = try rgb(bitmap, x: centerX - 120, y: topBezelY)
            #expect(topBezel.r > 0.85 && topBezel.g > 0.85 && topBezel.b > 0.88)
        }
    }

    @Test
    func rendererHandlesSolidGradientLetterboxAndExplicitCap() throws {
        let source = try solidCGImage(width: 400, height: 250, r: 0.9, g: 0.2, b: 0.2, a: 1)

        // Solid backdrop fills outer corners cleanly.
        let solidStyle = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookAir,
            backdrop: .solid(ScreenshotRGB(red: 0.1, green: 0.75, blue: 0.3)),
            padding: 40
        )
        let solidOut = try #require(ScreenshotBeautifierRenderer.render(
            image: source, pointSize: CGSize(width: 400, height: 250), style: solidStyle
        ))
        let solidCorner = try rgb(NSBitmapImageRep(cgImage: solidOut.image), x: 2, y: 2)
        #expect(solidCorner.a > 0.99 && solidCorner.g > 0.65 && solidCorner.r < 0.2)

        // Gradient backdrop fills outer corners cleanly.
        let gradientStyle = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .studioDisplay,
            backdrop: .gradient(.aurora),
            padding: 40
        )
        let gradientOut = try #require(ScreenshotBeautifierRenderer.render(
            image: source, pointSize: CGSize(width: 400, height: 250), style: gradientStyle
        ))
        let gradientCorner = try rgb(NSBitmapImageRep(cgImage: gradientOut.image), x: 2, y: 2)
        #expect(gradientCorner.a > 0.99 && gradientCorner.b > 0.7)

        // Ultra-tall screenshot sits centered on #111216 dark display surface inside the Mac viewport.
        let tallSource = try solidCGImage(width: 120, height: 480, r: 0.1, g: 0.9, b: 0.2, a: 1)
        let tallOut = try #require(ScreenshotBeautifierRenderer.render(
            image: tallSource,
            pointSize: CGSize(width: 120, height: 480),
            style: ScreenshotBeautifierStyle(isEnabled: true, deviceModel: .macBookAir, backdrop: .transparent, padding: 24)
        ))
        let tallBitmap = NSBitmapImageRep(cgImage: tallOut.image)
        let pillarX = Int((tallOut.layout.screenViewportRect.minX + 12).rounded())
        let pillarY = Int((tallOut.layout.canvasSize.height - tallOut.layout.screenViewportRect.midY).rounded())
        let pillar = try rgb(tallBitmap, x: pillarX, y: pillarY)
        #expect(pillar.a > 0.99 && abs(pillar.r - 0.067) < 0.04 && abs(pillar.g - 0.071) < 0.04 && abs(pillar.b - 0.086) < 0.04)

        // Explicit small cap scales down output pixels.
        let capped = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: solidStyle,
            maxDimension: 180,
            maxPixels: 100_000
        ))
        #expect(max(capped.image.width, capped.image.height) <= 180)

        // Padding 0 with maximum shadow still keeps outer transparent corners clear.
        let zeroPad = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: ScreenshotBeautifierStyle(
                isEnabled: true,
                deviceModel: .macBookPro,
                backdrop: .transparent,
                padding: 0,
                shadowIntensity: 1.0
            )
        ))
        #expect((try rgb(NSBitmapImageRep(cgImage: zeroPad.image), x: 1, y: 1)).a == 0)

        // Non-zero shadow darkens pixels beneath the Mac base compared to shadowIntensity == 0.
        let shadowOn = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: ScreenshotBeautifierStyle(
                isEnabled: true,
                deviceModel: .macBookPro,
                backdrop: .solid(ScreenshotRGB(red: 0.95, green: 0.95, blue: 0.95)),
                padding: 48,
                shadowIntensity: 1.0
            )
        ))
        let shadowOff = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: ScreenshotBeautifierStyle(
                isEnabled: true,
                deviceModel: .macBookPro,
                backdrop: .solid(ScreenshotRGB(red: 0.95, green: 0.95, blue: 0.95)),
                padding: 48,
                shadowIntensity: 0
            )
        ))
        let probeX = Int(shadowOn.layout.deviceBounds.midX.rounded())
        let probeY = Int((shadowOn.layout.canvasSize.height - (shadowOn.layout.deviceBounds.minY - 2)).rounded())
        let onLum = try rgb(NSBitmapImageRep(cgImage: shadowOn.image), x: probeX, y: probeY).r
        let offLum = try rgb(NSBitmapImageRep(cgImage: shadowOff.image), x: probeX, y: probeY).r
        #expect(onLum < offLum - 0.1)
    }

    @Test
    func allFourFinishesProduceDistinctChassisColors() throws {
        let source = try solidCGImage(width: 480, height: 300, r: 0.2, g: 0.2, b: 0.2, a: 1)
        var samples: [(finish: ScreenshotMacDeviceFinish, r: CGFloat, g: CGFloat, b: CGFloat)] = []

        for finish in ScreenshotMacDeviceFinish.allCases {
            let output = try #require(ScreenshotBeautifierRenderer.render(
                image: source,
                pointSize: CGSize(width: 480, height: 300),
                style: ScreenshotBeautifierStyle(
                    isEnabled: true,
                    deviceModel: .iMac,
                    finish: finish,
                    backdrop: .transparent,
                    padding: 32,
                    shadowIntensity: 0
                )
            ))
            let chin = try #require(output.layout.chinRect)
            let x = Int(chin.midX.rounded())
            let y = Int((output.layout.canvasSize.height - chin.midY).rounded())
            let pixel = try rgb(NSBitmapImageRep(cgImage: output.image), x: x, y: y)
            #expect(pixel.a > 0.99)
            samples.append((finish, pixel.r, pixel.g, pixel.b))
        }

        for i in 0..<samples.count {
            for j in (i + 1)..<samples.count {
                let a = samples[i]
                let b = samples[j]
                let distance = hypot(a.r - b.r, hypot(a.g - b.g, a.b - b.b))
                #expect(distance > 0.04, "Finishes \(a.finish.rawValue) and \(b.finish.rawValue) look too similar (\(distance))")
            }
        }
    }

    @Test
    func rendererHandlesNonRGBAndPreservesRGBColorSpaces() throws {
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookPro,
            backdrop: .gradient(.sunset),
            padding: 16
        )

        // Indexed palette PNG falls back to RGB (sRGB).
        let base64 = "iVBORw0KGgoAAAANSUhEUgAAAAQAAAAECAMAAACeL25MAAAABlBMVEX///8AAP94wDzzAAAADklEQVR4nGNgYARCVAIAAGAACZs7M4MAAAAASUVORK5CYII="
        let indexedData = try #require(Data(base64Encoded: base64))
        let indexedSource = try #require(CGImageSourceCreateWithData(indexedData as CFData, nil))
        let indexed = try #require(CGImageSourceCreateImageAtIndex(indexedSource, 0, nil))
        let indexedOut = try #require(ScreenshotBeautifierRenderer.render(
            image: indexed, pointSize: CGSize(width: 40, height: 25), style: style
        ))
        #expect(indexedOut.image.colorSpace?.model == .rgb)

        // CMYK falls back to RGB (sRGB).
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
            image: cmyk, pointSize: CGSize(width: 40, height: 25), style: style
        ))
        #expect(cmykOut.image.colorSpace?.model == .rgb)

        // Grayscale falls back to RGB (sRGB) and preserves colored gradient backdrop.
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
            image: gray, pointSize: CGSize(width: 40, height: 25), style: style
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
                image: rgbImage, pointSize: CGSize(width: 40, height: 25), style: style
            ))
            #expect(rgbOut.image.colorSpace?.name == name)
        }
    }

    @Test
    func legacyMetadataAndStyleJSONDecodeGracefullyAndRoundTrip() throws {
        // 1. Legacy ShelfScreenshotMetadata JSON without beautifierStyle.
        let legacyMetadataJSON = """
        {
          "source": { "capturedAt": 0 },
          "isLongScreenshot": false,
          "initialCaptureRect": [[0, 0], [100, 80]],
          "captureRect": [[0, 0], [100, 80]],
          "pixelWidth": 100,
          "pixelHeight": 80
        }
        """
        let decodedLegacyMetadata = try JSONDecoder().decode(ShelfScreenshotMetadata.self, from: Data(legacyMetadataJSON.utf8))
        #expect(decodedLegacyMetadata.beautifierStyle == nil)

        // 2. Legacy beautifier JSON missing deviceModel/finish and carrying removed .image backdrop.
        let oldBeautifierJSON = """
        {
          "isEnabled": true,
          "backdrop": { "image": { "path": "/tmp/legacy-wallpaper.png" } },
          "padding": 64,
          "cornerRadius": 16,
          "shadowIntensity": 0.7,
          "showsWindowChrome": true,
          "windowChromeStyle": "dark",
          "aspectRatio": "16:9",
          "insetBorder": false
        }
        """
        let migrated = try JSONDecoder().decode(ScreenshotBeautifierStyle.self, from: Data(oldBeautifierJSON.utf8))
        #expect(migrated.isEnabled)
        #expect(migrated.deviceModel == .macBookPro)
        #expect(migrated.finish == .spaceBlack)
        #expect(migrated.backdrop == .transparent)
        #expect(migrated.padding == 64)
        #expect(migrated.shadowIntensity == 0.7)

        // 3. Unknown enum strings and unknown backdrop fall back cleanly instead of throwing.
        let unknownEnumJSON = """
        {
          "isEnabled": true,
          "deviceModel": "macProFuture",
          "finish": "roseGoldFuture",
          "backdrop": { "futureKind": {} }
        }
        """
        let fallbackDecoded = try JSONDecoder().decode(ScreenshotBeautifierStyle.self, from: Data(unknownEnumJSON.utf8))
        #expect(fallbackDecoded.deviceModel == .macBookPro)
        #expect(fallbackDecoded.finish == .spaceBlack)
        #expect(fallbackDecoded.backdrop == .transparent)

        // 4. Round-trip through ShelfScreenshotDatabase SQLite storage.
        let dbDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-beautifier-db-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dbDir) }
        let db = ShelfScreenshotDatabase(directory: dbDir)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .studioDisplay,
            finish: .starlight,
            backdrop: .gradient(.ocean),
            padding: 64,
            shadowIntensity: 0.7
        )
        let id = UUID()
        let png = try pngData(solidCGImage(width: 160, height: 100, r: 0.5, g: 0.5, b: 0.5, a: 1))
        var metadata = decodedLegacyMetadata
        metadata.beautifierStyle = style
        try db.insert(ShelfScreenshotRecord(id: id, addedAt: Date(timeIntervalSince1970: 10), shelfOrder: 0, metadata: metadata, png: png))
        let loaded = try db.record(id: id)
        #expect(loaded.metadata.beautifierStyle == style)

        // 5. Legacy EditableState plist missing beautifierStyle decodes as disabled default.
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
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        let legacyEditData = try encoder.encode(LegacyEditableState(
            sourcePNG: png,
            sdrPNG: nil,
            imageSize: CGSize(width: 160, height: 100),
            annotations: [],
            nextNumber: 1,
            hasExtractedImage: false,
            cornerRadius: 0,
            preservesHDR: false
        ))
        let legacyModel = try ScreenshotEditorModel(editData: legacyEditData, isLongScreenshot: false)
        #expect(legacyModel.beautifierStyle == .default)
        #expect(!legacyModel.beautifierStyle.isEnabled)
        #expect(legacyModel.renderedImage().size == CGSize(width: 160, height: 100))

        // 6. Editable stash round-trips new style and exports matching device frame dimensions.
        legacyModel.setBeautifierStyle(style)
        let roundTrippedData = try legacyModel.editableStashData()
        let restoredModel = try ScreenshotEditorModel(editData: roundTrippedData, isLongScreenshot: false)
        #expect(restoredModel.beautifierStyle == style)
        let exportedPNG = try #require(restoredModel.pngData(requireCompleteRendering: true))
        let exportedRep = try #require(NSBitmapImageRep(data: exportedPNG))
        let expectedLayout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 160, height: 100), pixelWidth: 160, pixelHeight: 100, style: style
        ))
        #expect(exportedRep.pixelsWide == expectedLayout.outputPixelWidth)
        #expect(exportedRep.pixelsHigh == expectedLayout.outputPixelHeight)
    }

    @Test
    func undoRedoAndDebouncedAdjustmentGroupEditsProperly() async throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 160, height: 100, r: 0.2, g: 0.3, b: 0.4, a: 1),
            size: CGSize(width: 160, height: 100)
        )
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

        let expectedLayout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 160, height: 100),
            pixelWidth: 160,
            pixelHeight: 100,
            style: model.beautifierStyle
        ))
        #expect(model.renderedImage().size == expectedLayout.canvasSize)

        model.undo()
        #expect(model.beautifierStyle == .default)
        #expect(!model.canUndo)
        #expect(model.canRedo)
        #expect(model.renderedImage().size == CGSize(width: 160, height: 100))

        model.redo()
        #expect(model.beautifierStyle.isEnabled)
        #expect(model.beautifierStyle.padding == 60)

        // Discrete device change creates its own undo step.
        var iMacStyle = model.beautifierStyle
        iMacStyle.deviceModel = .iMac
        model.setBeautifierStyle(iMacStyle)
        model.undo()
        #expect(model.beautifierStyle.deviceModel == .macBookPro)
        #expect(model.beautifierStyle.padding == 60)

        // Debounced color picker ticks remain one undo group until sleep completes.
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

        let red = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotRGB(red: 1, green: 0, blue: 0)))
        let green = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotRGB(red: 0, green: 1, blue: 0)))
        let blue = ScreenshotBeautifierStyle(isEnabled: true, backdrop: .solid(ScreenshotRGB(red: 0, green: 0, blue: 1)))

        model.setBeautifierStyleDebounced(red, sleep: fakeSleep)
        await gates.waitForCount(1)
        model.setBeautifierStyleDebounced(green, sleep: fakeSleep)
        await gates.waitForCount(2)
        gates.resume(at: 0, throwing: CancellationError())
        await Task.yield()

        model.undo()
        #expect(model.beautifierStyle.deviceModel == .macBookPro && model.beautifierStyle.padding == 60)
        model.redo()
        #expect(model.beautifierStyle == green)

        model.setBeautifierStyleDebounced(red, sleep: fakeSleep)
        await gates.waitForCount(3)
        gates.resume(at: 1)
        gates.resume(at: 2)
        for _ in 0..<10 { await Task.yield() }
        model.setBeautifierStyle(blue)
        model.undo()
        #expect(model.beautifierStyle == red)
    }

    @Test
    func smartExtractionUndoPreservesBeautifierStyle() async throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 160, height: 100, r: 0.2, g: 0.6, b: 0.8, a: 1),
            size: CGSize(width: 160, height: 100)
        )
        let model = ScreenshotEditorModel(image: source)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookAir,
            finish: .silver,
            backdrop: .gradient(.sunset),
            padding: 32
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
    func previewFrameAndVectorLayerImagesAlignWithExportLayout() throws {
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookPro,
            finish: .midnight,
            backdrop: .transparent,
            padding: 48
        )
        let preview = try #require(ScreenshotBeautifierCanvasMath.previewFrame(
            imageSize: CGSize(width: 640, height: 400),
            pixelWidth: 640,
            pixelHeight: 400,
            style: style,
            in: CGRect(x: 0, y: 0, width: 900, height: 600),
            frozenAt: nil,
            zoom: 1,
            offset: .zero
        ))
        let scale = preview.frameGeometry.scale
        #expect(abs(preview.imageRect.width - preview.layout.screenContentRect.width * scale) < 0.001)
        #expect(abs(preview.imageRect.height - preview.layout.screenContentRect.height * scale) < 0.001)
        #expect(abs(preview.imageGeometry.scale - scale) < 0.001)
        #expect(rectContains(preview.frameRect, preview.screenViewportRect))
        #expect(rectContains(preview.screenViewportRect, preview.imageRect))

        let pixelSize = ScreenshotBeautifierCanvasMath.previewPixelSize(
            frameRect: preview.frameRect,
            backingScale: 2
        )
        #expect(max(pixelSize.width, pixelSize.height) <= Int(ScreenshotBeautifierCanvasMath.maxPreviewPixelDimension))

        let chassis = try #require(ScreenshotBeautifierRenderer.renderBackdropAndChassisImage(
            layout: preview.layout,
            style: style,
            pixelSize: pixelSize
        ))
        let chassisBitmap = NSBitmapImageRep(cgImage: chassis)
        #expect((try rgb(chassisBitmap, x: 2, y: 2)).a == 0)

        let overlay = try #require(ScreenshotBeautifierRenderer.renderScreenForegroundOverlayImage(
            layout: preview.layout,
            style: style,
            pixelSize: pixelSize
        ))
        let overlayBitmap = NSBitmapImageRep(cgImage: overlay)
        let notch = try #require(preview.layout.notchRect)
        let notchWingX = notch.minX + notch.width * 0.20
        let notchX = Int(((notchWingX / preview.layout.canvasSize.width) * CGFloat(pixelSize.width)).rounded())
        let notchY = Int((((preview.layout.canvasSize.height - notch.midY) / preview.layout.canvasSize.height) * CGFloat(pixelSize.height)).rounded())
        let notchPixel = try rgb(overlayBitmap, x: notchX, y: notchY)
        #expect(notchPixel.a > 0.95 && notchPixel.r < 0.25)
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

    private func rectContains(_ outer: CGRect, _ inner: CGRect, tolerance: CGFloat = 0.01) -> Bool {
        inner.minX >= outer.minX - tolerance
            && inner.minY >= outer.minY - tolerance
            && inner.maxX <= outer.maxX + tolerance
            && inner.maxY <= outer.maxY + tolerance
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
