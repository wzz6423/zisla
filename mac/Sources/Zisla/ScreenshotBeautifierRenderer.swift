import CoreGraphics
import Foundation
import ZislaCore

enum ScreenshotBeautifierRenderer {
    static let maxOutputDimension = 8_192
    static let maxOutputPixels = 33_554_432

    enum PreviewLayer: Hashable, Sendable {
        case chassis
        case foregroundOverlay
    }

    private struct PreviewCacheKey: Hashable {
        let layer: PreviewLayer
        let deviceModel: ScreenshotMacDeviceModel
        let finish: ScreenshotMacDeviceFinish
        let pixelWidth: Int
        let pixelHeight: Int
        let quantizedViewportRatio: Int
        let quantizedScreenLongEdge: Int
    }

    private final class PreviewLayerCache: @unchecked Sendable {
        private let maxEntries: Int
        private let lock = NSLock()
        private var entries: [PreviewCacheKey: CGImage] = [:]
        private var order: [PreviewCacheKey] = []

        init(maxEntries: Int) {
            self.maxEntries = maxEntries
        }

        var count: Int {
            lock.withLock { entries.count }
        }

        func image(for key: PreviewCacheKey) -> CGImage? {
            lock.withLock {
                guard let image = entries[key] else { return nil }
                if let idx = order.firstIndex(of: key) {
                    order.remove(at: idx)
                }
                order.append(key)
                return image
            }
        }

        func store(_ image: CGImage, for key: PreviewCacheKey) {
            lock.withLock {
                entries[key] = image
                if let idx = order.firstIndex(of: key) {
                    order.remove(at: idx)
                }
                order.append(key)
                while order.count > maxEntries {
                    let evicted = order.removeFirst()
                    entries.removeValue(forKey: evicted)
                }
            }
        }

        func clear() {
            lock.withLock {
                entries.removeAll()
                order.removeAll()
            }
        }
    }

    private static let maxPreviewCacheEntries = 16
    private static let previewCache = PreviewLayerCache(maxEntries: maxPreviewCacheEntries)

    struct Layout: Equatable {
        /// Canvas size in points (origin bottom-left for CoreGraphics).
        let canvasSize: CGSize
        let deviceBounds: CGRect
        let lidRect: CGRect
        let screenViewportRect: CGRect
        let screenContentRect: CGRect
        let notchRect: CGRect?
        let dynamicIslandRect: CGRect?
        let baseRect: CGRect?
        let chinRect: CGRect?
        let standRect: CGRect?
        let footRect: CGRect?
        let shellRim: CGFloat
        let bezelRect: CGRect
        let lidCornerRadius: CGFloat
        let screenCornerRadius: CGFloat
        let cameraDotCenter: CGPoint?
        let cameraDotRadius: CGFloat
        let outputPixelWidth: Int
        let outputPixelHeight: Int
        let pixelScale: CGFloat

        /// Top-left origin rectangle matching SwiftUI layout coordinates.
        var swiftUIImageRect: CGRect {
            CGRect(
                x: screenContentRect.minX,
                y: canvasSize.height - screenContentRect.maxY,
                width: screenContentRect.width,
                height: screenContentRect.height
            )
        }

        /// Top-left origin display viewport rectangle matching SwiftUI layout coordinates.
        var swiftUIScreenViewportRect: CGRect {
            CGRect(
                x: screenViewportRect.minX,
                y: canvasSize.height - screenViewportRect.maxY,
                width: screenViewportRect.width,
                height: screenViewportRect.height
            )
        }

        /// Top-left origin hardware chassis rectangle matching SwiftUI layout coordinates.
        var swiftUIDeviceRect: CGRect {
            CGRect(
                x: deviceBounds.minX,
                y: canvasSize.height - deviceBounds.maxY,
                width: deviceBounds.width,
                height: deviceBounds.height
            )
        }
    }

    struct Output {
        let image: CGImage
        let pointSize: CGSize
        let layout: Layout
    }

    static func layout(
        imageSize: CGSize,
        pixelWidth: Int,
        pixelHeight: Int,
        style: ScreenshotBeautifierStyle,
        maxDimension: Int = maxOutputDimension,
        maxPixels: Int = maxOutputPixels
    ) -> Layout? {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              pixelWidth > 0, pixelHeight > 0,
              maxDimension > 0, maxPixels > 0
        else { return nil }

        let sanitized = style.sanitized()
        let model = sanitized.deviceModel
        let baseScaleX = CGFloat(pixelWidth) / imageSize.width
        let baseScaleY = CGFloat(pixelHeight) / imageSize.height
        let rawScale = max(1, min(baseScaleX, baseScaleY))

        let inputRatio = imageSize.width / imageSize.height
        let viewportRatio = min(max(inputRatio, model.screenAspectRange.lowerBound), model.screenAspectRange.upperBound)
        let screenW: CGFloat
        let screenH: CGFloat
        if inputRatio < viewportRatio {
            screenH = imageSize.height
            screenW = screenH * viewportRatio
        } else if inputRatio > viewportRatio {
            screenW = imageSize.width
            screenH = screenW / viewportRatio
        } else {
            screenW = imageSize.width
            screenH = imageSize.height
        }

        // Derive bezel and hardware scale from geometric mean so square and widescreen frames stay balanced.
        let ref = sqrt(screenW * screenH)
        let bezelSide: CGFloat
        let bezelTop: CGFloat
        let bezelBottom: CGFloat
        let shellRim: CGFloat
        let lidCornerRadius: CGFloat
        let screenCornerRadius: CGFloat
        let chinHeight: CGFloat
        let baseOverhang: CGFloat
        let baseHeight: CGFloat
        let standWidth: CGFloat
        let standHeight: CGFloat
        let footWidth: CGFloat
        let footHeight: CGFloat

        switch model {
        case .macBookPro:
            bezelSide = ref * 0.021
            bezelTop = ref * 0.021
            bezelBottom = ref * 0.042
            shellRim = max(1.5, ref * 0.007)
            lidCornerRadius = max(5, ref * 0.034)
            screenCornerRadius = max(2, ref * 0.013)
            chinHeight = 0
            baseOverhang = min(screenW * 0.056, ref * 0.068)
            baseHeight = max(6, ref * 0.048)
            standWidth = 0
            standHeight = 0
            footWidth = 0
            footHeight = 0
        case .macBookProDynamicIsland:
            bezelSide = ref * 0.017
            bezelTop = ref * 0.018
            bezelBottom = ref * 0.036
            shellRim = max(1.5, ref * 0.0068)
            lidCornerRadius = max(5, ref * 0.035)
            screenCornerRadius = max(2.5, ref * 0.016)
            chinHeight = 0
            baseOverhang = min(screenW * 0.056, ref * 0.068)
            baseHeight = max(6, ref * 0.046)
            standWidth = 0
            standHeight = 0
            footWidth = 0
            footHeight = 0
        case .macBookAir:
            bezelSide = ref * 0.022
            bezelTop = ref * 0.022
            bezelBottom = ref * 0.038
            shellRim = max(1.2, ref * 0.0055)
            lidCornerRadius = max(5, ref * 0.036)
            screenCornerRadius = max(2, ref * 0.013)
            chinHeight = 0
            baseOverhang = min(screenW * 0.048, ref * 0.058)
            baseHeight = max(5, ref * 0.033)
            standWidth = 0
            standHeight = 0
            footWidth = 0
            footHeight = 0
        case .macBookNeo:
            bezelSide = ref * 0.035
            bezelTop = ref * 0.038
            bezelBottom = ref * 0.044
            shellRim = max(1.5, ref * 0.0065)
            lidCornerRadius = max(7, ref * 0.044)
            screenCornerRadius = max(3, ref * 0.018)
            chinHeight = 0
            baseOverhang = min(screenW * 0.050, ref * 0.060)
            baseHeight = max(6, ref * 0.038)
            standWidth = 0
            standHeight = 0
            footWidth = 0
            footHeight = 0
        case .iMac:
            bezelSide = ref * 0.032
            bezelTop = ref * 0.035
            bezelBottom = ref * 0.026
            shellRim = max(1.5, ref * 0.0055)
            lidCornerRadius = max(6, ref * 0.032)
            screenCornerRadius = max(2, ref * 0.006)
            chinHeight = min(screenH * 0.15, ref * 0.115)
            baseOverhang = 0
            baseHeight = 0
            standWidth = min(screenW * 0.20, ref * 0.21)
            standHeight = min(screenH * 0.20, ref * 0.155)
            footWidth = min(screenW * 0.34, ref * 0.34)
            footHeight = max(4, ref * 0.018)
        case .studioDisplay:
            bezelSide = ref * 0.028
            bezelTop = ref * 0.028
            bezelBottom = ref * 0.028
            shellRim = max(1.5, ref * 0.0075)
            lidCornerRadius = max(5, ref * 0.024)
            screenCornerRadius = max(1, ref * 0.004)
            chinHeight = 0
            baseOverhang = 0
            baseHeight = 0
            standWidth = min(screenW * 0.20, ref * 0.21)
            standHeight = min(screenH * 0.21, ref * 0.165)
            footWidth = min(screenW * 0.35, ref * 0.35)
            footHeight = max(4.5, ref * 0.020)
        }

        let bezelWidth = screenW + bezelSide * 2
        let bezelHeight = screenH + bezelTop + bezelBottom
        let lidWidth = bezelWidth + shellRim * 2
        let lidHeight = bezelHeight + chinHeight + shellRim * 2

        let lowerAssemblyHeight: CGFloat
        let deviceWidth: CGFloat
        switch model {
        case .macBookPro, .macBookProDynamicIsland, .macBookAir, .macBookNeo:
            lowerAssemblyHeight = baseHeight
            deviceWidth = lidWidth + baseOverhang * 2
        case .iMac, .studioDisplay:
            lowerAssemblyHeight = standHeight + footHeight
            deviceWidth = max(lidWidth, footWidth)
        }

        let deviceHeight = lidHeight + lowerAssemblyHeight
        let pad = sanitized.padding
        let canvasSize = CGSize(width: deviceWidth + pad * 2, height: deviceHeight + pad * 2)
        let deviceBounds = CGRect(x: pad, y: pad, width: deviceWidth, height: deviceHeight)

        let lidOrigin = CGPoint(
            x: deviceBounds.midX - lidWidth / 2,
            y: deviceBounds.minY + lowerAssemblyHeight
        )
        let lidRect = CGRect(origin: lidOrigin, size: CGSize(width: lidWidth, height: lidHeight))

        let bezelRect = CGRect(
            x: lidRect.minX + shellRim,
            y: lidRect.minY + shellRim + chinHeight,
            width: bezelWidth,
            height: bezelHeight
        )
        let screenViewportRect = CGRect(
            x: bezelRect.minX + bezelSide,
            y: bezelRect.minY + bezelBottom,
            width: screenW,
            height: screenH
        )
        let screenContentRect = CGRect(
            x: screenViewportRect.midX - imageSize.width / 2,
            y: screenViewportRect.midY - imageSize.height / 2,
            width: imageSize.width,
            height: imageSize.height
        )

        let notchRect: CGRect?
        let dynamicIslandRect: CGRect?
        let cameraDotCenter: CGPoint?
        let cameraDotRadius: CGFloat
        switch model {
        case .macBookPro:
            let notchWidth = min(screenW * 0.145, ref * 0.165)
            let notchHeight = min(screenH * 0.042, max(6, ref * 0.032))
            notchRect = CGRect(
                x: screenViewportRect.midX - notchWidth / 2,
                y: screenViewportRect.maxY - notchHeight,
                width: notchWidth,
                height: notchHeight
            )
            dynamicIslandRect = nil
            cameraDotCenter = CGPoint(x: screenViewportRect.midX, y: screenViewportRect.maxY - notchHeight * 0.48)
            cameraDotRadius = max(1.5, min(notchHeight * 0.24, ref * 0.0054))
        case .macBookAir:
            let notchWidth = min(screenW * 0.140, ref * 0.160)
            let notchHeight = min(screenH * 0.040, max(5.5, ref * 0.030))
            notchRect = CGRect(
                x: screenViewportRect.midX - notchWidth / 2,
                y: screenViewportRect.maxY - notchHeight,
                width: notchWidth,
                height: notchHeight
            )
            dynamicIslandRect = nil
            cameraDotCenter = CGPoint(x: screenViewportRect.midX, y: screenViewportRect.maxY - notchHeight * 0.48)
            cameraDotRadius = max(1.4, min(notchHeight * 0.23, ref * 0.0052))
        case .macBookProDynamicIsland:
            // Compact hole-punch Dynamic Island sized for the single FaceTime camera in the menu bar.
            let islandHeight = min(screenH * 0.030, max(5.5, ref * 0.023))
            let islandWidth = min(screenW * 0.066, max(islandHeight * 2.25, min(islandHeight * 2.65, ref * 0.058)))
            let topInset = max(2, islandHeight * 0.24)
            let pillRect = CGRect(
                x: screenViewportRect.midX - islandWidth / 2,
                y: screenViewportRect.maxY - topInset - islandHeight,
                width: islandWidth,
                height: islandHeight
            )
            notchRect = nil
            dynamicIslandRect = pillRect
            cameraDotCenter = CGPoint(x: pillRect.midX, y: pillRect.midY)
            cameraDotRadius = max(1.4, min(islandHeight * 0.26, ref * 0.0052))
        case .macBookNeo, .iMac, .studioDisplay:
            notchRect = nil
            dynamicIslandRect = nil
            cameraDotCenter = CGPoint(x: bezelRect.midX, y: screenViewportRect.maxY + bezelTop * 0.5)
            cameraDotRadius = max(1.3, min(bezelTop * 0.24, ref * 0.0048))
        }

        let baseRect: CGRect?
        let chinRect: CGRect?
        let standRect: CGRect?
        let footRect: CGRect?
        switch model {
        case .macBookPro, .macBookProDynamicIsland, .macBookAir, .macBookNeo:
            baseRect = CGRect(x: deviceBounds.minX, y: deviceBounds.minY, width: deviceWidth, height: baseHeight)
            chinRect = nil
            standRect = nil
            footRect = nil
        case .iMac:
            baseRect = nil
            chinRect = CGRect(
                x: lidRect.minX + shellRim,
                y: lidRect.minY + shellRim,
                width: bezelWidth,
                height: chinHeight
            )
            standRect = CGRect(
                x: deviceBounds.midX - standWidth / 2,
                y: deviceBounds.minY + footHeight,
                width: standWidth,
                height: standHeight
            )
            footRect = CGRect(
                x: deviceBounds.midX - footWidth / 2,
                y: deviceBounds.minY,
                width: footWidth,
                height: footHeight
            )
        case .studioDisplay:
            baseRect = nil
            chinRect = nil
            standRect = CGRect(
                x: deviceBounds.midX - standWidth / 2,
                y: deviceBounds.minY + footHeight,
                width: standWidth,
                height: standHeight
            )
            footRect = CGRect(
                x: deviceBounds.midX - footWidth / 2,
                y: deviceBounds.minY,
                width: footWidth,
                height: footHeight
            )
        }

        let rawPixelWidth = canvasSize.width * rawScale
        let rawPixelHeight = canvasSize.height * rawScale
        let dimensionScale = min(1, CGFloat(maxDimension) / max(rawPixelWidth, rawPixelHeight))
        let pixelCount = rawPixelWidth * rawPixelHeight
        let areaScale = pixelCount > CGFloat(maxPixels) ? sqrt(CGFloat(maxPixels) / pixelCount) : 1
        let capScale = min(dimensionScale, areaScale)

        let outputPixelWidth = max(1, Int((rawPixelWidth * capScale).rounded(.down)))
        let outputPixelHeight = max(1, Int((rawPixelHeight * capScale).rounded(.down)))

        return Layout(
            canvasSize: canvasSize,
            deviceBounds: deviceBounds,
            lidRect: lidRect,
            screenViewportRect: screenViewportRect,
            screenContentRect: screenContentRect,
            notchRect: notchRect,
            dynamicIslandRect: dynamicIslandRect,
            baseRect: baseRect,
            chinRect: chinRect,
            standRect: standRect,
            footRect: footRect,
            shellRim: shellRim,
            bezelRect: bezelRect,
            lidCornerRadius: lidCornerRadius,
            screenCornerRadius: screenCornerRadius,
            cameraDotCenter: cameraDotCenter,
            cameraDotRadius: cameraDotRadius,
            outputPixelWidth: outputPixelWidth,
            outputPixelHeight: outputPixelHeight,
            pixelScale: rawScale * capScale
        )
    }

    static func render(
        image: CGImage,
        pointSize: CGSize,
        style: ScreenshotBeautifierStyle,
        maxDimension: Int = maxOutputDimension,
        maxPixels: Int = maxOutputPixels
    ) -> Output? {
        let sanitized = style.sanitized()
        guard let layout = layout(
            imageSize: pointSize,
            pixelWidth: image.width,
            pixelHeight: image.height,
            style: sanitized,
            maxDimension: maxDimension,
            maxPixels: maxPixels
        ) else { return nil }

        guard let context = ScreenshotImageRendering.bitmapContext(
            width: layout.outputPixelWidth,
            height: layout.outputPixelHeight,
            matching: image
        ) else { return nil }

        let scaleX = CGFloat(layout.outputPixelWidth) / layout.canvasSize.width
        let scaleY = CGFloat(layout.outputPixelHeight) / layout.canvasSize.height
        context.scaleBy(x: scaleX, y: scaleY)
        context.interpolationQuality = .high

        renderBackdropAndChassis(layout: layout, style: sanitized, context: context)

        let screenPath = CGPath(
            roundedRect: layout.screenViewportRect,
            cornerWidth: layout.screenCornerRadius,
            cornerHeight: layout.screenCornerRadius,
            transform: nil
        )
        context.saveGState()
        context.addPath(screenPath)
        context.clip()
        context.draw(image, in: layout.screenContentRect)
        context.restoreGState()

        renderScreenForegroundOverlay(layout: layout, style: sanitized, context: context)

        guard let rendered = context.makeImage(),
              let output = ScreenshotImageRendering.preservingHeadroom(rendered, from: image)
        else { return nil }

        return Output(image: output, pointSize: layout.canvasSize, layout: layout)
    }

    static func cachedPreviewLayerImage(
        layer: PreviewLayer,
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        pixelSize: (width: Int, height: Int)
    ) -> CGImage? {
        guard pixelSize.width > 0, pixelSize.height > 0,
              layout.screenViewportRect.height > 0
        else { return nil }
        let sanitized = style.sanitized()
        let viewportRatio = layout.screenViewportRect.width / layout.screenViewportRect.height
        let screenLongEdge = max(layout.screenViewportRect.width, layout.screenViewportRect.height)
        let key = PreviewCacheKey(
            layer: layer,
            deviceModel: sanitized.deviceModel,
            finish: sanitized.finish,
            pixelWidth: pixelSize.width,
            pixelHeight: pixelSize.height,
            quantizedViewportRatio: Int((viewportRatio * 1_000).rounded()),
            quantizedScreenLongEdge: Int(screenLongEdge.rounded())
        )
        if let cached = previewCache.image(for: key) {
            return cached
        }
        let rendered: CGImage? = switch layer {
        case .chassis:
            renderChassisOnlyImage(layout: layout, style: sanitized, pixelSize: pixelSize)
        case .foregroundOverlay:
            renderForegroundOverlayOnlyImage(layout: layout, style: sanitized, pixelSize: pixelSize)
        }
        if let rendered {
            previewCache.store(rendered, for: key)
        }
        return rendered
    }

    static func renderChassisOnlyImage(
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        pixelSize: (width: Int, height: Int)
    ) -> CGImage? {
        guard pixelSize.width > 0, pixelSize.height > 0,
              layout.deviceBounds.width > 0, layout.deviceBounds.height > 0,
              let context = sRGBBitmapContext(width: pixelSize.width, height: pixelSize.height)
        else { return nil }
        context.scaleBy(
            x: CGFloat(pixelSize.width) / layout.deviceBounds.width,
            y: CGFloat(pixelSize.height) / layout.deviceBounds.height
        )
        // Translate deviceBounds to origin so cached chassis pixels stay invariant to padding and backdrop.
        context.translateBy(x: -layout.deviceBounds.minX, y: -layout.deviceBounds.minY)
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.interpolationQuality = .high
        renderChassis(layout: layout, style: style.sanitized(), context: context)
        return context.makeImage()
    }

    static func renderForegroundOverlayOnlyImage(
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        pixelSize: (width: Int, height: Int)
    ) -> CGImage? {
        guard pixelSize.width > 0, pixelSize.height > 0,
              layout.deviceBounds.width > 0, layout.deviceBounds.height > 0,
              let context = sRGBBitmapContext(width: pixelSize.width, height: pixelSize.height)
        else { return nil }
        context.scaleBy(
            x: CGFloat(pixelSize.width) / layout.deviceBounds.width,
            y: CGFloat(pixelSize.height) / layout.deviceBounds.height
        )
        context.translateBy(x: -layout.deviceBounds.minX, y: -layout.deviceBounds.minY)
        context.setAllowsAntialiasing(true)
        context.setShouldAntialias(true)
        context.interpolationQuality = .high
        renderScreenForegroundOverlay(layout: layout, style: style.sanitized(), context: context)
        return context.makeImage()
    }

    static func renderBackdropAndChassis(
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        context: CGContext
    ) {
        let sanitized = style.sanitized()
        let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize)
        drawBackdrop(sanitized.backdrop, in: canvasBounds, context: context)
        renderChassis(layout: layout, style: sanitized, context: context)
    }

    private static func renderChassis(
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        context: CGContext
    ) {
        let palette = style.finish.palette
        // Punch out the screen window so unused letterbox/pillarbox margins show the backdrop through.
        let screenPath = CGPath(
            roundedRect: layout.screenViewportRect,
            cornerWidth: layout.screenCornerRadius,
            cornerHeight: layout.screenCornerRadius,
            transform: nil
        )
        let hollowClip = CGMutablePath()
        hollowClip.addRect(layout.deviceBounds.insetBy(dx: -4, dy: -4))
        hollowClip.addPath(screenPath)

        switch style.deviceModel {
        case .macBookPro, .macBookProDynamicIsland, .macBookAir, .macBookNeo:
            context.saveGState()
            context.addPath(hollowClip)
            context.clip(using: .evenOdd)
            drawMacBookLid(layout: layout, palette: palette, context: context)
            context.restoreGState()
            if let baseRect = layout.baseRect {
                drawMacBookBase(
                    baseRect: baseRect,
                    lidRect: layout.lidRect,
                    palette: palette,
                    model: style.deviceModel,
                    context: context
                )
            }
        case .iMac:
            if let standRect = layout.standRect, let footRect = layout.footRect {
                drawDisplayStand(
                    standRect: standRect,
                    footRect: footRect,
                    topEdgeY: layout.lidRect.minY,
                    palette: palette,
                    context: context
                )
            }
            context.saveGState()
            context.addPath(hollowClip)
            context.clip(using: .evenOdd)
            drawIMacChassis(layout: layout, palette: palette, context: context)
            context.restoreGState()
        case .studioDisplay:
            if let standRect = layout.standRect, let footRect = layout.footRect {
                drawDisplayStand(
                    standRect: standRect,
                    footRect: footRect,
                    topEdgeY: layout.lidRect.minY,
                    palette: palette,
                    context: context
                )
            }
            context.saveGState()
            context.addPath(hollowClip)
            context.clip(using: .evenOdd)
            drawStudioDisplayChassis(layout: layout, palette: palette, context: context)
            context.restoreGState()
        }
    }

    static func renderScreenForegroundOverlay(
        layout: Layout,
        style: ScreenshotBeautifierStyle,
        context: CGContext
    ) {
        let sanitized = style.sanitized()
        let screenPath = CGPath(
            roundedRect: layout.screenViewportRect,
            cornerWidth: layout.screenCornerRadius,
            cornerHeight: layout.screenCornerRadius,
            transform: nil
        )

        // Subtle inner bezel lip keeps light screenshots from visually bleeding into the glass surround.
        context.saveGState()
        context.addPath(screenPath)
        context.setStrokeColor(sRGBColor(red: 0, green: 0, blue: 0, alpha: sanitized.deviceModel == .iMac ? 0.16 : 0.42))
        context.setLineWidth(max(0.75, layout.screenViewportRect.width * 0.0012))
        context.strokePath()
        context.restoreGState()

        if let notchRect = layout.notchRect {
            drawCameraNotch(in: notchRect, context: context)
        }

        if let islandRect = layout.dynamicIslandRect {
            drawDynamicIsland(in: islandRect, context: context)
        }

        if let dotCenter = layout.cameraDotCenter {
            drawCameraLens(center: dotCenter, radius: layout.cameraDotRadius, lightSurround: sanitized.deviceModel == .iMac, context: context)
        }
    }

    static var previewCacheCount: Int {
        previewCache.count
    }

    static func clearPreviewCache() {
        previewCache.clear()
    }

    private static func drawBackdrop(
        _ backdrop: ScreenshotBeautifierBackdrop,
        in bounds: CGRect,
        context: CGContext
    ) {
        switch backdrop {
        case .transparent:
            break
        case .solid(let color):
            context.setFillColor(cgColor(color.clamped()))
            context.fill(bounds)
        case .gradient(let preset):
            let colors = preset.stops.map { cgColor($0.color) } as CFArray
            let locations = preset.stops.map(\.location)
            guard let gradient = CGGradient(colorsSpace: sRGBColorSpace, colors: colors, locations: locations) else {
                return
            }
            context.saveGState()
            context.clip(to: bounds)
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: bounds.minX, y: bounds.maxY),
                end: CGPoint(x: bounds.maxX, y: bounds.minY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            context.restoreGState()
        }
    }

    private static func drawMacBookLid(
        layout: Layout,
        palette: ScreenshotMacDeviceFinish.Palette,
        context: CGContext
    ) {
        let lidPath = bottomSquareRoundedRect(layout.lidRect, topRadius: layout.lidCornerRadius, bottomRadius: max(2, layout.lidCornerRadius * 0.25))
        drawAnodizedShell(path: lidPath, rect: layout.lidRect, palette: palette, context: context)

        let bezelRadius = max(2, layout.lidCornerRadius - layout.shellRim)
        let bezelPath = bottomSquareRoundedRect(layout.bezelRect, topRadius: bezelRadius, bottomRadius: max(1, bezelRadius * 0.2))
        context.saveGState()
        context.addPath(bezelPath)
        context.setFillColor(sRGBColor(red: 0.035, green: 0.038, blue: 0.048, alpha: 1))
        context.fillPath()
        context.restoreGState()

        // Matte black inner hinge strip across the bottom lip of the lid.
        let hingeBandHeight = max(2, (layout.screenViewportRect.minY - layout.lidRect.minY) * 0.38)
        let hingeBand = CGRect(
            x: layout.lidRect.minX + layout.lidCornerRadius * 0.2,
            y: layout.lidRect.minY,
            width: layout.lidRect.width - layout.lidCornerRadius * 0.4,
            height: hingeBandHeight
        )
        context.saveGState()
        context.addPath(lidPath)
        context.clip()
        context.setFillColor(sRGBColor(red: 0.03, green: 0.032, blue: 0.04, alpha: 1))
        context.fill(hingeBand)
        context.restoreGState()
    }

    private static func drawMacBookBase(
        baseRect: CGRect,
        lidRect: CGRect,
        palette: ScreenshotMacDeviceFinish.Palette,
        model: ScreenshotMacDeviceModel,
        context: CGContext
    ) {
        let isPro = model == .macBookPro || model == .macBookProDynamicIsland
        let isNeo = model == .macBookNeo
        let feetHeight = max(1.5, baseRect.height * (isPro ? 0.14 : 0.12))
        let bodyRect = CGRect(
            x: baseRect.minX,
            y: baseRect.minY + feetHeight,
            width: baseRect.width,
            height: max(3, baseRect.height - feetHeight)
        )

        // Two subtle rubberized feet under the base deck corners.
        let footW = bodyRect.width * 0.055
        let footInset = bodyRect.width * 0.08
        context.setFillColor(sRGBColor(red: 0.06, green: 0.06, blue: 0.07, alpha: 1))
        for footX in [bodyRect.minX + footInset, bodyRect.maxX - footInset - footW] {
            let footPath = CGPath(
                roundedRect: CGRect(x: footX, y: baseRect.minY, width: footW, height: feetHeight + 1),
                cornerWidth: feetHeight * 0.45,
                cornerHeight: feetHeight * 0.45,
                transform: nil
            )
            context.addPath(footPath)
            context.fillPath()
        }

        // Tapered MacBook lower deck silhouette (flat top edge, gently rounded bottom underbelly corners).
        let bottomCurveX = bodyRect.width * (isNeo ? 0.044 : (isPro ? 0.038 : 0.032))
        let bottomCurveY = bodyRect.height * (isNeo ? 0.62 : (isPro ? 0.56 : 0.52))
        let deckPath = CGMutablePath()
        deckPath.move(to: CGPoint(x: bodyRect.minX + 1.5, y: bodyRect.maxY))
        deckPath.addLine(to: CGPoint(x: bodyRect.maxX - 1.5, y: bodyRect.maxY))
        deckPath.addQuadCurve(
            to: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY - bodyRect.height * 0.25),
            control: CGPoint(x: bodyRect.maxX, y: bodyRect.maxY)
        )
        deckPath.addLine(to: CGPoint(x: bodyRect.maxX, y: bodyRect.minY + bottomCurveY))
        deckPath.addCurve(
            to: CGPoint(x: bodyRect.maxX - bottomCurveX, y: bodyRect.minY),
            control1: CGPoint(x: bodyRect.maxX, y: bodyRect.minY + bottomCurveY * 0.12),
            control2: CGPoint(x: bodyRect.maxX - bottomCurveX * 0.35, y: bodyRect.minY)
        )
        deckPath.addLine(to: CGPoint(x: bodyRect.minX + bottomCurveX, y: bodyRect.minY))
        deckPath.addCurve(
            to: CGPoint(x: bodyRect.minX, y: bodyRect.minY + bottomCurveY),
            control1: CGPoint(x: bodyRect.minX + bottomCurveX * 0.35, y: bodyRect.minY),
            control2: CGPoint(x: bodyRect.minX, y: bodyRect.minY + bottomCurveY * 0.12)
        )
        deckPath.addLine(to: CGPoint(x: bodyRect.minX, y: bodyRect.maxY - bodyRect.height * 0.25))
        deckPath.addQuadCurve(
            to: CGPoint(x: bodyRect.minX + 1.5, y: bodyRect.maxY),
            control: CGPoint(x: bodyRect.minX, y: bodyRect.maxY)
        )
        deckPath.closeSubpath()

        // Horizontal cylindrical metallic gradient creates authentic machined aluminum curvature across the deck.
        context.saveGState()
        context.addPath(deckPath)
        context.clip()
        let horizontalColors = [
            cgColor(palette.shellDark),
            cgColor(palette.shellLight),
            cgColor(palette.shellMid),
            cgColor(palette.shellMid),
            cgColor(palette.shellLight),
            cgColor(palette.shellDark),
        ] as CFArray
        if let hGrad = CGGradient(
            colorsSpace: sRGBColorSpace,
            colors: horizontalColors,
            locations: [0, 0.10, 0.28, 0.72, 0.90, 1]
        ) {
            context.drawLinearGradient(
                hGrad,
                start: CGPoint(x: bodyRect.minX, y: bodyRect.midY),
                end: CGPoint(x: bodyRect.maxX, y: bodyRect.midY),
                options: []
            )
        }

        // Vertical bevel shading darkens the lower chin underbelly.
        let verticalColors = [
            sRGBColor(red: 1, green: 1, blue: 1, alpha: 0.16),
            sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.0),
            sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.28),
        ] as CFArray
        if let vGrad = CGGradient(colorsSpace: sRGBColorSpace, colors: verticalColors, locations: [0, 0.45, 1]) {
            context.drawLinearGradient(
                vGrad,
                start: CGPoint(x: bodyRect.midX, y: bodyRect.maxY),
                end: CGPoint(x: bodyRect.midX, y: bodyRect.minY),
                options: []
            )
        }

        // Top chamfer highlight line catching overhead studio light.
        context.setFillColor(cgColor(palette.edgeHighlight, alpha: 0.72))
        context.fill(CGRect(x: bodyRect.minX, y: bodyRect.maxY - max(0.75, bodyRect.height * 0.10), width: bodyRect.width, height: max(0.75, bodyRect.height * 0.10)))

        // Subtle recessed hinge groove right under the lid footprint.
        let hingeShadowWidth = lidRect.width * 0.72
        let hingeShadowHeight = max(1, bodyRect.height * 0.14)
        context.setFillColor(sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.36))
        context.fill(CGRect(
            x: lidRect.midX - hingeShadowWidth / 2,
            y: bodyRect.maxY - hingeShadowHeight,
            width: hingeShadowWidth,
            height: hingeShadowHeight
        ))

        // Center thumb scoop notch cut into the top lip of the base deck.
        let scoopWidth = lidRect.width * 0.135
        let scoopHeight = bodyRect.height * (isPro ? 0.46 : 0.42)
        let scoopRect = CGRect(
            x: bodyRect.midX - scoopWidth / 2,
            y: bodyRect.maxY - scoopHeight,
            width: scoopWidth,
            height: scoopHeight * 2
        )
        let scoopPath = CGPath(
            roundedRect: scoopRect,
            cornerWidth: scoopHeight * 0.65,
            cornerHeight: scoopHeight * 0.65,
            transform: nil
        )
        context.addPath(scoopPath)
        context.setFillColor(cgColor(palette.edgeShadow, alpha: 0.70))
        context.fillPath()
        context.addPath(scoopPath)
        context.setStrokeColor(cgColor(palette.edgeHighlight, alpha: 0.35))
        context.setLineWidth(0.75)
        context.strokePath()
        context.restoreGState()

        context.saveGState()
        context.addPath(deckPath)
        context.setStrokeColor(cgColor(palette.edgeShadow, alpha: 0.48))
        context.setLineWidth(max(0.5, bodyRect.height * 0.04))
        context.strokePath()
        context.restoreGState()
    }

    private static func drawIMacChassis(
        layout: Layout,
        palette: ScreenshotMacDeviceFinish.Palette,
        context: CGContext
    ) {
        let lidPath = CGPath(
            roundedRect: layout.lidRect,
            cornerWidth: layout.lidCornerRadius,
            cornerHeight: layout.lidCornerRadius,
            transform: nil
        )
        drawAnodizedShell(path: lidPath, rect: layout.lidRect, palette: palette, context: context)

        // Clip bezel and signature colored bottom chin inside the rounded aluminum rim.
        let innerRect = layout.lidRect.insetBy(dx: layout.shellRim, dy: layout.shellRim)
        let innerRadius = max(2, layout.lidCornerRadius - layout.shellRim)
        let innerPath = CGPath(
            roundedRect: innerRect,
            cornerWidth: innerRadius,
            cornerHeight: innerRadius,
            transform: nil
        )
        context.saveGState()
        context.addPath(innerPath)
        context.clip()

        // Crisp light off-white glass bezel characteristic of the 24-inch iMac.
        context.setFillColor(sRGBColor(red: 0.945, green: 0.949, blue: 0.960, alpha: 1))
        context.fill(layout.bezelRect)

        if let chinRect = layout.chinRect {
            let chinColors = [
                cgColor(palette.chinTop),
                cgColor(palette.chinBottom),
            ] as CFArray
            if let chinGradient = CGGradient(colorsSpace: sRGBColorSpace, colors: chinColors, locations: [0, 1]) {
                context.drawLinearGradient(
                    chinGradient,
                    start: CGPoint(x: chinRect.midX, y: chinRect.maxY),
                    end: CGPoint(x: chinRect.midX, y: chinRect.minY),
                    options: []
                )
            }
            // Delicate hairline separating the light glass bezel from the colored aluminum chin.
            context.setFillColor(sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.12))
            context.fill(CGRect(x: chinRect.minX, y: chinRect.maxY - 0.75, width: chinRect.width, height: 0.75))
            context.setFillColor(sRGBColor(red: 1, green: 1, blue: 1, alpha: 0.25))
            context.fill(CGRect(x: chinRect.minX, y: chinRect.maxY - 1.5, width: chinRect.width, height: 0.75))
        }
        context.restoreGState()
    }

    private static func drawStudioDisplayChassis(
        layout: Layout,
        palette: ScreenshotMacDeviceFinish.Palette,
        context: CGContext
    ) {
        let lidPath = CGPath(
            roundedRect: layout.lidRect,
            cornerWidth: layout.lidCornerRadius,
            cornerHeight: layout.lidCornerRadius,
            transform: nil
        )
        drawAnodizedShell(path: lidPath, rect: layout.lidRect, palette: palette, context: context)

        let bezelRadius = max(2, layout.lidCornerRadius - layout.shellRim)
        let bezelPath = CGPath(
            roundedRect: layout.bezelRect,
            cornerWidth: bezelRadius,
            cornerHeight: bezelRadius,
            transform: nil
        )
        context.saveGState()
        context.addPath(bezelPath)
        context.setFillColor(sRGBColor(red: 0.035, green: 0.038, blue: 0.048, alpha: 1))
        context.fillPath()
        context.restoreGState()
    }

    private static func displayStandNeckPath(
        standRect: CGRect,
        footRect: CGRect,
        topEdgeY: CGFloat
    ) -> CGPath {
        // Tapered vertical neck slightly wider at the foot seam for authentic perspective.
        let topInset = standRect.width * 0.06
        let neckPath = CGMutablePath()
        neckPath.move(to: CGPoint(x: standRect.minX + topInset, y: topEdgeY + 2))
        neckPath.addLine(to: CGPoint(x: standRect.maxX - topInset, y: topEdgeY + 2))
        neckPath.addLine(to: CGPoint(x: standRect.maxX, y: footRect.maxY - 1))
        neckPath.addLine(to: CGPoint(x: standRect.minX, y: footRect.maxY - 1))
        neckPath.closeSubpath()
        return neckPath
    }

    private static func displayStandFootPath(footRect: CGRect) -> CGPath {
        let footCorner = min(footRect.height * 0.45, 5)
        return CGPath(roundedRect: footRect, cornerWidth: footCorner, cornerHeight: footCorner, transform: nil)
    }

    private static func drawDisplayStand(
        standRect: CGRect,
        footRect: CGRect,
        topEdgeY: CGFloat,
        palette: ScreenshotMacDeviceFinish.Palette,
        context: CGContext
    ) {
        let neckPath = displayStandNeckPath(standRect: standRect, footRect: footRect, topEdgeY: topEdgeY)

        context.saveGState()
        context.addPath(neckPath)
        context.clip()
        let neckColors = [
            cgColor(palette.standDark),
            cgColor(palette.standLight),
            cgColor(palette.standMid),
            cgColor(palette.standLight),
            cgColor(palette.standDark),
        ] as CFArray
        if let neckGrad = CGGradient(colorsSpace: sRGBColorSpace, colors: neckColors, locations: [0, 0.22, 0.50, 0.80, 1]) {
            context.drawLinearGradient(
                neckGrad,
                start: CGPoint(x: standRect.minX, y: standRect.midY),
                end: CGPoint(x: standRect.maxX, y: standRect.midY),
                options: []
            )
        }
        // Soft ambient drop shadow cast by the display housing onto the upper neck.
        let neckShadowColors = [
            sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.42),
            sRGBColor(red: 0, green: 0, blue: 0, alpha: 0),
        ] as CFArray
        if let shadowGrad = CGGradient(colorsSpace: sRGBColorSpace, colors: neckShadowColors, locations: [0, 1]) {
            context.drawLinearGradient(
                shadowGrad,
                start: CGPoint(x: standRect.midX, y: topEdgeY),
                end: CGPoint(x: standRect.midX, y: topEdgeY - standRect.height * 0.42),
                options: []
            )
        }
        context.restoreGState()

        context.saveGState()
        context.addPath(neckPath)
        context.setStrokeColor(cgColor(palette.edgeShadow, alpha: 0.35))
        context.setLineWidth(0.75)
        context.strokePath()
        context.restoreGState()

        // Flat brushed aluminum base plate.
        let footPath = displayStandFootPath(footRect: footRect)
        context.saveGState()
        context.addPath(footPath)
        context.clip()
        let footColors = [
            cgColor(palette.standLight),
            cgColor(palette.standMid),
            cgColor(palette.standDark),
        ] as CFArray
        if let footGrad = CGGradient(colorsSpace: sRGBColorSpace, colors: footColors, locations: [0, 0.45, 1]) {
            context.drawLinearGradient(
                footGrad,
                start: CGPoint(x: footRect.midX, y: footRect.maxY),
                end: CGPoint(x: footRect.midX, y: footRect.minY),
                options: []
            )
        }
        context.setFillColor(cgColor(palette.edgeHighlight, alpha: 0.72))
        context.fill(CGRect(x: footRect.minX, y: footRect.maxY - max(0.75, footRect.height * 0.20), width: footRect.width, height: max(0.75, footRect.height * 0.20)))
        context.restoreGState()

        context.saveGState()
        context.addPath(footPath)
        context.setStrokeColor(cgColor(palette.edgeShadow, alpha: 0.42))
        context.setLineWidth(max(0.5, footRect.height * 0.08))
        context.strokePath()
        context.restoreGState()
    }

    private static func drawAnodizedShell(
        path: CGPath,
        rect: CGRect,
        palette: ScreenshotMacDeviceFinish.Palette,
        context: CGContext
    ) {
        context.saveGState()
        context.addPath(path)
        context.clip()
        let colors = [
            cgColor(palette.shellLight),
            cgColor(palette.shellMid),
            cgColor(palette.shellDark),
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: sRGBColorSpace, colors: colors, locations: [0, 0.45, 1]) {
            context.drawLinearGradient(
                gradient,
                start: CGPoint(x: rect.minX, y: rect.maxY),
                end: CGPoint(x: rect.maxX, y: rect.minY),
                options: []
            )
        }
        context.restoreGState()

        context.saveGState()
        context.addPath(path)
        context.setStrokeColor(cgColor(palette.edgeHighlight, alpha: 0.65))
        context.setLineWidth(max(0.75, rect.width * 0.0014))
        context.strokePath()
        context.restoreGState()
    }

    private static func drawCameraNotch(in rect: CGRect, context: CGContext) {
        let topShoulder = min(rect.height * 0.28, rect.width * 0.08)
        let bottomRadius = min(rect.height * 0.34, rect.width * 0.12)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: rect.minX - topShoulder, y: rect.maxY + 0.5))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - topShoulder),
            control: CGPoint(x: rect.minX, y: rect.maxY)
        )
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + bottomRadius))
        path.addQuadCurve(
            to: CGPoint(x: rect.minX + bottomRadius, y: rect.minY),
            control: CGPoint(x: rect.minX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX - bottomRadius, y: rect.minY))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX, y: rect.minY + bottomRadius),
            control: CGPoint(x: rect.maxX, y: rect.minY)
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - topShoulder))
        path.addQuadCurve(
            to: CGPoint(x: rect.maxX + topShoulder, y: rect.maxY + 0.5),
            control: CGPoint(x: rect.maxX, y: rect.maxY)
        )
        path.closeSubpath()

        context.saveGState()
        context.addPath(path)
        context.setFillColor(sRGBColor(red: 0.035, green: 0.038, blue: 0.048, alpha: 1))
        context.fillPath()
        context.restoreGState()
    }

    private static func drawDynamicIsland(in rect: CGRect, context: CGContext) {
        let cornerRadius = rect.height / 2
        let path = CGPath(
            roundedRect: rect,
            cornerWidth: cornerRadius,
            cornerHeight: cornerRadius,
            transform: nil
        )
        context.saveGState()
        context.addPath(path)
        context.setFillColor(sRGBColor(red: 0.015, green: 0.016, blue: 0.020, alpha: 1))
        context.fillPath()

        let rimWidth = max(0.5, rect.height * 0.06)
        let rimRect = rect.insetBy(dx: rimWidth / 2, dy: rimWidth / 2)
        let rimPath = CGPath(
            roundedRect: rimRect,
            cornerWidth: max(0.5, rimRect.height / 2),
            cornerHeight: max(0.5, rimRect.height / 2),
            transform: nil
        )
        context.addPath(rimPath)
        context.setStrokeColor(sRGBColor(red: 1, green: 1, blue: 1, alpha: 0.10))
        context.setLineWidth(rimWidth)
        context.strokePath()
        context.restoreGState()
    }

    private static func drawCameraLens(
        center: CGPoint,
        radius: CGFloat,
        lightSurround: Bool,
        context: CGContext
    ) {
        let housingRadius = radius * 1.45
        let housingRect = CGRect(
            x: center.x - housingRadius,
            y: center.y - housingRadius,
            width: housingRadius * 2,
            height: housingRadius * 2
        )
        context.setFillColor(sRGBColor(red: 0.08, green: 0.09, blue: 0.12, alpha: lightSurround ? 0.92 : 1))
        context.fillEllipse(in: housingRect)

        let lensRect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )
        context.setFillColor(sRGBColor(red: 0.10, green: 0.16, blue: 0.28, alpha: 1))
        context.fillEllipse(in: lensRect)

        let glintRadius = max(0.45, radius * 0.34)
        let glintRect = CGRect(
            x: center.x - radius * 0.25 - glintRadius,
            y: center.y + radius * 0.25 - glintRadius,
            width: glintRadius * 2,
            height: glintRadius * 2
        )
        context.setFillColor(sRGBColor(red: 0.62, green: 0.78, blue: 0.98, alpha: 0.78))
        context.fillEllipse(in: glintRect)
    }

    private static func bottomSquareRoundedRect(
        _ rect: CGRect,
        topRadius: CGFloat,
        bottomRadius: CGFloat
    ) -> CGPath {
        let path = CGMutablePath()
        let tr = min(topRadius, min(rect.width, rect.height) / 2)
        let br = min(bottomRadius, min(rect.width, rect.height) / 2)
        path.move(to: CGPoint(x: rect.minX + br, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - br, y: rect.minY))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + br), control: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - tr))
        path.addQuadCurve(to: CGPoint(x: rect.maxX - tr, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + tr, y: rect.maxY))
        path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - tr), control: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + br))
        path.addQuadCurve(to: CGPoint(x: rect.minX + br, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
        path.closeSubpath()
        return path
    }

    private static var sRGBColorSpace: CGColorSpace {
        CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    }

    private static func sRGBBitmapContext(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: sRGBColorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )
    }

    private static func cgColor(_ rgb: ScreenshotRGB, alpha: Double = 1) -> CGColor {
        sRGBColor(red: rgb.red, green: rgb.green, blue: rgb.blue, alpha: alpha)
    }

    private static func sRGBColor(red: Double, green: Double, blue: Double, alpha: Double) -> CGColor {
        CGColor(colorSpace: sRGBColorSpace, components: [red, green, blue, alpha])
            ?? CGColor(gray: 0, alpha: alpha)
    }
}
