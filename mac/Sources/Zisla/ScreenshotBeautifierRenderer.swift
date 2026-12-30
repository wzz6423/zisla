import CoreGraphics
import Darwin
import Foundation
import ImageIO
import ZislaCore

enum ScreenshotBeautifierRenderer {
    static let maxBackdropFileBytes: UInt64 = 64 * 1024 * 1024
    static let maxMADesktopPlistBytes: UInt64 = 1024 * 1024
    static let maxBackdropPixelDimension = 4_096
    static let maxOutputDimension = 8_192
    static let maxOutputPixels = 33_554_432

    enum BackdropValidationError: Error, Equatable {
        case invalidPath
        case symlinkRejected
        case notRegularFile
        case fileTooLarge
        case unreadable
        case invalidImage
        case unsupportedDynamicWallpaper
    }

    struct Layout: Equatable {
        /// Canvas size in points (origin bottom-left for CoreGraphics).
        let canvasSize: CGSize
        let cardRect: CGRect
        let imageRect: CGRect
        let chromeRect: CGRect?
        let outputPixelWidth: Int
        let outputPixelHeight: Int
        let pixelScale: CGFloat

        /// Top-left origin rectangle matching SwiftUI layout coordinates.
        var swiftUIImageRect: CGRect {
            CGRect(
                x: imageRect.minX,
                y: canvasSize.height - imageRect.maxY,
                width: imageRect.width,
                height: imageRect.height
            )
        }

        /// Top-left origin rectangle matching SwiftUI layout coordinates.
        var swiftUICardRect: CGRect {
            CGRect(
                x: cardRect.minX,
                y: canvasSize.height - cardRect.maxY,
                width: cardRect.width,
                height: cardRect.height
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
        let baseScaleX = CGFloat(pixelWidth) / imageSize.width
        let baseScaleY = CGFloat(pixelHeight) / imageSize.height
        let pixelScale = max(1, min(baseScaleX, baseScaleY))

        let chromeHeight = sanitized.showsWindowChrome ? ScreenshotBeautifierStyle.windowChromeHeight : 0
        let cardSize = CGSize(width: imageSize.width, height: imageSize.height + chromeHeight)
        let minCanvasWidth = cardSize.width + sanitized.padding * 2
        let minCanvasHeight = cardSize.height + sanitized.padding * 2

        let canvasSize: CGSize
        if let targetRatio = sanitized.aspectRatio.numericValue {
            let currentRatio = minCanvasWidth / minCanvasHeight
            if currentRatio < targetRatio {
                canvasSize = CGSize(width: minCanvasHeight * targetRatio, height: minCanvasHeight)
            } else {
                canvasSize = CGSize(width: minCanvasWidth, height: minCanvasWidth / targetRatio)
            }
        } else {
            canvasSize = CGSize(width: minCanvasWidth, height: minCanvasHeight)
        }

        let rawPixelWidth = canvasSize.width * pixelScale
        let rawPixelHeight = canvasSize.height * pixelScale
        let dimensionScale = min(1, CGFloat(maxDimension) / max(rawPixelWidth, rawPixelHeight))
        let pixelCount = rawPixelWidth * rawPixelHeight
        let areaScale = pixelCount > CGFloat(maxPixels) ? sqrt(CGFloat(maxPixels) / pixelCount) : 1
        let capScale = min(dimensionScale, areaScale)

        let outputPixelWidth = max(1, Int((rawPixelWidth * capScale).rounded(capScale < 1 ? .down : .toNearestOrAwayFromZero)))
        let outputPixelHeight = max(1, Int((rawPixelHeight * capScale).rounded(capScale < 1 ? .down : .toNearestOrAwayFromZero)))

        let cardOrigin = CGPoint(
            x: (canvasSize.width - cardSize.width) / 2,
            y: (canvasSize.height - cardSize.height) / 2
        )
        let cardRect = CGRect(origin: cardOrigin, size: cardSize)
        let imageRect = CGRect(origin: cardOrigin, size: imageSize)
        let chromeRect = sanitized.showsWindowChrome
            ? CGRect(x: cardRect.minX, y: cardRect.maxY - chromeHeight, width: imageSize.width, height: chromeHeight)
            : nil

        return Layout(
            canvasSize: canvasSize,
            cardRect: cardRect,
            imageRect: imageRect,
            chromeRect: chromeRect,
            outputPixelWidth: outputPixelWidth,
            outputPixelHeight: outputPixelHeight,
            pixelScale: pixelScale * capScale
        )
    }

    static func validateAndLoadBackdrop(
        at path: String,
        maxBytes: UInt64 = maxBackdropFileBytes,
        maxPixelDimension: Int = maxBackdropPixelDimension
    ) -> Result<CGImage, BackdropValidationError> {
        guard !path.isEmpty, path.hasPrefix("/") else { return .failure(.invalidPath) }

        if URL(fileURLWithPath: path).pathExtension.lowercased() == "madesktop" {
            switch resolveMADesktopAssetPath(at: path, maxBytes: min(maxBytes, maxMADesktopPlistBytes)) {
            case .failure(let error):
                return .failure(error)
            case .success(let assetPath):
                switch loadRegularImage(at: assetPath, maxBytes: maxBytes, maxPixelDimension: maxPixelDimension) {
                case .success(let image):
                    return .success(image)
                case .failure(.symlinkRejected):
                    return .failure(.symlinkRejected)
                case .failure(.fileTooLarge):
                    return .failure(.fileTooLarge)
                case .failure:
                    return .failure(.unsupportedDynamicWallpaper)
                }
            }
        }

        return loadRegularImage(at: path, maxBytes: maxBytes, maxPixelDimension: maxPixelDimension)
    }

    private static func resolveMADesktopAssetPath(
        at path: String,
        maxBytes: UInt64
    ) -> Result<String, BackdropValidationError> {
        // O_NOFOLLOW rejects symlink leaf files while permitting system parent links like /var -> /private/var.
        let descriptor = path.withCString { open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK) }
        guard descriptor >= 0 else {
            return .failure(errno == ELOOP ? .symlinkRejected : .unreadable)
        }
        defer { close(descriptor) }

        var info = stat()
        guard fstat(descriptor, &info) == 0 else { return .failure(.unreadable) }
        let fileType = info.st_mode & S_IFMT
        if fileType == S_IFDIR {
            return .failure(.unsupportedDynamicWallpaper)
        }
        guard fileType == S_IFREG else { return .failure(.notRegularFile) }
        guard info.st_size > 0 else { return .failure(.unsupportedDynamicWallpaper) }
        guard UInt64(info.st_size) <= maxBytes else { return .failure(.fileTooLarge) }

        let data: Data
        switch readFileData(descriptor: descriptor, expectedSize: Int(info.st_size), maxBytes: maxBytes) {
        case .success(let bytes):
            data = bytes
        case .failure(let error):
            return .failure(error)
        }

        guard let plist = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil) as? [String: Any],
              let assetPath = plist["thumbnailPath"] as? String,
              !assetPath.isEmpty,
              assetPath.hasPrefix("/"),
              URL(fileURLWithPath: assetPath).pathExtension.lowercased() != "madesktop"
        else { return .failure(.unsupportedDynamicWallpaper) }

        return .success(assetPath)
    }

    private static func loadRegularImage(
        at path: String,
        maxBytes: UInt64,
        maxPixelDimension: Int
    ) -> Result<CGImage, BackdropValidationError> {
        // O_NOFOLLOW rejects symlink leaf files while permitting system parent links like /var -> /private/var.
        let descriptor = path.withCString { open($0, O_RDONLY | O_NOFOLLOW | O_NONBLOCK) }
        guard descriptor >= 0 else {
            return .failure(errno == ELOOP ? .symlinkRejected : .unreadable)
        }
        defer { close(descriptor) }

        var info = stat()
        guard fstat(descriptor, &info) == 0 else { return .failure(.unreadable) }
        guard (info.st_mode & S_IFMT) == S_IFREG else { return .failure(.notRegularFile) }
        guard info.st_size > 0 else { return .failure(.invalidImage) }
        guard UInt64(info.st_size) <= maxBytes else { return .failure(.fileTooLarge) }

        let data: Data
        switch readFileData(descriptor: descriptor, expectedSize: Int(info.st_size), maxBytes: maxBytes) {
        case .success(let bytes):
            data = bytes
        case .failure(let error):
            return .failure(error)
        }

        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else {
            return .failure(.invalidImage)
        }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: max(1, maxPixelDimension),
        ]
        guard let decoded = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary),
              decoded.width > 0, decoded.height > 0
        else { return .failure(.invalidImage) }

        return .success(decoded)
    }

    private static func readFileData(
        descriptor: Int32,
        expectedSize: Int,
        maxBytes: UInt64
    ) -> Result<Data, BackdropValidationError> {
        var data = Data()
        data.reserveCapacity(expectedSize)
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        while true {
            let count = buffer.withUnsafeMutableBytes { rawBuffer in
                read(descriptor, rawBuffer.baseAddress, rawBuffer.count)
            }
            if count > 0 {
                if UInt64(data.count) + UInt64(count) > maxBytes {
                    return .failure(.fileTooLarge)
                }
                data.append(contentsOf: buffer[..<count])
            } else if count == 0 {
                return .success(data)
            } else if errno != EINTR {
                return .failure(.unreadable)
            }
        }
    }

    static func render(
        image: CGImage,
        pointSize: CGSize,
        style: ScreenshotBeautifierStyle,
        backdropImage: CGImage? = nil,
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

        let canvasBounds = CGRect(origin: .zero, size: layout.canvasSize)
        drawBackdrop(
            sanitized.backdrop,
            in: canvasBounds,
            context: context,
            preloadedImage: backdropImage
        )

        let clampedRadius = min(
            sanitized.cornerRadius,
            min(layout.cardRect.width, layout.cardRect.height) / 2
        )
        let cardPath = CGPath(
            roundedRect: layout.cardRect,
            cornerWidth: clampedRadius,
            cornerHeight: clampedRadius,
            transform: nil
        )

        if sanitized.shadowIntensity > 0 {
            let intensity = CGFloat(sanitized.shadowIntensity)
            let blur = 12 + 48 * intensity
            let offset = CGSize(width: 0, height: -(6 + 18 * intensity))
            let shadowColor = sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.12 + 0.42 * intensity)
            context.saveGState()
            // Clip outside the card so the drop shadow never bleeds beneath translucent screenshot pixels.
            context.addRect(canvasBounds.insetBy(dx: -blur * 2, dy: -blur * 2))
            context.addPath(cardPath)
            context.clip(using: .evenOdd)
            context.setShadow(offset: offset, blur: blur, color: shadowColor)
            context.setFillColor(sRGBColor(red: 0, green: 0, blue: 0, alpha: 1))
            context.addPath(cardPath)
            context.fillPath()
            context.restoreGState()
        }

        context.saveGState()
        context.addPath(cardPath)
        context.clip()
        if let chromeRect = layout.chromeRect {
            drawWindowChrome(in: chromeRect, style: sanitized.windowChromeStyle, context: context)
        }
        context.draw(image, in: layout.imageRect)
        context.restoreGState()

        if sanitized.insetBorder {
            let insetRect = layout.cardRect.insetBy(dx: 0.5, dy: 0.5)
            let insetRadius = max(0, clampedRadius - 0.5)
            let insetPath = CGPath(
                roundedRect: insetRect,
                cornerWidth: insetRadius,
                cornerHeight: insetRadius,
                transform: nil
            )
            let ringAlpha: CGFloat = sanitized.showsWindowChrome && sanitized.windowChromeStyle == .dark ? 0.20 : 0.42
            context.saveGState()
            context.addPath(insetPath)
            context.setStrokeColor(sRGBColor(red: 1, green: 1, blue: 1, alpha: ringAlpha))
            context.setLineWidth(1)
            context.strokePath()
            context.restoreGState()
        }

        guard let rendered = context.makeImage(),
              let output = ScreenshotImageRendering.preservingHeadroom(rendered, from: image)
        else { return nil }

        return Output(image: output, pointSize: layout.canvasSize, layout: layout)
    }

    private static func drawBackdrop(
        _ backdrop: ScreenshotBeautifierBackdrop,
        in bounds: CGRect,
        context: CGContext,
        preloadedImage: CGImage?
    ) {
        switch backdrop {
        case .gradient(let preset):
            drawGradient(preset, in: bounds, context: context)
        case .solid(let color):
            let clamped = color.clamped()
            context.setFillColor(sRGBColor(red: clamped.red, green: clamped.green, blue: clamped.blue, alpha: 1))
            context.fill(bounds)
        case .image(let path):
            let loaded: CGImage?
            if let preloadedImage {
                loaded = preloadedImage
            } else if case .success(let image) = validateAndLoadBackdrop(at: path) {
                loaded = image
            } else {
                loaded = nil
            }
            if let loaded {
                drawAspectFill(loaded, in: bounds, context: context)
            } else {
                drawGradient(.aurora, in: bounds, context: context)
            }
        }
    }

    private static func drawGradient(
        _ preset: ScreenshotBeautifierGradientPreset,
        in bounds: CGRect,
        context: CGContext
    ) {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let colors = preset.stops.map {
            sRGBColor(red: $0.color.red, green: $0.color.green, blue: $0.color.blue, alpha: 1)
        } as CFArray
        let locations = preset.stops.map(\.location)
        guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations) else {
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

    private static func drawAspectFill(_ image: CGImage, in bounds: CGRect, context: CGContext) {
        let imageWidth = CGFloat(image.width)
        let imageHeight = CGFloat(image.height)
        guard imageWidth > 0, imageHeight > 0 else { return }
        let scale = max(bounds.width / imageWidth, bounds.height / imageHeight)
        let drawWidth = imageWidth * scale
        let drawHeight = imageHeight * scale
        let drawRect = CGRect(
            x: bounds.midX - drawWidth / 2,
            y: bounds.midY - drawHeight / 2,
            width: drawWidth,
            height: drawHeight
        )
        context.saveGState()
        context.clip(to: bounds)
        context.draw(image, in: drawRect)
        context.restoreGState()
    }

    private static func drawWindowChrome(
        in rect: CGRect,
        style: ScreenshotBeautifierWindowChromeStyle,
        context: CGContext
    ) {
        let background: CGColor
        let divider: CGColor
        switch style {
        case .light:
            background = sRGBColor(red: 0.953, green: 0.953, blue: 0.961, alpha: 1)
            divider = sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.08)
        case .dark:
            background = sRGBColor(red: 0.169, green: 0.169, blue: 0.180, alpha: 1)
            divider = sRGBColor(red: 1, green: 1, blue: 1, alpha: 0.10)
        }
        context.setFillColor(background)
        context.fill(rect)

        context.setFillColor(divider)
        context.fill(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 0.5))

        let trafficLights: [(Double, Double, Double)] = [
            (1.0, 0.373, 0.341),
            (0.996, 0.737, 0.180),
            (0.157, 0.784, 0.251),
        ]
        let radius: CGFloat = 6
        let centerY = rect.midY
        for (index, rgb) in trafficLights.enumerated() {
            let centerX = rect.minX + 20 + CGFloat(index) * 20
            let dotRect = CGRect(x: centerX - radius, y: centerY - radius, width: radius * 2, height: radius * 2)
            context.setFillColor(sRGBColor(red: rgb.0, green: rgb.1, blue: rgb.2, alpha: 1))
            context.fillEllipse(in: dotRect)
            context.setStrokeColor(sRGBColor(red: 0, green: 0, blue: 0, alpha: 0.14))
            context.setLineWidth(0.5)
            context.strokeEllipse(in: dotRect.insetBy(dx: 0.25, dy: 0.25))
        }
    }

    private static func sRGBColor(red: Double, green: Double, blue: Double, alpha: Double) -> CGColor {
        let space = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        return CGColor(colorSpace: space, components: [red, green, blue, alpha])
            ?? CGColor(gray: 0, alpha: alpha)
    }
}
