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
    func defaultPaddingIsZeroAndStyleSanitizesUnsupportedFinishesAndRanges() {
        #expect(ScreenshotBeautifierStyle.default.padding == 0)
        #expect(ScreenshotBeautifierStyle(isEnabled: true).padding == 0)

        let dirty = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .iMac,
            finish: .midnight,
            backdrop: .solid(ScreenshotRGB(red: -1, green: 2.5, blue: .nan)),
            padding: 999
        )
        let clean = dirty.sanitized()
        #expect(clean.padding == ScreenshotBeautifierStyle.paddingRange.upperBound)
        #expect(clean.backdrop == .solid(ScreenshotRGB(red: 0, green: 1, blue: 0)))
        #expect(clean.deviceModel == .iMac)
        #expect(clean.finish == .blue)

        var negative = dirty
        negative.padding = -12
        let clampedNegative = negative.sanitized()
        #expect(clampedNegative.padding == 0)

        // Unsupported finishes snap to each model's default finish; supported finishes stay intact.
        #expect(ScreenshotMacDeviceFinish.skyBlue.resolvedFinish(for: .macBookAir) == .skyBlue)
        #expect(ScreenshotMacDeviceFinish.skyBlue.resolvedFinish(for: .macBookPro) == .spaceBlack)
        #expect(ScreenshotMacDeviceFinish.blush.resolvedFinish(for: .macBookNeo) == .blush)
        #expect(ScreenshotMacDeviceFinish.blush.resolvedFinish(for: .macBookAir) == .skyBlue)
        #expect(ScreenshotMacDeviceFinish.starlight.resolvedFinish(for: .studioDisplay) == .silver)
        #expect(ScreenshotMacDeviceFinish.spaceBlack.resolvedFinish(for: .macBookProDynamicIsland) == .spaceBlack)
        #expect(ScreenshotMacDeviceFinish.citrus.resolvedFinish(for: .macBookProDynamicIsland) == .spaceBlack)
        #expect(ScreenshotMacDeviceFinish.silver.resolvedFinish(for: .iMac) == .silver)
        #expect(ScreenshotMacDeviceFinish.green.resolvedFinish(for: .iMac) == .green)
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func geometryInvariantsHoldAcrossAllDeviceModelsAndAspectRatios(device: ScreenshotMacDeviceModel) throws {
        #expect(NSImage(systemSymbolName: device.symbolName, accessibilityDescription: nil) != nil)
        #expect(device.availableFinishes.contains(device.defaultFinish))

        let isMacBook = device == .macBookPro
            || device == .macBookProDynamicIsland
            || device == .macBookAir
            || device == .macBookNeo
        let sizes: [(name: String, size: CGSize, expectsEdgeToEdge: Bool)] = [
            ("16:10", CGSize(width: 1_600, height: 1_000), isMacBook),
            ("16:9", CGSize(width: 1_600, height: 900), !isMacBook),
            ("331x386", CGSize(width: 331, height: 386), false),
            ("1:1", CGSize(width: 600, height: 600), false),
            ("ultraWide", CGSize(width: 2_400, height: 600), false),
            ("ultraTall", CGSize(width: 500, height: 1_600), false),
        ]

        let style = ScreenshotBeautifierStyle(isEnabled: true, deviceModel: device, finish: device.defaultFinish, padding: 48)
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

            if isMacBook, sample.name == "16:10" {
                let deviceRatio = layout.deviceBounds.width / layout.deviceBounds.height
                #expect(
                    deviceRatio >= 1.42 && deviceRatio <= 1.65,
                    "Expected compact MacBook proportions for \(device.rawValue) \(sample.name), got \(deviceRatio)"
                )
            }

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
            case .macBookPro, .macBookAir:
                let notch = try #require(layout.notchRect)
                let base = try #require(layout.baseRect)
                #expect(layout.dynamicIslandRect == nil)
                #expect(rectContains(layout.screenViewportRect, notch))
                #expect(abs(notch.maxY - layout.screenViewportRect.maxY) < 0.001)
                #expect(rectContains(layout.deviceBounds, base))
                #expect(layout.chinRect == nil && layout.standRect == nil && layout.footRect == nil)
            case .macBookProDynamicIsland:
                let pill = try #require(layout.dynamicIslandRect)
                let base = try #require(layout.baseRect)
                let proLayout = try #require(ScreenshotBeautifierRenderer.layout(
                    imageSize: sample.size,
                    pixelWidth: Int(sample.size.width),
                    pixelHeight: Int(sample.size.height),
                    style: ScreenshotBeautifierStyle(isEnabled: true, deviceModel: .macBookPro, padding: 48)
                ))
                let proNotch = try #require(proLayout.notchRect)
                let pillRatio = pill.width / pill.height
                #expect(layout.notchRect == nil)
                #expect(rectContains(layout.screenViewportRect, pill))
                #expect(pill.maxY < layout.screenViewportRect.maxY - 1.5, "Dynamic Island pill must float below top edge")
                #expect(pillRatio >= 2.2 && pillRatio <= 2.8, "Expected compact pill ratio for \(sample.name), got \(pillRatio)")
                #expect(pill.width < layout.screenViewportRect.width * 0.075, "Dynamic Island too wide for \(sample.name): \(pill.width)")
                #expect(pill.width < proNotch.width * 0.55, "Dynamic Island should stay much narrower than classic notch")
                #expect(abs(pill.midX - layout.screenViewportRect.midX) < 0.001)
                #expect(rectContains(layout.deviceBounds, base))
                #expect(layout.chinRect == nil && layout.standRect == nil && layout.footRect == nil)
            case .macBookNeo:
                let base = try #require(layout.baseRect)
                #expect(layout.notchRect == nil && layout.dynamicIslandRect == nil)
                #expect(rectContains(layout.deviceBounds, base))
                #expect(layout.chinRect == nil && layout.standRect == nil && layout.footRect == nil)
            case .iMac:
                let chin = try #require(layout.chinRect)
                let stand = try #require(layout.standRect)
                let foot = try #require(layout.footRect)
                #expect(layout.notchRect == nil && layout.dynamicIslandRect == nil && layout.baseRect == nil)
                #expect(rectContains(layout.lidRect, chin))
                #expect(rectContains(layout.deviceBounds, stand))
                #expect(rectContains(layout.deviceBounds, foot))
            case .studioDisplay:
                let stand = try #require(layout.standRect)
                let foot = try #require(layout.footRect)
                #expect(layout.notchRect == nil && layout.dynamicIslandRect == nil && layout.baseRect == nil && layout.chinRect == nil)
                #expect(rectContains(layout.deviceBounds, stand))
                #expect(rectContains(layout.deviceBounds, foot))
            }

            // SwiftUI top-left rects map consistently from CoreGraphics bottom-left rects.
            let swiftUI = layout.swiftUIImageRect
            #expect(abs(swiftUI.minX - layout.screenContentRect.minX) < 0.001)
            #expect(abs(swiftUI.minY - (layout.canvasSize.height - layout.screenContentRect.maxY)) < 0.001)
            #expect(swiftUI.size == layout.screenContentRect.size)

            let swiftUIDevice = layout.swiftUIDeviceRect
            #expect(abs(swiftUIDevice.minX - layout.deviceBounds.minX) < 0.001)
            #expect(abs(swiftUIDevice.minY - (layout.canvasSize.height - layout.deviceBounds.maxY)) < 0.001)
            #expect(swiftUIDevice.size == layout.deviceBounds.size)
        }
    }

    @Test
    func macBookNeoUsesThickerUniformBezelThanMacBookAir() throws {
        let size = CGSize(width: 1_600, height: 1_000)
        let air = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: size,
            pixelWidth: 1_600,
            pixelHeight: 1_000,
            style: ScreenshotBeautifierStyle(isEnabled: true, deviceModel: .macBookAir)
        ))
        let neo = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: size,
            pixelWidth: 1_600,
            pixelHeight: 1_000,
            style: ScreenshotBeautifierStyle(isEnabled: true, deviceModel: .macBookNeo)
        ))
        let airSide = air.screenViewportRect.minX - air.bezelRect.minX
        let airTop = air.bezelRect.maxY - air.screenViewportRect.maxY
        let airBottom = air.screenViewportRect.minY - air.bezelRect.minY
        let neoSide = neo.screenViewportRect.minX - neo.bezelRect.minX
        let neoTop = neo.bezelRect.maxY - neo.screenViewportRect.maxY
        let neoBottom = neo.screenViewportRect.minY - neo.bezelRect.minY
        #expect(neoSide > airSide + 10)
        #expect(neoTop > airTop + 10)
        #expect(neoBottom > airBottom + 6)
        #expect(air.notchRect != nil && neo.notchRect == nil && neo.dynamicIslandRect == nil)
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

        // Borderline 1x input whose unrounded pixel area fits maxOutputPixels must still stay within cap after integer rounding.
        let borderline = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 5_436, height: 4_023),
            pixelWidth: 5_436,
            pixelHeight: 4_023,
            style: ScreenshotBeautifierStyle(isEnabled: true, deviceModel: .macBookPro, padding: 160)
        ))
        #expect(borderline.outputPixelWidth <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(borderline.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputDimension)
        #expect(borderline.outputPixelWidth * borderline.outputPixelHeight <= ScreenshotBeautifierRenderer.maxOutputPixels)
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func hollowChassisAndRenderLetBackdropShowThroughMargins(device: ScreenshotMacDeviceModel) throws {
        let portraitSize = CGSize(width: 331, height: 386)
        let source = try solidCGImage(width: 331, height: 386, r: 0.10, g: 0.85, b: 0.25, a: 1)

        let transparentStyle = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: device,
            finish: device.defaultFinish,
            backdrop: .transparent,
            padding: 32
        )
        let layout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: portraitSize,
            pixelWidth: 331,
            pixelHeight: 386,
            style: transparentStyle
        ))

        let devicePixels = (
            width: max(1, Int(layout.deviceBounds.width.rounded())),
            height: max(1, Int(layout.deviceBounds.height.rounded()))
        )
        let chassis = try #require(ScreenshotBeautifierRenderer.renderChassisOnlyImage(
            layout: layout,
            style: transparentStyle,
            pixelSize: devicePixels
        ))
        let chassisBitmap = NSBitmapImageRep(cgImage: chassis)
        let chassisCenterX = Int((((layout.screenViewportRect.midX - layout.deviceBounds.minX) / layout.deviceBounds.width) * CGFloat(devicePixels.width)).rounded())
        let chassisCenterY = Int((((layout.deviceBounds.maxY - layout.screenViewportRect.midY) / layout.deviceBounds.height) * CGFloat(devicePixels.height)).rounded())
        #expect((try rgb(chassisBitmap, x: chassisCenterX, y: chassisCenterY)).a == 0, "Chassis screen window must be hollow for \(device.rawValue)")

        let leftMarginX = (layout.screenViewportRect.minX + layout.screenContentRect.minX) * 0.5
        let rightMarginX = (layout.screenContentRect.maxX + layout.screenViewportRect.maxX) * 0.5
        let marginY = layout.screenViewportRect.midY

        let transparentOut = try #require(ScreenshotBeautifierRenderer.render(
            image: source, pointSize: portraitSize, style: transparentStyle
        ))
        let transparentBmp = NSBitmapImageRep(cgImage: transparentOut.image)
        for marginX in [leftMarginX, rightMarginX] {
            let p = try sampleCanvasPoint(transparentBmp, layout: transparentOut.layout, canvasX: marginX, canvasY: marginY)
            #expect(p.a == 0, "Expected transparent pillarbox margin for \(device.rawValue), got \(p)")
        }

        let solidRGB = ScreenshotRGB(red: 0.12, green: 0.68, blue: 0.92)
        var solidStyle = transparentStyle
        solidStyle.backdrop = .solid(solidRGB)
        let solidOut = try #require(ScreenshotBeautifierRenderer.render(
            image: source, pointSize: portraitSize, style: solidStyle
        ))
        // Sample raw sRGB bytes directly; NSBitmapImageRep.colorAt re-tags sRGB CGImages as Generic RGB.
        let solidRaw = try rawPixels(solidOut.image)
        for marginX in [leftMarginX, rightMarginX] {
            let px = Int(((marginX / solidOut.layout.canvasSize.width) * CGFloat(solidOut.image.width)).rounded())
            let py = Int((((solidOut.layout.canvasSize.height - marginY) / solidOut.layout.canvasSize.height) * CGFloat(solidOut.image.height)).rounded())
            let offset = (py * solidOut.image.width + px) * 4
            let r = Double(solidRaw[offset]) / 255
            let g = Double(solidRaw[offset + 1]) / 255
            let b = Double(solidRaw[offset + 2]) / 255
            let a = Double(solidRaw[offset + 3]) / 255
            #expect(
                a > 0.99 && abs(r - solidRGB.red) < 0.01 && abs(g - solidRGB.green) < 0.01 && abs(b - solidRGB.blue) < 0.01,
                "Expected solid backdrop inside pillarbox margin for \(device.rawValue), got (r: \(r), g: \(g), b: \(b), a: \(a))"
            )
        }

        var gradientStyle = transparentStyle
        gradientStyle.backdrop = .gradient(.sunset)
        let gradientOut = try #require(ScreenshotBeautifierRenderer.render(
            image: source, pointSize: portraitSize, style: gradientStyle
        ))
        let gradientBmp = NSBitmapImageRep(cgImage: gradientOut.image)
        for marginX in [leftMarginX, rightMarginX] {
            let p = try sampleCanvasPoint(gradientBmp, layout: gradientOut.layout, canvasX: marginX, canvasY: marginY)
            #expect(p.a > 0.99 && p.r > 0.85 && p.r > p.b + 0.30, "Expected sunset gradient in pillarbox margin for \(device.rawValue), got \(p)")
        }
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func outerMarginHasNoShadowHaloOnSolidOrTransparentExports(device: ScreenshotMacDeviceModel) throws {
        let pointSize = CGSize(width: 960, height: 600)
        let solidStyle = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: device,
            finish: .spaceBlack,
            backdrop: .solid(ScreenshotRGB(red: 1, green: 1, blue: 1)),
            padding: 48
        )
        let src1x = try solidCGImage(width: 960, height: 600, r: 0.2, g: 0.5, b: 0.9, a: 1)
        let src2x = try solidCGImage(width: 1_920, height: 1_200, r: 0.2, g: 0.5, b: 0.9, a: 1)

        for (label, src) in [("1x", src1x), ("2x", src2x)] {
            let solidOut = try #require(ScreenshotBeautifierRenderer.render(image: src, pointSize: pointSize, style: solidStyle))
            let solidBmp = NSBitmapImageRep(cgImage: solidOut.image)
            let layout = solidOut.layout
            let probes: [(name: String, x: CGFloat, y: CGFloat)] = [
                ("belowDevice", layout.deviceBounds.midX, layout.deviceBounds.minY - 3),
                ("aboveLid", layout.lidRect.midX, layout.lidRect.maxY + 4),
                ("leftOfLid", layout.lidRect.minX - 6, layout.lidRect.midY),
                ("rightOfLid", layout.lidRect.maxX + 6, layout.lidRect.midY),
            ]
            for probe in probes {
                let p = try sampleCanvasPoint(solidBmp, layout: layout, canvasX: probe.x, canvasY: probe.y)
                #expect(
                    p.r > 0.99 && p.g > 0.99 && p.b > 0.99,
                    "Unexpected shadow halo for \(device.rawValue) \(label) at \(probe.name): \(p)"
                )
            }
            if let standRect = layout.standRect {
                let besideStand = try sampleCanvasPoint(
                    solidBmp,
                    layout: layout,
                    canvasX: standRect.minX - 5,
                    canvasY: standRect.minY + standRect.height * 0.25
                )
                #expect(
                    besideStand.r > 0.99 && besideStand.g > 0.99 && besideStand.b > 0.99,
                    "Unexpected stand halo for \(device.rawValue) \(label): \(besideStand)"
                )
            }
        }

        // Transparent export keeps outer corners and margin below the device completely transparent.
        var transparentStyle = solidStyle
        transparentStyle.backdrop = .transparent
        let transparentOut = try #require(ScreenshotBeautifierRenderer.render(image: src2x, pointSize: pointSize, style: transparentStyle))
        let transparentBmp = NSBitmapImageRep(cgImage: transparentOut.image)
        let w = transparentOut.image.width
        let h = transparentOut.image.height
        for (x, y) in [(2, 2), (w - 3, 2), (2, h - 3), (w - 3, h - 3)] {
            #expect((try rgb(transparentBmp, x: x, y: y)).a == 0)
        }
        let belowTransparent = try sampleCanvasPoint(
            transparentBmp,
            layout: transparentOut.layout,
            canvasX: transparentOut.layout.deviceBounds.midX,
            canvasY: transparentOut.layout.deviceBounds.minY - 3
        )
        #expect(belowTransparent.a == 0)
    }

    @Test
    func editorCanvasPreviewLetsBackdropShowThroughHollowScreenWindow() async throws {
        let sourceImage = NSImage(
            cgImage: try solidCGImage(width: 120, height: 480, r: 0.1, g: 0.9, b: 0.2, a: 1),
            size: CGSize(width: 120, height: 480)
        )
        let model = ScreenshotEditorModel(image: sourceImage)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .iMac,
            finish: .silver,
            backdrop: .solid(ScreenshotRGB(red: 0.92, green: 0.22, blue: 0.18)),
            padding: 32
        )
        model.setBeautifierStyle(style)
        model.setCornerRadius(24)

        let suite = "zisla.tests.beautifier-preview.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let selectionState = ScreenshotAnnotationSelectionState()

        let editorView = ScreenshotEditorView(
            model: model,
            selectionState: selectionState,
            settingsStore: settingsStore,
            mode: .localImage,
            onClose: {},
            onCopy: {},
            onPinToggle: { _ in },
            onLongCapture: {}
        )

        let canvasSize = CGSize(width: 600, height: 400)
        let host = NSHostingView(
            rootView: editorView
                .canvas(showsImage: true)
                .frame(width: canvasSize.width, height: canvasSize.height)
                .environment(\.colorScheme, .light)
        )
        host.sizingOptions = []
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: canvasSize.width, height: canvasSize.height),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        for _ in 0..<8 {
            host.layoutSubtreeIfNeeded()
            host.cacheDisplay(in: host.bounds, to: bitmap)
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }

        let preview = try #require(ScreenshotBeautifierCanvasMath.previewFrame(
            imageSize: sourceImage.size,
            pixelWidth: 120,
            pixelHeight: 480,
            style: style,
            in: CGRect(origin: .zero, size: canvasSize),
            frozenAt: nil,
            zoom: 1,
            offset: .zero
        ))
        let scaleX = CGFloat(bitmap.pixelsWide) / canvasSize.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / canvasSize.height

        // Left pillarbox band sits inside hollow screenViewportRect and exposes the red backdrop.
        let pillarX = Int((((preview.screenViewportRect.minX + preview.imageRect.minX) * 0.5) * scaleX).rounded())
        let pillarY = Int((preview.screenViewportRect.midY * scaleY).rounded())
        let pillar = try rgb(bitmap, x: pillarX, y: pillarY)
        #expect(
            pillar.r > 0.70 && pillar.r > pillar.g + 0.35 && pillar.r > pillar.b + 0.35,
            "Expected red backdrop through hollow screen window in live preview pillarbox, got \(pillar)"
        )

        // Bright off-white iMac bezel directly above the screen viewport (offset from center camera lens) confirms chassis rendered underneath.
        let bezelX = Int(((preview.screenViewportRect.minX + preview.screenViewportRect.width * 0.25) * scaleX).rounded())
        let bezelY = Int(((preview.screenViewportRect.minY - 4) * scaleY).rounded())
        let bezel = try rgb(bitmap, x: bezelX, y: bezelY)
        #expect(bezel.r > 0.80 && bezel.g > 0.80 && bezel.b > 0.80, "Expected light iMac bezel above screen, got \(bezel)")

        // Green screenshot remains visible at center.
        let centerX = Int((preview.imageRect.midX * scaleX).rounded())
        let centerY = Int((preview.imageRect.midY * scaleY).rounded())
        let center = try rgb(bitmap, x: centerX, y: centerY)
        #expect(center.g > 0.70 && center.g > center.r + 0.30 && center.g > center.b + 0.30, "Expected green screenshot content at center, got \(center)")
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func rendererDrawsChassisAndTransparentCornersForEveryDeviceModel(device: ScreenshotMacDeviceModel) throws {
        let source = try solidCGImage(width: 640, height: 400, r: 0.08, g: 0.42, b: 0.96, a: 1)
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: device,
            finish: .spaceBlack,
            backdrop: .transparent,
            padding: 48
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

        // MacBook Pro and MacBook Air notches sit dark at top-center over the blue screenshot.
        if let notch = layout.notchRect {
            // Probe the notch wing rather than the center camera lens so disabling notch rendering fails.
            let notchX = Int((notch.minX + notch.width * 0.20).rounded())
            let notchY = Int((layout.canvasSize.height - (notch.minY + notch.height * 0.5)).rounded())
            let notchPixel = try rgb(bitmap, x: notchX, y: notchY)
            #expect(notchPixel.a > 0.95 && notchPixel.b < 0.35, "Expected dark camera notch on \(device.rawValue)")

            let besideNotchX = Int((notch.minX - 18).rounded())
            let besideNotch = try rgb(bitmap, x: besideNotchX, y: notchY)
            #expect(besideNotch.b > 0.8, "Expected blue screenshot content beside the notch on \(device.rawValue)")
        }

        // Dynamic Island pill floats inside a bright screenshot leaving visible pixels above and beside it.
        if let island = layout.dynamicIslandRect {
            let brightSource = try solidCGImage(width: 640, height: 400, r: 0.96, g: 0.97, b: 0.99, a: 1)
            let brightOutput = try #require(ScreenshotBeautifierRenderer.render(
                image: brightSource,
                pointSize: CGSize(width: 640, height: 400),
                style: style
            ))
            let brightBitmap = NSBitmapImageRep(cgImage: brightOutput.image)
            let islandWingX = Int((island.minX + island.width * 0.22).rounded())
            let islandY = Int((layout.canvasSize.height - island.midY).rounded())
            let pillPixel = try rgb(brightBitmap, x: islandWingX, y: islandY)
            #expect(pillPixel.a > 0.95 && pillPixel.r < 0.2 && pillPixel.g < 0.2 && pillPixel.b < 0.25, "Expected dark Dynamic Island pill")

            let abovePillY = Int((layout.canvasSize.height - (island.maxY + 1.5)).rounded())
            let abovePill = try rgb(brightBitmap, x: islandWingX, y: abovePillY)
            #expect(abovePill.r > 0.85 && abovePill.g > 0.85 && abovePill.b > 0.85, "Expected bright screenshot pixels above floating Dynamic Island")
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

        // Ultra-tall screenshot on a transparent backdrop leaves transparent pillarbox margins inside the viewport.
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
        #expect(pillar.a == 0)

        // Explicit small cap scales down output pixels.
        let capped = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: solidStyle,
            maxDimension: 180,
            maxPixels: 100_000
        ))
        #expect(max(capped.image.width, capped.image.height) <= 180)

        // Padding 0 keeps outer transparent corners clear.
        let zeroPad = try #require(ScreenshotBeautifierRenderer.render(
            image: source,
            pointSize: CGSize(width: 400, height: 250),
            style: ScreenshotBeautifierStyle(
                isEnabled: true,
                deviceModel: .macBookPro,
                backdrop: .transparent,
                padding: 0
            )
        ))
        #expect((try rgb(NSBitmapImageRep(cgImage: zeroPad.image), x: 1, y: 1)).a == 0)
    }

    @Test(arguments: ScreenshotMacDeviceModel.allCases)
    func availableFinishesProduceDistinctRenderedColorsPerDevice(device: ScreenshotMacDeviceModel) throws {
        let source = try solidCGImage(width: 480, height: 300, r: 0.2, g: 0.2, b: 0.2, a: 1)
        var samples: [(finish: ScreenshotMacDeviceFinish, r: CGFloat, g: CGFloat, b: CGFloat)] = []

        for finish in device.availableFinishes {
            let output = try #require(ScreenshotBeautifierRenderer.render(
                image: source,
                pointSize: CGSize(width: 480, height: 300),
                style: ScreenshotBeautifierStyle(
                    isEnabled: true,
                    deviceModel: device,
                    finish: finish,
                    backdrop: .transparent,
                    padding: 32
                )
            ))
            let probeRect = try #require(output.layout.chinRect ?? output.layout.baseRect ?? output.layout.footRect)
            let x = Int((probeRect.minX + probeRect.width * 0.25).rounded())
            let y = Int((output.layout.canvasSize.height - probeRect.midY).rounded())
            let pixel = try rgb(NSBitmapImageRep(cgImage: output.image), x: x, y: y)
            #expect(pixel.a > 0.99)
            samples.append((finish, pixel.r, pixel.g, pixel.b))
        }

        for i in 0..<samples.count {
            for j in (i + 1)..<samples.count {
                let a = samples[i]
                let b = samples[j]
                let distance = hypot(a.r - b.r, hypot(a.g - b.g, a.b - b.b))
                #expect(
                    distance > 0.04,
                    "Finishes \(a.finish.rawValue) and \(b.finish.rawValue) on \(device.rawValue) look too similar (\(distance))"
                )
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
            finish: .silver,
            backdrop: .gradient(.ocean),
            padding: 64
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
    func previewFrameAndVectorLayerImagesAlignAndRemainInvariantToPadding() throws {
        let style = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookPro,
            finish: .spaceBlack,
            backdrop: .transparent,
            padding: 0
        )
        let paddedStyle = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .macBookPro,
            finish: .spaceBlack,
            backdrop: .gradient(.aurora),
            padding: 80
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
        let paddedPreview = try #require(ScreenshotBeautifierCanvasMath.previewFrame(
            imageSize: CGSize(width: 640, height: 400),
            pixelWidth: 640,
            pixelHeight: 400,
            style: paddedStyle,
            in: CGRect(x: 0, y: 0, width: 900, height: 600),
            frozenAt: nil,
            zoom: 1,
            offset: .zero
        ))
        let scale = preview.frameGeometry.scale
        #expect(abs(preview.imageRect.width - preview.layout.screenContentRect.width * scale) < 0.001)
        #expect(abs(preview.imageRect.height - preview.layout.screenContentRect.height * scale) < 0.001)
        #expect(abs(preview.imageGeometry.scale - scale) < 0.001)
        #expect(rectContains(preview.frameRect, preview.deviceRect))
        #expect(rectContains(preview.deviceRect, preview.screenViewportRect))
        #expect(rectContains(preview.screenViewportRect, preview.imageRect))

        let exactDevicePixels = (width: 360, height: 225)
        let chassisZero = try #require(ScreenshotBeautifierRenderer.renderChassisOnlyImage(
            layout: preview.layout,
            style: style,
            pixelSize: exactDevicePixels
        ))
        let chassisPadded = try #require(ScreenshotBeautifierRenderer.renderChassisOnlyImage(
            layout: paddedPreview.layout,
            style: paddedStyle,
            pixelSize: exactDevicePixels
        ))
        #expect(try rawPixels(chassisZero) == rawPixels(chassisPadded), "Chassis-only pixels must not depend on padding or backdrop")

        let chassisBitmap = NSBitmapImageRep(cgImage: chassisZero)
        #expect((try rgb(chassisBitmap, x: 2, y: 2)).a == 0)

        let overlay = try #require(ScreenshotBeautifierRenderer.renderForegroundOverlayOnlyImage(
            layout: preview.layout,
            style: style,
            pixelSize: exactDevicePixels
        ))
        let overlayBitmap = NSBitmapImageRep(cgImage: overlay)
        let notch = try #require(preview.layout.notchRect)
        let notchWingX = notch.minX - preview.layout.deviceBounds.minX + notch.width * 0.20
        let notchX = Int(((notchWingX / preview.layout.deviceBounds.width) * CGFloat(exactDevicePixels.width)).rounded())
        let notchY = Int((((preview.layout.deviceBounds.maxY - notch.midY) / preview.layout.deviceBounds.height) * CGFloat(exactDevicePixels.height)).rounded())
        let notchPixel = try rgb(overlayBitmap, x: notchX, y: notchY)
        #expect(notchPixel.a > 0.95 && notchPixel.r < 0.25)

        // Resting preview renders at exact 1:1 native physical pixels; drag preview buckets at >= 1024px.
        let exactNativeRect = CGRect(x: 0, y: 0, width: 317, height: 211)
        let restingSize = ScreenshotBeautifierCanvasMath.previewDevicePixelSize(
            deviceRect: exactNativeRect,
            backingScale: 2,
            isAdjusting: false
        )
        #expect(restingSize.width == 634 && restingSize.height == 422)

        let adjustingSize = ScreenshotBeautifierCanvasMath.previewDevicePixelSize(
            deviceRect: exactNativeRect,
            backingScale: 2,
            isAdjusting: true
        )
        #expect(max(adjustingSize.width, adjustingSize.height) == 1_024)

        // Bucketed device preview cache hits across padding changes, distinguishes screen size, and caps at 16 entries.
        ScreenshotBeautifierRenderer.clearPreviewCache()
        let pixelSize = ScreenshotBeautifierCanvasMath.previewDevicePixelSize(
            deviceRect: preview.deviceRect,
            backingScale: 2,
            isAdjusting: true
        )
        #expect(max(pixelSize.width, pixelSize.height) <= Int(ScreenshotBeautifierCanvasMath.adjustingMaxPreviewPixelDimension))
        let cachedFirst = try #require(ScreenshotBeautifierRenderer.cachedPreviewLayerImage(
            layer: .chassis,
            layout: preview.layout,
            style: style,
            pixelSize: pixelSize
        ))
        let cachedSecond = try #require(ScreenshotBeautifierRenderer.cachedPreviewLayerImage(
            layer: .chassis,
            layout: paddedPreview.layout,
            style: paddedStyle,
            pixelSize: pixelSize
        ))
        #expect(cachedFirst === cachedSecond)
        #expect(ScreenshotBeautifierRenderer.previewCacheCount == 1)

        let largerSameRatioLayout = try #require(ScreenshotBeautifierRenderer.layout(
            imageSize: CGSize(width: 1_280, height: 800),
            pixelWidth: 1_280,
            pixelHeight: 800,
            style: style
        ))
        let cachedLarger = try #require(ScreenshotBeautifierRenderer.cachedPreviewLayerImage(
            layer: .chassis,
            layout: largerSameRatioLayout,
            style: style,
            pixelSize: pixelSize
        ))
        #expect(cachedLarger !== cachedFirst)
        #expect(ScreenshotBeautifierRenderer.previewCacheCount == 2)

        for index in 0..<20 {
            _ = ScreenshotBeautifierRenderer.cachedPreviewLayerImage(
                layer: .chassis,
                layout: preview.layout,
                style: style,
                pixelSize: (width: 120 + index, height: 80)
            )
        }
        #expect(ScreenshotBeautifierRenderer.previewCacheCount <= 16)
        ScreenshotBeautifierRenderer.clearPreviewCache()
    }

    @Test
    func activateAndDisableBeautifierMaintainCleanUndoSemantics() throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 160, height: 100, r: 0.2, g: 0.3, b: 0.4, a: 1),
            size: CGSize(width: 160, height: 100)
        )
        let model = ScreenshotEditorModel(image: source)
        #expect(!model.beautifierStyle.isEnabled)
        #expect(!model.canUndo)

        // Opening the beautifier immediately enables framing in one undo step.
        model.activateBeautifier()
        #expect(model.beautifierStyle == ScreenshotBeautifierStyle(isEnabled: true))
        #expect(model.canUndo)

        // Repeated activation while enabled is a no-op and adds no extra undo step.
        model.activateBeautifier()
        model.undo()
        #expect(!model.beautifierStyle.isEnabled)
        #expect(!model.canUndo)

        model.redo()
        #expect(model.beautifierStyle.isEnabled)

        let customized = ScreenshotBeautifierStyle(
            isEnabled: true,
            deviceModel: .iMac,
            finish: .pink,
            backdrop: .gradient(.ocean),
            padding: 96
        )
        model.beginBeautifierAdjustment()
        #expect(model.isAdjustingBeautifier)
        model.setBeautifierStyle(customized)
        model.endBeautifierAdjustment()
        #expect(!model.isAdjustingBeautifier)

        // Disabling framing turns it off in one undo step while retaining style preferences.
        model.disableBeautifier()
        #expect(!model.beautifierStyle.isEnabled)
        #expect(model.beautifierStyle.deviceModel == .iMac)
        model.disableBeautifier()
        model.undo()
        #expect(model.beautifierStyle == customized)

        // Re-activating restores previously selected options.
        model.disableBeautifier()
        model.activateBeautifier()
        #expect(model.beautifierStyle == customized)
    }

    @Test
    func popoverRendersIslandOutlinedPickerCleanlyAcrossLocales() async throws {
        let source = NSImage(
            cgImage: try solidCGImage(width: 320, height: 200, r: 0.2, g: 0.5, b: 0.9, a: 1),
            size: CGSize(width: 320, height: 200)
        )
        let model = ScreenshotEditorModel(image: source)
        let backdrops: [ScreenshotBeautifierBackdrop] = [
            .solid(ScreenshotRGB(red: 0.23, green: 0.43, blue: 0.94)),
            .gradient(.aurora),
        ]
        let removedFooterTokens = [
            "关闭套壳", "重置", "输出尺寸",
            "Turn Off Frame", "Reset", "Output",
        ]

        for backdrop in backdrops {
            model.setBeautifierStyle(ScreenshotBeautifierStyle(
                isEnabled: true,
                deviceModel: .iMac,
                finish: .blue,
                backdrop: backdrop
            ))
            for (language, visualStyle) in [
                (AppLanguage.simplifiedChinese, IslandVisualStyle.frosted),
                (AppLanguage.english, IslandVisualStyle.transparent),
                (AppLanguage.german, IslandVisualStyle.frosted),
                (AppLanguage.russian, IslandVisualStyle.frosted),
                (AppLanguage.arabic, IslandVisualStyle.transparent),
            ] {
                let rootView = ScreenshotBeautifierPopoverView(model: model)
                    .environment(\.islandVisualStyle, visualStyle)
                    .environment(\.locale, language.locale)
                    .environment(\.layoutDirection, language == .arabic ? .rightToLeft : .leftToRight)
                let host = NSHostingView(rootView: rootView)
                host.layoutSubtreeIfNeeded()
                let fitting = host.fittingSize
                #expect(fitting.width > 0 && fitting.height > 0, "Zero fitting size for \(language.rawValue)")
                #expect(
                    fitting.width <= 324.5,
                    "Popover width overflowed 324pt for \(language.rawValue): \(fitting.width)"
                )
                host.frame = CGRect(origin: .zero, size: CGSize(width: 324, height: fitting.height))
                host.layoutSubtreeIfNeeded()
                await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
                #expect(!containsNSColorWell(in: host), "Unexpected NSColorWell oval preview in beautifier popover")
                let texts = collectAccessibleStrings(in: host)
                for token in removedFooterTokens {
                    #expect(
                        !texts.contains(where: { $0.contains(token) }),
                        "Removed footer token '\(token)' still present in \(language.rawValue): \(texts)"
                    )
                }
            }
        }
    }

    private func containsNSColorWell(in view: NSView) -> Bool {
        if view is NSColorWell { return true }
        return view.subviews.contains(where: containsNSColorWell(in:))
    }

    private func collectAccessibleStrings(in root: Any) -> [String] {
        var strings: [String] = []
        var visited = Set<ObjectIdentifier>()

        func visit(_ element: Any) {
            let object = element as AnyObject
            let id = ObjectIdentifier(object)
            guard visited.insert(id).inserted else { return }

            if let field = element as? NSTextField, !field.stringValue.isEmpty {
                strings.append(field.stringValue)
            }
            if let button = element as? NSButton, !button.title.isEmpty {
                strings.append(button.title)
            }
            if let a11y = element as? NSAccessibilityProtocol {
                if let label = a11y.accessibilityLabel(), !label.isEmpty { strings.append(label) }
                if let title = a11y.accessibilityTitle(), !title.isEmpty { strings.append(title) }
                if let value = a11y.accessibilityValue() as? String, !value.isEmpty { strings.append(value) }
                if let children = a11y.accessibilityChildren() {
                    for child in children {
                        visit(child)
                    }
                }
            }
            if let view = element as? NSView {
                for subview in view.subviews {
                    visit(subview)
                }
            }
        }

        visit(root)
        return strings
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

    private func sampleCanvasPoint(
        _ bitmap: NSBitmapImageRep,
        layout: ScreenshotBeautifierRenderer.Layout,
        canvasX: CGFloat,
        canvasY: CGFloat
    ) throws -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let px = Int((canvasX / layout.canvasSize.width) * CGFloat(bitmap.pixelsWide))
        let py = Int(((layout.canvasSize.height - canvasY) / layout.canvasSize.height) * CGFloat(bitmap.pixelsHigh))
        return try rgb(bitmap, x: min(max(px, 0), bitmap.pixelsWide - 1), y: min(max(py, 0), bitmap.pixelsHigh - 1))
    }

    private func rawPixels(_ image: CGImage) throws -> Data {
        let width = image.width
        let height = image.height
        let bytesPerRow = width * 4
        var buffer = Data(count: bytesPerRow * height)
        try buffer.withUnsafeMutableBytes { rawBuffer in
            let context = try #require(CGContext(
                data: rawBuffer.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ))
            context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        }
        return buffer
    }

    private func rgb(_ bitmap: NSBitmapImageRep, x: Int, y: Int) throws -> (r: CGFloat, g: CGFloat, b: CGFloat, a: CGFloat) {
        let color = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
        return (color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent)
    }
}
