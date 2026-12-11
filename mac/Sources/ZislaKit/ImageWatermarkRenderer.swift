import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct ImageWatermarkOverlay {
    let url: URL
    let x: Int
    let y: Int
}

struct ImageWatermarkRenderer {
    enum Content {
        case text(String)
        case image(CGImage)
    }

    let options: ImageWatermarkOptions
    let content: Content

    private struct Layout {
        let size: CGSize
        let rotatedSize: CGSize
        let factor: CGFloat
        let frame: CTFrame?
        let inset: CGFloat
    }

    private func layout(for bounds: CGSize) -> Layout {
        let inset = min(16, (min(bounds.width, bounds.height) * 0.03).rounded(.down))
        let available = CGSize(width: bounds.width - 2 * inset, height: bounds.height - 2 * inset)
        let desiredWidth = min(available.width, bounds.width * options.scale)
        let intrinsicSize: CGSize
        let frame: CTFrame?
        switch content {
        case let .text(text):
            let value = options.colorValue!
            let color = CGColor(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!, components: [
                CGFloat((value >> 16) & 255) / 255, CGFloat((value >> 8) & 255) / 255, CGFloat(value & 255) / 255, 1,
            ])!
            let attributes: [NSAttributedString.Key: Any] = [
                NSAttributedString.Key(kCTFontAttributeName as String): CTFontCreateWithName("Helvetica-Bold" as CFString, 48, nil),
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
            ]
            let setter = CTFramesetterCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            let size = CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRange(location: 0, length: text.utf16.count), nil,
                                                                    CGSize(width: 1_024, height: CGFloat.greatestFiniteMagnitude), nil)
            intrinsicSize = CGSize(width: ceil(size.width) + 2, height: ceil(size.height) + 2)
            frame = CTFramesetterCreateFrame(setter, CFRange(location: 0, length: text.utf16.count),
                                             CGPath(rect: CGRect(origin: .zero, size: intrinsicSize), transform: nil), nil)
        case let .image(image):
            intrinsicSize = CGSize(width: image.width, height: image.height)
            frame = nil
        }
        var factor = min(desiredWidth / intrinsicSize.width, available.height / intrinsicSize.height)
        var size = CGSize(width: max(1, ceil(intrinsicSize.width * factor)), height: max(1, ceil(intrinsicSize.height * factor)))
        let angle = options.rotationDegrees * .pi / 180
        let rotated = CGSize(width: abs(cos(angle)) * size.width + abs(sin(angle)) * size.height,
                             height: abs(sin(angle)) * size.width + abs(cos(angle)) * size.height)
        if options.rotationDegrees != 0 {
            let fit = min(1, available.width / rotated.width, available.height / rotated.height)
            factor *= fit
            size = CGSize(width: size.width * fit, height: size.height * fit)
        }
        let rotatedSize = CGSize(width: abs(cos(angle)) * size.width + abs(sin(angle)) * size.height,
                                 height: abs(sin(angle)) * size.width + abs(cos(angle)) * size.height)
        return Layout(size: size, rotatedSize: rotatedSize,
                      factor: factor, frame: frame, inset: inset)
    }

    func render(width: Int, height: Int, to url: URL,
                createDestination: (URL) -> CGImageDestination? = { CGImageDestinationCreateWithURL($0 as CFURL, UTType.png.identifier as CFString, 1, nil) }) throws -> ImageWatermarkOverlay {
        let bounds = CGRect(x: 0, y: 0, width: width, height: height)
        let layout = layout(for: bounds.size)
        let compact = options.layout == .single && options.rotationDegrees == 0
        let canvas = compact ? layout.size : bounds.size
        guard let context = CGContext(data: nil, width: Int(canvas.width), height: Int(canvas.height), bitsPerComponent: 8,
                                      bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {
            throw ImageProcessingError.resourceLimit
        }
        if compact {
            context.setAlpha(options.opacity)
            context.interpolationQuality = .high
            paint(layout, in: context)
        } else {
            try draw(layout, in: bounds, context: context)
        }
        try Task.checkCancellation()
        guard let image = context.makeImage(),
              let destination = createDestination(url) else {
            throw ImageProcessingError.invalidOutput
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw ImageProcessingError.invalidOutput }
        let x: Int
        let y: Int
        let inset = Int(layout.inset)
        if !compact { return ImageWatermarkOverlay(url: url, x: 0, y: 0) }
        switch options.position {
        case .center: x = (width - image.width) / 2; y = (height - image.height) / 2
        case .topLeft: x = inset; y = inset
        case .topRight: x = width - inset - image.width; y = inset
        case .bottomLeft: x = inset; y = height - inset - image.height
        case .bottomRight: x = width - inset - image.width; y = height - inset - image.height
        }
        return ImageWatermarkOverlay(url: url, x: x, y: y)
    }

    func draw(in bounds: CGRect, context: CGContext) throws {
        guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0,
              bounds.minX.isFinite, bounds.minY.isFinite, bounds.maxX.isFinite, bounds.maxY.isFinite else {
            throw ImageProcessingError.resourceLimit
        }
        try draw(layout(for: bounds.size), in: bounds, context: context)
    }

    private func draw(_ layout: Layout, in bounds: CGRect, context: CGContext) throws {
        try Task.checkCancellation()
        context.saveGState()
        defer { context.restoreGState() }
        context.clip(to: bounds)
        context.interpolationQuality = .high
        context.setAlpha(options.opacity)
        if options.layout == .tiled {
            let gap = min(bounds.width, bounds.height) * options.spacing
            let step = CGSize(width: max(1, layout.rotatedSize.width + gap), height: max(1, layout.rotatedSize.height + gap))
            let columns = ceil((bounds.width + layout.rotatedSize.width) / (2 * step.width))
            let rows = ceil((bounds.height + layout.rotatedSize.height) / (2 * step.height))
            guard (2 * columns + 1) * (2 * rows + 1) <= 100_000 else { throw ImageProcessingError.resourceLimit }
            for row in -Int(rows)...Int(rows) {
                for column in -Int(columns)...Int(columns) {
                    stamp(layout, at: CGPoint(x: bounds.midX + CGFloat(column) * step.width,
                                               y: bounds.midY + CGFloat(row) * step.height), context: context)
                }
            }
        } else {
            let horizontal: CGFloat = switch options.position {
            case .topLeft, .bottomLeft: bounds.minX + layout.inset + layout.rotatedSize.width / 2
            case .topRight, .bottomRight: bounds.maxX - layout.inset - layout.rotatedSize.width / 2
            case .center: bounds.midX
            }
            let vertical: CGFloat = switch options.position {
            case .topLeft, .topRight: bounds.maxY - layout.inset - layout.rotatedSize.height / 2
            case .bottomLeft, .bottomRight: bounds.minY + layout.inset + layout.rotatedSize.height / 2
            case .center: bounds.midY
            }
            stamp(layout, at: CGPoint(x: horizontal, y: vertical), context: context)
        }
    }

    private func stamp(_ layout: Layout, at center: CGPoint, context: CGContext) {
        context.saveGState()
        context.translateBy(x: center.x, y: center.y)
        context.rotate(by: options.rotationDegrees * .pi / 180)
        context.translateBy(x: -layout.size.width / 2, y: -layout.size.height / 2)
        paint(layout, in: context)
        context.restoreGState()
    }

    private func paint(_ layout: Layout, in context: CGContext) {
        switch content {
        case .text:
            context.scaleBy(x: layout.factor, y: layout.factor)
            CTFrameDraw(layout.frame!, context)
        case let .image(image): context.draw(image, in: CGRect(origin: .zero, size: layout.size))
        }
    }
}
