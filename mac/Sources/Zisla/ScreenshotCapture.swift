import AppKit
import ZislaCore
import ZislaKit
import os.log
import ScreenCaptureKit
import SwiftUI

enum ScreenshotCaptureError: LocalizedError, Equatable {
    case screenUnavailable
    case windowUnavailable
    case permissionRequired

    var errorDescription: String? {
        switch self {
        case .screenUnavailable:
            "无法读取当前显示器"
        case .windowUnavailable:
            "无法读取便签关联的应用窗口"
        case .permissionRequired:
            "请在系统设置的“隐私与安全性 > 屏幕录制”中允许 zisla"
        }
    }
}

struct ScreenshotFrameDiagnostics: Equatable, Sendable {
    let api: String
    let width: Int
    let height: Int
    let bytesPerRow: Int
    let colorSpaceName: String?
    let bitmapInfo: UInt32
    let alphaInfo: UInt32
    let sampleHash: UInt64
    let uniqueSampleCount: Int

    var appearsUniform: Bool {
        uniqueSampleCount == 1
    }
}

enum ScreenshotCaptureService {
    private static let logger = Logger(
        subsystem: "dev.wzz.zisla",
        category: "ScreenshotCapture"
    )

    static func requirePermission(
        _ hasAccess: () -> Bool = CGPreflightScreenCaptureAccess
    ) throws {
        guard hasAccess() else {
            throw ScreenshotCaptureError.permissionRequired
        }
    }

    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? {
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        guard let number = screen.deviceDescription[key] as? NSNumber else { return nil }
        return CGDirectDisplayID(number.uint32Value)
    }

    /// Starting with macOS 15, `CGDisplayCreateImage` is obsolete. It still links and returns an image
    /// with the correct dimensions, but its contents may come from reclaimed video memory and appear
    /// as a solid-color overlay. Always use ScreenCaptureKit, falling back only on macOS 14.
    @MainActor
    static func capture(
        screen: NSScreen,
        includeHDR: Bool = false
    ) async throws -> (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?) {
        try requirePermission()
        guard let displayID = displayID(for: screen) else {
            throw ScreenshotCaptureError.screenUnavailable
        }
        do {
            let images = try await captureWithScreenCaptureKit(
                displayID: displayID,
                screen: screen,
                excludingProcessIdentifier: nil,
                includeHDR: includeHDR
            )
            return (NSImage(cgImage: images.sdr, size: screen.frame.size), images.sdr, images.hdr)
        } catch {
            if #unavailable(macOS 15.0) {
                guard let rawImage = CGDisplayCreateImage(displayID) else { throw error }
                let cgImage = try detachedImageAndDiagnose(
                    rawImage,
                    api: "CGDisplayCreateImage"
                )
                return (NSImage(cgImage: cgImage, size: screen.frame.size), cgImage, nil)
            }
            throw error
        }
    }

    @MainActor
    static func capture(
        screen: NSScreen,
        excludingApplicationWithProcessIdentifier processIdentifier: pid_t,
        includeHDR: Bool = false
    ) async throws -> (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?) {
        try requirePermission()
        guard let displayID = displayID(for: screen) else {
            throw ScreenshotCaptureError.screenUnavailable
        }
        let images = try await captureWithScreenCaptureKit(
            displayID: displayID,
            screen: screen,
            excludingProcessIdentifier: processIdentifier,
            includeHDR: includeHDR
        )
        return (NSImage(cgImage: images.sdr, size: screen.frame.size), images.sdr, images.hdr)
    }

    static var supportsHDRCapture: Bool {
        #if arch(arm64)
            if #available(macOS 15.0, *) { return true }
        #endif
        return false
    }

    @available(macOS 26.0, *)
    static func screenshotConfiguration(width: Int, height: Int, includeHDR: Bool) -> SCScreenshotConfiguration {
        let configuration = SCScreenshotConfiguration()
        configuration.width = width
        configuration.height = height
        configuration.showsCursor = false
        configuration.ignoreShadows = false
        configuration.ignoreClipping = false
        configuration.includeChildWindows = true
        configuration.displayIntent = .local
        configuration.dynamicRange = includeHDR ? .bothSDRAndHDR : .sdr
        return configuration
    }

    static func streamConfiguration(width: Int, height: Int, includeHDR: Bool) -> SCStreamConfiguration {
        let configuration: SCStreamConfiguration
        if #available(macOS 15.0, *), includeHDR {
            configuration = SCStreamConfiguration(preset: .captureHDRScreenshotLocalDisplay)
        } else {
            configuration = SCStreamConfiguration()
        }
        configuration.width = width
        configuration.height = height
        configuration.captureResolution = .best
        configuration.showsCursor = false
        configuration.ignoreShadowsDisplay = false
        configuration.ignoreGlobalClipDisplay = false
        if #available(macOS 14.2, *) {
            configuration.includeChildWindows = true
        }
        return configuration
    }

    @MainActor
    private static func captureWithScreenCaptureKit(
        displayID: CGDirectDisplayID,
        screen: NSScreen,
        excludingProcessIdentifier processIdentifier: pid_t?,
        includeHDR: Bool
    ) async throws -> (sdr: CGImage, hdr: CGImage?) {
        let content = try await SCShareableContent.excludingDesktopWindows(
            false,
            onScreenWindowsOnly: true
        )
        guard let display = content.displays.first(where: { $0.displayID == displayID }) else {
            throw ScreenshotCaptureError.screenUnavailable
        }
        let excludedApplications = processIdentifier.map { identifier in
            content.applications.filter { $0.processID == identifier }
        } ?? []
        let preservedWindowNumbers = Set(
            NSApp?.windows
                .filter {
                    $0.isVisible && (
                        $0 is CommandPaletteWindow
                            || ($0.windowController as? ScreenshotEditorWindowController)?.isPinnedPresentation == true
                    )
                }
                .map { CGWindowID($0.windowNumber) } ?? []
        )
        let exceptingWindows = excludedApplications.isEmpty
            ? []
            : content.windows.filter { preservedWindowNumbers.contains($0.windowID) }

        let filter = SCContentFilter(
            display: display,
            excludingApplications: excludedApplications,
            exceptingWindows: exceptingWindows
        )
        // NSScreen may become stale after display reconfiguration; a zero scale would collapse pixel dimensions.
        let scale = max(screen.backingScaleFactor, 1)
        let width = max(1, Int((screen.frame.width * scale).rounded()))
        let height = max(1, Int((screen.frame.height * scale).rounded()))
        let capturesHDR = includeHDR && supportsHDRCapture
            && screen.maximumPotentialExtendedDynamicRangeColorComponentValue > 1

        if #available(macOS 26.0, *) {
            let configuration = screenshotConfiguration(width: width, height: height, includeHDR: capturesHDR)
            let output = try await SCScreenshotManager.captureScreenshot(
                contentFilter: filter,
                configuration: configuration
            )
            guard let image = output.sdrImage else {
                throw ScreenshotCaptureError.screenUnavailable
            }
            let hdr = try output.hdrImage.map { try detachedImageAndDiagnose($0, api: "SCScreenshotConfiguration HDR") }
            return (try detachedImageAndDiagnose(image, api: "SCScreenshotConfiguration"), hdr)
        }

        let configuration = streamConfiguration(width: width, height: height, includeHDR: capturesHDR)
        let image = try await SCScreenshotManager.captureImage(
            contentFilter: filter,
            configuration: configuration
        )
        let detached = try detachedImageAndDiagnose(image, api: "SCStreamConfiguration")
        if capturesHDR {
            guard let sdr = ScreenshotImageRendering.sdrImage(from: detached) else {
                throw ScreenshotCaptureError.screenUnavailable
            }
            return (sdr, detached)
        }
        return (detached, nil)
    }

    @available(macOS 14.0, *)
    private static func detachedImageAndDiagnose(
        _ image: CGImage,
        api: String
    ) throws -> CGImage {
        let diagnostics = frameDiagnostics(for: image, api: api)
        logger.info(
            "capture api=\(diagnostics.api, privacy: .public) size=\(diagnostics.width)x\(diagnostics.height, privacy: .public) bytesPerRow=\(diagnostics.bytesPerRow, privacy: .public) colorSpace=\(diagnostics.colorSpaceName ?? "unknown", privacy: .public) bitmapInfo=\(diagnostics.bitmapInfo, privacy: .public) alphaInfo=\(diagnostics.alphaInfo, privacy: .public) sampleUnique=\(diagnostics.uniqueSampleCount, privacy: .public) sampleHash=\(String(diagnostics.sampleHash, radix: 16), privacy: .public)"
        )
        if diagnostics.appearsUniform {
            logger.warning(
                "capture frame appears uniform; preserving frame for diagnosis api=\(diagnostics.api, privacy: .public) sampleHash=\(String(diagnostics.sampleHash, radix: 16), privacy: .public)"
            )
        }
        guard let detached = detachedImage(from: image) else {
            throw ScreenshotCaptureError.screenUnavailable
        }
        return detached
    }

    static func detachedImage(from image: CGImage) -> CGImage? {
        guard image.width > 0, image.height > 0 else { return nil }
        let (bytesPerRow, overflow) = image.width.multipliedReportingOverflow(
            by: ScreenshotImageRendering.isHDR(image) ? 8 : 4
        )
        guard !overflow else { return nil }
        let (_, byteCountOverflow) = bytesPerRow.multipliedReportingOverflow(by: image.height)
        guard !byteCountOverflow else { return nil }
        guard let context = ScreenshotImageRendering.bitmapContext(
            width: image.width, height: image.height, matching: image
        ) else { return nil }
        context.interpolationQuality = .none
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        guard let detached = context.makeImage() else { return nil }
        return ScreenshotImageRendering.preservingHeadroom(detached, from: image)
    }

    static func frameDiagnostics(
        for image: CGImage,
        api: String
    ) -> ScreenshotFrameDiagnostics {
        let sampleWidth = min(max(image.width, 0), 8)
        let sampleHeight = min(max(image.height, 0), 8)
        var sampleBytes = [UInt8](repeating: 0, count: max(sampleWidth * sampleHeight * 4, 1))
        if sampleWidth > 0, sampleHeight > 0,
           let context = CGContext(
               data: &sampleBytes,
               width: sampleWidth,
               height: sampleHeight,
               bitsPerComponent: 8,
               bytesPerRow: sampleWidth * 4,
               space: CGColorSpaceCreateDeviceRGB(),
               bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
           ) {
            context.interpolationQuality = .none
            context.draw(
                image,
                in: CGRect(x: 0, y: 0, width: sampleWidth, height: sampleHeight)
            )
        }

        var hash: UInt64 = 1_469_598_103_934_665_603
        var colors = Set<UInt32>()
        for offset in stride(from: 0, to: sampleBytes.count, by: 4) {
            guard offset + 3 < sampleBytes.count else { break }
            let red = UInt32(sampleBytes[offset])
            let green = UInt32(sampleBytes[offset + 1])
            let blue = UInt32(sampleBytes[offset + 2])
            let alpha = UInt32(sampleBytes[offset + 3])
            colors.insert((red << 24) | (green << 16) | (blue << 8) | alpha)
            for byte in sampleBytes[offset...offset + 3] {
                hash ^= UInt64(byte)
                hash &*= 1_099_511_628_211
            }
        }

        return ScreenshotFrameDiagnostics(
            api: api,
            width: image.width,
            height: image.height,
            bytesPerRow: image.bytesPerRow,
            colorSpaceName: image.colorSpace?.name as String?,
            bitmapInfo: image.bitmapInfo.rawValue,
            alphaInfo: image.alphaInfo.rawValue,
            sampleHash: hash,
            uniqueSampleCount: colors.count
        )
    }

    static func image(from cgImage: CGImage, cropInScreenPoints rect: CGRect, screenSize: CGSize) -> NSImage? {
        let scaleX = CGFloat(cgImage.width) / max(screenSize.width, 1)
        let scaleY = CGFloat(cgImage.height) / max(screenSize.height, 1)
        let normalized = rect.standardized.intersection(CGRect(origin: .zero, size: screenSize))
        guard normalized.width >= 2, normalized.height >= 2 else { return nil }
        let cropRect = CGRect(
            x: normalized.minX * scaleX,
            y: normalized.minY * scaleY,
            width: normalized.width * scaleX,
            height: normalized.height * scaleY
        ).integral.intersection(CGRect(x: 0, y: 0, width: cgImage.width, height: cgImage.height))
        guard let cropped = cgImage.cropping(to: cropRect),
              let output = ScreenshotImageRendering.preservingHeadroom(cropped, from: cgImage)
        else { return nil }
        return NSImage(
            cgImage: output,
            size: CGSize(width: normalized.width, height: normalized.height)
        )
    }

    static func pixelColor(
        at point: CGPoint,
        in cgImage: CGImage,
        screenSize: CGSize
    ) -> ScreenshotRGBA? {
        ScreenshotPixelSampler(cgImage: cgImage)?.color(at: point, screenSize: screenSize)
    }
}

// Create the buffer only once when entering screenshot mode to avoid redrawing the entire screen during repeated hover color sampling.
final class ScreenshotPixelSampler {
    private let pixels: [UInt8]
    private let width: Int
    private let height: Int
    private let bytesPerRow: Int

    init?(cgImage: CGImage) {
        let sourceWidth = cgImage.width
        let sourceHeight = cgImage.height
        guard sourceWidth > 0, sourceHeight > 0 else { return nil }
        let (sourceBytesPerRow, rowOverflow) = sourceWidth.multipliedReportingOverflow(by: 4)
        guard !rowOverflow else { return nil }
        let (byteCount, byteCountOverflow) = sourceBytesPerRow.multipliedReportingOverflow(by: sourceHeight)
        guard !byteCountOverflow else { return nil }

        width = sourceWidth
        height = sourceHeight
        bytesPerRow = sourceBytesPerRow

        var buffer = [UInt8](repeating: 0, count: byteCount)
        guard let context = CGContext(
            data: &buffer,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: bytesPerRow,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        pixels = buffer
    }

    func color(at point: CGPoint, screenSize: CGSize) -> ScreenshotRGBA? {
        guard screenSize.width > 0, screenSize.height > 0,
              point.x >= 0, point.y >= 0,
              point.x < screenSize.width, point.y < screenSize.height,
              width > 0, height > 0
        else { return nil }

        let x = min(
            max(Int((point.x / screenSize.width * CGFloat(width)).rounded(.down)), 0),
            width - 1
        )
        let y = min(
            max(Int((point.y / screenSize.height * CGFloat(height)).rounded(.down)), 0),
            height - 1
        )
        let (rowOffset, rowOverflow) = y.multipliedReportingOverflow(by: bytesPerRow)
        let (columnOffset, columnOverflow) = x.multipliedReportingOverflow(by: 4)
        let (offset, offsetOverflow) = rowOffset.addingReportingOverflow(columnOffset)
        let (endOffset, endOverflow) = offset.addingReportingOverflow(3)
        guard !rowOverflow, !columnOverflow, !offsetOverflow, !endOverflow,
              offset >= 0, endOffset < pixels.count else { return nil }
        return ScreenshotRGBA(
            red: CGFloat(pixels[offset]) / 255,
            green: CGFloat(pixels[offset + 1]) / 255,
            blue: CGFloat(pixels[offset + 2]) / 255,
            alpha: CGFloat(pixels[offset + 3]) / 255
        )
    }
}

extension ScreenshotRGBA {
    var hex: String {
        let components = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", components[0], components[1], components[2])
    }

    var rgbText: String {
        let components = [red, green, blue].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return "R " + String(components[0])
            + "  G " + String(components[1])
            + "  B " + String(components[2])
    }
}

struct ScreenshotCaptureResult {
    let image: NSImage
    let selectionRect: CGRect
    let screenImage: NSImage
    let screenCGImage: CGImage
    let screen: NSScreen
    var hdrScreenCGImage: CGImage? = nil
}

struct ScreenshotBackingImage: NSViewRepresentable {
    let image: NSImage
    var preservesHDR = false
    var opacity: CGFloat = 1

    func makeNSView(context: Context) -> ScreenshotBackingImageView {
        let imageView = ScreenshotBackingImageView()
        imageView.imageAlignment = .alignCenter
        imageView.imageFrameStyle = .none
        imageView.imageScaling = .scaleAxesIndependently
        return imageView
    }

    func updateNSView(_ imageView: ScreenshotBackingImageView, context: Context) {
        imageView.update(image: image, preservesHDR: preservesHDR, opacity: opacity)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: ScreenshotBackingImageView, context: Context) -> CGSize? {
        proposal.replacingUnspecifiedDimensions(by: image.size)
    }
}

@MainActor
final class ScreenshotBackingImageView: NSImageView {
    let hdrLayer = CALayer()
    private var imageSize = CGSize.zero

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        hdrLayer.contentsGravity = .resize
        hdrLayer.isHidden = true
        layer?.addSublayer(hdrLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var intrinsicContentSize: NSSize { imageSize }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        hdrLayer.frame = bounds
        hdrLayer.contentsScale = window?.backingScaleFactor ?? 1
        CATransaction.commit()
    }

    func update(image: NSImage, preservesHDR: Bool, opacity: CGFloat) {
        imageSize = image.size
        invalidateIntrinsicContentSize()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if preservesHDR, let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
           ScreenshotImageRendering.isHDR(cgImage) {
            self.image = nil
            alphaValue = 1
            hdrLayer.contents = cgImage
            hdrLayer.opacity = Float(opacity)
            hdrLayer.isHidden = false
        } else {
            self.image = image
            alphaValue = opacity
            hdrLayer.contents = nil
            hdrLayer.isHidden = true
        }
        if #available(macOS 26.0, *) {
            hdrLayer.preferredDynamicRange = hdrLayer.isHidden ? .standard : .high
        } else {
            hdrLayer.wantsExtendedDynamicRangeContent = !hdrLayer.isHidden
        }
        if #available(macOS 15.0, *) {
            // Local-display captures are already mapped by WindowServer; another tone curve changes their appearance.
            hdrLayer.toneMapMode = .never
        }
        CATransaction.commit()
        needsLayout = true
    }
}

@MainActor
final class ScreenshotSelectionHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum ScreenshotSelectionHandle: CaseIterable, Hashable {
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left
}

enum ScreenshotSelectionGeometry {
    static let minimumLength: CGFloat = 24

    static func resized(
        _ rect: CGRect,
        using handle: ScreenshotSelectionHandle,
        translation: CGSize,
        within bounds: CGRect
    ) -> CGRect {
        let source = rect.standardized.intersection(bounds)
        var minX = source.minX
        var maxX = source.maxX
        var minY = source.minY
        var maxY = source.maxY

        switch handle {
        case .topLeft, .left, .bottomLeft:
            minX = min(max(source.minX + translation.width, bounds.minX), source.maxX - minimumLength)
        case .topRight, .right, .bottomRight:
            maxX = max(min(source.maxX + translation.width, bounds.maxX), source.minX + minimumLength)
        case .top, .bottom:
            break
        }

        switch handle {
        case .topLeft, .top, .topRight:
            minY = min(max(source.minY + translation.height, bounds.minY), source.maxY - minimumLength)
        case .bottomLeft, .bottom, .bottomRight:
            maxY = max(min(source.maxY + translation.height, bounds.maxY), source.minY + minimumLength)
        case .left, .right:
            break
        }

        return CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
    }

    static func position(of handle: ScreenshotSelectionHandle, in rect: CGRect) -> CGPoint {
        switch handle {
        case .topLeft: CGPoint(x: rect.minX, y: rect.minY)
        case .top: CGPoint(x: rect.midX, y: rect.minY)
        case .topRight: CGPoint(x: rect.maxX, y: rect.minY)
        case .right: CGPoint(x: rect.maxX, y: rect.midY)
        case .bottomRight: CGPoint(x: rect.maxX, y: rect.maxY)
        case .bottom: CGPoint(x: rect.midX, y: rect.maxY)
        case .bottomLeft: CGPoint(x: rect.minX, y: rect.maxY)
        case .left: CGPoint(x: rect.minX, y: rect.midY)
        }
    }

    /// Estimated badge size used to determine whether it fits outside the selection.
    static let badgeEstimatedSize = CGSize(width: 104, height: 27)

    /// Places the badge outside the selection's lower-right edge, falling back inside when needed.
    static func badgePosition(
        for selection: CGRect,
        in bounds: CGSize,
        badgeSize: CGSize = badgeEstimatedSize
    ) -> CGPoint {
        let badge = badgeSize
        let gap: CGFloat = 8
        let rect = selection.standardized

        // Prefer the outside right edge, falling back inside when it does not fit.
        let outsideCenterX = rect.maxX + gap + badge.width / 2
        let fitsOutside = outsideCenterX + badge.width / 2 <= bounds.width
        let centerX: CGFloat
        if fitsOutside {
            centerX = outsideCenterX
        } else {
            centerX = max(badge.width / 2, rect.maxX - gap - badge.width / 2)
        }

        // Align the badge bottom with the selection and clamp it to the screen bounds.
        let preferredCenterY = rect.maxY - badge.height / 2
        let centerY = min(
            max(badge.height / 2, preferredCenterY),
            bounds.height - badge.height / 2
        )

        return CGPoint(x: centerX, y: centerY)
    }
}

enum ScreenshotSnapTargetGeometry {
    static func localRect(_ rect: CGRect, in displayBounds: CGRect) -> CGRect? {
        let localBounds = CGRect(origin: .zero, size: displayBounds.size)
        let local = rect.standardized
            .offsetBy(dx: -displayBounds.minX, dy: -displayBounds.minY)
            .intersection(localBounds)
        return local.width >= 2 && local.height >= 2 ? local : nil
    }

    static func globalPoint(_ point: CGPoint, in displayBounds: CGRect) -> CGPoint {
        CGPoint(x: displayBounds.minX + point.x, y: displayBounds.minY + point.y)
    }

    static func target(
        at point: CGPoint,
        component: CGRect? = nil,
        in rects: [CGRect]
    ) -> CGRect? {
        if let component, component.contains(point) { return component }
        return rects.first { $0.contains(point) }
    }
}

struct ScreenshotSnapTargetProcessTracker {
    private(set) var lastExternalProcess: pid_t?

    mutating func target(
        frontmost: pid_t?,
        currentProcess: pid_t
    ) -> pid_t? {
        guard let frontmost else { return lastExternalProcess }
        guard frontmost != currentProcess else { return lastExternalProcess }
        lastExternalProcess = frontmost
        return frontmost
    }
}

struct ScreenshotWindowCandidate: Equatable {
    let rect: CGRect
    let layer: Int
    let alpha: Double
    let ownerProcessIdentifier: pid_t?
    var isPinnedScreenshot = false
}

enum ScreenshotSnapTargetProvider {
    @MainActor
    static func windowRects(on screen: NSScreen) -> [CGRect] {
        guard let displayID = ScreenshotCaptureService.displayID(for: screen) else { return [] }
        let displayBounds = CGDisplayBounds(displayID)
        let localBounds = CGRect(origin: .zero, size: displayBounds.size)
        return filteredWindowRects(
            windowCandidates(),
            within: displayBounds
        )
        .compactMap { ScreenshotSnapTargetGeometry.localRect($0, in: displayBounds) }
        .filter { !isFullDisplayWindow($0, within: localBounds) }
    }

    @MainActor
    private static func windowCandidates() -> [ScreenshotWindowCandidate] {
        guard let windows = CGWindowListCopyWindowInfo(
            [.optionOnScreenOnly, .excludeDesktopElements],
            kCGNullWindowID
        ) as? [[String: Any]] else { return [] }

        return windows.compactMap { window -> ScreenshotWindowCandidate? in
            guard let bounds = window[kCGWindowBounds as String] as? NSDictionary,
                  let rect = CGRect(dictionaryRepresentation: bounds as CFDictionary)
            else { return nil }
            let nsWindow = (window[kCGWindowNumber as String] as? NSNumber).flatMap {
                NSApp?.window(withWindowNumber: $0.intValue)
            }
            let controller = nsWindow?.windowController as? ScreenshotEditorWindowController
            return ScreenshotWindowCandidate(
                rect: rect,
                layer: (window[kCGWindowLayer as String] as? NSNumber)?.intValue ?? 0,
                alpha: (window[kCGWindowAlpha as String] as? NSNumber)?.doubleValue ?? 1,
                ownerProcessIdentifier: (window[kCGWindowOwnerPID as String] as? NSNumber).map { $0.int32Value },
                isPinnedScreenshot: controller?.isPinnedPresentation == true || nsWindow is CommandPaletteWindow
            )
        }
    }

    static func filteredWindowRects(
        _ candidates: [ScreenshotWindowCandidate],
        excludingProcessIdentifier processIdentifier: pid_t? = nil,
        within displayBounds: CGRect? = nil
    ) -> [CGRect] {
        candidates.compactMap { candidate in
            guard candidate.layer == 0 || candidate.isPinnedScreenshot,
                  candidate.alpha > 0.01,
                  candidate.rect.width >= 40,
                  candidate.rect.height >= 30,
                  processIdentifier == nil || candidate.ownerProcessIdentifier != processIdentifier
            else { return nil }
            if let displayBounds,
               isFullDisplayWindow(candidate.rect, within: displayBounds) {
                return nil
            }
            return candidate.rect
        }
    }

    static func frontmostWindowProcessIdentifier(
        at localPoint: CGPoint,
        in candidates: [ScreenshotWindowCandidate],
        within displayBounds: CGRect
    ) -> pid_t? {
        let point = ScreenshotSnapTargetGeometry.globalPoint(localPoint, in: displayBounds)
        let currentProcess = ProcessInfo.processInfo.processIdentifier
        return candidates.first {
            // Our capture overlays cover the screen without owning the application underneath.
            $0.alpha > 0.01
                && ($0.layer == 0 || $0.isPinnedScreenshot || $0.ownerProcessIdentifier != currentProcess)
                && $0.rect.contains(point)
        }?.ownerProcessIdentifier
    }

    private static func isFullDisplayWindow(_ rect: CGRect, within displayBounds: CGRect) -> Bool {
        let local = rect.standardized.intersection(displayBounds)
        guard local.width > 0, local.height > 0 else { return false }
        return local.width >= displayBounds.width * 0.98
            && local.height >= displayBounds.height * 0.98
    }

    @MainActor
    static func accessibilityRect(
        at localPoint: CGPoint,
        processIdentifier: pid_t,
        displayBounds: CGRect
    ) -> CGRect? {
        guard AXIsProcessTrusted(), processIdentifier > 0 else { return nil }
        // Per-application AX queries can hit elements behind another application's window.
        guard frontmostWindowProcessIdentifier(
            at: localPoint,
            in: windowCandidates(),
            within: displayBounds
        ) == processIdentifier else { return nil }
        let application = AXUIElementCreateApplication(processIdentifier)
        AXUIElementSetMessagingTimeout(application, 0.05)
        let point = ScreenshotSnapTargetGeometry.globalPoint(localPoint, in: displayBounds)
        var element: AXUIElement?
        guard AXUIElementCopyElementAtPosition(
                  application,
                  Float(point.x),
                  Float(point.y),
                  &element
              ) == .success,
              let element,
              let frame = frame(of: element)
        else { return nil }
        guard let local = ScreenshotSnapTargetGeometry.localRect(frame, in: displayBounds) else {
            return nil
        }
        let displaySize = displayBounds.size
        guard local.width < displaySize.width * 0.98
            || local.height < displaySize.height * 0.98
        else {
            return nil
        }
        return local
    }

    private static func frame(of element: AXUIElement) -> CGRect? {
        var positionRef: CFTypeRef?
        var sizeRef: CFTypeRef?
        guard AXUIElementCopyAttributeValue(
                  element,
                  kAXPositionAttribute as CFString,
                  &positionRef
              ) == .success,
              AXUIElementCopyAttributeValue(
                  element,
                  kAXSizeAttribute as CFString,
                  &sizeRef
              ) == .success,
              let positionRef,
              let sizeRef,
              CFGetTypeID(positionRef) == AXValueGetTypeID(),
              CFGetTypeID(sizeRef) == AXValueGetTypeID()
        else { return nil }

        var position = CGPoint.zero
        var size = CGSize.zero
        let positionValue = unsafeDowncast(positionRef, to: AXValue.self)
        let sizeValue = unsafeDowncast(sizeRef, to: AXValue.self)
        guard AXValueGetValue(positionValue, .cgPoint, &position),
              AXValueGetValue(sizeValue, .cgSize, &size)
        else { return nil }
        return CGRect(origin: position, size: size)
    }
}

@MainActor
final class ScreenshotSelectionPanel: NSPanel {
    var onCancel: (() -> Void)?
    var onCopyColor: (() -> Void)?
    var currentColor: ScreenshotRGBA?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if Self.isCopyColorEvent(event) {
            onCopyColor?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if Self.isCopyColorEvent(event) {
            onCopyColor?()
            return
        }
        super.keyDown(with: event)
    }

    private static func isCopyColorEvent(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        return modifiers.isEmpty && event.charactersIgnoringModifiers?.lowercased() == "c"
    }
}

@MainActor
final class ScreenshotColorCopyFeedback: ObservableObject {
    @Published private(set) var copiedColor: ScreenshotRGBA?
    private var dismissWorkItem: DispatchWorkItem?

    func show(for color: ScreenshotRGBA) {
        dismissWorkItem?.cancel()
        copiedColor = color
        let workItem = DispatchWorkItem { [weak self] in
            self?.copiedColor = nil
        }
        dismissWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: workItem)
    }

}

@MainActor
final class ScreenshotSelectionController: NSObject, NSWindowDelegate {
    typealias CaptureScreen = @MainActor (NSScreen) async throws -> (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?)
    typealias PresentPanels = @MainActor ([ScreenshotSelectionPanel]) -> Void
    typealias WillPresentPanels = @MainActor () async -> Void
    typealias SnapTargets = (NSScreen) -> [CGRect]

    private var panels: [ScreenshotSelectionPanel] = []
    private var didFinish = false
    private var didRequestPermission = false
    private var isPreparingPanels = false
    /// Asynchronous capture allows overlapping starts; use a session ID to discard stale captures.
    private var startSessionID = 0
    private var colorCopyMonitor: Any?
    private let captureScreen: CaptureScreen
    private let presentPanels: PresentPanels
    private let snapTargets: SnapTargets
    private let capturedProcessIdentifier: pid_t?

    var onCaptured: ((ScreenshotCaptureResult) -> Void)?
    var onCancelled: (() -> Void)?
    var onSelectionWillPresent: WillPresentPanels?
    var selectionWindowCount: Int { panels.count }

    init(
        capturedProcessIdentifier: pid_t? = nil,
        captureScreen: @escaping CaptureScreen = { try await ScreenshotCaptureService.capture(screen: $0, includeHDR: true) },
        presentPanels: @escaping PresentPanels = ScreenshotSelectionController.present,
        snapTargets: @escaping SnapTargets = {
            ScreenshotSnapTargetProvider.windowRects(on: $0)
        }
    ) {
        self.capturedProcessIdentifier = capturedProcessIdentifier
        self.captureScreen = captureScreen
        self.presentPanels = presentPanels
        self.snapTargets = snapTargets
    }

    func start(on screen: NSScreen) async {
        await start(on: [screen])
    }

    func start(on screens: [NSScreen]) async {
        didFinish = false
        isPreparingPanels = false
        closePanels()
        startSessionID += 1
        let sessionID = startSessionID
        guard !screens.isEmpty else {
            didFinish = true
            onCancelled?()
            return
        }

        var captures: [(screen: NSScreen, image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?)] = []
        do {
            for screen in screens {
                guard sessionID == startSessionID, !didFinish else { return }
                let capture = try await captureScreen(screen)
                guard sessionID == startSessionID, !didFinish else { return }
                captures.append((screen, capture.image, capture.cgImage, capture.hdrCGImage))
            }
        } catch {
            guard sessionID == startSessionID, !didFinish else { return }
            if case ScreenshotCaptureError.permissionRequired = error,
               !didRequestPermission {
                didRequestPermission = true
                if CGRequestScreenCaptureAccess() {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                    guard sessionID == startSessionID, !didFinish else { return }
                    await start(on: screens)
                    return
                }
            }
            didFinish = true
            onCancelled?()
            presentCaptureError(error)
            return
        }
        didRequestPermission = false
        // Another capture may have started in the meantime; do not present an overlay for this stale capture.
        guard sessionID == startSessionID, !didFinish else { return }

        isPreparingPanels = true
        if let onSelectionWillPresent {
            await onSelectionWillPresent()
        }
        guard sessionID == startSessionID, !didFinish else {
            if sessionID == startSessionID {
                isPreparingPanels = false
            }
            return
        }
        panels = captures.map { capture in
            let copyFeedback = ScreenshotColorCopyFeedback()
            let displayBounds = ScreenshotCaptureService.displayID(for: capture.screen)
                .map(CGDisplayBounds)
                ?? CGRect(origin: .zero, size: capture.screen.frame.size)
            let panel = ScreenshotSelectionPanel(
                contentRect: ScreenshotWindowGeometry.localContentRect(
                    for: capture.screen.frame,
                    on: capture.screen.frame
                ),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: capture.screen
            )
            panel.isReleasedWhenClosed = false
            panel.isOpaque = false
            panel.backgroundColor = .clear
            panel.hasShadow = false
            panel.level = .screenSaver
            panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            panel.hidesOnDeactivate = false
            panel.delegate = self
            panel.onCancel = { [weak self] in self?.cancel() }
            panel.onCopyColor = { [weak panel] in
                guard let color = panel?.currentColor else { return }
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                pasteboard.setString(color.hex, forType: .string)
                copyFeedback.show(for: color)
            }
            panel.contentView = ScreenshotSelectionHostingView(
                rootView: ScreenshotSelectionView(
                    image: capture.hdrCGImage.map { NSImage(cgImage: $0, size: capture.image.size) } ?? capture.image,
                    cgImage: capture.cgImage,
                    onCancel: { [weak self] in self?.cancel() },
                    onSelection: { [weak self] rect in
                        self?.finish(
                            selection: rect,
                            on: capture.screen,
                            screenImage: capture.image,
                            screenCGImage: capture.cgImage,
                            hdrScreenCGImage: capture.hdrCGImage
                        )
                    },
                    snapTarget: { point in
                        let component = self.capturedProcessIdentifier.flatMap { processIdentifier in
                            ScreenshotSnapTargetProvider.accessibilityRect(
                                at: point,
                                processIdentifier: processIdentifier,
                                displayBounds: displayBounds
                            )
                        }
                        return ScreenshotSnapTargetGeometry.target(
                            at: point,
                            component: component,
                            in: self.snapTargets(capture.screen)
                        )
                    },
                    onColorChange: { [weak panel] color in
                        panel?.currentColor = color
                    },
                    copyFeedback: copyFeedback
                )
            )
            panel.setFrame(capture.screen.frame, display: true)
            return panel
        }
        isPreparingPanels = false
        presentPanels(panels)
        installColorCopyMonitor()
    }

    func cancel() {
        guard !didFinish, (!panels.isEmpty || isPreparingPanels) else { return }
        didFinish = true
        startSessionID += 1
        isPreparingPanels = false
        closePanels()
        onCancelled?()
    }

    func windowWillClose(_ notification: Notification) {
        guard let closingPanel = notification.object as? ScreenshotSelectionPanel,
              panels.contains(where: { $0 === closingPanel }),
              !didFinish
        else { return }
        didFinish = true
        panels.removeAll { $0 === closingPanel }
        closingPanel.onCancel = nil
        closingPanel.delegate = nil
        closePanels()
        onCancelled?()
    }

    private func finish(
        selection rect: CGRect,
        on screen: NSScreen,
        screenImage: NSImage,
        screenCGImage: CGImage,
        hdrScreenCGImage: CGImage?
    ) {
        guard !didFinish else { return }
        let screenBounds = CGRect(origin: .zero, size: screen.frame.size)
        let normalized = rect.standardized.intersection(screenBounds)
        guard let image = ScreenshotCaptureService.image(
            from: screenCGImage,
            cropInScreenPoints: normalized,
            screenSize: screen.frame.size
        ) else {
            cancel()
            return
        }
        didFinish = true
        closePanels()
        onCaptured?(ScreenshotCaptureResult(
            image: image,
            selectionRect: normalized,
            screenImage: screenImage,
            screenCGImage: screenCGImage,
            screen: screen,
            hdrScreenCGImage: hdrScreenCGImage
        ))
    }

    private func closePanels() {
        if let colorCopyMonitor {
            NSEvent.removeMonitor(colorCopyMonitor)
            self.colorCopyMonitor = nil
        }
        let panelsToClose = panels
        panels.removeAll()
        for panel in panelsToClose {
            panel.delegate = nil
            panel.onCancel = nil
            panel.onCopyColor = nil
            panel.currentColor = nil
            panel.orderOut(nil)
            panel.contentView = nil
            panel.close()
        }
    }

    private func installColorCopyMonitor() {
        guard colorCopyMonitor == nil else { return }
        colorCopyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            let modifiers = event.modifierFlags
                .intersection(.deviceIndependentFlagsMask)
                .subtracting([.capsLock, .numericPad, .function])
            guard modifiers.isEmpty,
                  event.charactersIgnoringModifiers?.lowercased() == "c"
            else { return event }
            self?.copyColor(at: NSEvent.mouseLocation)
            return nil
        }
    }

    private func copyColor(at location: CGPoint) {
        let panel = panels.first(where: { $0.frame.contains(location) })
            ?? panels.first(where: { $0.isKeyWindow })
        panel?.onCopyColor?()
    }

    private static func present(_ panels: [ScreenshotSelectionPanel]) {
        for (index, panel) in panels.enumerated() {
            if index == 0 {
                panel.makeKeyAndOrderFront(nil)
            } else {
                panel.orderFrontRegardless()
            }
        }
        NSApp.activate(ignoringOtherApps: true)
    }

    private func presentCaptureError(_ error: Error) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppLocalization.text("截图失败")
        alert.informativeText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        alert.addButton(withTitle: AppLocalization.text("好"))
        alert.runModal()
    }
}

struct ScreenshotSelectionView: View {
    let image: NSImage?
    let cgImage: CGImage?
    let onCancel: () -> Void
    let onSelection: (CGRect) -> Void
    var snapTarget: (CGPoint) -> CGRect? = { _ in nil }
    var onColorChange: (ScreenshotRGBA?) -> Void = { _ in }
    @ObservedObject private var copyFeedback: ScreenshotColorCopyFeedback

    private let pixelSampler: ScreenshotPixelSampler?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var startPoint: CGPoint?
    @State private var selection = CGRect.zero
    @State private var snapSelection: CGRect?
    @State private var hoverColor: ScreenshotRGBA?
    @State private var hoverPoint: CGPoint?
    @State private var lastSnapQueryDate: Date?
    @State private var lastSnapQueryPoint: CGPoint?

    init(
        image: NSImage?,
        cgImage: CGImage?,
        onCancel: @escaping () -> Void,
        onSelection: @escaping (CGRect) -> Void,
        snapTarget: @escaping (CGPoint) -> CGRect? = { _ in nil },
        onColorChange: @escaping (ScreenshotRGBA?) -> Void = { _ in },
        copyFeedback: ScreenshotColorCopyFeedback = ScreenshotColorCopyFeedback()
    ) {
        self.image = image
        self.cgImage = cgImage
        self.onCancel = onCancel
        self.onSelection = onSelection
        self.snapTarget = snapTarget
        self.onColorChange = onColorChange
        self.copyFeedback = copyFeedback
        pixelSampler = cgImage.flatMap { ScreenshotPixelSampler(cgImage: $0) }
    }

    var body: some View {
        GeometryReader { proxy in
            let displayedSelection = startPoint == nil ? snapSelection ?? selection : selection
            ZStack(alignment: .topLeading) {
                Group {
                    if let image {
                        ScreenshotBackingImage(image: image, preservesHDR: true)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    } else {
                        Color.black
                    }

                    Color.black.opacity(0.44)

                    if displayedSelection.width > 1, displayedSelection.height > 1, let image {
                        let snapAnimation: Animation? = (!reduceMotion && startPoint == nil) ? ZislaMotion.hover : nil
                        ScreenshotBackingImage(image: image, preservesHDR: true)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .mask {
                                Rectangle()
                                    .frame(width: displayedSelection.width, height: displayedSelection.height)
                                    .position(x: displayedSelection.midX, y: displayedSelection.midY)
                                    .animation(snapAnimation, value: displayedSelection)
                            }

                        ScreenshotSelectionBorderFrame(
                            rect: displayedSelection,
                            isSnapping: startPoint == nil
                        )
                        .animation(snapAnimation, value: displayedSelection)

                        ScreenshotSelectionSizeBadge(
                            selection: displayedSelection,
                            bounds: proxy.size
                        )
                    }
                }
                .allowsHitTesting(false)

                VStack {
                    HStack(spacing: 10) {
                        Text(AppLocalization.text("拖动选择截图区域"))
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Button(action: onCancel) {
                            Label(AppLocalization.text("取消"), systemImage: "xmark")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 14)
                    .foregroundStyle(.white)
                    Spacer()
                }
                if let hoverColor, let hoverPoint {
                    hoverColorBadge(
                        hoverColor,
                        isCopied: copyFeedback.copiedColor == hoverColor,
                        near: hoverPoint,
                        in: proxy.size
                    )
                }
            }
            .contentShape(Rectangle())
            .gesture(selectionGesture)
            .simultaneousGesture(
                TapGesture(count: 2)
                    .exclusively(before: TapGesture())
                    .onEnded { gesture in
                        switch gesture {
                        case .first:
                            onSelection(CGRect(origin: .zero, size: proxy.size))
                        case .second:
                            if let snapSelection { onSelection(snapSelection) }
                        }
                    }
            )
            .onContinuousHover { phase in
                guard startPoint == nil else { return }
                switch phase {
                case .active(let point):
                    let now = Date()
                    let movedDistance = lastSnapQueryPoint.map {
                        hypot(point.x - $0.x, point.y - $0.y)
                    } ?? .infinity
                    if lastSnapQueryDate == nil
                        || now.timeIntervalSince(lastSnapQueryDate ?? .distantPast) >= 0.05
                        || movedDistance >= 12 {
                        snapSelection = snapTarget(point)
                        lastSnapQueryDate = now
                        lastSnapQueryPoint = point
                    }
                    hoverColor = pixelSampler?.color(at: point, screenSize: proxy.size)
                        ?? cgImage.flatMap {
                            ScreenshotCaptureService.pixelColor(
                                at: point,
                                in: $0,
                                screenSize: proxy.size
                            )
                        }
                    hoverPoint = point
                    onColorChange(hoverColor)
                case .ended:
                    snapSelection = nil
                    hoverColor = nil
                    hoverPoint = nil
                    lastSnapQueryDate = nil
                    lastSnapQueryPoint = nil
                    onColorChange(nil)
                }
            }
        }
        .ignoresSafeArea()
    }

    func hoverColorBadge(
        _ color: ScreenshotRGBA,
        isCopied: Bool,
        near point: CGPoint,
        in size: CGSize
    ) -> some View {
        ScreenshotHoverColorBadgeLayout(point: point) {
            HStack(spacing: 6) {
                Circle()
                    .fill(color.swiftUIColor)
                    .frame(width: 14, height: 14)
                    .overlay(Circle().stroke(.white.opacity(0.8), lineWidth: 1))
                Text(color.hex)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white)
                Text(color.rgbText)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.8))
                if isCopied {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(AppLocalization.text("已复制"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.green)
                } else {
                    Text(AppLocalization.text("按下 C 复制颜色"))
                        .font(.system(size: 10))
                        .foregroundStyle(.white.opacity(0.8))
                }
            }
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(.black.opacity(0.68), in: Capsule())
        }
        .frame(width: size.width, height: size.height)
        .allowsHitTesting(false)
    }

    private var selectionGesture: some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { value in
                let origin = startPoint ?? value.startLocation
                if startPoint == nil {
                    startPoint = origin
                    snapSelection = nil
                }
                selection = CGRect(
                    x: min(origin.x, value.location.x),
                    y: min(origin.y, value.location.y),
                    width: abs(value.location.x - origin.x),
                    height: abs(value.location.y - origin.y)
                )
            }
            .onEnded { _ in
                defer { startPoint = nil }
                guard selection.width > 2, selection.height > 2 else { return }
                onSelection(selection)
            }
    }

}

/// Precision capture frame combining a contrast-backed outline, subtle corner brackets, and a traveling border beam.
private struct ScreenshotSelectionBorderFrame: View {
    let rect: CGRect
    let isSnapping: Bool

    var body: some View {
        let shape = Rectangle()
        ZStack {
            shape
                .stroke(Color.black.opacity(0.45), lineWidth: 3)
            BorderBeamOverlay(
                shape: shape,
                palette: .accent,
                lineWidth: 2,
                arcFraction: 0.28,
                duration: isSnapping ? 2.8 : 2.1,
                showsBaseStroke: true,
                baseStrokeOpacity: 0.65
            )
            cornerBrackets
        }
        .frame(width: rect.width, height: rect.height)
        .position(x: rect.midX, y: rect.midY)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var cornerBrackets: some View {
        Canvas { context, size in
            let arm = min(12, min(size.width, size.height) * 0.28)
            guard arm >= 3 else { return }
            var path = Path()
            path.move(to: CGPoint(x: 0.5, y: arm))
            path.addLine(to: CGPoint(x: 0.5, y: 0.5))
            path.addLine(to: CGPoint(x: arm, y: 0.5))
            path.move(to: CGPoint(x: size.width - arm, y: 0.5))
            path.addLine(to: CGPoint(x: size.width - 0.5, y: 0.5))
            path.addLine(to: CGPoint(x: size.width - 0.5, y: arm))
            path.move(to: CGPoint(x: size.width - 0.5, y: size.height - arm))
            path.addLine(to: CGPoint(x: size.width - 0.5, y: size.height - 0.5))
            path.addLine(to: CGPoint(x: size.width - arm, y: size.height - 0.5))
            path.move(to: CGPoint(x: arm, y: size.height - 0.5))
            path.addLine(to: CGPoint(x: 0.5, y: size.height - 0.5))
            path.addLine(to: CGPoint(x: 0.5, y: size.height - arm))
            context.stroke(
                path,
                with: .color(.white.opacity(0.92)),
                style: StrokeStyle(lineWidth: 2, lineCap: .square, lineJoin: .miter)
            )
        }
    }
}

struct ScreenshotHoverColorBadgeLayout: Layout {
    let point: CGPoint

    static func position(near point: CGPoint, in size: CGSize, badgeSize: CGSize) -> CGPoint {
        let halfWidth = badgeSize.width / 2
        let halfHeight = badgeSize.height / 2
        let horizontalOffset = point.x < size.width / 2 ? halfWidth : -halfWidth
        let verticalOffset: CGFloat = point.y < 70 ? 34 : -34
        return CGPoint(
            x: min(max(point.x + horizontalOffset, halfWidth), max(halfWidth, size.width - halfWidth)),
            y: min(max(point.y + verticalOffset, halfHeight), max(halfHeight, size.height - halfHeight))
        )
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let badge = subviews[0]
        let badgeProposal = ProposedViewSize(width: bounds.width, height: nil)
        let badgeSize = badge.sizeThatFits(badgeProposal)
        let position = Self.position(near: point, in: bounds.size, badgeSize: badgeSize)
        badge.place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y),
                    anchor: .center, proposal: badgeProposal)
    }
}

/// Places the selection size badge outside the right edge, falling back inside when space is limited.
struct ScreenshotSelectionSizeBadge: View {
    let selection: CGRect
    let bounds: CGSize
    var cornerRadius: CGFloat? = nil

    private var label: String {
        "\(Int(selection.width.rounded())) × \(Int(selection.height.rounded()))"
            + (cornerRadius.map { " · r: \(Int($0.rounded()))" } ?? "")
    }

    var badgeSize: CGSize {
        // The readout uses monospaced glyphs; avoid CoreText's throwing attributed-string measurement.
        let font = NSFont.monospacedSystemFont(ofSize: 12, weight: .medium)
        return CGSize(
            width: ceil(font.maximumAdvancement.width * CGFloat(label.utf16.count)) + 20,
            height: ceil(font.ascender - font.descender) + 12
        )
    }

    var body: some View {
        let pos = ScreenshotSelectionGeometry.badgePosition(for: selection, in: bounds, badgeSize: badgeSize)
        Text(label)
            .font(.system(size: 12, weight: .medium, design: .monospaced))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.72), in: Capsule())
            .fixedSize()
            .position(x: pos.x, y: pos.y)
            .allowsHitTesting(false)
    }
}
