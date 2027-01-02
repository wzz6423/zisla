import AppKit
import Carbon.HIToolbox
import CoreImage
import CoreML
import ImageIO
import SwiftUI
import UniformTypeIdentifiers
import Vision
import ZislaCore
import ZislaKit

enum ScreenshotTool: String, CaseIterable, Identifiable {
    case rectangle
    case ellipse
    case brush
    case highlighter
    case arrow
    case number
    case text
    case mosaic
    case extraction

    var id: Self { self }
    var supportsSmartRegion: Bool { self == .rectangle || self == .highlighter }

    var symbol: String {
        switch self {
        case .rectangle: "rectangle"
        case .ellipse: "circle"
        case .brush: "pencil.tip"
        case .highlighter: "highlighter"
        case .arrow: "arrow.up.right"
        case .number: "1.circle"
        case .text: "textformat"
        case .mosaic: "square.grid.3x3"
        case .extraction: "square.dashed.inset.filled"
        }
    }

    var title: String {
        switch self {
        case .rectangle: "矩形"
        case .ellipse: "椭圆"
        case .brush: "画笔"
        case .highlighter: "荧光笔"
        case .arrow: "箭头"
        case .number: "标号"
        case .text: "文字"
        case .mosaic: "模糊"
        case .extraction: "提取"
        }
    }

    static func matchingShortcut(
        keyCode: UInt32,
        modifiers: UInt32,
        hotkeys: [String: VoiceInputHotkeyPreset]
    ) -> Self? {
        allCases.first { tool in
            guard let hotkey = hotkeys[tool.rawValue] else { return false }
            return hotkey.keyCode == keyCode && hotkey.carbonModifiers == modifiers
        }
    }
}

enum ScreenshotArrowStyle: String, CaseIterable, Identifiable, Equatable, Codable {
    case tapered
    case straight

    var id: Self { self }

    var symbol: String {
        switch self {
        case .straight: "arrow.up.right"
        case .tapered: "arrowshape.up.right.fill"
        }
    }

    var title: String {
        switch self {
        case .straight: "直线"
        case .tapered: "渐粗"
        }
    }
}

enum ScreenshotArrowGeometry {
    static func headPoints(
        from start: CGPoint,
        to end: CGPoint,
        lineWidth: CGFloat,
        minimumLength: CGFloat
    ) -> (tip: CGPoint, left: CGPoint, right: CGPoint) {
        let angle = atan2(end.y - start.y, end.x - start.x)
        let headLength = max(minimumLength, lineWidth * 3)
        return (
            tip: end,
            left: CGPoint(
                x: end.x - cos(angle - .pi / 6) * headLength,
                y: end.y - sin(angle - .pi / 6) * headLength
            ),
            right: CGPoint(
                x: end.x - cos(angle + .pi / 6) * headLength,
                y: end.y - sin(angle + .pi / 6) * headLength
            )
        )
    }

    static func taperedShaftPoints(
        from start: CGPoint,
        to end: CGPoint,
        lineWidth: CGFloat
    ) -> [CGPoint]? {
        let delta = CGPoint(x: end.x - start.x, y: end.y - start.y)
        let length = hypot(delta.x, delta.y)
        guard length > 0 else { return nil }

        let unit = CGPoint(x: delta.x / length, y: delta.y / length)
        let normal = CGPoint(x: -unit.y, y: unit.x)
        let startWidth = max(0.8, lineWidth * 0.3)
        let endWidth = max(1, lineWidth)
        let startOffset = CGPoint(x: normal.x * startWidth / 2, y: normal.y * startWidth / 2)
        let endOffset = CGPoint(x: normal.x * endWidth / 2, y: normal.y * endWidth / 2)

        return [
            CGPoint(x: start.x + startOffset.x, y: start.y + startOffset.y),
            CGPoint(x: end.x + endOffset.x, y: end.y + endOffset.y),
            CGPoint(x: end.x - endOffset.x, y: end.y - endOffset.y),
            CGPoint(x: start.x - startOffset.x, y: start.y - startOffset.y),
        ]
    }
}

enum ScreenshotObscureShape: String, CaseIterable, Identifiable, Codable {
    case rectangle
    case brush

    var id: Self { self }

    var symbol: String {
        switch self {
        case .rectangle: "rectangle"
        case .brush: "scribble"
        }
    }

    var title: String {
        switch self {
        case .rectangle: "矩形"
        case .brush: "画笔"
        }
    }
}

enum ScreenshotObscureEffect: String, CaseIterable, Identifiable, Codable {
    case blur
    case pixelate

    var id: Self { self }

    var title: String {
        switch self {
        case .blur: "模糊"
        case .pixelate: "马赛克"
        }
    }

    var strengthTitle: String {
        switch self {
        case .blur: "模糊度"
        case .pixelate: "格子"
        }
    }
}

struct ScreenshotRGBA: Equatable, Codable {
    var red: CGFloat
    var green: CGFloat
    var blue: CGFloat
    var alpha: CGFloat = 1

    static let accent = ScreenshotRGBA(red: 1, green: 0.25, blue: 0.2)
    static let black = ScreenshotRGBA(red: 0, green: 0, blue: 0)
    static let white = ScreenshotRGBA(red: 1, green: 1, blue: 1)

    static func contrastingTextColor(for background: ScreenshotRGBA) -> ScreenshotRGBA {
        let linearized = [background.red, background.green, background.blue].map { component in
            component <= 0.04045
                ? component / 12.92
                : pow((component + 0.055) / 1.055, 2.4)
        }
        let luminance = linearized[0] * 0.2126 + linearized[1] * 0.7152 + linearized[2] * 0.0722
        return luminance > 0.179 ? .black : .white
    }

    var nsColor: NSColor {
        NSColor(
            calibratedRed: red,
            green: green,
            blue: blue,
            alpha: alpha
        )
    }

    var swiftUIColor: Color {
        Color(red: red, green: green, blue: blue, opacity: alpha)
    }

    init(_ color: NSColor) {
        let resolved = color.usingColorSpace(.deviceRGB) ?? color
        red = resolved.redComponent
        green = resolved.greenComponent
        blue = resolved.blueComponent
        alpha = resolved.alphaComponent
    }

    init(red: CGFloat, green: CGFloat, blue: CGFloat, alpha: CGFloat = 1) {
        self.red = red
        self.green = green
        self.blue = blue
        self.alpha = alpha
    }

    static func hsb(hue: CGFloat, saturation: CGFloat, brightness: CGFloat, alpha: CGFloat = 1) -> ScreenshotRGBA {
        let sector = ((hue.truncatingRemainder(dividingBy: 1)) + 1).truncatingRemainder(dividingBy: 1) * 6
        let chroma = brightness * saturation
        let secondary = chroma * (1 - abs(sector.truncatingRemainder(dividingBy: 2) - 1))
        let offset = brightness - chroma
        let (red, green, blue): (CGFloat, CGFloat, CGFloat) = switch Int(sector) {
        case 0: (chroma, secondary, 0)
        case 1: (secondary, chroma, 0)
        case 2: (0, chroma, secondary)
        case 3: (0, secondary, chroma)
        case 4: (secondary, 0, chroma)
        default: (chroma, 0, secondary)
        }
        return ScreenshotRGBA(red: red + offset, green: green + offset, blue: blue + offset, alpha: alpha)
    }
}

enum ScreenshotTextRendering {
    static let defaultFontSize: CGFloat = 14
    static let minimumFontSize: CGFloat = 3
    private static let backgroundStrokeWidth: CGFloat = -60

    static func font(for fontSize: CGFloat) -> NSFont {
        NSFont.systemFont(ofSize: max(minimumFontSize, fontSize), weight: .semibold)
    }

    static func backgroundAttributedString(_ text: String, fontSize: CGFloat) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: font(for: fontSize),
                .foregroundColor: NSColor.white,
                .strokeColor: NSColor.white,
                .strokeWidth: backgroundStrokeWidth,
            ]
        )
    }

    static func foregroundAttributedString(
        _ text: String,
        color: ScreenshotRGBA,
        fontSize: CGFloat
    ) -> NSAttributedString {
        NSAttributedString(
            string: text,
            attributes: [
                .font: font(for: fontSize),
                .foregroundColor: color.nsColor,
            ]
        )
    }

    static func draw(
        _ text: String,
        color: ScreenshotRGBA,
        fontSize: CGFloat,
        in rect: NSRect
    ) {
        let context = NSGraphicsContext.current?.cgContext
        context?.saveGState()
        context?.setLineJoin(.round)
        backgroundAttributedString(text, fontSize: fontSize).draw(in: rect)
        context?.restoreGState()
        foregroundAttributedString(text, color: color, fontSize: fontSize).draw(in: rect)
    }

    static func size(
        of text: String,
        color: ScreenshotRGBA,
        fontSize: CGFloat
    ) -> CGSize {
        foregroundAttributedString(text, color: color, fontSize: fontSize).size()
    }

    static func inset(for fontSize: CGFloat) -> CGFloat {
        max(1, abs(backgroundStrokeWidth) * max(minimumFontSize, fontSize) / 100)
    }
}

enum ScreenshotInlineTextLayout {
    static let initialWidth: CGFloat = 80
    static let placeholderOpacity: CGFloat = 0.6

    static func lineHeight(for fontSize: CGFloat) -> CGFloat {
        let font = ScreenshotTextRendering.font(for: fontSize)
        return ceil(font.ascender - font.descender + font.leading)
    }

    static func width(from startX: CGFloat, to rightEdge: CGFloat) -> CGFloat {
        max(rightEdge - min(max(startX, 0), rightEdge), 1)
    }

    static func width(
        for text: String,
        fontSize: CGFloat,
        from startX: CGFloat,
        to rightEdge: CGFloat
    ) -> CGFloat {
        let availableWidth = width(from: startX, to: rightEdge)
        let contentWidth = text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map { ScreenshotTextRendering.size(of: String($0), color: .black, fontSize: fontSize).width }
            .max() ?? 0
        return min(max(initialWidth, ceil(contentWidth)), availableWidth)
    }

    static func contentHeight(for text: String, fontSize: CGFloat, width: CGFloat) -> CGFloat {
        let font = ScreenshotTextRendering.font(for: fontSize)
        let storage = NSTextStorage(
            string: text.isEmpty ? " " : text,
            attributes: [.font: font]
        )
        let layoutManager = NSLayoutManager()
        let textContainer = NSTextContainer(size: NSSize(
            width: max(width, 1),
            height: .greatestFiniteMagnitude
        ))
        textContainer.lineFragmentPadding = 0
        layoutManager.addTextContainer(textContainer)
        storage.addLayoutManager(layoutManager)
        layoutManager.ensureLayout(for: textContainer)
        return max(lineHeight(for: fontSize), ceil(layoutManager.usedRect(for: textContainer).height))
    }

}

enum ScreenshotHighlighterGeometry {
    static let opacity: CGFloat = 0.3

    static func markersPath(in rect: CGRect, lineWidth: CGFloat, endingAt lastRow: CGRect? = nil) -> Path {
        guard !rect.isEmpty else { return Path() }
        let end = lastRow ?? rect
        let radius = lineWidth * 2
        return Path { path in
            path.addRect(CGRect(
                x: rect.minX - lineWidth / 2,
                y: rect.minY - radius,
                width: lineWidth,
                height: rect.height + radius
            ))
            path.addRect(CGRect(
                x: end.maxX - lineWidth / 2,
                y: end.minY,
                width: lineWidth,
                height: end.height + radius
            ))
            path.addEllipse(in: CGRect(
                x: rect.minX - radius,
                y: rect.minY - radius * 2,
                width: radius * 2,
                height: radius * 2
            ))
            path.addEllipse(in: CGRect(
                x: end.maxX - radius,
                y: end.maxY,
                width: radius * 2,
                height: radius * 2
            ))
        }
    }
}

struct ScreenshotAnnotation: Identifiable, Equatable, Codable {
    enum Kind: String, Equatable, Codable {
        case rectangle
        case ellipse
        case brush
        case highlighter
        case arrow
        case number
        case text
        case mosaic
    }

    let id: UUID
    var kind: Kind
    var points: [CGPoint] = []
    var rect: CGRect = .zero
    var text = ""
    var color = ScreenshotRGBA.accent
    var fillColor: ScreenshotRGBA?
    var lineWidth: CGFloat = 3
    var highlighterShowsMarkers = true
    var arrowStyle: ScreenshotArrowStyle = .straight
    var fontSize: CGFloat = ScreenshotTextRendering.defaultFontSize
    var number = 1
    static let obscureStrengthUpperBound: CGFloat = 12

    var obscureShape: ScreenshotObscureShape = .rectangle
    var obscureEffect: ScreenshotObscureEffect = .blur
    var obscurePixelateStrength: CGFloat = 3
    /// Softens the contrast of synthetic blocks without sampling the original image.
    var obscureBlurStrength: CGFloat = 0
    var rotation: CGFloat = 0
    var cornerRadius: CGFloat? = nil
    var redactionCategory: ScreenshotRedactionCategory?
    var relativeOutlineRows: [CGRect]? = nil
    var textSelection: ScreenshotTextSelection? = nil

    var outlineRows: [CGRect] {
        let bounds = rect.standardized
        return relativeOutlineRows?.map { row in
            CGRect(x: bounds.minX + row.minX * bounds.width, y: bounds.minY + row.minY * bounds.height,
                   width: row.width * bounds.width, height: row.height * bounds.height)
        } ?? [bounds]
    }

    mutating func setOutlineRows(_ rows: [CGRect]) {
        rect = rows.reduce(CGRect.null) { $0.union($1) }
        relativeOutlineRows = rows.map { row in
            CGRect(x: (row.minX - rect.minX) / rect.width, y: (row.minY - rect.minY) / rect.height,
                   width: row.width / rect.width, height: row.height / rect.height)
        }
    }

    var obscureStrength: CGFloat {
        get {
            switch obscureEffect {
            case .pixelate: obscurePixelateStrength
            case .blur: obscureBlurStrength
            }
        }
        set {
            switch obscureEffect {
            case .pixelate: obscurePixelateStrength = newValue
            case .blur: obscureBlurStrength = newValue
            }
        }
    }

    init(
        id: UUID = UUID(),
        kind: Kind,
        points: [CGPoint] = [],
        rect: CGRect = .zero,
        text: String = "",
        color: ScreenshotRGBA = .accent,
        fillColor: ScreenshotRGBA? = nil,
        lineWidth: CGFloat = 3,
        highlighterShowsMarkers: Bool = true,
        arrowStyle: ScreenshotArrowStyle = .straight,
        fontSize: CGFloat = ScreenshotTextRendering.defaultFontSize,
        number: Int = 1,
        obscureShape: ScreenshotObscureShape = .rectangle,
        obscureEffect: ScreenshotObscureEffect = .blur,
        obscureStrength: CGFloat = 3,
        obscureBlurStrength: CGFloat? = nil,
        rotation: CGFloat = 0,
        cornerRadius: CGFloat? = nil
    ) {
        self.id = id
        self.kind = kind
        self.points = points
        self.rect = rect
        self.text = text
        self.color = color
        self.fillColor = fillColor
        self.lineWidth = lineWidth
        self.highlighterShowsMarkers = highlighterShowsMarkers
        self.arrowStyle = arrowStyle
        self.fontSize = fontSize
        self.number = number
        self.obscureShape = obscureShape
        self.obscureEffect = obscureEffect
        self.rotation = rotation
        self.cornerRadius = cornerRadius
        self.obscureStrength = obscureStrength
        if let obscureBlurStrength { self.obscureBlurStrength = obscureBlurStrength }
    }
}

enum ScreenshotAnnotationTransform {
    static func translated(
        _ annotation: ScreenshotAnnotation,
        by translation: CGSize,
        textRightEdge: CGFloat? = nil
    ) -> ScreenshotAnnotation {
        var result = annotation
        result.points = annotation.points.map { point in
            CGPoint(x: point.x + translation.width, y: point.y + translation.height)
        }
        if annotation.rect != .zero {
            result.rect = annotation.rect.offsetBy(dx: translation.width, dy: translation.height)
        }
        if annotation.kind == .text,
           let textRightEdge,
           !result.text.isEmpty,
           ScreenshotAnnotationGeometry.bounds(for: result) != .zero {
            let rect = ScreenshotAnnotationGeometry.bounds(for: result).standardized
            let availableWidth = ScreenshotInlineTextLayout.width(
                from: rect.minX,
                to: textRightEdge
            )
            let contentWidth = ScreenshotInlineTextLayout.width(
                for: result.text,
                fontSize: result.fontSize,
                from: rect.minX,
                to: textRightEdge
            )
            let width = min(availableWidth, max(rect.width, contentWidth))
            result.rect = CGRect(
                x: rect.minX,
                y: rect.minY,
                width: width,
                height: ScreenshotInlineTextLayout.contentHeight(
                    for: result.text,
                    fontSize: result.fontSize,
                    width: width
                )
            )
            result.points = [result.rect.center]
        }
        return result
    }

    static func scaled(_ annotation: ScreenshotAnnotation, by scale: CGFloat) -> ScreenshotAnnotation {
        let factor = max(0.1, scale)
        var result = annotation
        if annotation.rect != .zero {
            let rect = annotation.rect.standardized
            let size = CGSize(width: rect.width * factor, height: rect.height * factor)
            result.rect = CGRect(
                x: rect.midX - size.width / 2,
                y: rect.midY - size.height / 2,
                width: size.width,
                height: size.height
            )
            if annotation.kind == .text {
                result.fontSize = max(3, annotation.fontSize * factor)
            } else if annotation.kind == .number {
                result.lineWidth = max(1, annotation.lineWidth * factor)
            }
        } else if annotation.kind == .text {
            result.fontSize = max(3, annotation.fontSize * factor)
        } else if annotation.kind == .number {
            result.lineWidth = max(1, annotation.lineWidth * factor)
        } else {
            let center = annotation.points.reduce(CGPoint.zero) { partial, point in
                CGPoint(x: partial.x + point.x, y: partial.y + point.y)
            }
            let count = CGFloat(max(annotation.points.count, 1))
            let midpoint = CGPoint(x: center.x / count, y: center.y / count)
            result.points = annotation.points.map { point in
                CGPoint(
                    x: midpoint.x + (point.x - midpoint.x) * factor,
                    y: midpoint.y + (point.y - midpoint.y) * factor
                )
            }
        }
        return result
    }

    static func rotated(_ annotation: ScreenshotAnnotation, by angle: CGFloat) -> ScreenshotAnnotation {
        var result = annotation
        result.rotation += angle
        return result
    }
}

enum ScreenshotAnnotationEditHandle: Equatable {
    case topLeft
    case top
    case topRight
    case right
    case bottomRight
    case bottom
    case bottomLeft
    case left
    case rotation
    case textStart
    case textEnd
}

enum ScreenshotAnnotationGeometry {
    static let minimumSize: CGFloat = 12
    static let handleRadius: CGFloat = 14
    static let rotationOffset: CGFloat = 24

    static func numberDiameter(for lineWidth: CGFloat) -> CGFloat {
        max(18, lineWidth * 7)
    }

    static func bounds(for annotation: ScreenshotAnnotation) -> CGRect {
        if annotation.rect != .zero { return annotation.rect.standardized }
        guard let point = annotation.points.first else { return .zero }
        if usesPathGeometry(annotation) {
            return pathBounds(
                for: pathGeometryPoints(for: annotation),
                inset: max(1, annotation.lineWidth / 2),
                minimumSize: minimumSize
            )
        }
        if annotation.kind == .text {
            let size = ScreenshotTextRendering.size(
                of: annotation.text,
                color: annotation.color,
                fontSize: annotation.fontSize
            )
            let inset = ScreenshotTextRendering.inset(for: annotation.fontSize)
            return CGRect(
                x: point.x - max(size.width + inset * 2, minimumSize) / 2,
                y: point.y - max(size.height + inset * 2, minimumSize) / 2,
                width: max(size.width + inset * 2, minimumSize),
                height: max(size.height + inset * 2, minimumSize)
            )
        }
        if annotation.kind == .number {
            let diameter = numberDiameter(for: annotation.lineWidth)
            return CGRect(
                x: point.x - diameter / 2,
                y: point.y - diameter / 2,
                width: diameter,
                height: diameter
            )
        }
        return CGRect(x: point.x - minimumSize / 2, y: point.y - minimumSize / 2, width: minimumSize, height: minimumSize)
    }

    private static func usesPathGeometry(_ annotation: ScreenshotAnnotation) -> Bool {
        annotation.kind == .brush
            || annotation.kind == .arrow
            || (annotation.kind == .mosaic && annotation.obscureShape == .brush)
    }

    private static func pathGeometryPoints(for annotation: ScreenshotAnnotation) -> [CGPoint] {
        guard annotation.kind == .arrow,
              let start = annotation.points.first,
              let end = annotation.points.last
        else { return annotation.points }

        let headPoints = ScreenshotArrowGeometry.headPoints(
            from: start,
            to: end,
            lineWidth: annotation.lineWidth,
            minimumLength: 10
        )
        return [start, end, headPoints.left, headPoints.right]
    }

    private static func pathHitTestPoints(for annotation: ScreenshotAnnotation) -> [CGPoint] {
        guard annotation.kind == .arrow,
              let start = annotation.points.first,
              let end = annotation.points.last
        else { return annotation.points }

        let headPoints = ScreenshotArrowGeometry.headPoints(
            from: start,
            to: end,
            lineWidth: annotation.lineWidth,
            minimumLength: 10
        )
        return [start, end, headPoints.left, end, headPoints.right]
    }

    private static func pathBounds(
        for points: [CGPoint],
        inset: CGFloat,
        minimumSize: CGFloat
    ) -> CGRect {
        guard let first = points.first else { return .zero }
        let minX = (points.map(\.x).min() ?? first.x) - inset
        let maxX = (points.map(\.x).max() ?? first.x) + inset
        let minY = (points.map(\.y).min() ?? first.y) - inset
        let maxY = (points.map(\.y).max() ?? first.y) + inset
        let width = max(maxX - minX, minimumSize)
        let height = max(maxY - minY, minimumSize)
        return CGRect(
            x: (minX + maxX - width) / 2,
            y: (minY + maxY - height) / 2,
            width: width,
            height: height
        )
    }

    static func localPoint(_ point: CGPoint, in rect: CGRect, rotation: CGFloat) -> CGPoint {
        let center = rect.center
        let translated = CGPoint(x: point.x - center.x, y: point.y - center.y)
        let cosine = cos(-rotation)
        let sine = sin(-rotation)
        return CGPoint(
            x: center.x + translated.x * cosine - translated.y * sine,
            y: center.y + translated.x * sine + translated.y * cosine
        )
    }

    static func rotatedPoint(_ point: CGPoint, around center: CGPoint, by rotation: CGFloat) -> CGPoint {
        let translated = CGPoint(x: point.x - center.x, y: point.y - center.y)
        let cosine = cos(rotation)
        let sine = sin(rotation)
        return CGPoint(
            x: center.x + translated.x * cosine - translated.y * sine,
            y: center.y + translated.x * sine + translated.y * cosine
        )
    }

    static func contains(_ point: CGPoint, in annotation: ScreenshotAnnotation) -> Bool {
        if annotation.relativeOutlineRows != nil {
            let local = localPoint(point, in: annotation.rect, rotation: annotation.rotation)
            return ScreenshotRegionOutline.path(for: annotation.outlineRows, cornerRadius: annotation.cornerRadius ?? 0)
                .contains(local)
        }
        if usesPathGeometry(annotation) {
            let hitPoint = annotation.rotation == 0
                ? point
                : localPoint(point, in: bounds(for: annotation), rotation: annotation.rotation)
            return pathContains(
                hitPoint,
                points: pathHitTestPoints(for: annotation),
                hitRadius: max(handleRadius, annotation.lineWidth / 2 + 4)
            )
        }
        let rect = bounds(for: annotation).insetBy(dx: -handleRadius, dy: -handleRadius)
        return rect.contains(localPoint(point, in: bounds(for: annotation), rotation: annotation.rotation))
    }

    private static func pathContains(
        _ point: CGPoint,
        points: [CGPoint],
        hitRadius: CGFloat
    ) -> Bool {
        guard let first = points.first else { return false }
        guard points.count > 1 else { return point.distance(to: first) <= hitRadius }
        return zip(points, points.dropFirst()).contains { start, end in
            distance(from: point, toSegmentFrom: start, to: end) <= hitRadius
        }
    }

    private static func distance(
        from point: CGPoint,
        toSegmentFrom start: CGPoint,
        to end: CGPoint
    ) -> CGFloat {
        let delta = CGPoint(x: end.x - start.x, y: end.y - start.y)
        let lengthSquared = delta.x * delta.x + delta.y * delta.y
        guard lengthSquared > 0 else { return point.distance(to: start) }
        let projection = min(
            max(
                ((point.x - start.x) * delta.x + (point.y - start.y) * delta.y) / lengthSquared,
                0
            ),
            1
        )
        let nearest = CGPoint(
            x: start.x + delta.x * projection,
            y: start.y + delta.y * projection
        )
        return point.distance(to: nearest)
    }

    static func handle(at point: CGPoint, in annotation: ScreenshotAnnotation) -> ScreenshotAnnotationEditHandle? {
        let rect = bounds(for: annotation)
        let local = localPoint(point, in: rect, rotation: annotation.rotation)
        let hitRadius = handleHitRadius(for: annotation)
        if annotation.textSelection != nil {
            let rows = annotation.outlineRows
            let first = rows[0]
            let last = rows[rows.count - 1]
            let candidates: [(ScreenshotAnnotationEditHandle, CGPoint)] = [
                (.textStart, CGPoint(x: first.minX, y: first.minY)),
                (.textEnd, CGPoint(x: last.maxX, y: last.maxY)),
                (.rotation, CGPoint(x: rect.midX, y: rect.minY - rotationOffset)),
            ]
            return candidates.min { local.distance(to: $0.1) < local.distance(to: $1.1) }
                .flatMap { local.distance(to: $0.1) <= hitRadius ? $0.0 : nil }
        }
        var candidates: [(ScreenshotAnnotationEditHandle, CGPoint)] = [
            (.topLeft, CGPoint(x: rect.minX, y: rect.minY)),
            (.topRight, CGPoint(x: rect.maxX, y: rect.minY)),
            (.bottomRight, CGPoint(x: rect.maxX, y: rect.maxY)),
            (.bottomLeft, CGPoint(x: rect.minX, y: rect.maxY)),
        ]
        if annotation.kind == .rectangle || annotation.kind == .highlighter {
            candidates += [
                (.top, CGPoint(x: rect.midX, y: rect.minY)),
                (.right, CGPoint(x: rect.maxX, y: rect.midY)),
                (.bottom, CGPoint(x: rect.midX, y: rect.maxY)),
                (.left, CGPoint(x: rect.minX, y: rect.midY)),
            ]
        }
        if annotation.kind == .rectangle || annotation.kind == .ellipse || annotation.kind == .highlighter
            || annotation.kind == .text || annotation.kind == .arrow {
            candidates.append((.rotation, CGPoint(x: rect.midX, y: rect.minY - rotationOffset)))
        }
        return candidates.first { local.distance(to: $0.1) <= hitRadius }?.0
    }

    static func handleHitRadius(for annotation: ScreenshotAnnotation) -> CGFloat {
        let rect = bounds(for: annotation)
        let radius = min(handleRadius, max(5, min(rect.width, rect.height) * 0.25))
        return annotation.kind == .number ? radius * 0.9 : radius
    }

    static func shortestAngleDelta(from start: CGFloat, to current: CGFloat) -> CGFloat {
        let fullRotation = 2 * CGFloat.pi
        var delta = (current - start).truncatingRemainder(dividingBy: fullRotation)
        if delta > CGFloat.pi {
            delta -= fullRotation
        } else if delta < -CGFloat.pi {
            delta += fullRotation
        }
        return delta
    }

    static func transform(
        _ annotation: ScreenshotAnnotation,
        handle: ScreenshotAnnotationEditHandle?,
        from start: CGPoint,
        to current: CGPoint,
        textRightEdge: CGFloat? = nil
    ) -> ScreenshotAnnotation {
        let rect = bounds(for: annotation)
        guard let handle else {
            return ScreenshotAnnotationTransform.translated(
                annotation,
                by: CGSize(width: current.x - start.x, height: current.y - start.y),
                textRightEdge: annotation.kind == .text ? textRightEdge : nil
            )
        }
        if handle == .rotation && annotation.kind != .number {
            let center = rect.center
            let startAngle = atan2(start.y - center.y, start.x - center.x)
            let currentAngle = atan2(current.y - center.y, current.x - center.x)
            return ScreenshotAnnotationTransform.rotated(
                annotation,
                by: shortestAngleDelta(from: startAngle, to: currentAngle)
            )
        }

        if handle == .textStart || handle == .textEnd {
            guard var selection = annotation.textSelection, current.x.isFinite, current.y.isFinite else { return annotation }
            let local = localPoint(current, in: rect, rotation: annotation.rotation)
            let normalized = CGPoint(x: (local.x - rect.minX) / rect.width, y: (local.y - rect.minY) / rect.height)
            let boundary = selection.boundary(at: normalized)
            if handle == .textStart { selection.start = min(boundary, selection.end - 1) }
            else { selection.end = max(boundary, selection.start + 1) }
            guard selection != annotation.textSelection else { return annotation }
            let selectedRows = selection.outlineRows.map { row in
                CGRect(x: rect.minX + row.minX * rect.width, y: rect.minY + row.minY * rect.height,
                       width: row.width * rect.width, height: row.height * rect.height)
            }
            var result = annotation
            result.setOutlineRows(selectedRows)
            let rotatedCenter = rotatedPoint(result.rect.center, around: rect.center, by: annotation.rotation)
            selection.rebase(from: rect, to: result.rect)
            result.rect = result.rect.offsetBy(dx: rotatedCenter.x - result.rect.midX, dy: rotatedCenter.y - result.rect.midY)
            result.textSelection = selection
            return result
        }

        let localCurrent = localPoint(current, in: rect, rotation: annotation.rotation)
        if annotation.kind == .number {
            let oppositeCorner: CGPoint
            switch handle {
            case .topLeft:
                oppositeCorner = CGPoint(x: rect.maxX, y: rect.maxY)
            case .topRight:
                oppositeCorner = CGPoint(x: rect.minX, y: rect.maxY)
            case .bottomRight:
                oppositeCorner = CGPoint(x: rect.minX, y: rect.minY)
            case .bottomLeft:
                oppositeCorner = CGPoint(x: rect.maxX, y: rect.minY)
            case .top, .right, .bottom, .left, .rotation, .textStart, .textEnd:
                return annotation
            }
            let diameter = max(
                numberDiameter(for: 1),
                abs(localCurrent.x - oppositeCorner.x),
                abs(localCurrent.y - oppositeCorner.y)
            )
            let resizedRect: CGRect
            switch handle {
            case .topLeft:
                resizedRect = CGRect(
                    x: oppositeCorner.x - diameter,
                    y: oppositeCorner.y - diameter,
                    width: diameter,
                    height: diameter
                )
            case .topRight:
                resizedRect = CGRect(
                    x: oppositeCorner.x,
                    y: oppositeCorner.y - diameter,
                    width: diameter,
                    height: diameter
                )
            case .bottomRight:
                resizedRect = CGRect(origin: oppositeCorner, size: CGSize(width: diameter, height: diameter))
            case .bottomLeft:
                resizedRect = CGRect(
                    x: oppositeCorner.x - diameter,
                    y: oppositeCorner.y,
                    width: diameter,
                    height: diameter
                )
            case .top, .right, .bottom, .left, .rotation, .textStart, .textEnd:
                return annotation
            }
            var result = annotation
            result.lineWidth = diameter / 7
            result.points = [resizedRect.center]
            return result
        }

        var minX = rect.minX
        var maxX = rect.maxX
        var minY = rect.minY
        var maxY = rect.maxY
        switch handle {
        case .topLeft:
            minX = min(localCurrent.x, maxX - minimumSize)
            minY = min(localCurrent.y, maxY - minimumSize)
        case .top:
            minY = min(localCurrent.y, maxY - minimumSize)
        case .topRight:
            maxX = max(localCurrent.x, minX + minimumSize)
            minY = min(localCurrent.y, maxY - minimumSize)
        case .right:
            maxX = max(localCurrent.x, minX + minimumSize)
        case .bottomRight:
            maxX = max(localCurrent.x, minX + minimumSize)
            maxY = max(localCurrent.y, minY + minimumSize)
        case .bottom:
            maxY = max(localCurrent.y, minY + minimumSize)
        case .bottomLeft:
            minX = min(localCurrent.x, maxX - minimumSize)
            maxY = max(localCurrent.y, minY + minimumSize)
        case .left:
            minX = min(localCurrent.x, maxX - minimumSize)
        case .rotation, .textStart, .textEnd:
            break
        }
        let oppositeCorner: CGPoint
        switch handle {
        case .topLeft:
            oppositeCorner = CGPoint(x: rect.maxX, y: rect.maxY)
        case .top:
            oppositeCorner = CGPoint(x: rect.midX, y: rect.maxY)
        case .topRight:
            oppositeCorner = CGPoint(x: rect.minX, y: rect.maxY)
        case .right:
            oppositeCorner = CGPoint(x: rect.minX, y: rect.midY)
        case .bottomRight:
            oppositeCorner = CGPoint(x: rect.minX, y: rect.minY)
        case .bottom:
            oppositeCorner = CGPoint(x: rect.midX, y: rect.minY)
        case .bottomLeft:
            oppositeCorner = CGPoint(x: rect.maxX, y: rect.minY)
        case .left:
            oppositeCorner = CGPoint(x: rect.maxX, y: rect.midY)
        case .rotation, .textStart, .textEnd:
            return annotation
        }
        var resizedRect = CGRect(x: minX, y: minY, width: maxX - minX, height: maxY - minY)
        if annotation.rotation != 0 {
            let fixedCorner = rotatedPoint(oppositeCorner, around: rect.center, by: annotation.rotation)
            let resizedCorner = rotatedPoint(oppositeCorner, around: resizedRect.center, by: annotation.rotation)
            resizedRect = resizedRect.offsetBy(
                dx: fixedCorner.x - resizedCorner.x,
                dy: fixedCorner.y - resizedCorner.y
            )
        }
        if usesPathGeometry(annotation) {
            guard annotation.rotation == 0 else {
                let widthScale = rect.width > 0 ? resizedRect.width / rect.width : 1
                let heightScale = rect.height > 0 ? resizedRect.height / rect.height : 1
                var result = annotation
                result.points = annotation.points.map { point in
                    let local = localPoint(point, in: rect, rotation: annotation.rotation)
                    let resizedLocal = CGPoint(
                        x: resizedRect.minX + (local.x - rect.minX) * widthScale,
                        y: resizedRect.minY + (local.y - rect.minY) * heightScale
                    )
                    return rotatedPoint(resizedLocal, around: resizedRect.center, by: annotation.rotation)
                }
                result.rect = .zero
                return result
            }
            let sourceBounds = pathBounds(
                for: pathGeometryPoints(for: annotation),
                inset: 0,
                minimumSize: 0
            )
            let leftInset = sourceBounds.minX - rect.minX
            let rightInset = rect.maxX - sourceBounds.maxX
            let topInset = sourceBounds.minY - rect.minY
            let bottomInset = rect.maxY - sourceBounds.maxY
            let targetMinX = resizedRect.minX + leftInset
            let targetMinY = resizedRect.minY + topInset
            let targetWidth = max(0, resizedRect.width - leftInset - rightInset)
            let targetHeight = max(0, resizedRect.height - topInset - bottomInset)
            let widthScale = sourceBounds.width > 0 ? targetWidth / sourceBounds.width : 1
            let heightScale = sourceBounds.height > 0 ? targetHeight / sourceBounds.height : 1
            var result = annotation
            result.points = annotation.points.map { point in
                CGPoint(
                    x: targetMinX + (point.x - sourceBounds.minX) * widthScale,
                    y: targetMinY + (point.y - sourceBounds.minY) * heightScale
                )
            }
            result.rect = .zero
            return result
        }
        var result = annotation
        result.rect = resizedRect
        if annotation.kind == .text {
            result.points = [result.rect.origin]
        }
        return result
    }
}

private extension CGPoint {
    func distance(to other: CGPoint) -> CGFloat {
        hypot(x - other.x, y - other.y)
    }
}

@MainActor
final class ScreenshotEditorModel: ObservableObject {
    private struct RedactionState: Codable {
        var categories = Set(ScreenshotRedactionCategory.allCases)
        var hidden: [ScreenshotAnnotation] = []
        var isEnabled = false

        @MainActor
        func translated(by translation: CGSize) -> Self {
            Self(categories: categories, hidden: ScreenshotEditorModel.translated(hidden, by: translation), isEnabled: isEnabled)
        }
    }

    private struct EditableState: Codable {
        let sourcePNG: Data
        let sdrPNG: Data?
        let imageSize: CGSize
        let annotations: [ScreenshotAnnotation]
        let nextNumber: Int
        let hasExtractedImage: Bool
        let cornerRadius: CGFloat
        let preservesHDR: Bool
        let redaction: RedactionState?
        let beautifierStyle: ScreenshotBeautifierStyle?
    }

    private struct Snapshot {
        let image: NSImage
        let annotations: [ScreenshotAnnotation]
        let nextNumber: Int
        let hasExtractedImage: Bool
        let cornerRadius: CGFloat
        var extractionMode: ScreenshotExtractionMode? = nil
        var extractionSource: ExtractionSource? = nil
        var extractionRegions: [[CGPoint]] = []
        var sdrImage: NSImage? = nil
        var redaction = RedactionState()
        var beautifierStyle: ScreenshotBeautifierStyle = .default
    }

    private struct ExtractionSource {
        let image: NSImage
        var annotations: [ScreenshotAnnotation]
        var nextNumber: Int
        var pendingTextDraft: PendingTextDraft?
        var pendingAnnotationDraft: ScreenshotAnnotation?
        var sdrImage: NSImage? = nil
        var redaction = RedactionState()
    }

    @Published var image: NSImage {
        didSet {
            cachedImageCGImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            let refreshSmartRegion = isSmartRegionEnabled
            cancelRecognition()
            redaction = RedactionState()
            cancelExtraction()
            extractionMode = nil
            extractionSource = nil
            extractionRegions = []
            pendingExtractionRegion = []
            hasExtractedImage = false
            sdrImage = nil
            cornerRadius = ScreenshotRoundedCornerGeometry.clampedRadius(cornerRadius, in: image.size)
            cornerRadiusAdjustmentHasUndoPoint = nil
            endBeautifierAdjustment()
            if refreshSmartRegion { recognizeRegions() }
        }
    }
    private(set) var cachedImageCGImage: CGImage?
    var imagePixelSize: (width: Int, height: Int) {
        (
            cachedImageCGImage?.width ?? max(1, Int(image.size.width.rounded())),
            cachedImageCGImage?.height ?? max(1, Int(image.size.height.rounded()))
        )
    }
    private(set) var sdrImage: NSImage?
    @Published var preservesHDR = false {
        didSet { refreshMosaicPreview() }
    }
    var hdrEnabled: Bool { preservesHDR && canPreserveHDR }
    var canPreserveHDR: Bool {
        image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            .map(ScreenshotImageRendering.isHDR) ?? false
    }

    var hdrSlotWidth: CGFloat? {
        guard canPreserveHDR else { return nil }
        let precedesRecognitionMenu = !canUndo && !canRedo
        return ScreenshotToolbarLayout.hdrButtonWidth + (precedesRecognitionMenu && ScreenshotToolbarLayout.showsControlTitles ? 12 : 0)
    }

    var displayImage: NSImage {
        sourceImage(preservingHDR: hdrEnabled)
    }
    @Published private(set) var mosaicPreviewImage: NSImage
    @Published private(set) var annotations: [ScreenshotAnnotation] = [] {
        didSet { cancelExtraction() }
    }
    @Published private(set) var canUndo = false
    @Published private(set) var canRedo = false
    @Published var tool: ScreenshotTool = .rectangle {
        didSet {
            guard tool != oldValue else { return }
            cancelExtraction()
            pendingExtractionRegion = []
            if isSmartRegionEnabled, !tool.supportsSmartRegion { cancelRecognition() }
        }
    }
    @Published var color = ScreenshotRGBA.accent
    @Published var fillColor: ScreenshotRGBA?
    @Published var isEditingFillColor = false
    @Published var lineWidth: CGFloat = 3
    @Published var annotationCornerRadius: CGFloat = 0
    @Published var highlighterShowsMarkers = true
    @Published private(set) var cornerRadius: CGFloat = 0
    @Published private(set) var beautifierStyle: ScreenshotBeautifierStyle = .default
    @Published private(set) var isAdjustingBeautifier = false
    @Published var arrowStyle: ScreenshotArrowStyle = .tapered
    @Published var fontSize: CGFloat = ScreenshotTextRendering.defaultFontSize
    @Published var obscureShape: ScreenshotObscureShape = .rectangle
    @Published var obscureEffect: ScreenshotObscureEffect = .blur
    @Published var pixelateStrength: CGFloat = 3
    @Published var blurStrength: CGFloat = ScreenshotSmartRedaction.defaultBlurStrength
    @Published var mosaicBlurStrength: CGFloat = 0
    @Published private var redaction = RedactionState()
    @Published private(set) var isRedacting = false
    var smartRedactionCategories: Set<ScreenshotRedactionCategory> { redaction.categories }
    var isSmartRedactionEnabled: Bool { redaction.isEnabled }
    @Published var statusMessage: String?
    @Published private(set) var isRecognizing = false
    @Published private(set) var isSmartRegionEnabled = false
    @Published private(set) var detectedRegions: [ScreenshotDetectedRegion] = []
    let systemTranslation = ClipboardSystemTranslationBridge()
    @Published private(set) var isExtracting = false
    @Published private(set) var hasExtractedImage = false
    @Published private(set) var extractionMode: ScreenshotExtractionMode?
    @Published private(set) var extractionRegions: [[CGPoint]] = []
    @Published private(set) var pendingExtractionRegion: [CGPoint] = []
    @Published var isPinned = false {
        didSet {
            if isPinned {
                cancelExtraction()
                if isSmartRegionEnabled { cancelRecognition() }
            }
        }
    }
    @Published private(set) var isLongCapturePreviewing = false
    @Published private(set) var hasLongCaptureResult = false
    @Published var longCaptureAutoScroll = ScreenshotLongCaptureAutoScroll()
    @Published var longCaptureDirection = ScreenshotLongCaptureDirection.vertical
    private(set) var lastLongCaptureFrameResult = ScreenshotLongCaptureFrameResult.rejected

    var autoScrollPlacement: ScreenshotLongCapturePlacement {
        lastLongCapturePlacement ?? .append
    }

    var obscureBlurStrength: CGFloat {
        switch obscureEffect {
        case .pixelate: mosaicBlurStrength
        case .blur: blurStrength
        }
    }

    /// Strength of the effect that is currently selected; each effect keeps its own slider value.
    var obscureStrength: CGFloat {
        get {
            switch obscureEffect {
            case .pixelate: pixelateStrength
            case .blur: blurStrength
            }
        }
        set {
            switch obscureEffect {
            case .pixelate: pixelateStrength = newValue
            case .blur: blurStrength = newValue
            }
        }
    }

    private var undoStack: [Snapshot] = []
    private var redoStack: [Snapshot] = []
    private var nextNumber = 1
    private var lastLongCaptureFrame: NSImage?
    private var lastLongCapturePlacement: ScreenshotLongCapturePlacement?
    /// Pixels the most recently stitched frame added below the composite. Repeating pages score a whole
    /// row away just as well as the truth, so the previous step is what tells the two apart.
    private var lastLongCaptureNewContent: Int?
    private var recognitionOperation: ScreenshotRecognitionOperation?
    private var recognitionTask: Task<Void, Never>?
    private var extractionOperation: ScreenshotExtractionOperation?
    private var extractionSource: ExtractionSource?
    private var cornerRadiusAdjustmentHasUndoPoint: Bool?
    private var annotationCornerRadiusAdjustmentHasUndoPoint: Bool?
    private var beautifierAdjustmentHasUndoPoint: Bool?
    private var beautifierDebouncedEndTask: Task<Void, Never>?

    struct PendingTextDraft: Equatable {
        let id: UUID
        var text: String
        let isNew: Bool
    }

    private(set) var pendingTextDraft: PendingTextDraft?

    /// Geometry the canvas has drawn but not yet handed over, so an interrupted mouse-up cannot
    /// silently drop a shape, number, or stroke when the image is exported.
    private(set) var pendingAnnotationDraft: ScreenshotAnnotation?

    @MainActor
    struct RenderingDependencies {
        var makeBitmap: (Int, Int, CGImage) -> CGContext? = { width, height, source in
            ScreenshotImageRendering.bitmapContext(width: width, height: height, matching: source)
        }
        var makeGraphicsContext: (CGContext) -> NSGraphicsContext? = { NSGraphicsContext(cgContext: $0, flipped: false) }
        var makeMaskContext: (Int, Int) -> CGContext? = { width, height in
            CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        }
        var makeMaskImage: (CGContext) -> CGImage? = { $0.makeImage() }
        var makeFilter: (String) -> CIFilter? = { CIFilter(name: $0) }
        var filterOutput: (CIFilter) -> CIImage? = { $0.outputImage }
        var makeCoreImage: (CIImage, CGImage) -> CGImage? = { ScreenshotImageRendering.render($0, matching: $1, context: ciContext) }
        var makeFinalImage: (CGContext) -> CGImage? = { $0.makeImage() }
    }

    var renderingDependencies = RenderingDependencies()

    private enum RenderingError: LocalizedError {
        case unavailable

        var errorDescription: String? { AppLocalization.text("图片生成失败") }
    }

    init(image: NSImage, sdrImage: NSImage? = nil) {
        self.image = image
        cachedImageCGImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        self.sdrImage = sdrImage
        mosaicPreviewImage = sdrImage ?? image
    }

    convenience init(editData: Data, isLongScreenshot: Bool) throws {
        let state = try PropertyListDecoder().decode(EditableState.self, from: editData)
        guard state.imageSize.width > 0, state.imageSize.width <= CGFloat(Int32.max),
              state.imageSize.height > 0, state.imageSize.height <= CGFloat(Int32.max),
              state.nextNumber > 0, state.nextNumber < Int.max else {
            throw CocoaError(.fileReadCorruptFile)
        }
        for annotation in state.annotations {
            if let fillColor = annotation.fillColor,
               !(fillColor.red.isFinite && fillColor.green.isFinite
                   && fillColor.blue.isFinite && fillColor.alpha.isFinite) { throw CocoaError(.fileReadCorruptFile) }
        }
        for annotation in state.annotations where annotation.textSelection != nil {
            guard annotation.rect.width > 0, annotation.rect.height > 0, !annotation.outlineRows.isEmpty,
                  annotation.outlineRows.allSatisfy({
                      $0.minX.isFinite && $0.minY.isFinite && $0.width.isFinite && $0.height.isFinite && $0.width > 0 && $0.height > 0
                  }) else { throw CocoaError(.fileReadCorruptFile) }
        }
        func image(from png: Data) throws -> NSImage {
            guard let source = CGImageSourceCreateWithData(png as CFData, nil),
                  let pixels = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return NSImage(cgImage: pixels, size: state.imageSize)
        }
        try self.init(image: image(from: state.sourcePNG), sdrImage: state.sdrPNG.map(image(from:)))
        annotations = state.annotations
        redaction = state.redaction ?? RedactionState()
        nextNumber = state.nextNumber
        hasExtractedImage = state.hasExtractedImage
        hasLongCaptureResult = isLongScreenshot
        cornerRadius = ScreenshotRoundedCornerGeometry.clampedRadius(state.cornerRadius, in: state.imageSize)
        preservesHDR = state.preservesHDR
        beautifierStyle = (state.beautifierStyle ?? .default).sanitized()
    }

    func editableStashData() throws -> Data {
        guard let sourcePNG = Self.encodePNG(image, preservingHDR: canPreserveHDR) else {
            throw RenderingError.unavailable
        }
        let sdrPNG = try sdrImage.map { image in
            guard let png = Self.encodePNG(image, preservingHDR: false) else { throw RenderingError.unavailable }
            return png
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        return try encoder.encode(EditableState(sourcePNG: sourcePNG, sdrPNG: sdrPNG, imageSize: image.size,
                                                annotations: annotations, nextNumber: nextNumber,
                                                hasExtractedImage: hasExtractedImage, cornerRadius: cornerRadius,
                                                preservesHDR: preservesHDR, redaction: redaction,
                                                beautifierStyle: beautifierStyle))
    }

    private func sourceImage(preservingHDR: Bool) -> NSImage {
        if preservingHDR { return image }
        if let sdrImage { return sdrImage }
        guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              ScreenshotImageRendering.isHDR(source),
              let sdr = ScreenshotImageRendering.sdrImage(from: source)
        else { return image }
        return NSImage(cgImage: sdr, size: image.size)
    }

    func beginCornerRadiusAdjustment() {
        cornerRadiusAdjustmentHasUndoPoint = false
    }

    func setCornerRadius(_ radius: CGFloat) {
        let next = ScreenshotRoundedCornerGeometry.clampedRadius(radius, in: image.size)
        guard next != cornerRadius else { return }
        cancelExtraction()
        if cornerRadiusAdjustmentHasUndoPoint != true {
            saveUndoPoint()
            if cornerRadiusAdjustmentHasUndoPoint != nil {
                cornerRadiusAdjustmentHasUndoPoint = true
            }
        }
        cornerRadius = next
    }

    func endCornerRadiusAdjustment() {
        cornerRadiusAdjustmentHasUndoPoint = nil
    }

    func beginBeautifierAdjustment() {
        beautifierDebouncedEndTask?.cancel()
        beautifierDebouncedEndTask = nil
        beautifierAdjustmentHasUndoPoint = false
        isAdjustingBeautifier = true
    }

    func setBeautifierStyle(_ style: ScreenshotBeautifierStyle) {
        let next = style.sanitized()
        guard next != beautifierStyle else { return }
        cancelExtraction()
        if beautifierAdjustmentHasUndoPoint != true {
            saveUndoPoint()
            if beautifierAdjustmentHasUndoPoint != nil {
                beautifierAdjustmentHasUndoPoint = true
            }
        }
        beautifierStyle = next
    }

    func setBeautifierStyleDebounced(
        _ style: ScreenshotBeautifierStyle,
        debounce: Duration = .milliseconds(450),
        sleep: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        if beautifierAdjustmentHasUndoPoint == nil {
            beginBeautifierAdjustment()
        }
        setBeautifierStyle(style)
        beautifierDebouncedEndTask?.cancel()
        beautifierDebouncedEndTask = Task { [weak self] in
            do {
                try await sleep(debounce)
            } catch {
                return
            }
            guard let self, !Task.isCancelled else { return }
            self.endBeautifierAdjustment()
        }
    }

    func endBeautifierAdjustment() {
        beautifierDebouncedEndTask?.cancel()
        beautifierDebouncedEndTask = nil
        beautifierAdjustmentHasUndoPoint = nil
        isAdjustingBeautifier = false
    }

    func activateBeautifier() {
        endBeautifierAdjustment()
        var next = beautifierStyle
        next.isEnabled = true
        setBeautifierStyle(next)
    }

    func resetBeautifier() {
        endBeautifierAdjustment()
        var next = ScreenshotBeautifierStyle.default
        next.isEnabled = true
        setBeautifierStyle(next)
    }

    func disableBeautifier() {
        endBeautifierAdjustment()
        var next = beautifierStyle
        next.isEnabled = false
        setBeautifierStyle(next)
    }

    func beginAnnotationCornerRadiusAdjustment() {
        annotationCornerRadiusAdjustmentHasUndoPoint = false
    }

    func endAnnotationCornerRadiusAdjustment() {
        annotationCornerRadiusAdjustmentHasUndoPoint = nil
    }

    @discardableResult
    func selectExtractionMode(
        _ mode: ScreenshotExtractionMode,
        extractImage: @escaping @Sendable (CGImage, ScreenshotExtractionOperation) async throws -> CGImage? = {
            try $1.extract($0)
        }
    ) -> Task<Void, Never>? {
        let previous = snapshot
        let source = extractionInput
        let isDeselecting = extractionMode == mode
        cancelExtraction()
        extractionRegions = []
        pendingExtractionRegion = []
        if image !== source.image, isDeselecting || mode == .lasso {
            saveUndoPoint(previous)
            restore(Snapshot(
                image: source.image, annotations: source.annotations, nextNumber: source.nextNumber,
                hasExtractedImage: false, cornerRadius: cornerRadius, sdrImage: source.sdrImage,
                redaction: source.redaction, beautifierStyle: beautifierStyle
            ))
            pendingTextDraft = source.pendingTextDraft
            pendingAnnotationDraft = source.pendingAnnotationDraft
        }
        extractionMode = isDeselecting ? nil : mode
        statusMessage = nil
        guard !isDeselecting, mode != .lasso else { return nil }
        return extract(mode, previous: previous, extractImage: extractImage)
    }

    private func extract(
        _ mode: ScreenshotExtractionMode,
        previous: Snapshot,
        extractImage: @escaping @Sendable (CGImage, ScreenshotExtractionOperation) async throws -> CGImage?
    ) -> Task<Void, Never> {
        let input = extractionInput
        let operation = ScreenshotExtractionOperation(
            mode: mode,
            imageSize: input.image.size,
            regions: extractionRegions
        )
        extractionOperation = operation
        isExtracting = true
        let renderModel = extractionRenderModel(input)

        return Task {
            await withTaskCancellationHandler {
                defer {
                    if extractionOperation === operation {
                        extractionOperation = nil
                        isExtracting = false
                    }
                }
                guard extractionOperation === operation, !Task.isCancelled else { return }
                // Export commits drafts, so render a copy until extraction has a successful result.
                guard let rendered = try? renderModel.renderedImage(requireCompleteRendering: true, preservingHDR: true),
                      let source = rendered.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                    statusMessage = AppLocalization.text("无法读取图片")
                    return
                }
                let saved = renderModel.snapshot
                statusMessage = AppLocalization.text("正在提取...")
                let result = await Task.detached(priority: .userInitiated) { () -> Result<CGImage?, any Error> in
                    do {
                        try operation.checkCancellation()
                        let image = try await extractImage(source, operation)
                        if let image {
                            guard image.width == source.width, image.height == source.height else {
                                throw ScreenshotExtractionError.maskSizeMismatch
                            }
                            guard try ScreenshotImageExtraction.containsVisiblePixels(image) else { return .success(nil) }
                        }
                        return .success(image)
                    } catch {
                        return .failure(error)
                    }
                }.value
                guard extractionOperation === operation else { return }
                guard !Task.isCancelled else {
                    statusMessage = nil
                    return
                }
                switch result {
                case let .failure(error):
                    if error is CancellationError {
                        statusMessage = nil
                    } else {
                        statusMessage = AppLocalization.text("提取失败：%@", error.localizedDescription)
                    }
                case let .success(extracted):
                    guard let extracted else {
                        statusMessage = AppLocalization.text("未找到可提取区域")
                        return
                    }
                    extractionOperation = nil
                    isExtracting = false
                    let undoModel = extractionRenderModel(ExtractionSource(
                        image: previous.image, annotations: previous.annotations, nextNumber: previous.nextNumber,
                        pendingTextDraft: pendingTextDraft, pendingAnnotationDraft: pendingAnnotationDraft
                    ))
                    undoModel.commitPendingTextDraft()
                    undoModel.commitPendingAnnotationDraft()
                    saveUndoPoint(Snapshot(
                        image: previous.image,
                        annotations: undoModel.annotations,
                        nextNumber: undoModel.nextNumber,
                        hasExtractedImage: previous.hasExtractedImage,
                        cornerRadius: cornerRadius,
                        extractionMode: previous.extractionMode,
                        extractionSource: previous.extractionSource,
                        extractionRegions: previous.extractionRegions,
                        sdrImage: previous.sdrImage, redaction: previous.redaction,
                        beautifierStyle: beautifierStyle
                    ))
                    pendingTextDraft = nil
                    pendingAnnotationDraft = nil
                    image = NSImage(cgImage: extracted, size: rendered.size)
                    annotations = []
                    nextNumber = saved.nextNumber
                    hasExtractedImage = true
                    extractionSource = ExtractionSource(
                        image: saved.image, annotations: saved.annotations, nextNumber: saved.nextNumber,
                        pendingTextDraft: nil, pendingAnnotationDraft: nil, sdrImage: saved.sdrImage, redaction: input.redaction
                    )
                    extractionMode = mode
                    extractionRegions = operation.regions
                    refreshMosaicPreview()
                    statusMessage = AppLocalization.text("提取完成")
                }
            } onCancel: {
                operation.cancel()
            }
        }
    }

    func cancelExtraction() {
        extractionOperation?.cancel()
        extractionOperation = nil
        if isExtracting { statusMessage = nil }
        isExtracting = false
    }

    @discardableResult
    func updateExtractionRegion(
        _ points: [CGPoint],
        isComplete: Bool,
        extractImage: @escaping @Sendable (CGImage, ScreenshotExtractionOperation) async throws -> CGImage? = {
            try $1.extract($0)
        }
    ) -> Task<Void, Never>? {
        guard extractionMode == .lasso else { return nil }
        let previous = snapshot
        cancelExtraction()
        pendingExtractionRegion = points
        guard isComplete else { return nil }
        pendingExtractionRegion = []
        guard points.count >= 3 else { return nil }
        extractionRegions.append(points)
        return extract(.lasso, previous: previous, extractImage: extractImage)
    }

    private var extractionInput: ExtractionSource {
        guard var source = extractionSource else {
            return ExtractionSource(
                image: image, annotations: annotations, nextNumber: nextNumber,
                pendingTextDraft: pendingTextDraft, pendingAnnotationDraft: pendingAnnotationDraft, sdrImage: sdrImage, redaction: redaction
            )
        }
        source.annotations += annotations
        source.nextNumber = nextNumber
        source.pendingTextDraft = pendingTextDraft
        source.pendingAnnotationDraft = pendingAnnotationDraft
        return source
    }

    private func extractionRenderModel(_ source: ExtractionSource) -> ScreenshotEditorModel {
        let model = ScreenshotEditorModel(image: source.image, sdrImage: source.sdrImage)
        model.renderingDependencies = renderingDependencies
        model.annotations = source.annotations
        model.nextNumber = source.nextNumber
        model.pendingTextDraft = source.pendingTextDraft
        model.pendingAnnotationDraft = source.pendingAnnotationDraft
        return model
    }

    @discardableResult
    func recognize(
        _ mode: ScreenshotRecognitionMode,
        targetLanguage: String = AppLocalization.currentLanguage.translateTargetCode,
        translationService: ClipboardTranslationService = .live(),
        makeTranslationFailureAlert: @escaping @MainActor () -> NSAlert = { NSAlert() },
        chooseTableDestination: @escaping @MainActor () async -> URL? = { nil },
        recognizeImage: @escaping @Sendable (CGImage, ScreenshotRecognitionOperation) async throws -> [ScreenshotRecognizedFragment] = {
            try await ScreenshotRecognitionWarmUp.shared.recognize($0, operation: $1)
        },
        presentText: @escaping @MainActor (String, ScreenshotRecognitionOperation) -> Void
    ) -> Task<Void, Never>? {
        guard !isRecognizing else { return nil }
        if isSmartRegionEnabled { cancelRecognition() }
        let operation = ScreenshotRecognitionOperation()
        recognitionOperation = operation
        isRecognizing = true

        recognitionTask = Task {
            defer {
                if isCurrentRecognition(operation) { isRecognizing = false }
            }
            guard isCurrentRecognition(operation) else { return }
            var tableURL: URL?
            if case .table = mode {
                tableURL = await chooseTableDestination()
                guard isCurrentRecognition(operation) else { return }
                guard tableURL != nil else {
                    statusMessage = AppLocalization.text("已取消保存表格")
                    return
                }
            }
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                statusMessage = AppLocalization.text("无法读取图片")
                return
            }
            statusMessage = AppLocalization.text("正在识别...")
            let destination = tableURL
            let result = await Task.detached(priority: .userInitiated) { () -> Result<String, any Error> in
                do {
                    let fragments = try await recognizeImage(cgImage, operation)
                    try operation.checkCancellation()
                    switch mode {
                    case .text, .translate:
                        return .success(ScreenshotRecognitionFormatter.plainText(from: fragments))
                    case .table:
                        let table = ScreenshotRecognitionFormatter.table(from: fragments, image: cgImage)
                        if !table.isEmpty, let destination {
                            try ScreenshotXLSXExporter.write(table, to: destination, checkCancellation: operation.checkCancellation)
                        }
                        return .success(table.rows.map { $0.joined(separator: "\t") }.joined(separator: "\n"))
                    }
                } catch {
                    return .failure(error)
                }
            }.value
            guard isCurrentRecognition(operation) else { return }
            switch result {
            case let .failure(error):
                statusMessage = AppLocalization.text("识别失败：%@", error.localizedDescription)
            case let .success(text):
                guard !text.isEmpty else {
                    statusMessage = AppLocalization.text("未识别到文字")
                    return
                }
                if let tableURL {
                    statusMessage = AppLocalization.text("表格已保存：%@", tableURL.lastPathComponent)
                } else {
                    var result = text
                    if case .translate = mode {
                        statusMessage = AppLocalization.text("正在翻译…")
                        do {
                            result = try await systemTranslation.autoTranslate(
                                text, targetLanguage: targetLanguage, service: translationService
                            )
                        } catch {
                            guard isCurrentRecognition(operation) else { return }
                            statusMessage = nil
                            guard !Task.isCancelled else { return }
                            presentTranslationFailure(error, operation: operation, alert: makeTranslationFailureAlert())
                            return
                        }
                        guard isCurrentRecognition(operation) else { return }
                    }
                    statusMessage = nil
                    presentText(result, operation)
                }
            }
        }
        return recognitionTask
    }

    @discardableResult
    func toggleSmartRegion(isRepeat: Bool = false) -> Bool {
        guard tool.supportsSmartRegion, !isLongCapturePreviewing, !isPinned else { return false }
        if !isRepeat {
            if isSmartRegionEnabled { cancelRecognition() }
            else { recognizeRegions() }
        }
        return true
    }

    @discardableResult
    func recognizeRegions(
        detectRegions: @escaping @Sendable (CGImage, CGSize, ScreenshotRecognitionOperation) async throws -> [ScreenshotDetectedRegion] = {
            try await ScreenshotRegionDetection.detect($0, imageSize: $1, operation: $2)
        }
    ) -> Task<Void, Never>? {
        guard tool.supportsSmartRegion, !isRecognizing, !isLongCapturePreviewing, !isPinned else { return nil }
        let operation = ScreenshotRecognitionOperation()
        recognitionOperation = operation
        isSmartRegionEnabled = true
        isRecognizing = true
        detectedRegions = []
        statusMessage = AppLocalization.text("正在识别区域")
        recognitionTask = Task {
            defer {
                if isCurrentRecognition(operation) { isRecognizing = false }
            }
            guard isCurrentRecognition(operation) else { return }
            guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                statusMessage = AppLocalization.text("无法读取图片")
                return
            }
            do {
                let regions = try await detectRegions(cgImage, image.size, operation)
                try operation.checkCancellation()
                guard isCurrentRecognition(operation) else { return }
                detectedRegions = regions
                statusMessage = regions.isEmpty
                    ? AppLocalization.text("未找到可识别区域")
                    : AppLocalization.text("已识别 %ld 个区域", regions.count)
            } catch {
                guard isCurrentRecognition(operation) else { return }
                statusMessage = AppLocalization.text("区域识别失败：%@", error.localizedDescription)
            }
        }
        return recognitionTask
    }

    func selectObscureShape(_ shape: ScreenshotObscureShape?) {
        if let shape {
            if isRedacting { cancelRecognition() }
            redaction.isEnabled = false
            obscureShape = shape
        } else {
            redactSensitiveContent()
        }
    }

    func setRedactionCategory(_ category: ScreenshotRedactionCategory, enabled: Bool) {
        guard enabled != smartRedactionCategories.contains(category) else { return }
        saveUndoPoint()
        let previousCount = annotations.count
        if enabled {
            redaction.categories.insert(category)
            annotations.append(contentsOf: redaction.hidden.filter { $0.redactionCategory == category })
            redaction.hidden.removeAll { $0.redactionCategory == category }
        } else {
            redaction.categories.remove(category)
            redaction.hidden.append(contentsOf: annotations.filter { $0.redactionCategory == category })
            annotations.removeAll { $0.redactionCategory == category }
        }
        if annotations.count != previousCount { refreshMosaicPreview() }
    }

    func applySmartRedactionStyle() {
        func updatedStyle(_ annotation: ScreenshotAnnotation) -> ScreenshotAnnotation {
            guard annotation.redactionCategory != nil else { return annotation }
            var result = annotation
            result.obscureEffect = obscureEffect
            result.obscureStrength = obscureStrength
            result.obscureBlurStrength = obscureBlurStrength
            return result
        }
        let updated = annotations.map(updatedStyle)
        let updatedHidden = redaction.hidden.map(updatedStyle)
        guard updated != annotations || updatedHidden != redaction.hidden else { return }
        saveUndoPoint()
        annotations = updated
        redaction.hidden = updatedHidden
        refreshMosaicPreview()
    }

    @discardableResult
    func redactSensitiveContent(
        detect: @escaping @Sendable (CGImage, CGSize, Set<ScreenshotRedactionCategory>, ScreenshotRecognitionOperation) async throws -> [ScreenshotRedactionRegion] = {
            try await ScreenshotSmartRedaction.detect($0, imageSize: $1, categories: $2, operation: $3)
        }
    ) -> Task<Void, Never>? {
        redaction.isEnabled = true
        guard !isRecognizing else { return nil }
        if annotations.contains(where: { $0.redactionCategory != nil }) || !redaction.hidden.isEmpty { return nil }
        guard let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            statusMessage = AppLocalization.text("无法读取图片")
            return nil
        }

        let operation = ScreenshotRecognitionOperation()
        recognitionOperation = operation
        isRecognizing = true
        isRedacting = true
        statusMessage = AppLocalization.text("正在查找敏感内容")
        recognitionTask = Task {
            defer {
                if isCurrentRecognition(operation) {
                    isRedacting = false
                    isRecognizing = false
                }
            }
            do {
                let regions = try await detect(cgImage, image.size, Set(ScreenshotRedactionCategory.allCases), operation)
                try operation.checkCancellation()
                guard isCurrentRecognition(operation) else { return }
                guard !regions.isEmpty else {
                    statusMessage = AppLocalization.text("未找到匹配内容")
                    return
                }
                saveUndoPoint()
                var marks: [ScreenshotAnnotation] = []
                for region in regions {
                    var mark = ScreenshotAnnotation(
                        kind: .mosaic, rect: region.rect, obscureEffect: obscureEffect,
                        obscureStrength: obscureStrength, obscureBlurStrength: obscureBlurStrength
                    )
                    mark.redactionCategory = region.category
                    if redaction.categories.contains(region.category) { marks.append(mark) }
                    else { redaction.hidden.append(mark) }
                }
                annotations.append(contentsOf: marks)
                refreshMosaicPreview()
                statusMessage = nil
            } catch is CancellationError {
                if isCurrentRecognition(operation) { statusMessage = nil }
                return
            } catch {
                guard isCurrentRecognition(operation) else { return }
                statusMessage = AppLocalization.text("智能打码失败：%@", error.localizedDescription)
            }
        }
        return recognitionTask
    }

    func outlineAnnotation(in rows: [CGRect] = [], padding: CGFloat = 0, textSelection: ScreenshotTextSelection? = nil) -> ScreenshotAnnotation? {
        guard tool.supportsSmartRegion else { return nil }
        let imageBounds = CGRect(origin: .zero, size: image.size)
        var textSelection = textSelection
        textSelection?.padding = CGSize(width: padding, height: padding / 2)
        textSelection?.clipBounds = imageBounds
        let boundedRows = (textSelection?.outlineRows ?? rows.map {
            $0.standardized.insetBy(dx: -padding, dy: -padding / 2).intersection(imageBounds)
        }).filter { $0.width > 2 && $0.height > 2 }
        let bounds = boundedRows.reduce(CGRect.null) { $0.union($1) }
        guard !bounds.isNull else { return nil }
        let isRectangle = tool == .rectangle
        var annotation = ScreenshotAnnotation(
            kind: isRectangle ? .rectangle : .highlighter,
            rect: bounds,
            color: color,
            fillColor: isRectangle ? fillColor : nil,
            lineWidth: lineWidth,
            highlighterShowsMarkers: highlighterShowsMarkers,
            cornerRadius: isRectangle ? ScreenshotRoundedCornerGeometry.clampedRadius(annotationCornerRadius, in: bounds.size) : nil
        )
        if boundedRows.count > 1 || textSelection != nil { annotation.setOutlineRows(boundedRows) }
        textSelection?.rebase(to: bounds)
        annotation.textSelection = textSelection
        return annotation
    }

    func presentTranslationFailure(
        _ error: any Error,
        operation: ScreenshotRecognitionOperation,
        alert: NSAlert = NSAlert()
    ) {
        alert.messageText = AppLocalization.text("翻译")
        let summary = AppLocalization.text("翻译失败，请重试或使用浏览器翻译")
        alert.informativeText = error is ClipboardTranslationError ? summary : summary + "\n\n" + error.localizedDescription
        ScreenshotDialogPresentation.present(alert, buttonTitles: ["关闭"], shouldPresent: {
            self.isCurrentRecognition(operation)
        }) { _ in }
    }

    func presentRecognitionResult(
        _ text: String,
        mode: ScreenshotRecognitionMode,
        operation: ScreenshotRecognitionOperation,
        makePanel: @MainActor (String, String, NSSize) -> ScreenshotRecognitionResultPanel = {
            ScreenshotRecognitionResultPanel(text: $0, title: $1, viewport: $2)
        },
        copyText: @escaping @MainActor (String) -> Bool = { ClipboardHistoryPasteboard.write(.text($0)) }
    ) {
        let result = text
        let viewport = WindowPlacement.screenUnderMouse()?.visibleFrame.size ?? NSSize(width: 800, height: 800)
        let panel = makePanel(result, AppLocalization.text(mode.title), viewport)
        let copyResult: @MainActor () -> Void = {
            self.statusMessage = copyText(result)
                ? AppLocalization.text("%@，结果已复制", AppLocalization.text(mode.title))
                : AppLocalization.text("无法写入剪贴板")
        }
        panel.onCopy = {
            guard self.isCurrentRecognition(operation) else { return }
            copyResult()
        }
        ScreenshotDialogPresentation.present(panel, shouldPresent: {
            self.isCurrentRecognition(operation)
        }, onPresent: {
            if case .translate = mode { copyResult() }
        })
    }

    func cancelRecognition() {
        recognitionOperation?.cancel()
        recognitionOperation = nil
        recognitionTask?.cancel()
        if isRecognizing || isSmartRegionEnabled { statusMessage = nil }
        isRecognizing = false
        isRedacting = false
        isSmartRegionEnabled = false
        detectedRegions = []
    }

    func isCurrentRecognition(_ operation: ScreenshotRecognitionOperation) -> Bool {
        recognitionOperation === operation
    }

    func add(_ annotation: ScreenshotAnnotation, saveUndo: Bool = true) {
        if saveUndo { saveUndoPoint() }
        let existingIndex = annotations.firstIndex(where: { $0.id == annotation.id })
        let changesMosaic = annotation.kind == .mosaic
            || existingIndex.map { annotations[$0].kind == .mosaic } == true
        if let existingIndex {
            annotations[existingIndex] = annotation
        } else {
            annotations.append(annotation)
        }
        if annotation.kind == .number { nextNumber = max(nextNumber, annotation.number + 1) }
        if changesMosaic { refreshMosaicPreview() }
    }

    func update(_ annotation: ScreenshotAnnotation, saveUndo: Bool = true) {
        guard let index = annotations.firstIndex(where: { $0.id == annotation.id }) else {
            if saveUndo { add(annotation) }
            return
        }
        let changesMosaic = annotation.kind == .mosaic || annotations[index].kind == .mosaic
        if saveUndo { saveUndoPoint() }
        annotations[index] = annotation
        if changesMosaic { refreshMosaicPreview() }
    }

    func applySelectedFill(to annotationID: UUID, fillColor: ScreenshotRGBA?) {
        guard var shape = annotations.first(where: { $0.id == annotationID }),
              shape.kind == .rectangle || shape.kind == .ellipse,
              shape.fillColor != fillColor else { return }
        shape.fillColor = fillColor
        update(shape)
    }

    func applySelectedStyle(
        to annotationID: UUID,
        color: ScreenshotRGBA? = nil,
        lineWidth: CGFloat? = nil,
        cornerRadius: CGFloat? = nil,
        highlighterShowsMarkers: Bool? = nil,
        arrowStyle: ScreenshotArrowStyle? = nil,
        fontSize: CGFloat? = nil,
        obscureEffect: ScreenshotObscureEffect? = nil,
        obscureStrength: CGFloat? = nil,
        obscureBlurStrength: CGFloat? = nil
    ) {
        guard let annotation = annotations.first(where: { $0.id == annotationID }) else { return }
        var updated = annotation
        var changed = false
        if let color, annotation.color != color {
            updated.color = color
            changed = true
        }
        switch annotation.kind {
        case .rectangle, .ellipse, .highlighter:
            if let lineWidth, annotation.lineWidth != lineWidth {
                updated.lineWidth = lineWidth
                changed = true
            }
            if annotation.kind == .rectangle, let cornerRadius {
                let radius = ScreenshotRoundedCornerGeometry.clampedRadius(cornerRadius, in: annotation.rect.size)
                if (updated.cornerRadius ?? 0) != radius {
                    updated.cornerRadius = radius
                    changed = true
                }
            }
            if annotation.kind == .highlighter,
               let highlighterShowsMarkers,
               annotation.highlighterShowsMarkers != highlighterShowsMarkers {
                updated.highlighterShowsMarkers = highlighterShowsMarkers
                changed = true
            }
        case .arrow:
            if let arrowStyle, annotation.arrowStyle != arrowStyle {
                updated.arrowStyle = arrowStyle
                changed = true
            }
            if let lineWidth, annotation.lineWidth != lineWidth {
                updated.lineWidth = lineWidth
                changed = true
            }
        case .text:
            if let fontSize, annotation.fontSize != fontSize {
                updated.fontSize = fontSize
                changed = true
            }
        case .mosaic:
            if let obscureEffect, annotation.obscureEffect != obscureEffect {
                updated.obscureEffect = obscureEffect
                changed = true
            }
            if let lineWidth, annotation.lineWidth != lineWidth {
                updated.lineWidth = lineWidth
                changed = true
            }
            if let obscureStrength, updated.obscureStrength != obscureStrength {
                updated.obscureStrength = obscureStrength
                changed = true
            }
            if let obscureBlurStrength, annotation.obscureBlurStrength != obscureBlurStrength {
                updated.obscureBlurStrength = obscureBlurStrength
                changed = true
            }
        default:
            break
        }
        guard changed else { return }
        if cornerRadius != nil, let hasUndoPoint = annotationCornerRadiusAdjustmentHasUndoPoint {
            update(updated, saveUndo: !hasUndoPoint)
            annotationCornerRadiusAdjustmentHasUndoPoint = true
        } else {
            update(updated)
        }
    }

    func remove(id: UUID, saveUndo: Bool = true) {
        guard let removed = annotations.first(where: { $0.id == id }) else { return }
        if pendingAnnotationDraft?.id == id { pendingAnnotationDraft = nil }
        if saveUndo { saveUndoPoint() }
        annotations.removeAll { $0.id == id }
        if removed.kind == .mosaic { refreshMosaicPreview() }
    }

    func numberAnnotation(at point: CGPoint) -> ScreenshotAnnotation {
        ScreenshotAnnotation(
            kind: .number,
            points: [point],
            color: color,
            lineWidth: lineWidth,
            number: nextNumber
        )
    }

    func addNumber(at point: CGPoint) {
        add(numberAnnotation(at: point))
    }

    func replaceCapture(
        with newImage: NSImage,
        translatingAnnotationsBy translation: CGSize,
        sdrImage: NSImage? = nil
    ) {
        pendingAnnotationDraft = nil
        let translatedRedaction = redaction.translated(by: translation)
        image = newImage
        redaction = translatedRedaction
        self.sdrImage = sdrImage
        annotations = Self.translated(annotations, by: translation)
        func translatedSnapshot(_ snapshot: Snapshot) -> Snapshot {
            Snapshot(
                image: newImage,
                annotations: Self.translated(snapshot.annotations, by: translation),
                nextNumber: snapshot.nextNumber,
                hasExtractedImage: false,
                cornerRadius: ScreenshotRoundedCornerGeometry.clampedRadius(snapshot.cornerRadius, in: newImage.size),
                sdrImage: sdrImage,
                redaction: snapshot.redaction.translated(by: translation),
                beautifierStyle: snapshot.beautifierStyle
            )
        }
        undoStack = undoStack.map(translatedSnapshot)
        redoStack = redoStack.map(translatedSnapshot)
        refreshMosaicPreview()
    }

    func undo() {
        cancelExtraction()
        pendingExtractionRegion = []
        pendingAnnotationDraft = nil
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(snapshot)
        restore(previous)
        syncHistoryState()
    }

    func redo() {
        cancelExtraction()
        pendingExtractionRegion = []
        pendingAnnotationDraft = nil
        guard let next = redoStack.popLast() else { return }
        undoStack.append(snapshot)
        restore(next)
        syncHistoryState()
    }

    @discardableResult
    func append(
        image nextImage: NSImage,
        direction: ScreenshotLongCaptureDirection = .vertical
    ) -> Bool {
        lastLongCaptureFrameResult = .rejected
        let previous = lastLongCaptureFrame?.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let next = nextImage.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let isVisuallyUnchanged: Bool = {
            guard let previous, let next else { return false }
            return ScreenshotLongCaptureMatcher.isVisuallyUnchanged(previous: previous, next: next)
        }()
        let match: ScreenshotLongCaptureMatch? = {
            guard let previous, let next else { return nil }
            return ScreenshotLongCaptureMatcher.match(
                previous: previous,
                next: next,
                direction: direction,
                expectedNewContent: lastLongCaptureNewContent
            )
        }()
        if isVisuallyUnchanged {
            guard let previous, let next, let match,
                  ScreenshotLongCaptureMatcher.isReliableMotion(
                      previous: previous,
                      next: next,
                      direction: direction,
                      match: match
                  )
            else {
                // Keep `lastLongCaptureFrame` where the composite already ends. Measuring a skipped
                // repaint against a later frame would apply an overlap to the wrong pixels.
                lastLongCaptureFrameResult = .unchanged
                statusMessage = AppLocalization.text("等待页面滚动")
                return false
            }
        }
        if let lastLongCapturePlacement, let match,
           match.placement != lastLongCapturePlacement {
            statusMessage = AppLocalization.text("等待页面滚动")
            return false
        }
        if isLongCapturePreviewing, match == nil {
            statusMessage = AppLocalization.text("未检测到可拼接区域，请放慢滚动")
            return false
        }
        guard let combined = Self.stackedImage(
            first: image,
            second: nextImage,
            direction: direction,
            match: match
        ) else {
            statusMessage = AppLocalization.text("长截图拼接失败")
            return false
        }
        saveUndoPoint()
        let previousRedaction = redaction
        image = combined
        redaction = previousRedaction
        if match?.placement == .prepend {
            let addedLength: CGFloat = switch direction {
            case .vertical:
                nextImage.size.height * (1 - (match?.overlapFraction ?? 0))
            case .horizontal:
                nextImage.size.width * (1 - (match?.overlapFraction ?? 0))
            }
            let translation = direction == .vertical
                ? CGSize(width: 0, height: addedLength)
                : CGSize(width: addedLength, height: 0)
            redaction = previousRedaction.translated(by: translation)
            annotations = Self.translated(
                annotations,
                by: translation
            )
        }
        lastLongCaptureFrame = nextImage
        if let placement = match?.placement {
            lastLongCapturePlacement = placement
        }
        // Remember how much this frame actually added. The next match uses it to tell the true alignment
        // apart from the one a whole row away that repeating content scores just as well.
        if let match {
            let nextAxisLength = direction == .vertical ? next?.height : next?.width
            if let nextAxisLength {
                lastLongCaptureNewContent = max(0, nextAxisLength - match.overlapPixels)
            }
        }
        refreshMosaicPreview()
        lastLongCaptureFrameResult = .appended
        statusMessage = AppLocalization.text("已追加一屏，继续点击长截图可继续拼接")
        return true
    }

    func beginLongCapturePreview() {
        cancelExtraction()
        if isSmartRegionEnabled { cancelRecognition() }
        longCaptureAutoScroll = ScreenshotLongCaptureAutoScroll()
        isLongCapturePreviewing = true
        hasLongCaptureResult = false
        lastLongCaptureFrame = image
        lastLongCapturePlacement = nil
        lastLongCaptureNewContent = nil
    }

    func completeLongCapturePreview() {
        longCaptureAutoScroll.stop()
        isLongCapturePreviewing = false
        hasLongCaptureResult = true
        lastLongCaptureFrame = nil
        lastLongCapturePlacement = nil
        lastLongCaptureNewContent = nil
    }

    func endLongCapturePreview() {
        longCaptureAutoScroll.stop()
        isLongCapturePreviewing = false
        hasLongCaptureResult = false
        lastLongCaptureFrame = nil
        lastLongCapturePlacement = nil
        lastLongCaptureNewContent = nil
    }

    func beginTextDraft(id: UUID, text: String, isNew: Bool) {
        cancelExtraction()
        pendingTextDraft = PendingTextDraft(id: id, text: text, isNew: isNew)
    }

    func updateTextDraft(id: UUID, text: String, isNew: Bool) {
        cancelExtraction()
        guard let pendingTextDraft, pendingTextDraft.id == id else {
            self.pendingTextDraft = PendingTextDraft(id: id, text: text, isNew: isNew)
            return
        }
        self.pendingTextDraft = PendingTextDraft(
            id: pendingTextDraft.id,
            text: text,
            isNew: pendingTextDraft.isNew
        )
    }

    @discardableResult
    func commitPendingTextDraft() -> Bool {
        guard let draft = pendingTextDraft else { return false }
        pendingTextDraft = nil
        guard var annotation = annotations.first(where: { $0.id == draft.id }) else { return false }

        let value = draft.text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else {
            if draft.isNew { remove(id: draft.id, saveUndo: false) }
            return false
        }

        annotation.text = value
        if !annotation.points.isEmpty {
            let rect = ScreenshotAnnotationGeometry.bounds(for: annotation)
            let width = ScreenshotInlineTextLayout.width(
                for: annotation.text,
                fontSize: annotation.fontSize,
                from: rect.minX,
                to: image.size.width
            )
            let height = ScreenshotInlineTextLayout.contentHeight(
                for: annotation.text,
                fontSize: annotation.fontSize,
                width: width
            )
            annotation.rect = CGRect(
                x: rect.minX,
                y: rect.minY,
                width: width,
                height: height
            )
            annotation.points = [annotation.rect.center]
        }

        if draft.isNew {
            remove(id: draft.id, saveUndo: false)
        }
        add(annotation)
        return true
    }

    func discardPendingTextDraft() {
        guard let draft = pendingTextDraft else { return }
        cancelExtraction()
        pendingTextDraft = nil
        if draft.isNew { remove(id: draft.id, saveUndo: false) }
    }

    func updatePendingAnnotationDraft(_ annotation: ScreenshotAnnotation?) {
        cancelExtraction()
        pendingAnnotationDraft = annotation
    }

    @discardableResult
    func commitPendingAnnotationDraft() -> Bool {
        guard let draft = pendingAnnotationDraft else { return false }
        pendingAnnotationDraft = nil
        add(draft)
        return true
    }

    func discardPendingAnnotationDraft() {
        if pendingAnnotationDraft != nil { cancelExtraction() }
        pendingAnnotationDraft = nil
    }

    func renderedImage(preservingHDR: Bool? = nil) -> NSImage {
        (try? renderedImage(requireCompleteRendering: false, preservingHDR: preservingHDR))
            ?? sourceImage(preservingHDR: preservingHDR ?? preservesHDR)
    }

    func renderedImage(requireCompleteRendering: Bool, preservingHDR: Bool? = nil) throws -> NSImage {
        commitPendingTextDraft()
        commitPendingAnnotationDraft()
        let renderedBase = try imageApplyingMosaics(adding: nil, requireCompleteRendering: requireCompleteRendering,
                                                    preservingHDR: preservingHDR ?? preservesHDR)
        guard let base = renderedBase.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw RenderingError.unavailable
        }

        let pixelWidth = base.width
        let pixelHeight = base.height
        guard let context = renderingDependencies.makeBitmap(pixelWidth, pixelHeight, base),
              let graphicsContext = renderingDependencies.makeGraphicsContext(context)
        else { throw RenderingError.unavailable }

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = graphicsContext
        context.scaleBy(x: CGFloat(pixelWidth) / image.size.width, y: CGFloat(pixelHeight) / image.size.height)
        context.draw(base, in: CGRect(origin: .zero, size: image.size))
        for annotation in annotations where annotation.kind != .mosaic {
            draw(annotation, in: image.size)
        }
        let bounds = CGRect(origin: .zero, size: image.size)
        context.addRect(bounds)
        context.addPath(CGPath(roundedRect: bounds, cornerWidth: cornerRadius, cornerHeight: cornerRadius, transform: nil))
        context.clip(using: .evenOdd)
        context.clear(bounds)
        graphicsContext.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()

        guard let rendered = renderingDependencies.makeFinalImage(context),
              let output = ScreenshotImageRendering.preservingHeadroom(rendered, from: base)
        else { throw RenderingError.unavailable }
        if beautifierStyle.isEnabled {
            guard let beautified = ScreenshotBeautifierRenderer.render(
                image: output,
                pointSize: image.size,
                style: beautifierStyle
            ) else { throw RenderingError.unavailable }
            return NSImage(cgImage: beautified.image, size: beautified.pointSize)
        }
        return NSImage(cgImage: output, size: image.size)
    }

    func pngData(requireCompleteRendering: Bool = true) -> Data? {
        let rendered: NSImage
        if requireCompleteRendering {
            guard let output = try? renderedImage(requireCompleteRendering: true) else { return nil }
            rendered = output
        } else {
            rendered = renderedImage()
        }
        return Self.encodePNG(rendered, preservingHDR: hdrEnabled)
    }

    private static func encodePNG(_ image: NSImage, preservingHDR: Bool) -> Data? {
        if preservingHDR {
            guard let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                  let encoded = ciContext.createCGImage(
                      CIImage(cgImage: source),
                      from: CGRect(x: 0, y: 0, width: source.width, height: source.height),
                      format: .RGBA16, colorSpace: CGColorSpace(name: CGColorSpace.itur_2100_PQ)!
                  )
            else { return nil }
            // PNG cannot store extended floating-point samples. PQ preserves HDR in its integer range.
            let data = NSMutableData()
            guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
            else { return nil }
            CGImageDestinationAddImage(destination, encoded, nil)
            guard CGImageDestinationFinalize(destination) else { return nil }
            return data as Data
        }
        guard let representation = image.representations
            .compactMap({ $0 as? NSBitmapImageRep })
            .first ?? NSBitmapImageRep(data: image.tiffRepresentation ?? Data())
        else { return nil }
        return representation.representation(using: .png, properties: [:])
    }

    func imageApplyingMosaics() -> NSImage {
        imageApplyingMosaics(adding: nil)
    }

    func imageApplyingMosaics(adding draft: ScreenshotAnnotation?, preservingHDR: Bool? = nil) -> NSImage {
        (try? imageApplyingMosaics(adding: draft, requireCompleteRendering: false,
                                   preservingHDR: preservingHDR ?? preservesHDR))
            ?? sourceImage(preservingHDR: preservingHDR ?? preservesHDR)
    }

    private func imageApplyingMosaics(
        adding draft: ScreenshotAnnotation?, requireCompleteRendering: Bool, preservingHDR: Bool
    ) throws -> NSImage {
        let image = sourceImage(preservingHDR: preservingHDR)
        var obscures = annotations.filter { $0.kind == .mosaic }
        if let draft, draft.kind == .mosaic {
            // A draft carrying an existing id is an in-flight edit of that region, so it replaces the
            // stored copy instead of stacking a second obscure pass over the same pixels.
            if let index = obscures.firstIndex(where: { $0.id == draft.id }) {
                obscures[index] = draft
            } else {
                obscures.append(draft)
            }
        }
        if requireCompleteRendering {
            obscures.removeAll { !Self.obscureIntersectsImage($0, imageSize: image.size) }
        }
        guard !obscures.isEmpty,
              image.size.width > 0,
              image.size.height > 0,
              let source = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
        else {
            return image
        }

        // Remove sensitive pixels before any blur can spread them outside their masks.
        obscures.sort { $0.obscureEffect == .pixelate && $1.obscureEffect == .blur }
        var output = CIImage(cgImage: source)
        let extent = output.extent
        let scaleX = extent.width / image.size.width
        let scaleY = extent.height / image.size.height
        var mosaicOutput: CIImage?
        var mosaicMasks: [CIImage] = []

        // Combine masks only for rendering so one scan does not allocate a full-size bitmap per match.
        var remaining = obscures[...]
        while var annotation = remaining.popFirst() {
            if annotation.redactionCategory != nil {
                var rows = [annotation.rect]
                while let next = remaining.first, next.redactionCategory != nil,
                      next.obscureEffect == annotation.obscureEffect, next.obscureStrength == annotation.obscureStrength,
                      next.obscureBlurStrength == annotation.obscureBlurStrength {
                    rows.append(next.rect)
                    remaining.removeFirst()
                }
                annotation.setOutlineRows(rows)
            }
            guard let mask = obscureMask(
                for: annotation,
                imageSize: image.size,
                extent: extent,
                scaleX: scaleX,
                scaleY: scaleY
            ), let blend = renderingDependencies.makeFilter("CIBlendWithMask") else {
                if requireCompleteRendering { throw RenderingError.unavailable }
                continue
            }

            let filtered: CIImage?
            switch annotation.obscureEffect {
            case .pixelate:
                let blockSize = max(8, annotation.obscureStrength * 3) * max(scaleX, scaleY)
                filtered = mosaicPattern(blockSize: blockSize, softness: annotation.obscureBlurStrength, extent: extent)
            case .blur:
                let blur = renderingDependencies.makeFilter("CIGaussianBlur")
                blur?.setValue(output, forKey: kCIInputImageKey)
                blur?.setValue(
                    max(4, annotation.obscureBlurStrength * 1.5) * max(scaleX, scaleY),
                    forKey: kCIInputRadiusKey
                )
                let blurred = blur.flatMap(renderingDependencies.filterOutput)
                filtered = blurred?.clamped(to: extent).cropped(to: extent)
            }
            guard let filtered else {
                if requireCompleteRendering { throw RenderingError.unavailable }
                continue
            }

            blend.setValue(filtered, forKey: kCIInputImageKey)
            blend.setValue(output, forKey: kCIInputBackgroundImageKey)
            blend.setValue(mask, forKey: kCIInputMaskImageKey)
            if let blended = renderingDependencies.filterOutput(blend)?.cropped(to: extent) {
                output = blended
                if annotation.obscureEffect == .pixelate {
                    mosaicOutput = output
                    mosaicMasks.append(mask)
                }
            } else if requireCompleteRendering {
                throw RenderingError.unavailable
            }
        }

        if let mosaicOutput, obscures.contains(where: { $0.obscureEffect == .blur }) {
            for mask in mosaicMasks {
                guard let blend = renderingDependencies.makeFilter("CIBlendWithMask") else {
                    if requireCompleteRendering { throw RenderingError.unavailable }
                    continue
                }
                blend.setValue(mosaicOutput, forKey: kCIInputImageKey)
                blend.setValue(output, forKey: kCIInputBackgroundImageKey)
                blend.setValue(mask, forKey: kCIInputMaskImageKey)
                if let restored = renderingDependencies.filterOutput(blend)?.cropped(to: extent) {
                    output = restored
                } else if requireCompleteRendering {
                    throw RenderingError.unavailable
                }
            }
        }

        guard let result = renderingDependencies.makeCoreImage(output, source) else { throw RenderingError.unavailable }
        return NSImage(cgImage: result, size: image.size)
    }

    private static func obscureIntersectsImage(_ annotation: ScreenshotAnnotation, imageSize: CGSize) -> Bool {
        let imageBounds = CGRect(origin: .zero, size: imageSize)
        switch annotation.obscureShape {
        case .rectangle:
            return !annotation.rect.standardized.intersection(imageBounds).isEmpty
        case .brush:
            guard annotation.points.count > 1 else { return false }
            let path = CGMutablePath()
            path.addLines(between: annotation.points)
            let coverage = path.copy(strokingWithWidth: max(12, annotation.lineWidth * 5),
                                     lineCap: .round, lineJoin: .round, miterLimit: 10).boundingBoxOfPath
            return !coverage.intersection(imageBounds).isEmpty
        }
    }

    private func mosaicPattern(blockSize: CGFloat, softness: CGFloat, extent: CGRect) -> CIImage? {
        guard let tile = renderingDependencies.makeFilter("CIAffineTile") else { return nil }
        // A fixed tile keeps previews and exports identical, including on transparent sources.
        let contrast = 1 - 0.25 * min(1, max(0, softness / ScreenshotAnnotation.obscureStrengthUpperBound))
        let shades: [Int] = [
            64, 160, 96, 192, 128, 80, 176, 112,
            144, 96, 208, 112, 64, 160, 128, 192,
            80, 176, 128, 160, 192, 112, 64, 144,
            192, 112, 64, 144, 96, 208, 160, 80,
            128, 208, 160, 80, 176, 128, 96, 192,
            96, 144, 80, 192, 112, 64, 208, 160,
            176, 64, 128, 96, 160, 192, 112, 80,
            112, 192, 144, 208, 80, 144, 96, 176,
        ]
        let data = Data(shades.map { UInt8(128 + CGFloat($0 - 128) * contrast) })
        let pattern = CIImage(bitmapData: data, bytesPerRow: 8, size: CGSize(width: 8, height: 8),
                              format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())
        tile.setValue(pattern, forKey: kCIInputImageKey)
        return renderingDependencies.filterOutput(tile)?.samplingNearest()
            .transformed(by: CGAffineTransform(scaleX: blockSize, y: blockSize)).cropped(to: extent)
    }

    private func obscureMask(
        for annotation: ScreenshotAnnotation,
        imageSize: CGSize,
        extent: CGRect,
        scaleX: CGFloat,
        scaleY: CGFloat
    ) -> CIImage? {
        let width = Int(extent.width.rounded(.up))
        let height = Int(extent.height.rounded(.up))
        guard width > 0, height > 0,
              let context = renderingDependencies.makeMaskContext(width, height)
        else { return nil }

        context.setFillColor(CGColor(red: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        context.setShouldAntialias(annotation.obscureEffect != .pixelate)

        switch annotation.obscureShape {
        case .rectangle:
            let bounds = CGRect(origin: .zero, size: imageSize)
            for rect in annotation.outlineRows {
                let rect = rect.standardized.intersection(bounds)
                guard rect.width > 0, rect.height > 0 else { continue }
                context.fill(CGRect(
                    x: rect.minX * scaleX,
                    y: (imageSize.height - rect.maxY) * scaleY,
                    width: rect.width * scaleX,
                    height: rect.height * scaleY
                ))
            }
        case .brush:
            guard let first = annotation.points.first else { return nil }
            context.setLineWidth(max(12, annotation.lineWidth * 5) * max(scaleX, scaleY))
            context.setLineCap(.round)
            context.setLineJoin(.round)
            context.move(to: CGPoint(
                x: first.x * scaleX,
                y: (imageSize.height - first.y) * scaleY
            ))
            for point in annotation.points.dropFirst() {
                context.addLine(to: CGPoint(
                    x: point.x * scaleX,
                    y: (imageSize.height - point.y) * scaleY
                ))
            }
            context.strokePath()
        }

        guard let image = renderingDependencies.makeMaskImage(context) else { return nil }
        return CIImage(cgImage: image).cropped(to: extent)
    }

    private func saveUndoPoint(_ saved: Snapshot? = nil) {
        undoStack.append(saved ?? snapshot)
        if undoStack.count > 80 { undoStack.removeFirst() }
        redoStack.removeAll(keepingCapacity: true)
        syncHistoryState()
    }

    private func syncHistoryState() {
        canUndo = !undoStack.isEmpty
        canRedo = !redoStack.isEmpty
    }

    private var snapshot: Snapshot {
        Snapshot(
            image: image,
            annotations: annotations,
            nextNumber: nextNumber,
            hasExtractedImage: hasExtractedImage,
            cornerRadius: cornerRadius,
            extractionMode: extractionMode,
            extractionSource: extractionSource,
            extractionRegions: extractionRegions,
            sdrImage: sdrImage,
            redaction: redaction,
            beautifierStyle: beautifierStyle
        )
    }

    private func restore(_ snapshot: Snapshot) {
        var restoredRedaction = snapshot.redaction
        if image === snapshot.image {
            // Undo edits on the current image without changing the selected tool.
            restoredRedaction.isEnabled = redaction.isEnabled
        } else {
            image = snapshot.image
        }
        sdrImage = snapshot.sdrImage
        annotations = snapshot.annotations
        redaction = restoredRedaction
        nextNumber = snapshot.nextNumber
        hasExtractedImage = snapshot.hasExtractedImage
        cornerRadius = snapshot.cornerRadius
        endBeautifierAdjustment()
        beautifierStyle = snapshot.beautifierStyle
        extractionMode = snapshot.extractionMode
        extractionSource = snapshot.extractionSource
        extractionRegions = snapshot.extractionRegions
        refreshMosaicPreview()
    }

    private func refreshMosaicPreview() {
        mosaicPreviewImage = imageApplyingMosaics()
    }

    private static func translated(
        _ annotations: [ScreenshotAnnotation],
        by translation: CGSize
    ) -> [ScreenshotAnnotation] {
        annotations.map { annotation in
            var translated = annotation
            translated.points = annotation.points.map { point in
                CGPoint(x: point.x + translation.width, y: point.y + translation.height)
            }
            if annotation.rect != .zero {
                translated.rect = annotation.rect.offsetBy(
                    dx: translation.width,
                    dy: translation.height
                )
            }
            return translated
        }
    }

    private func draw(_ annotation: ScreenshotAnnotation, in imageSize: CGSize) {
        let color = annotation.kind == .highlighter
            ? NSColor(srgbRed: annotation.color.red, green: annotation.color.green,
                      blue: annotation.color.blue, alpha: annotation.color.alpha)
            : annotation.color.nsColor
        color.setStroke()
        color.setFill()

        let context = NSGraphicsContext.current?.cgContext
        context?.saveGState()
        defer { context?.restoreGState() }
        let center = appKitPoint(
            ScreenshotAnnotationGeometry.bounds(for: annotation).center,
            imageHeight: imageSize.height
        )
        context?.translateBy(x: center.x, y: center.y)
        context?.rotate(by: annotation.kind == .highlighter || annotation.kind == .rectangle ? -annotation.rotation : annotation.rotation)
        context?.translateBy(x: -center.x, y: -center.y)

        switch annotation.kind {
        case .rectangle:
            context?.translateBy(x: 0, y: imageSize.height)
            context?.scaleBy(x: 1, y: -1)
            context?.setLineWidth(annotation.lineWidth)
            context?.addPath(ScreenshotRegionOutline.path(for: annotation.outlineRows, cornerRadius: annotation.cornerRadius ?? 0))
            annotation.fillColor?.nsColor.setFill()
            context?.drawPath(using: annotation.fillColor == nil ? .stroke : .fillStroke)
        case .ellipse:
            let rect = appKitRect(annotation.rect, imageHeight: imageSize.height)
            let strokeWidth = min(annotation.lineWidth, min(rect.width, rect.height))
            let path = NSBezierPath(ovalIn: rect.insetBy(dx: strokeWidth / 2, dy: strokeWidth / 2))
            if let fill = annotation.fillColor {
                fill.nsColor.setFill()
                path.fill()
            }
            path.lineWidth = strokeWidth
            path.stroke()
        case .brush:
            drawLine(annotation.points, imageHeight: imageSize.height, lineWidth: annotation.lineWidth)
        case .highlighter:
            context?.translateBy(x: 0, y: imageSize.height)
            context?.scaleBy(x: 1, y: -1)
            let rows = annotation.outlineRows
            context?.setFillColor(color.withAlphaComponent(
                annotation.color.alpha * ScreenshotHighlighterGeometry.opacity
            ).cgColor)
            context?.addPath(ScreenshotRegionOutline.path(for: rows))
            context?.fillPath()
            if annotation.highlighterShowsMarkers, let first = rows.first {
                context?.setFillColor(color.cgColor)
                context?.addPath(ScreenshotHighlighterGeometry.markersPath(
                    in: first,
                    lineWidth: annotation.lineWidth,
                    endingAt: rows.last
                ).cgPath)
                context?.fillPath()
            }
        case .arrow:
            guard let start = annotation.points.first, let end = annotation.points.last else { return }
            if annotation.arrowStyle == .tapered,
               let shaftPoints = ScreenshotArrowGeometry.taperedShaftPoints(
                   from: start,
                   to: end,
                   lineWidth: annotation.lineWidth
               ) {
                let shaft = NSBezierPath()
                shaft.move(to: appKitPoint(shaftPoints[0], imageHeight: imageSize.height))
                for point in shaftPoints.dropFirst() {
                    shaft.line(to: appKitPoint(point, imageHeight: imageSize.height))
                }
                shaft.close()
                shaft.fill()
            } else {
                let line = NSBezierPath()
                line.move(to: appKitPoint(start, imageHeight: imageSize.height))
                line.line(to: appKitPoint(end, imageHeight: imageSize.height))
                line.lineWidth = annotation.lineWidth
                line.stroke()
            }
            let headPoints = ScreenshotArrowGeometry.headPoints(
                from: start,
                to: end,
                lineWidth: annotation.lineWidth,
                minimumLength: 10
            )
            let head = NSBezierPath()
            head.move(to: appKitPoint(headPoints.tip, imageHeight: imageSize.height))
            head.line(to: appKitPoint(headPoints.left, imageHeight: imageSize.height))
            head.move(to: appKitPoint(headPoints.tip, imageHeight: imageSize.height))
            head.line(to: appKitPoint(headPoints.right, imageHeight: imageSize.height))
            head.lineWidth = annotation.lineWidth
            head.stroke()
        case .number:
            guard let point = annotation.points.first else { return }
            let center = appKitPoint(point, imageHeight: imageSize.height)
            let radius = ScreenshotAnnotationGeometry.numberDiameter(for: annotation.lineWidth) / 2
            let circle = NSBezierPath(ovalIn: NSRect(
                x: center.x - radius,
                y: center.y - radius,
                width: radius * 2,
                height: radius * 2
            ))
            color.setFill()
            NSColor.white.setStroke()
            circle.lineWidth = 1.5
            circle.fill()
            circle.stroke()
            let text = "\(annotation.number)" as NSString
            let font = NSFont.systemFont(ofSize: radius * 0.9, weight: .bold)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.white,
            ]
            let textSize = text.size(withAttributes: attributes)
            text.draw(
                at: NSPoint(
                    x: center.x - textSize.width / 2,
                    y: center.y - textSize.height / 2
                ),
                withAttributes: attributes
            )
        case .text:
            guard !annotation.points.isEmpty else { return }
            let bounds = ScreenshotAnnotationGeometry.bounds(for: annotation)
            ScreenshotTextRendering.draw(
                annotation.text,
                color: annotation.color,
                fontSize: annotation.fontSize,
                in: NSRect(
                    x: bounds.minX,
                    y: imageSize.height - bounds.maxY,
                    width: bounds.width,
                    height: bounds.height
                )
            )
        case .mosaic:
            break
        }
    }

    private func drawLine(_ points: [CGPoint], imageHeight: CGFloat, lineWidth: CGFloat) {
        guard let first = points.first else { return }
        let path = NSBezierPath()
        path.move(to: appKitPoint(first, imageHeight: imageHeight))
        for point in points.dropFirst() {
            path.line(to: appKitPoint(point, imageHeight: imageHeight))
        }
        path.lineWidth = lineWidth
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private func appKitPoint(_ point: CGPoint, imageHeight: CGFloat) -> CGPoint {
        CGPoint(x: point.x, y: imageHeight - point.y)
    }

    private func appKitRect(_ rect: CGRect, imageHeight: CGFloat) -> CGRect {
        let normalized = rect.standardized
        return CGRect(
            x: normalized.minX,
            y: imageHeight - normalized.maxY,
            width: normalized.width,
            height: normalized.height
        )
    }

    private static func stackedImage(
        first: NSImage,
        second: NSImage,
        direction: ScreenshotLongCaptureDirection,
        match: ScreenshotLongCaptureMatch?
    ) -> NSImage? {
        let placement = match?.placement ?? .append
        let overlapFraction = match?.overlapFraction ?? 0
        let size: CGSize = switch direction {
        case .vertical:
            CGSize(
                width: max(first.size.width, second.size.width),
                height: first.size.height + second.size.height * (1 - overlapFraction)
            )
        case .horizontal:
            CGSize(
                width: first.size.width + second.size.width * (1 - overlapFraction),
                height: max(first.size.height, second.size.height)
            )
        }
        guard size.width > 0, size.height > 0 else { return nil }

        if let firstCGImage = first.cgImage(forProposedRect: nil, context: nil, hints: nil),
           let secondCGImage = second.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            // The matcher reports an exact pixel overlap. Rounding it again here (or scaling a fraction)
            // is what left a duplicated strip at the seam of long screenshots.
            let overlap = min(
                match?.overlapPixels ?? 0,
                direction == .vertical
                    ? min(firstCGImage.height, secondCGImage.height)
                    : min(firstCGImage.width, secondCGImage.width)
            )
            if let output = ScreenshotImageRendering.bitmapContext(
                width: direction == .vertical
                    ? max(firstCGImage.width, secondCGImage.width)
                    : firstCGImage.width + secondCGImage.width - overlap,
                height: direction == .vertical
                    ? firstCGImage.height + secondCGImage.height - overlap
                    : max(firstCGImage.height, secondCGImage.height),
                matching: ScreenshotImageRendering.isHDR(firstCGImage) ? firstCGImage : secondCGImage
            ) {
                output.interpolationQuality = .none
                output.setFillColor(NSColor.white.cgColor)
                output.fill(CGRect(x: 0, y: 0, width: output.width, height: output.height))
                // Centring is snapped to whole pixels: a half-pixel origin mixed with `.none`
                // interpolation smears the edge column of the shorter frame into a pale hairline.
                let verticalOrigin = (CGFloat(output.width - firstCGImage.width) / 2).rounded(.down)
                let secondVerticalOrigin = (CGFloat(output.width - secondCGImage.width) / 2).rounded(.down)
                let horizontalOrigin = (CGFloat(output.height - firstCGImage.height) / 2).rounded(.down)
                let secondHorizontalOrigin = (CGFloat(output.height - secondCGImage.height) / 2).rounded(.down)
                switch direction {
                case .vertical:
                    if placement == .append {
                        output.draw(
                            firstCGImage,
                            in: CGRect(
                                x: verticalOrigin,
                                y: CGFloat(secondCGImage.height - overlap),
                                width: CGFloat(firstCGImage.width),
                                height: CGFloat(firstCGImage.height)
                            )
                        )
                        output.draw(
                            secondCGImage,
                            in: CGRect(
                                x: secondVerticalOrigin,
                                y: 0,
                                width: CGFloat(secondCGImage.width),
                                height: CGFloat(secondCGImage.height)
                            )
                        )
                    } else {
                        output.draw(
                            firstCGImage,
                            in: CGRect(
                                x: verticalOrigin,
                                y: 0,
                                width: CGFloat(firstCGImage.width),
                                height: CGFloat(firstCGImage.height)
                            )
                        )
                        output.draw(
                            secondCGImage,
                            in: CGRect(
                                x: secondVerticalOrigin,
                                y: CGFloat(firstCGImage.height - overlap),
                                width: CGFloat(secondCGImage.width),
                                height: CGFloat(secondCGImage.height)
                            )
                        )
                    }
                case .horizontal:
                    if placement == .append {
                        output.draw(
                            firstCGImage,
                            in: CGRect(
                                x: 0,
                                y: horizontalOrigin,
                                width: CGFloat(firstCGImage.width),
                                height: CGFloat(firstCGImage.height)
                            )
                        )
                        output.draw(
                            secondCGImage,
                            in: CGRect(
                                x: CGFloat(firstCGImage.width - overlap),
                                y: secondHorizontalOrigin,
                                width: CGFloat(secondCGImage.width),
                                height: CGFloat(secondCGImage.height)
                            )
                        )
                    } else {
                        output.draw(
                            firstCGImage,
                            in: CGRect(
                                x: CGFloat(secondCGImage.width - overlap),
                                y: horizontalOrigin,
                                width: CGFloat(firstCGImage.width),
                                height: CGFloat(firstCGImage.height)
                            )
                        )
                        output.draw(
                            secondCGImage,
                            in: CGRect(
                                x: 0,
                                y: secondHorizontalOrigin,
                                width: CGFloat(secondCGImage.width),
                                height: CGFloat(secondCGImage.height)
                            )
                        )
                    }
                }
                if let combined = output.makeImage(),
                   let preserved = ScreenshotImageRendering.preservingHeadroom(combined,
                                                                               from: ScreenshotImageRendering.isHDR(firstCGImage) ? firstCGImage : secondCGImage) {
                    return NSImage(cgImage: preserved, size: size)
                }
            }
        }

        let output = NSImage(size: size)
        output.lockFocus()
        NSColor.white.setFill()
        NSBezierPath(rect: NSRect(origin: .zero, size: size)).fill()
        switch direction {
        case .vertical:
            let addedHeight = second.size.height * (1 - overlapFraction)
            let firstY = placement == .append ? addedHeight : 0
            let secondY = placement == .append ? 0 : first.size.height - second.size.height * overlapFraction
            first.draw(
                in: NSRect(x: (size.width - first.size.width) / 2, y: firstY, width: first.size.width, height: first.size.height),
                from: .zero, operation: .sourceOver, fraction: 1
            )
            second.draw(
                in: NSRect(x: (size.width - second.size.width) / 2, y: secondY, width: second.size.width, height: second.size.height),
                from: .zero, operation: .sourceOver, fraction: 1
            )
        case .horizontal:
            let addedWidth = second.size.width * (1 - overlapFraction)
            let firstX = placement == .append ? 0 : addedWidth
            let secondX = placement == .append ? first.size.width - second.size.width * overlapFraction : 0
            first.draw(
                in: NSRect(x: firstX, y: (size.height - first.size.height) / 2, width: first.size.width, height: first.size.height),
                from: .zero, operation: .sourceOver, fraction: 1
            )
            second.draw(
                in: NSRect(x: secondX, y: (size.height - second.size.height) / 2, width: second.size.width, height: second.size.height),
                from: .zero, operation: .sourceOver, fraction: 1
            )
        }
        output.unlockFocus()
        return output
    }

    private static let ciContext = CIContext()
}

@MainActor
final class ScreenshotAnnotationSelectionState: ObservableObject {
    @Published var selectedAnnotationID: UUID?
    @Published var isInlineTextEditing = false

    func deselect() {
        selectedAnnotationID = nil
    }

    func deleteSelectedAnnotation(from model: ScreenshotEditorModel) -> Bool {
        guard !isInlineTextEditing, let selectedAnnotationID else { return false }
        guard model.annotations.contains(where: { $0.id == selectedAnnotationID }) else {
            deselect()
            return false
        }
        model.remove(id: selectedAnnotationID)
        deselect()
        return true
    }
}

struct ScreenshotCanvasGeometry {
    let canvasSize: CGSize
    let imageSize: CGSize
    let scale: CGFloat
    let origin: CGPoint
    let offset: CGSize

    init(canvasSize: CGSize, imageSize: CGSize, zoom: CGFloat = 1, offset: CGSize = .zero) {
        self.canvasSize = canvasSize
        self.imageSize = imageSize
        let widthScale = canvasSize.width / max(imageSize.width, 1)
        let heightScale = canvasSize.height / max(imageSize.height, 1)
        scale = min(widthScale, heightScale) * max(0.01, zoom)
        let renderedSize = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        self.offset = Self.clampedOffset(offset, canvasSize: canvasSize, renderedSize: renderedSize)
        origin = CGPoint(
            x: (canvasSize.width - renderedSize.width) / 2 + self.offset.width,
            y: (canvasSize.height - renderedSize.height) / 2 + self.offset.height
        )
    }

    init(canvasSize: CGSize, imageSize: CGSize, scale: CGFloat, origin: CGPoint, offset: CGSize) {
        self.canvasSize = canvasSize
        self.imageSize = imageSize
        self.scale = scale
        self.origin = origin
        self.offset = offset
    }

    /// Maps the image into the canvas that renders it. While a selection handle is being dragged the
    /// canvas already follows the new selection but the crop only lands on release, so the mapping stays
    /// frozen to `canvasAtResizeStart`: annotations hold their on-screen position instead of rescaling to
    /// the in-flight selection and snapping back once the new crop replaces the image.
    static func fitting(
        imageSize: CGSize,
        in canvas: CGRect,
        frozenAt canvasAtResizeStart: CGRect?,
        zoom: CGFloat = 1,
        offset: CGSize = .zero
    ) -> ScreenshotCanvasGeometry {
        let base = ScreenshotCanvasGeometry(
            canvasSize: canvasAtResizeStart?.size ?? canvas.size,
            imageSize: imageSize,
            zoom: zoom,
            offset: offset
        )
        guard let canvasAtResizeStart else { return base }
        return ScreenshotCanvasGeometry(
            canvasSize: canvas.size,
            imageSize: imageSize,
            scale: base.scale,
            origin: CGPoint(
                x: base.origin.x + canvasAtResizeStart.minX - canvas.minX,
                y: base.origin.y + canvasAtResizeStart.minY - canvas.minY
            ),
            offset: base.offset
        )
    }

    var renderedSize: CGSize {
        CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
    }

    func clampedOffset(_ offset: CGSize) -> CGSize {
        Self.clampedOffset(offset, canvasSize: canvasSize, renderedSize: renderedSize)
    }

    private static func clampedOffset(
        _ offset: CGSize,
        canvasSize: CGSize,
        renderedSize: CGSize
    ) -> CGSize {
        let horizontalLimit = max(0, (renderedSize.width - canvasSize.width) / 2)
        let verticalLimit = max(0, (renderedSize.height - canvasSize.height) / 2)
        return CGSize(
            width: min(max(offset.width, -horizontalLimit), horizontalLimit),
            height: min(max(offset.height, -verticalLimit), verticalLimit)
        )
    }

    func imagePoint(from canvasPoint: CGPoint) -> CGPoint {
        CGPoint(
            x: min(max((canvasPoint.x - origin.x) / max(scale, 0.0001), 0), imageSize.width),
            y: min(max((canvasPoint.y - origin.y) / max(scale, 0.0001), 0), imageSize.height)
        )
    }

    func canvasPoint(from imagePoint: CGPoint) -> CGPoint {
        CGPoint(x: origin.x + imagePoint.x * scale, y: origin.y + imagePoint.y * scale)
    }

    func canvasRect(from imageRect: CGRect) -> CGRect {
        let rect = imageRect.standardized
        return CGRect(
            x: origin.x + rect.minX * scale,
            y: origin.y + rect.minY * scale,
            width: rect.width * scale,
            height: rect.height * scale
        )
    }
}

enum ScreenshotCanvasStyle {
    static let draftDashPattern: [CGFloat] = []
    static let smartRegionPreviewDashPattern: [CGFloat] = [4, 3]
    static let smartRegionPreviewLineWidth: CGFloat = 1
}

@MainActor
struct ScreenshotToolbarDragWrapper<Content: View>: View {
    private let content: Content
    let restingCenter: CGPoint
    let toolbarSize: CGSize
    let bounds: CGRect
    let onDragEnd: (CGPoint) -> Void

    init(
        restingCenter: CGPoint,
        toolbarSize: CGSize,
        bounds: CGRect,
        onDragEnd: @escaping (CGPoint) -> Void,
        @ViewBuilder content: () -> Content
    ) {
        self.restingCenter = restingCenter
        self.toolbarSize = toolbarSize
        self.bounds = bounds
        self.onDragEnd = onDragEnd
        self.content = content()
    }

    var body: some View {
        ScreenshotToolbarDragRepresentable(
            rootView: content,
            restingCenter: restingCenter,
            toolbarSize: toolbarSize,
            bounds: bounds,
            onDragEnd: onDragEnd
        )
        .frame(width: max(0, bounds.width), height: max(0, bounds.height))
    }
}

private struct ScreenshotToolbarDragRepresentable<Content: View>: NSViewRepresentable {
    typealias NSViewType = ScreenshotToolbarDragContainer<Content>

    let rootView: Content
    let restingCenter: CGPoint
    let toolbarSize: CGSize
    let bounds: CGRect
    let onDragEnd: (CGPoint) -> Void

    func makeNSView(context: Context) -> ScreenshotToolbarDragContainer<Content> {
        ScreenshotToolbarDragContainer(
            rootView: rootView,
            restingCenter: restingCenter,
            toolbarSize: toolbarSize,
            bounds: bounds,
            onDragEnd: onDragEnd
        )
    }

    func updateNSView(
        _ nsView: ScreenshotToolbarDragContainer<Content>,
        context: Context
    ) {
        nsView.update(
            rootView: rootView,
            restingCenter: restingCenter,
            toolbarSize: toolbarSize,
            bounds: bounds,
            onDragEnd: onDragEnd
        )
    }
}

@MainActor
final class ScreenshotToolbarDragContainer<Content: View>: NSView {
    private let hostingView: NSHostingView<Content>
    private let toolbarView = ScreenshotToolbarContentView()
    private let dragHandleView = ScreenshotToolbarDragHandleView()
    private var restingCenter: CGPoint
    private var toolbarSize: CGSize
    private var layoutBounds: CGRect
    private var onDragEnd: (CGPoint) -> Void
    private var dragStartPoint: CGPoint?
    private var dragStartCenter: CGPoint?
    private var isDragging = false

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    init(
        rootView: Content,
        restingCenter: CGPoint,
        toolbarSize: CGSize,
        bounds: CGRect,
        onDragEnd: @escaping (CGPoint) -> Void
    ) {
        hostingView = NSHostingView(rootView: rootView)
        self.restingCenter = restingCenter
        self.toolbarSize = toolbarSize
        layoutBounds = bounds
        self.onDragEnd = onDragEnd
        super.init(frame: .zero)

        toolbarView.addSubview(hostingView)
        toolbarView.addSubview(dragHandleView)
        addSubview(toolbarView)
        dragHandleView.toolTip = AppLocalization.text("拖动工具栏")

        dragHandleView.onMouseDown = { [weak self] event in
            self?.beginDrag(with: event)
        }
        dragHandleView.onMouseDragged = { [weak self] event in
            self?.continueDrag(with: event)
        }
        dragHandleView.onMouseUp = { [weak self] event in
            self?.endDrag(with: event)
        }
        updateToolbarFrame(center: restingCenter)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func update(
        rootView: Content,
        restingCenter: CGPoint,
        toolbarSize: CGSize,
        bounds: CGRect,
        onDragEnd: @escaping (CGPoint) -> Void
    ) {
        hostingView.rootView = rootView
        self.restingCenter = restingCenter
        self.toolbarSize = toolbarSize
        layoutBounds = bounds
        self.onDragEnd = onDragEnd
        guard !isDragging else { return }
        updateToolbarFrame(center: restingCenter)
    }

    override func layout() {
        super.layout()
        guard !isDragging else { return }
        updateToolbarFrame(center: restingCenter)
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let hit = super.hitTest(point)
        return hit === self ? nil : hit
    }

    private func updateToolbarFrame(center: CGPoint) {
        let clampedCenter = ScreenshotToolbarLayout.clampedCenter(
            center,
            toolbarSize: toolbarSize,
            in: layoutBounds
        )
        toolbarView.frame = CGRect(
            x: clampedCenter.x - toolbarSize.width / 2,
            y: clampedCenter.y - toolbarSize.height / 2,
            width: toolbarSize.width,
            height: toolbarSize.height
        )
        updateToolbarSubviews()
    }

    private func moveToolbar(to center: CGPoint) {
        let clampedCenter = ScreenshotToolbarLayout.clampedCenter(
            center,
            toolbarSize: toolbarSize,
            in: layoutBounds
        )
        toolbarView.setFrameOrigin(CGPoint(
            x: clampedCenter.x - toolbarSize.width / 2,
            y: clampedCenter.y - toolbarSize.height / 2
        ))
    }

    private func updateToolbarSubviews() {
        hostingView.frame = toolbarView.bounds
        dragHandleView.frame = CGRect(
            x: 0,
            y: 0,
            width: ScreenshotToolbarLayout.horizontalPadding
                + ScreenshotToolbarLayout.dragHandleWidth,
            height: toolbarSize.height
        )
    }

    private func beginDrag(with event: NSEvent) {
        dragStartPoint = event.locationInWindow
        dragStartCenter = toolbarView.frame.center
        isDragging = false
    }

    private func continueDrag(with event: NSEvent) {
        guard let dragStartPoint, let dragStartCenter else { return }
        let currentPoint = event.locationInWindow
        let translation = CGSize(
            width: currentPoint.x - dragStartPoint.x,
            height: dragStartPoint.y - currentPoint.y
        )
        isDragging = true
        moveToolbar(to: CGPoint(
            x: dragStartCenter.x + translation.width,
            y: dragStartCenter.y + translation.height
        ))
    }

    private func endDrag(with event: NSEvent) {
        guard let dragStartPoint, let dragStartCenter else { return }
        defer {
            self.dragStartPoint = nil
            self.dragStartCenter = nil
            isDragging = false
        }
        guard isDragging else { return }

        let currentPoint = event.locationInWindow
        let finalCenter = ScreenshotToolbarLayout.clampedCenter(
            CGPoint(
                x: dragStartCenter.x + currentPoint.x - dragStartPoint.x,
                y: dragStartCenter.y + dragStartPoint.y - currentPoint.y
            ),
            toolbarSize: toolbarSize,
            in: layoutBounds
        )
        moveToolbar(to: finalCenter)
        onDragEnd(finalCenter)
    }
}

@MainActor
private final class ScreenshotToolbarContentView: NSView {
    override var isFlipped: Bool { true }
}

@MainActor
final class ScreenshotToolbarDragHandleView: NSView {
    var onMouseDown: ((NSEvent) -> Void)?
    var onMouseDragged: ((NSEvent) -> Void)?
    var onMouseUp: ((NSEvent) -> Void)?

    override var isFlipped: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        onMouseDown?(event)
    }

    override func mouseDragged(with event: NSEvent) {
        onMouseDragged?(event)
    }

    override func mouseUp(with event: NSEvent) {
        onMouseUp?(event)
    }
}

enum ScreenshotToolbarLayout {
    static let controlCount = 20
    /// Chinese fits every toolbar label in a 60pt cell (widest: the Chinese "Unpin" label at 40pt).
    /// The same words run 61–145pt in other languages, and growing every equal cell to fit would push the rail beyond
    /// the viewport and clip tools away. Those languages drop to icons only —
    /// every button already carries the full wording in `.help`.
    static var controlWidth: CGFloat { showsControlTitles ? 60 : 34 }
    static var hdrButtonWidth: CGFloat { showsControlTitles ? 32 : controlWidth }
    static let controlHeight: CGFloat = 28
    static let dragHandleWidth: CGFloat = 28
    static let dragHandleColumns = 2
    static let dragHandleRows = 3
    static let dragHandleDotRadius: CGFloat = 2
    static let dragHandleHorizontalSpacing: CGFloat = 6
    static let dragHandleVerticalSpacing: CGFloat = 5
    static let spacing: CGFloat = 2
    static let horizontalPadding: CGFloat = 5
    static let height: CGFloat = 38
    static let cornerRadius: CGFloat = 10
    static let borderOpacity: Double = 0.08

    static var contentWidth: CGFloat {
        contentWidth(forControlCount: controlCount)
    }

    static func contentWidth(
        forControlCount count: Int,
        statusMessage: String? = nil,
        includesDragHandle: Bool = true,
        hdrSlotWidth: CGFloat? = nil
    ) -> CGFloat {
        let itemCount = (includesDragHandle ? 1 : 0) + count + (statusMessage == nil ? 0 : 1)
        return horizontalPadding * 2
            + (includesDragHandle ? dragHandleWidth : 0)
            + CGFloat(count) * controlWidth
            + (hdrSlotWidth.map { $0 - controlWidth } ?? 0)
            + (statusMessage.map(statusWidth(for:)) ?? 0)
            + CGFloat(max(0, itemCount - 1)) * spacing
    }

    static func statusWidth(for message: String) -> CGFloat {
        min(240, ceil((message as NSString).size(withAttributes: [
            .font: NSFont.systemFont(ofSize: 11)
        ]).width))
    }

    static func viewportWidth(
        availableWidth: CGFloat,
        controlCount: Int = controlCount,
        statusMessage: String? = nil,
        hdrSlotWidth: CGFloat? = nil
    ) -> CGFloat {
        min(contentWidth(
            forControlCount: controlCount,
            statusMessage: statusMessage,
            hdrSlotWidth: hdrSlotWidth
        ), max(0, availableWidth - 24))
    }

    /// Every label the 60pt cells host, in the same order `toolbar(viewportWidth:popoverEdge:)` builds
    /// them. Mosaic is excluded because the rail renders the obscure effect instead.
    private static var titleKeys: [String] {
        ScreenshotTool.allCases.filter { $0 != .mosaic }.map(\.title)
            + ScreenshotObscureEffect.allCases.map(\.title)
            + ScreenshotLongCaptureDirection.allCases.map(\.title)
            + ["圆角", "套壳", "取色", "撤销", "重做", "继续", "长截图", "完成", "缩小", "放大", "取消置顶", "钉图", "暂存", "复制", "保存", "关闭"]
    }

    /// `NSCache` is thread-safe; declared with `nonisolated(unsafe)` to satisfy strict concurrency checking.
    private nonisolated(unsafe) static let titleFitCache = NSCache<NSString, NSNumber>()

    private static func titleWidth(_ key: String, language: AppLanguage, font: NSFont) -> CGFloat {
        (AppLocalization.string(key, language: language) as NSString)
            .size(withAttributes: [.font: font]).width
    }

    /// The obscure panel's strength labels share a 36pt column, which every Chinese wording fits
    /// (widest: the Chinese blur label at 33pt). Translations run to 89pt for German, so widen the column
    /// by the overflow only: Chinese keeps its 36pt and the popover grows instead of truncating.
    static var obscureStrengthLabelWidth: CGFloat {
        obscureStrengthLabelWidth(for: AppLocalization.currentLanguage)
    }

    static func obscureStrengthLabelWidth(for language: AppLanguage) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 11, weight: .medium)
        func widest(_ language: AppLanguage) -> CGFloat {
            ["粗细", "模糊度", "格子"]
                .map { ceil(titleWidth($0, language: language, font: font)) }
                .max() ?? 0
        }
        return 36 + max(0, widest(language) - widest(.simplifiedChinese))
    }

    /// The Chinese wording is what the 60pt cells were sized around, so it is also the budget: a
    /// language keeps its titles only while no label is wider than the widest Chinese one, which lets
    /// `fitsSingleLine` absorb the remainder. Chinese is compared against itself and always fits, so
    /// its rail never changes.
    static var showsControlTitles: Bool {
        showsControlTitles(for: AppLocalization.currentLanguage)
    }

    static func showsControlTitles(for language: AppLanguage) -> Bool {
        let cacheKey = language.rawValue as NSString
        if let cached = titleFitCache.object(forKey: cacheKey) { return cached.boolValue }
        let font = NSFont.systemFont(ofSize: 10, weight: .medium)
        let budget = titleKeys
            .map { ceil(titleWidth($0, language: .simplifiedChinese, font: font)) }
            .max() ?? 0
        let fits = titleKeys.allSatisfy { ceil(titleWidth($0, language: language, font: font)) <= budget }
        titleFitCache.setObject(NSNumber(value: fits), forKey: cacheKey)
        return fits
    }

    static func clampedCenter(_ center: CGPoint, toolbarSize: CGSize, in bounds: CGRect) -> CGPoint {
        let halfWidth = toolbarSize.width / 2
        let halfHeight = toolbarSize.height / 2
        let minimumX = bounds.minX + halfWidth
        let maximumX = bounds.maxX - halfWidth
        let minimumY = bounds.minY + halfHeight
        let maximumY = bounds.maxY - halfHeight
        return CGPoint(
            x: minimumX <= maximumX ? min(max(center.x, minimumX), maximumX) : bounds.midX,
            y: minimumY <= maximumY ? min(max(center.y, minimumY), maximumY) : bounds.midY
        )
    }
}

enum ScreenshotToolPopoverPlacement {
    static func preferredEdge(
        toolbarFrame: CGRect,
        selectionRect: CGRect?,
        bounds: CGRect
    ) -> Edge {
        guard let selectionRect, !selectionRect.isEmpty else { return .bottom }

        let toolbar = toolbarFrame.standardized
        let selection = selectionRect.standardized
        let overlapAbove = max(0, toolbar.minY - selection.minY)
        let overlapBelow = max(0, selection.maxY - toolbar.maxY)

        if overlapAbove == 0, overlapBelow > 0 { return .top }
        if overlapBelow == 0, overlapAbove > 0 { return .bottom }
        if overlapAbove != overlapBelow {
            return overlapAbove < overlapBelow ? .top : .bottom
        }

        let aboveSpace = max(0, toolbar.minY - bounds.minY)
        let belowSpace = max(0, bounds.maxY - toolbar.maxY)
        return aboveSpace > belowSpace ? .top : .bottom
    }
}

struct ScreenshotToolbarDragDots: View {
    var body: some View {
        Canvas { context, size in
            let totalWidth = ScreenshotToolbarLayout.dragHandleHorizontalSpacing
                * CGFloat(ScreenshotToolbarLayout.dragHandleColumns - 1)
            let totalHeight = ScreenshotToolbarLayout.dragHandleVerticalSpacing
                * CGFloat(ScreenshotToolbarLayout.dragHandleRows - 1)
            let startX = (size.width - totalWidth) / 2
            let startY = (size.height - totalHeight) / 2

            for row in 0..<ScreenshotToolbarLayout.dragHandleRows {
                for column in 0..<ScreenshotToolbarLayout.dragHandleColumns {
                    let center = CGPoint(
                        x: startX + CGFloat(column) * ScreenshotToolbarLayout.dragHandleHorizontalSpacing,
                        y: startY + CGFloat(row) * ScreenshotToolbarLayout.dragHandleVerticalSpacing
                    )
                    let radius = ScreenshotToolbarLayout.dragHandleDotRadius
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: center.x - radius,
                            y: center.y - radius,
                            width: radius * 2,
                            height: radius * 2
                        )),
                        with: .color(.secondary.opacity(0.7))
                    )
                }
            }
        }
        .accessibilityHidden(true)
    }
}

struct ScreenshotEditorOverlayConfiguration {
    let backgroundImage: NSImage
    let initialSelection: CGRect
    let cropImage: (CGRect) -> NSImage?
    var cropSDRImage: ((CGRect) -> NSImage?)? = nil
}

private struct ScreenshotOutlinedText: NSViewRepresentable {
    let text: String
    let color: ScreenshotRGBA
    let fontSize: CGFloat

    func makeNSView(context: Context) -> ScreenshotOutlinedTextView {
        ScreenshotOutlinedTextView(
            text: text,
            color: color,
            fontSize: fontSize
        )
    }

    func updateNSView(_ nsView: ScreenshotOutlinedTextView, context: Context) {
        nsView.update(text: text, color: color, fontSize: fontSize)
    }
}

private final class ScreenshotOutlinedTextView: NSView {
    private var text = ""
    private var color = ScreenshotRGBA.accent
    private var fontSize = ScreenshotTextRendering.defaultFontSize

    override var isOpaque: Bool { false }

    init(text: String, color: ScreenshotRGBA, fontSize: CGFloat) {
        super.init(frame: .zero)
        update(text: text, color: color, fontSize: fontSize)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
    }

    func update(text: String, color: ScreenshotRGBA, fontSize: CGFloat) {
        self.text = text
        self.color = color
        self.fontSize = fontSize
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard !text.isEmpty else { return }
        ScreenshotTextRendering.draw(
            text,
            color: color,
            fontSize: fontSize,
            in: bounds
        )
    }
}

private final class ScreenshotInlineTextView: NSTextView {
    var placeholder = ""
    var placeholderColor = NSColor.labelColor
    var onCancel: () -> Void = {}

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholder.isEmpty else { return }
        (placeholder as NSString).draw(
            at: .zero,
            withAttributes: [
                .font: font ?? NSFont.systemFont(ofSize: ScreenshotTextRendering.defaultFontSize),
                .foregroundColor: placeholderColor,
            ]
        )
    }

    override func cancelOperation(_ sender: Any?) {
        onCancel()
    }
}

private struct ScreenshotInlineTextEditor: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let color: ScreenshotRGBA
    let placeholderColor: ScreenshotRGBA
    let fontSize: CGFloat
    let width: CGFloat
    let onCancel: () -> Void
    let onTextChange: (String) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeNSView(context: Context) -> ScreenshotInlineTextView {
        let textView = ScreenshotInlineTextView()
        textView.delegate = context.coordinator
        textView.isEditable = true
        textView.isSelectable = true
        textView.isRichText = false
        textView.allowsUndo = true
        textView.drawsBackground = false
        textView.textContainerInset = .zero
        textView.textContainer?.lineFragmentPadding = 0
        textView.isHorizontallyResizable = false
        textView.isVerticallyResizable = true
        textView.minSize = .zero
        textView.maxSize = NSSize(
            width: CGFloat.greatestFiniteMagnitude,
            height: CGFloat.greatestFiniteMagnitude
        )
        textView.onCancel = onCancel
        return textView
    }

    func updateNSView(_ textView: ScreenshotInlineTextView, context: Context) {
        context.coordinator.parent = self
        textView.placeholder = AppLocalization.text("输入文字")
        textView.placeholderColor = placeholderColor.nsColor.withAlphaComponent(
            placeholderColor.alpha * ScreenshotInlineTextLayout.placeholderOpacity
        )
        textView.textContainer?.containerSize = NSSize(
            width: max(width, 1),
            height: .greatestFiniteMagnitude
        )
        textView.textContainer?.widthTracksTextView = true

        if textView.string != text {
            textView.string = text
        }

        let font = ScreenshotTextRendering.font(for: fontSize)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color.nsColor,
        ]
        textView.font = font
        textView.textColor = color.nsColor
        textView.insertionPointColor = color.nsColor
        textView.typingAttributes = attributes
        textView.textStorage?.setAttributes(
            attributes,
            range: NSRange(location: 0, length: (textView.string as NSString).length)
        )
        textView.needsDisplay = true

        if isFocused {
            DispatchQueue.main.async {
                guard textView.window?.firstResponder !== textView else { return }
                textView.window?.makeFirstResponder(textView)
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: ScreenshotInlineTextEditor

        init(_ parent: ScreenshotInlineTextEditor) {
            self.parent = parent
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.isFocused = true
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            parent.text = textView.string
            parent.onTextChange(textView.string)
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
        }
    }
}

private struct BeautifierTransitionKey: Equatable {
    let isEnabled: Bool
    let deviceModel: ScreenshotMacDeviceModel
    let finish: ScreenshotMacDeviceFinish
    let padding: CGFloat
    let backdrop: ScreenshotBeautifierBackdrop

    init(style: ScreenshotBeautifierStyle) {
        isEnabled = style.isEnabled
        deviceModel = style.deviceModel
        finish = style.finish
        padding = style.padding
        backdrop = style.backdrop
    }
}

struct ScreenshotTransparencyBackground: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(nsColor: .white)))
            let tileSize: CGFloat = 10
            for y in 0..<Int(ceil(size.height / tileSize)) {
                for x in 0..<Int(ceil(size.width / tileSize)) where (x + y).isMultiple(of: 2) {
                    context.fill(Path(CGRect(
                        x: CGFloat(x) * tileSize, y: CGFloat(y) * tileSize,
                        width: tileSize, height: tileSize
                    )), with: .color(Color(white: 0.88)))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ScreenshotToolAttributesRow<Content: View>: View {
    var spacing: CGFloat = 10
    @ViewBuilder var content: Content

    var body: some View {
        HStack(spacing: spacing) {
            content
        }
        .keepsIntrinsicWidth()
        .padding(.horizontal, 12)
        .frame(height: ScreenshotToolbarLayout.height)
    }
}

struct ScreenshotExtractionControls: View {
    @Environment(\.locale) private var locale
    @ObservedObject var model: ScreenshotEditorModel
    let onSelectMode: (ScreenshotExtractionMode) -> Void

    var body: some View {
        ScreenshotToolAttributesRow {
            ScreenshotExtractionModePicker(
                selection: model.extractionMode,
                status: model.isExtracting ? AppLocalization.string("正在提取...", locale: locale) : model.statusMessage,
                locale: locale, onSelectMode: onSelectMode
            )
        }
    }
}

private struct ScreenshotExtractionModePicker: NSViewRepresentable {
    @Environment(\.layoutDirection) private var layoutDirection
    var selection: ScreenshotExtractionMode?
    let status: String?
    let locale: Locale
    let onSelectMode: (ScreenshotExtractionMode) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSSegmentedControl {
        let control = NSSegmentedControl()
        control.segmentCount = ScreenshotExtractionMode.allCases.count
        control.target = context.coordinator
        control.action = #selector(Coordinator.selectMode(_:))
        return control
    }

    func updateNSView(_ control: NSSegmentedControl, context: Context) {
        context.coordinator.picker = self
        control.userInterfaceLayoutDirection = layoutDirection == .rightToLeft ? .rightToLeft : .leftToRight
        for (index, mode) in ScreenshotExtractionMode.allCases.enumerated() {
            control.setLabel(AppLocalization.string(mode.title, locale: locale), forSegment: index)
            control.setSelected(selection == mode, forSegment: index)
            control.setToolTip(selection == mode ? status : nil, forSegment: index)
        }
        control.setAccessibilityLabel(AppLocalization.string("提取方式", locale: locale))
    }

    @MainActor
    final class Coordinator: NSObject {
        var picker: ScreenshotExtractionModePicker

        init(_ picker: ScreenshotExtractionModePicker) { self.picker = picker }

        @objc func selectMode(_ control: NSSegmentedControl) {
            let modes = ScreenshotExtractionMode.allCases
            let next = modes.indices.first { control.isSelected(forSegment: $0) }
                .map { modes[$0] }
            let selection = next == picker.selection ? nil : next
            if let next { picker.onSelectMode(next) }
            picker.selection = selection
            for (index, mode) in modes.enumerated() {
                control.setSelected(mode == selection, forSegment: index)
            }
        }
    }
}

enum ScreenshotEditorMode {
    case screenshot
    case localImage
    case stashedScreenshot
}

struct ScreenshotEditorView: View {
    @ObservedObject private var shortcutSettings: FeatureSettingsStore
    @ObservedObject var model: ScreenshotEditorModel
    @ObservedObject var selectionState: ScreenshotAnnotationSelectionState
    let overlayConfiguration: ScreenshotEditorOverlayConfiguration?
    let toolbarOnly: Bool
    let mode: ScreenshotEditorMode
    let onClose: () -> Void
    let onCopy: () -> Void
    let onSampledColor: @MainActor (NSColor) -> Void
    let onStash: () -> Void
    let onSave: () -> Void
    let onPinToggle: (Bool) -> Void
    let onLongCapture: () -> Void
    let onLongCaptureFinish: () -> Void
    let tableDirectory: () -> URL?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.displayScale) private var displayScale
    @Namespace private var toolbarSelectionNamespace
    @State private var draftPoints: [CGPoint] = []
    @State private var draftRect = CGRect.zero
    @State private var smartRegionDraft: ScreenshotAnnotation?
    @State private var textDraft = ""
    @State private var inlineTextPlaceholderColor = ScreenshotRGBA.black
    @State private var inlineTextID: UUID?
    @State private var inlineTextIsNew = false
    @State private var inlineTextFocused = false
    @State private var activeAnnotationEdit: ActiveAnnotationEdit?
    @State private var editPreview: ScreenshotAnnotation?
    @State private var hoveredSelectionHandle: ScreenshotSelectionHandle?
    @State private var activeSelectionResizeHandle: ScreenshotSelectionHandle?
    @State private var hoveredAnnotationHandle: ScreenshotAnnotationEditHandle?
    @State private var hoveredCornerRadiusHandle = false
    @State private var hoveredAnnotationCornerRadiusHandle = false
    @State private var settledAnnotationID: UUID?
    @State private var settledAnnotationToken = 0
    @State private var activeToolMenuID: ScreenshotTool?
    @State private var isCornerRadiusPopoverPresented = false
    @State private var isBeautifierPopoverPresented = false
    @State private var cornerRadiusDragStart: CGFloat?
    @State private var annotationCornerRadiusDragStart: CGFloat?
    @State private var statusMessage: String?
    @State private var selectionRect: CGRect
    @State private var resizeStartRect: CGRect?
    @State private var toolbarCenter: CGPoint?
    @State private var canvasZoom: CGFloat = 1
    @State private var canvasOffset = CGSize.zero
    @State private var regionPointer: CGPoint?

    private static let canvasZoomRange: ClosedRange<CGFloat> = 0.5...4

    private struct ActiveAnnotationEdit {
        let id: UUID
        let original: ScreenshotAnnotation
        let handle: ScreenshotAnnotationEditHandle?
        let startPoint: CGPoint
    }

    var toolbarControlCount: Int {
        (mode == .screenshot ? 18 : 15)
            + (mode == .stashedScreenshot ? 1 : 0)
            + (model.canPreserveHDR ? 1 : 0)
            + (model.canUndo ? 1 : 0)
            + (model.canRedo ? 1 : 0)
            + (mode == .screenshot && model.isLongCapturePreviewing ? 2 : 0)
            + (mode != .localImage && model.hasLongCaptureResult && !model.isLongCapturePreviewing ? 2 : 0)
    }

    init(
        model: ScreenshotEditorModel,
        selectionState: ScreenshotAnnotationSelectionState,
        settingsStore: FeatureSettingsStore = AppModel.shared.settingsStore,
        overlayConfiguration: ScreenshotEditorOverlayConfiguration? = nil,
        toolbarOnly: Bool = false,
        mode: ScreenshotEditorMode = .screenshot,
        tableDirectory: @escaping () -> URL? = { nil },
        onClose: @escaping () -> Void,
        onCopy: @escaping () -> Void,
        onSampledColor: @escaping @MainActor (NSColor) -> Void = { _ in },
        onStash: @escaping () -> Void = {},
        onSave: @escaping () -> Void = {},
        onPinToggle: @escaping (Bool) -> Void,
        onLongCapture: @escaping () -> Void,
        onLongCaptureFinish: @escaping () -> Void = {}
    ) {
        self.model = model
        self.selectionState = selectionState
        self.shortcutSettings = settingsStore
        self.overlayConfiguration = overlayConfiguration
        self.toolbarOnly = toolbarOnly
        self.mode = mode
        self.tableDirectory = tableDirectory
        self.onClose = onClose
        self.onCopy = onCopy
        self.onSampledColor = onSampledColor
        self.onStash = onStash
        self.onSave = onSave
        self.onPinToggle = onPinToggle
        self.onLongCapture = onLongCapture
        self.onLongCaptureFinish = onLongCaptureFinish
        _selectionRect = State(initialValue: overlayConfiguration?.initialSelection.standardized ?? .zero)
    }

    var body: some View {
        annotationStyleObservedContent
            .onChange(of: model.arrowStyle) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedStyle(to: annotationID, arrowStyle: newValue)
            }
            .onChange(of: model.fontSize) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedStyle(to: annotationID, fontSize: newValue)
            }
            .onChange(of: model.pixelateStrength) { _, newValue in
                applyObscureStrength(newValue, ifSelectedRegionUses: .pixelate)
            }
            .onChange(of: model.obscureEffect) { _, newValue in
                if model.isSmartRedactionEnabled && selectionState.selectedAnnotationID == nil {
                    model.applySmartRedactionStyle()
                    return
                }
                guard let annotationID = selectionState.selectedAnnotationID,
                      let annotation = model.annotations.first(where: { $0.id == annotationID }),
                      annotation.redactionCategory != nil,
                      annotation.obscureEffect != newValue
                else { return }
                model.applySelectedStyle(to: annotationID, obscureEffect: newValue, obscureStrength: model.obscureStrength,
                                         obscureBlurStrength: model.obscureBlurStrength)
            }
            .onChange(of: model.blurStrength) { _, newValue in
                applyObscureStrength(newValue, ifSelectedRegionUses: .blur)
            }
            .onChange(of: model.mosaicBlurStrength) { _, newValue in
                applyObscureBlurStrength(newValue, ifSelectedRegionUses: .pixelate)
            }
            .background {
                if #available(macOS 15.0, *) {
                    ClipboardSystemTranslationView(bridge: model.systemTranslation)
                }
            }
    }

    private var editorStateObservedContent: some View {
        Group {
            if toolbarOnly {
                toolbarOnlyContent
            } else {
                editorContent
            }
        }
        .onChange(of: model.statusMessage) { _, newValue in
            statusMessage = newValue
        }
        .onChange(of: model.hasLongCaptureResult) { _, _ in
            canvasZoom = 1
            canvasOffset = .zero
        }
        .onChange(of: model.tool) { _, _ in
            model.commitPendingAnnotationDraft()
            draftPoints.removeAll(keepingCapacity: true)
            draftRect = .zero
            smartRegionDraft = nil
        }
        .onChange(of: model.isSmartRegionEnabled) { _, enabled in
            if !enabled { regionPointer = nil }
        }
        .onChange(of: model.image) { _, _ in
            selectionState.deselect()
            inlineTextID = nil
            inlineTextIsNew = false
            inlineTextFocused = false
            selectionState.isInlineTextEditing = false
            textDraft = ""
            draftPoints.removeAll(keepingCapacity: true)
            draftRect = .zero
            smartRegionDraft = nil
        }
        .task(id: settledAnnotationToken) {
            guard settledAnnotationID != nil else { return }
            try? await Task.sleep(for: .milliseconds(420))
            guard !Task.isCancelled else { return }
            settledAnnotationID = nil
        }
        .onChange(of: selectionState.selectedAnnotationID) { _, newValue in
            guard let newValue else {
                editPreview = nil
                activeAnnotationEdit = nil
                hoveredAnnotationHandle = nil
                return
            }
            guard let annotation = model.annotations.first(where: { $0.id == newValue }) else { return }
            model.color = annotation.color
            switch annotation.kind {
            case .rectangle, .ellipse:
                model.fillColor = annotation.fillColor
                model.lineWidth = annotation.lineWidth
                if annotation.kind == .rectangle {
                    model.annotationCornerRadius = annotation.cornerRadius ?? 0
                }
            case .highlighter:
                model.lineWidth = annotation.lineWidth
                model.highlighterShowsMarkers = annotation.highlighterShowsMarkers
            case .arrow:
                model.arrowStyle = annotation.arrowStyle
                model.lineWidth = annotation.lineWidth
            case .text:
                model.fontSize = annotation.fontSize
            case .mosaic:
                model.lineWidth = annotation.lineWidth
                if annotation.redactionCategory != nil {
                    model.obscureEffect = annotation.obscureEffect
                }
                switch annotation.obscureEffect {
                case .pixelate:
                    model.pixelateStrength = annotation.obscurePixelateStrength
                    model.mosaicBlurStrength = annotation.obscureBlurStrength
                case .blur:
                    model.blurStrength = annotation.obscureBlurStrength
                }
            default:
                break
            }
        }
    }

    private var annotationStyleObservedContent: some View {
        editorStateObservedContent
            .onChange(of: model.color) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedStyle(to: annotationID, color: newValue)
            }
            .onChange(of: model.fillColor) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedFill(to: annotationID, fillColor: newValue)
            }
            .onChange(of: model.lineWidth) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedStyle(to: annotationID, lineWidth: newValue)
            }
            .onChange(of: model.highlighterShowsMarkers) { _, newValue in
                guard let annotationID = selectionState.selectedAnnotationID else { return }
                model.applySelectedStyle(to: annotationID, highlighterShowsMarkers: newValue)
            }
            .onReceive(model.$annotations) { newValue in
                guard let selectedID = selectionState.selectedAnnotationID else { return }
                guard let annotation = newValue.first(where: { $0.id == selectedID }) else {
                    selectionState.deselect()
                    return
                }
                if annotation.kind == .highlighter {
                    model.highlighterShowsMarkers = annotation.highlighterShowsMarkers
                }
            }
    }

    private var toolbarOnlyContent: some View {
        GeometryReader { proxy in
            toolbar(viewportWidth: proxy.size.width)
        }
        .frame(height: ScreenshotToolbarLayout.height)
    }

    @ViewBuilder
    private var editorContent: some View {
        if let overlayConfiguration {
            overlayEditor(configuration: overlayConfiguration)
        } else {
            windowEditor
        }
    }

    private var windowEditor: some View {
        VStack(spacing: 0) {
            header
            Divider()
            canvas(showsImage: true)
            Divider()
            standaloneToolbar
        }
        .frame(minWidth: 720, minHeight: 480)
        .background(.regularMaterial)
    }

    private var standaloneToolbar: some View {
        GeometryReader { proxy in
            toolbar(
                viewportWidth: proxy.size.width,
                showsDragHandle: false,
                isFloating: false
            )
        }
        .frame(height: ScreenshotToolbarLayout.height)
    }

    private func overlayEditor(
        configuration: ScreenshotEditorOverlayConfiguration
    ) -> some View {
        GeometryReader { proxy in
            let bounds = CGRect(origin: .zero, size: proxy.size)
            let toolbarSize = CGSize(
                width: ScreenshotToolbarLayout.viewportWidth(
                    availableWidth: proxy.size.width,
                    controlCount: toolbarControlCount,
                    statusMessage: model.statusMessage,
                    hdrSlotWidth: model.hdrSlotWidth
                ),
                height: ScreenshotToolbarLayout.height
            )
            let defaultToolbarCenter = overlayToolbarCenter(
                toolbarSize: toolbarSize,
                bounds: bounds
            )
            let restingToolbarCenter = ScreenshotToolbarLayout.clampedCenter(
                toolbarCenter ?? defaultToolbarCenter,
                toolbarSize: toolbarSize,
                in: bounds
            )
            let toolbarFrame = CGRect(
                x: restingToolbarCenter.x - toolbarSize.width / 2,
                y: restingToolbarCenter.y - toolbarSize.height / 2,
                width: toolbarSize.width,
                height: toolbarSize.height
            )
            let popoverEdge = ScreenshotToolPopoverPlacement.preferredEdge(
                toolbarFrame: toolbarFrame,
                selectionRect: selectionRect,
                bounds: bounds
            )

            ZStack(alignment: .topLeading) {
                ScreenshotBackingImage(image: configuration.backgroundImage, preservesHDR: true)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .allowsHitTesting(false)

                Color.black.opacity(0.44)
                    .allowsHitTesting(false)

                ScreenshotBackingImage(image: configuration.backgroundImage, preservesHDR: true)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .mask {
                        RoundedRectangle(cornerRadius: selectionCornerRadius, style: .circular)
                            .frame(width: selectionRect.width, height: selectionRect.height)
                            .position(selectionRect.center)
                    }
                    .allowsHitTesting(false)

                canvas(showsImage: model.hdrEnabled || model.hasLongCaptureResult || model.hasExtractedImage || model.beautifierStyle.isEnabled)
                    .frame(width: selectionRect.width, height: selectionRect.height)
                    .position(selectionRect.center)
                    .clipped()

                selectionBorder

                BoundingBoxAxisGuideOverlay(
                    guide: activeSelectionResizeHandle
                        .map(BoundingBoxHandleDirection.init(selectionHandle:))
                        .flatMap { BoundingBoxResizeGeometry.axisGuide(for: $0, in: selectionRect) }
                )

                ForEach(ScreenshotSelectionHandle.allCases, id: \.self) { handle in
                    selectionHandle(handle, bounds: bounds)
                }

                cornerRadiusHandle(bounds: bounds)

                ScreenshotToolbarDragWrapper(
                    restingCenter: restingToolbarCenter,
                    toolbarSize: toolbarSize,
                    bounds: bounds,
                    onDragEnd: { newCenter in
                        toolbarCenter = newCenter
                    }
                ) {
                    toolbar(viewportWidth: toolbarSize.width, popoverEdge: popoverEdge)
                }

                if let activeSelectionResizeHandle {
                    BoundingBoxDimensionPillsOverlay(
                        placements: BoundingBoxResizeGeometry.dimensionPills(
                            for: BoundingBoxHandleDirection(selectionHandle: activeSelectionResizeHandle),
                            in: selectionRect,
                            clampBounds: bounds
                        )
                    )
                } else {
                    ScreenshotSelectionSizeBadge(
                        selection: selectionRect,
                        bounds: proxy.size,
                        cornerRadius: model.cornerRadius
                    )
                }
            }
            .background(Color.black)
        }
        .ignoresSafeArea()
    }

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: mode == .localImage ? "photo" : "camera.viewfinder")
                .foregroundStyle(Color.accentColor)
            Text(AppLocalization.text(mode == .localImage ? "图片编辑" : "截图编辑"))
                .font(.system(size: 14, weight: .semibold))
            Text("\(Int(model.image.size.width.rounded())) × \(Int(model.image.size.height.rounded())) · r: \(Int(model.cornerRadius.rounded()))")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .help(AppLocalization.text("圆角"))
            Spacer()
            if let message = statusMessage ?? model.statusMessage {
                Text(message)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fitsSingleLine()
            }
            Button(action: onClose) {
                Label(AppLocalization.text("关闭"), systemImage: "xmark")
                    .font(.system(size: 11, weight: .medium))
                    .frame(height: 26)
            }
            .buttonStyle(.plain)
            .help(AppLocalization.text(mode == .localImage ? "关闭图片编辑器" : "关闭截图编辑器"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
    }

    func canvas(showsImage: Bool) -> some View {
        GeometryReader { proxy in
            let beautifierPreview = model.beautifierStyle.isEnabled
                ? ScreenshotBeautifierCanvasMath.previewFrame(
                    imageSize: model.image.size,
                    pixelWidth: model.imagePixelSize.width,
                    pixelHeight: model.imagePixelSize.height,
                    style: model.beautifierStyle,
                    in: CGRect(origin: selectionRect.standardized.origin, size: proxy.size),
                    frozenAt: resizeStartRect,
                    zoom: model.hasLongCaptureResult ? canvasZoom : 1,
                    offset: model.hasLongCaptureResult ? canvasOffset : .zero
                )
                : nil
            let geometry = beautifierPreview?.imageGeometry ?? ScreenshotCanvasGeometry.fitting(
                imageSize: model.image.size,
                in: CGRect(origin: selectionRect.standardized.origin, size: proxy.size),
                frozenAt: resizeStartRect,
                zoom: model.hasLongCaptureResult ? canvasZoom : 1,
                offset: model.hasLongCaptureResult ? canvasOffset : .zero
            )
            let mosaicDraft = mosaicDraftAnnotation
            let previewImage = mosaicDraft.map { model.imageApplyingMosaics(adding: $0) }
                ?? model.mosaicPreviewImage

            let beautifierTransition = BeautifierTransitionKey(style: model.beautifierStyle)
            let beautifierAnimation: Animation? = (reduceMotion || resizeStartRect != nil)
                ? nil
                : .spring(response: 0.30, dampingFraction: 0.86)
            let beautifierVisibilityTransition: AnyTransition = reduceMotion
                ? .identity
                : .scale(scale: 0.96).combined(with: .opacity)

            ZStack(alignment: .topLeading) {
                if showsImage {
                    Color.black.opacity(0.12)
                }
                Group {
                    if let beautifierPreview {
                        let scale = beautifierPreview.frameGeometry.scale
                        let screenRadius = beautifierPreview.layout.screenCornerRadius * scale
                        let surface = ScreenshotBeautifierRenderer.displaySurfaceColor
                        Group {
                            switch model.beautifierStyle.backdrop {
                            case .transparent:
                                ScreenshotTransparencyBackground()
                            case .solid(let rgb):
                                Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
                            case .gradient(let preset):
                                // Absolute UnitPoints match CoreGraphics top-left to bottom-right export even in RTL locales.
                                LinearGradient(
                                    stops: preset.stops.map {
                                        Gradient.Stop(
                                            color: Color(red: $0.color.red, green: $0.color.green, blue: $0.color.blue),
                                            location: $0.location
                                        )
                                    },
                                    startPoint: UnitPoint(x: 0, y: 0),
                                    endPoint: UnitPoint(x: 1, y: 1)
                                )
                            }
                        }
                        .frame(width: beautifierPreview.frameRect.width, height: beautifierPreview.frameRect.height)
                        .position(x: beautifierPreview.frameRect.midX, y: beautifierPreview.frameRect.midY)
                        .allowsHitTesting(false)
                        .transition(beautifierVisibilityTransition)

                        ScreenshotBeautifierDeviceLayerView(
                            layer: .chassis,
                            layout: beautifierPreview.layout,
                            style: model.beautifierStyle,
                            deviceRect: beautifierPreview.deviceRect,
                            backingScale: displayScale,
                            isAdjusting: model.isAdjustingBeautifier
                        )
                        .equatable()
                        .transition(beautifierVisibilityTransition)

                        RoundedRectangle(cornerRadius: screenRadius, style: .continuous)
                            .fill(Color(red: surface.red, green: surface.green, blue: surface.blue))
                            .frame(width: beautifierPreview.screenViewportRect.width, height: beautifierPreview.screenViewportRect.height)
                            .position(x: beautifierPreview.screenViewportRect.midX, y: beautifierPreview.screenViewportRect.midY)
                            .allowsHitTesting(false)
                            .transition(beautifierVisibilityTransition)
                    }
                }
                .animation(beautifierAnimation, value: beautifierTransition)
                ZStack(alignment: .topLeading) {
                    if beautifierPreview == nil, model.hasExtractedImage {
                        ScreenshotTransparencyBackground()
                    }
                    if showsImage || model.annotations.contains(where: { $0.kind == .mosaic }) || mosaicDraft != nil {
                        ScreenshotBackingImage(image: previewImage, preservesHDR: model.hdrEnabled)
                            .frame(width: geometry.renderedSize.width, height: geometry.renderedSize.height)
                            .position(
                                x: geometry.origin.x + geometry.renderedSize.width / 2,
                                y: geometry.origin.y + geometry.renderedSize.height / 2
                            )
                            .animation(beautifierAnimation, value: beautifierTransition)
                    }

                    ForEach(model.annotations) { storedAnnotation in
                        let annotation = editPreview?.id == storedAnnotation.id
                            ? editPreview!
                            : storedAnnotation
                        annotationView(annotation, geometry: geometry)
                    }
                    .animation(beautifierAnimation, value: beautifierTransition)

                    draftAnnotation(geometry: geometry, canvasBounds: CGRect(origin: .zero, size: proxy.size))

                    if !reduceMotion,
                       let settledAnnotationID,
                       let settled = model.annotations.first(where: { $0.id == settledAnnotationID }),
                       settled.kind == .rectangle || settled.kind == .ellipse || settled.kind == .highlighter {
                        let settledRect = geometry.canvasRect(from: ScreenshotAnnotationGeometry.bounds(for: settled))
                        AnnotationCommitSettlePulse(
                            rect: settledRect,
                            cornerRadius: (settled.cornerRadius ?? 0) * geometry.scale,
                            isEllipse: settled.kind == .ellipse,
                            tint: settled.color.swiftUIColor
                        )
                        .id(settledAnnotationToken)
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
                .mask {
                    if let beautifierPreview {
                        let scale = beautifierPreview.frameGeometry.scale
                        let screenRadius = beautifierPreview.layout.screenCornerRadius * scale
                        RoundedRectangle(cornerRadius: model.cornerRadius * geometry.scale, style: .circular)
                            .frame(width: geometry.renderedSize.width, height: geometry.renderedSize.height)
                            .position(
                                x: geometry.origin.x + geometry.renderedSize.width / 2,
                                y: geometry.origin.y + geometry.renderedSize.height / 2
                            )
                            .mask {
                                RoundedRectangle(cornerRadius: screenRadius, style: .continuous)
                                    .frame(width: beautifierPreview.screenViewportRect.width, height: beautifierPreview.screenViewportRect.height)
                                    .position(x: beautifierPreview.screenViewportRect.midX, y: beautifierPreview.screenViewportRect.midY)
                            }
                            .animation(beautifierAnimation, value: beautifierTransition)
                    } else if overlayConfiguration != nil && !model.hasLongCaptureResult {
                        RoundedRectangle(cornerRadius: selectionCornerRadius, style: .circular)
                            .frame(width: proxy.size.width, height: proxy.size.height)
                    } else {
                        RoundedRectangle(cornerRadius: model.cornerRadius * geometry.scale, style: .circular)
                            .frame(width: geometry.renderedSize.width, height: geometry.renderedSize.height)
                            .position(
                                x: geometry.origin.x + geometry.renderedSize.width / 2,
                                y: geometry.origin.y + geometry.renderedSize.height / 2
                            )
                            .animation(beautifierAnimation, value: beautifierTransition)
                    }
                }

                Group {
                    if let beautifierPreview {
                        ScreenshotBeautifierDeviceLayerView(
                            layer: .foregroundOverlay,
                            layout: beautifierPreview.layout,
                            style: model.beautifierStyle,
                            deviceRect: beautifierPreview.deviceRect,
                            backingScale: displayScale,
                            isAdjusting: model.isAdjustingBeautifier
                        )
                        .equatable()
                        .transition(beautifierVisibilityTransition)
                    }
                }
                .animation(beautifierAnimation, value: beautifierTransition)

                if let selectedAnnotationID = selectionState.selectedAnnotationID,
                   let selected = (editPreview?.id == selectedAnnotationID
                       ? editPreview
                       : model.annotations.first(where: { $0.id == selectedAnnotationID })) {
                    annotationSelectionOverlay(
                        inlineTextPreview(selected),
                        geometry: geometry,
                        canvasBounds: CGRect(origin: .zero, size: proxy.size)
                    )
                }

                if model.tool == .extraction, model.extractionMode == .lasso {
                    extractionSelectionOverlay(geometry: geometry)
                }

                if model.isSmartRegionEnabled, draftRect == .zero, activeAnnotationEdit == nil,
                   let regionPointer, geometry.canvasRect(from: CGRect(origin: .zero, size: model.image.size)).contains(regionPointer),
                   let candidate = ScreenshotDetectedRegionGeometry.preferredRegion(
                       at: geometry.imagePoint(from: regionPointer), in: model.detectedRegions
                   ), let preview = model.outlineAnnotation(in: candidate.rows, padding: 4) {
                    let path = Path(ScreenshotRegionOutline.path(for: preview.outlineRows.map(geometry.canvasRect(from:)),
                                                                 cornerRadius: (preview.cornerRadius ?? 0) * geometry.scale))
                    path.fill(model.color.swiftUIColor.opacity(0.12))
                        .overlay(path.stroke(
                            model.color.swiftUIColor,
                            style: StrokeStyle(
                                lineWidth: ScreenshotCanvasStyle.smartRegionPreviewLineWidth,
                                dash: ScreenshotCanvasStyle.smartRegionPreviewDashPattern
                            )
                        ))
                        .allowsHitTesting(false)
                }

                ScreenshotPointerInteractionView(
                    onDrag: { start, current, isComplete in
                        handleCanvasDrag(
                            from: start,
                            to: current,
                            isComplete: isComplete,
                            geometry: geometry
                        )
                    },
                    onDragBegan: {
                        // A lost mouse-up leaves the previous stroke pending; pressing again keeps
                        // it instead of folding its geometry into the next one.
                        model.commitPendingAnnotationDraft()
                        if model.tool == .extraction {
                            model.updateExtractionRegion([], isComplete: false)
                        }
                        draftPoints.removeAll(keepingCapacity: true)
                        draftRect = .zero
                        smartRegionDraft = nil
                        hoveredAnnotationHandle = nil
                    },
                    onDoubleClick: { location in
                        guard model.tool != .extraction else { return }
                        let point = geometry.imagePoint(from: location)
                        guard let annotation = editableAnnotation(at: point), annotation.kind == .text else {
                            return
                        }
                        beginInlineTextEditing(annotation)
                    },
                    onMagnify: { magnification in
                        guard model.hasLongCaptureResult else { return }
                        adjustCanvasZoom(by: magnification)
                    },
                    onScrollPan: { delta in
                        guard model.hasLongCaptureResult else { return }
                        canvasOffset = geometry.clampedOffset(CGSize(
                            width: canvasOffset.width + delta.width,
                            height: canvasOffset.height + delta.height
                        ))
                    },
                    onPointerMove: { location in
                        if model.isSmartRegionEnabled { regionPointer = location }
                        if let location,
                           activeAnnotationEdit == nil,
                           let selectedID = selectionState.selectedAnnotationID,
                           let selected = model.annotations.first(where: { $0.id == selectedID }) {
                            hoveredAnnotationHandle = ScreenshotAnnotationGeometry.handle(
                                at: geometry.imagePoint(from: location),
                                in: selected
                            )
                        } else if hoveredAnnotationHandle != nil {
                            hoveredAnnotationHandle = nil
                        }
                    }
                )

                if let selectedID = selectionState.selectedAnnotationID,
                   let selected = editPreview?.id == selectedID
                   ? editPreview
                   : model.annotations.first(where: { $0.id == selectedID }),
                   selected.kind == .rectangle {
                    annotationCornerRadiusHandle(selected, geometry: geometry)
                }

                if let inlineTextID,
                   let annotation = model.annotations.first(where: { $0.id == inlineTextID }) {
                    inlineTextField(annotation, geometry: geometry)
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    private var selectionBorder: some View {
        let shape = RoundedRectangle(cornerRadius: selectionCornerRadius, style: .circular)
        let isProcessing = model.isRecognizing || model.isExtracting || model.isRedacting
        return ZStack {
            BoundingBoxSelectionOutline(shape: shape, lineWidth: 1.5)
            if isProcessing {
                BorderBeamOverlay(
                    shape: shape,
                    palette: .zislaBlue,
                    lineWidth: 2.2,
                    arcFraction: 0.30,
                    duration: 2.0,
                    showsBaseStroke: false
                )
            }
        }
        .frame(width: selectionRect.width, height: selectionRect.height)
        .position(selectionRect.center)
        .allowsHitTesting(false)
    }

    private var selectionCornerRadius: CGFloat {
        let scale = model.hasLongCaptureResult
            ? ScreenshotCanvasGeometry(canvasSize: selectionRect.size, imageSize: model.image.size, zoom: canvasZoom).scale
            : 1
        return ScreenshotRoundedCornerGeometry.clampedRadius(model.cornerRadius * scale, in: selectionRect.size)
    }

    private func cornerRadiusHandle(bounds: CGRect) -> some View {
        let position = ScreenshotRoundedCornerGeometry.handlePosition(
            in: selectionRect, radius: selectionCornerRadius, within: bounds
        )
        let scale = model.hasLongCaptureResult
            ? ScreenshotCanvasGeometry(canvasSize: selectionRect.size, imageSize: model.image.size, zoom: canvasZoom).scale
            : 1
        let isDragging = cornerRadiusDragStart != nil
        let visualScale = BoundingBoxResizeGeometry.circleHandleScale(
            isActive: hoveredCornerRadiusHandle,
            isDragging: isDragging,
            reduceMotion: reduceMotion
        )
        return Circle()
            .fill(BorderBeamPalette.coreBlue)
            .overlay(Circle().stroke(.white, lineWidth: 2))
            .shadow(color: BorderBeamPalette.coreBlue.opacity(isDragging ? 0.38 : 0.18), radius: isDragging ? 3 : 1.5)
            .scaleEffect(visualScale)
            .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: hoveredCornerRadiusHandle)
            .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: isDragging)
            .overlay {
                ScreenshotPointerInteractionView(
                    onDrag: { start, current, isComplete in
                        guard let cornerRadiusDragStart else { return }
                        model.setCornerRadius(cornerRadiusDragStart + (current.x - start.x) / scale)
                        if isComplete {
                            model.endCornerRadiusAdjustment()
                            self.cornerRadiusDragStart = nil
                        }
                    },
                    onDragBegan: {
                        commitInlineText()
                        cornerRadiusDragStart = model.cornerRadius
                        model.beginCornerRadiusAdjustment()
                    },
                    usesScreenCoordinatesForDrag: true,
                    onPointerFocusChange: { isInside in
                        hoveredCornerRadiusHandle = isInside
                    }
                )
            }
            .frame(width: ScreenshotRoundedCornerGeometry.handleSize, height: ScreenshotRoundedCornerGeometry.handleSize)
            .position(position)
            .help(AppLocalization.text("圆角"))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(AppLocalization.text("圆角"))
            .accessibilityValue("\(Int(model.cornerRadius.rounded()))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: model.setCornerRadius(model.cornerRadius + 1)
                case .decrement: model.setCornerRadius(model.cornerRadius - 1)
                @unknown default: break
                }
            }
    }

    private func selectionHandle(_ handle: ScreenshotSelectionHandle, bounds: CGRect) -> some View {
        let activeHandle = BoundingBoxResizeGeometry.activeHandle(
            dragging: activeSelectionResizeHandle,
            hovered: hoveredSelectionHandle
        )
        return BoundingBoxCircleHandle(
            diameter: 12,
            strokeWidth: 2,
            isActive: activeHandle == handle,
            isDragging: activeSelectionResizeHandle == handle,
            hitSize: 28
        )
        .position(ScreenshotSelectionGeometry.position(of: handle, in: selectionRect))
        .onHover { isHovered in
            if isHovered {
                hoveredSelectionHandle = handle
            } else if hoveredSelectionHandle == handle {
                hoveredSelectionHandle = nil
            }
        }
        .highPriorityGesture(selectionResizeGesture(handle: handle, bounds: bounds))
    }

    private func selectionResizeGesture(
        handle: ScreenshotSelectionHandle,
        bounds: CGRect
    ) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { value in
                let source = resizeStartRect ?? selectionRect
                if resizeStartRect == nil { resizeStartRect = source }
                if activeSelectionResizeHandle != handle { activeSelectionResizeHandle = handle }
                selectionRect = ScreenshotSelectionGeometry.resized(
                    source,
                    using: handle,
                    translation: value.translation,
                    within: bounds
                )
            }
            .onEnded { _ in
                let previous = resizeStartRect ?? selectionRect
                resizeStartRect = nil
                activeSelectionResizeHandle = nil
                commitSelectionChange(from: previous, to: selectionRect)
            }
    }

    private func commitSelectionChange(from previous: CGRect, to next: CGRect) {
        guard previous != next, let overlayConfiguration else { return }
        guard let image = overlayConfiguration.cropImage(next) else {
            selectionRect = previous
            model.statusMessage = AppLocalization.text("选区无效")
            return
        }
        model.replaceCapture(
            with: image,
            translatingAnnotationsBy: CGSize(
                width: previous.minX - next.minX,
                height: previous.minY - next.minY
            ),
            sdrImage: overlayConfiguration.cropSDRImage?(next)
        )
    }

    private func overlayToolbarCenter(toolbarSize: CGSize, bounds: CGRect) -> CGPoint {
        let margin: CGFloat = 8
        let minimumX = bounds.minX + toolbarSize.width / 2 + margin
        let maximumX = bounds.maxX - toolbarSize.width / 2 - margin
        let x = min(max(selectionRect.midX, minimumX), maximumX)
        let below = selectionRect.maxY + margin + toolbarSize.height / 2
        let above = selectionRect.minY - margin - toolbarSize.height / 2
        let y: CGFloat
        if below + toolbarSize.height / 2 + margin <= bounds.maxY {
            y = below
        } else if above - toolbarSize.height / 2 - margin >= bounds.minY {
            y = above
        } else {
            y = min(
                bounds.maxY - toolbarSize.height / 2 - margin,
                max(bounds.minY + toolbarSize.height / 2 + margin, selectionRect.maxY - toolbarSize.height / 2 - margin)
            )
        }
        return CGPoint(x: x, y: y)
    }

    @ViewBuilder
    private func annotationView(
        _ annotation: ScreenshotAnnotation,
        geometry: ScreenshotCanvasGeometry
    ) -> some View {
        let color = annotation.color.swiftUIColor
        switch annotation.kind {
        case .rectangle, .highlighter:
            let canvasRect = geometry.canvasRect(from: annotation.rect)
            let rows = annotation.outlineRows.map { geometry.canvasRect(from: $0).offsetBy(dx: -canvasRect.minX, dy: -canvasRect.minY) }
            let outline = Path(ScreenshotRegionOutline.path(for: rows, cornerRadius: (annotation.cornerRadius ?? 0) * geometry.scale))
            ZStack {
                if annotation.kind == .rectangle {
                    if let fill = annotation.fillColor { outline.fill(fill.swiftUIColor) }
                    outline.stroke(color, lineWidth: max(1, annotation.lineWidth * geometry.scale))
                } else {
                    outline.fill(color.opacity(Double(ScreenshotHighlighterGeometry.opacity)))
                    if annotation.highlighterShowsMarkers, let first = rows.first {
                        ScreenshotHighlighterGeometry.markersPath(
                            in: first, lineWidth: annotation.lineWidth * geometry.scale, endingAt: rows.last
                        ).fill(color)
                    }
                }
            }
            .frame(width: canvasRect.width, height: canvasRect.height)
            .rotationEffect(.radians(Double(annotation.rotation)))
            .position(canvasRect.center)
        case .ellipse:
            let canvasRect = geometry.canvasRect(from: annotation.rect)
            let strokeWidth = min(
                max(1, annotation.lineWidth * geometry.scale),
                min(canvasRect.width, canvasRect.height)
            )
            Ellipse()
                .fill(annotation.fillColor?.swiftUIColor ?? .clear)
                .overlay {
                    Ellipse().strokeBorder(color, lineWidth: strokeWidth)
                }
                .frame(width: canvasRect.width, height: canvasRect.height)
                .rotationEffect(.radians(Double(annotation.rotation)))
                .position(geometry.canvasPoint(from: annotation.rect.standardized.center))
        case .brush:
            strokePath(
                annotation.points,
                geometry: geometry,
                color: color,
                lineWidth: annotation.lineWidth
            )
        case .arrow:
            let bounds = ScreenshotAnnotationGeometry.bounds(for: annotation)
            arrowView(
                annotation.points,
                geometry: geometry,
                color: color,
                lineWidth: annotation.lineWidth,
                style: annotation.arrowStyle,
                rotation: annotation.rotation,
                rotationCenter: bounds.center
            )
        case .number:
            if let point = annotation.points.first {
                let diameter = ScreenshotAnnotationGeometry.numberDiameter(for: annotation.lineWidth)
                    * geometry.scale
                ZStack {
                    Circle().fill(color)
                    Circle().stroke(.white, lineWidth: max(1, 1.5 * geometry.scale))
                    Text("\(annotation.number)")
                        .font(.system(
                            size: max(10, annotation.lineWidth * 3.2) * geometry.scale,
                            weight: .bold
                        ))
                        .foregroundStyle(.white)
                }
                .frame(width: diameter, height: diameter)
                .position(geometry.canvasPoint(from: point))
            }
        case .text:
            if annotation.points.first != nil {
                let bounds = ScreenshotAnnotationGeometry.bounds(for: annotation)
                let canvasBounds = geometry.canvasRect(from: bounds)
                ScreenshotOutlinedText(
                    text: annotation.text,
                    color: annotation.color,
                    fontSize: annotation.fontSize * geometry.scale
                )
                .frame(
                    width: canvasBounds.width,
                    height: canvasBounds.height
                )
                .position(geometry.canvasPoint(from: bounds.center))
                .rotationEffect(.radians(Double(annotation.rotation)))
            }
        case .mosaic:
            EmptyView()
        }
    }

    private func annotationSelectionOverlay(
        _ annotation: ScreenshotAnnotation,
        geometry: ScreenshotCanvasGeometry,
        canvasBounds: CGRect
    ) -> some View {
        let rect = ScreenshotAnnotationGeometry.bounds(for: annotation)
        let canvasRect = geometry.canvasRect(from: rect)
        let handleSize = max(8, 10 * geometry.scale)
        let showRotationHandle = annotation.kind == .rectangle
            || annotation.kind == .ellipse
            || annotation.kind == .highlighter
            || annotation.kind == .text
            || annotation.kind == .arrow
        let rotationDistance = ScreenshotAnnotationGeometry.rotationOffset * geometry.scale
        let draggingHandle = activeAnnotationEdit?.id == annotation.id ? activeAnnotationEdit?.handle : nil
        let activeHandle = BoundingBoxResizeGeometry.activeHandle(
            dragging: draggingHandle,
            hovered: hoveredAnnotationHandle
        )
        let draggingDirection = draggingHandle.flatMap(BoundingBoxHandleDirection.init(annotationHandle:))
        let localBounds = CGRect(origin: .zero, size: canvasRect.size)
        let directionalHandles: [(handle: ScreenshotAnnotationEditHandle, direction: BoundingBoxHandleDirection, point: CGPoint)] =
            annotation.textSelection != nil ? [] : [
                (.topLeft, .topLeft, CGPoint(x: 0, y: 0)),
                (.topRight, .topRight, CGPoint(x: canvasRect.width, y: 0)),
                (.bottomRight, .bottomRight, CGPoint(x: canvasRect.width, y: canvasRect.height)),
                (.bottomLeft, .bottomLeft, CGPoint(x: 0, y: canvasRect.height)),
            ] + (annotation.kind == .rectangle || annotation.kind == .highlighter ? [
                (.top, .top, CGPoint(x: canvasRect.width / 2, y: 0)),
                (.right, .right, CGPoint(x: canvasRect.width, y: canvasRect.height / 2)),
                (.bottom, .bottom, CGPoint(x: canvasRect.width / 2, y: canvasRect.height)),
                (.left, .left, CGPoint(x: 0, y: canvasRect.height / 2)),
            ] : [])
        let textEndpoints: [(handle: ScreenshotAnnotationEditHandle, point: CGPoint)] = annotation.textSelection != nil ? [
            (.textStart, CGPoint(x: (annotation.outlineRows[0].minX - rect.minX) * geometry.scale,
                                 y: (annotation.outlineRows[0].minY - rect.minY) * geometry.scale)),
            (.textEnd, CGPoint(x: (annotation.outlineRows.last!.maxX - rect.minX) * geometry.scale,
                               y: (annotation.outlineRows.last!.maxY - rect.minY) * geometry.scale)),
        ] : []
        let centerInCanvas = geometry.canvasPoint(from: rect.center)

        return ZStack(alignment: .topLeading) {
            ZStack {
                if annotation.relativeOutlineRows != nil {
                    let rows = annotation.outlineRows.map {
                        geometry.canvasRect(from: $0).offsetBy(dx: -canvasRect.minX, dy: -canvasRect.minY)
                    }
                    let regionPath = Path(ScreenshotRegionOutline.path(for: rows, cornerRadius: (annotation.cornerRadius ?? 0) * geometry.scale))
                    BoundingBoxSelectionOutline(shape: regionPath, lineWidth: 1.25)
                } else {
                    BoundingBoxSelectionOutline(shape: Rectangle(), lineWidth: 1.25)
                }

                BoundingBoxAxisGuideOverlay(
                    guide: draggingDirection.flatMap { BoundingBoxResizeGeometry.axisGuide(for: $0, in: localBounds) }
                )

                ForEach(Array(directionalHandles.enumerated()), id: \.offset) { _, item in
                    BoundingBoxCircleHandle(
                        diameter: handleSize,
                        strokeWidth: 1.2,
                        isActive: activeHandle == item.handle,
                        isDragging: draggingHandle == item.handle,
                        hitSize: max(20, handleSize + 10)
                    )
                    .position(item.point)
                }

                ForEach(Array(textEndpoints.enumerated()), id: \.offset) { _, endpoint in
                    let isDragging = draggingHandle == endpoint.handle
                    let isActive = activeHandle == endpoint.handle
                    Circle()
                        .fill(BorderBeamPalette.coreBlue)
                        .overlay(Circle().stroke(.white, lineWidth: 1.2))
                        .shadow(color: BorderBeamPalette.coreBlue.opacity(isDragging ? 0.38 : 0.18), radius: 1.5)
                        .frame(width: handleSize, height: handleSize)
                        .scaleEffect(BoundingBoxResizeGeometry.circleHandleScale(
                            isActive: isActive,
                            isDragging: isDragging,
                            reduceMotion: reduceMotion
                        ))
                        .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: isActive)
                        .position(endpoint.point)
                }

                if showRotationHandle {
                    Path { path in
                        path.move(to: CGPoint(x: canvasRect.width / 2, y: 0))
                        path.addLine(to: CGPoint(x: canvasRect.width / 2, y: -rotationDistance))
                    }
                    .stroke(Color.accentColor.opacity(0.85), lineWidth: 1)

                    BoundingBoxRotationHandle(
                        isHovered: activeHandle == .rotation,
                        isActive: draggingHandle == .rotation,
                        size: max(12, handleSize + 2)
                    )
                    .position(x: canvasRect.width / 2, y: -rotationDistance)
                }
            }
            .frame(width: canvasRect.width, height: canvasRect.height)
            .rotationEffect(.radians(Double(annotation.rotation)))
            .position(centerInCanvas)

            if let draggingDirection {
                let localAnchor = BoundingBoxResizeGeometry.anchor(for: draggingDirection, in: canvasRect)
                let rotatedAnchor = annotation.rotation == 0
                    ? localAnchor
                    : ScreenshotAnnotationGeometry.rotatedPoint(
                        localAnchor,
                        around: centerInCanvas,
                        by: annotation.rotation
                    )
                BoundingBoxDimensionPillsOverlay(
                    placements: BoundingBoxResizeGeometry.dimensionPills(
                        for: draggingDirection,
                        anchor: rotatedAnchor,
                        displaySize: rect.size,
                        clampBounds: canvasBounds
                    )
                )
            }
        }
        .allowsHitTesting(false)
    }

    private func annotationCornerRadiusHandle(
        _ annotation: ScreenshotAnnotation,
        geometry: ScreenshotCanvasGeometry
    ) -> some View {
        let rect = ScreenshotAnnotationGeometry.bounds(for: annotation)
        let canvasRect = geometry.canvasRect(from: rect)
        let localBounds = CGRect(origin: .zero, size: canvasRect.size)
        let scale = geometry.scale
        let radius = ScreenshotRoundedCornerGeometry.clampedRadius(annotation.cornerRadius ?? 0, in: rect.size) * scale
        let position = ScreenshotRoundedCornerGeometry.handlePosition(onTopEdgeOf: localBounds, radius: radius)
        let isDragging = annotationCornerRadiusDragStart != nil
        let visualScale = BoundingBoxResizeGeometry.circleHandleScale(
            isActive: hoveredAnnotationCornerRadiusHandle,
            isDragging: isDragging,
            reduceMotion: reduceMotion
        )
        return ZStack {
            Circle()
                .fill(BorderBeamPalette.coreBlue)
                .overlay(Circle().stroke(.white, lineWidth: 2))
                .shadow(color: BorderBeamPalette.coreBlue.opacity(isDragging ? 0.38 : 0.18), radius: isDragging ? 3 : 1.5)
                .scaleEffect(visualScale)
                .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: hoveredAnnotationCornerRadiusHandle)
                .animation(reduceMotion ? nil : BoundingBoxResizeGeometry.springAnimation, value: isDragging)
                .overlay {
                    ScreenshotPointerInteractionView(
                        onDrag: { start, current, isComplete in
                            guard let annotationCornerRadiusDragStart else { return }
                            let deltaX = current.x - start.x
                            let deltaY = current.y - start.y
                            let radiusDelta = (deltaX * cos(annotation.rotation) + deltaY * sin(annotation.rotation)) / scale
                            let nextRadius = ScreenshotRoundedCornerGeometry.clampedRadius(
                                annotationCornerRadiusDragStart + radiusDelta,
                                in: rect.size
                            )
                            model.annotationCornerRadius = nextRadius
                            model.applySelectedStyle(to: annotation.id, cornerRadius: nextRadius)
                            if isComplete {
                                model.endAnnotationCornerRadiusAdjustment()
                                self.annotationCornerRadiusDragStart = nil
                            }
                        },
                        onDragBegan: {
                            annotationCornerRadiusDragStart = annotation.cornerRadius ?? 0
                            model.beginAnnotationCornerRadiusAdjustment()
                        },
                        usesScreenCoordinatesForDrag: true,
                        onPointerFocusChange: { isInside in
                            hoveredAnnotationCornerRadiusHandle = isInside
                        }
                    )
                }
                .frame(width: ScreenshotRoundedCornerGeometry.handleSize,
                       height: ScreenshotRoundedCornerGeometry.handleSize)
                .position(position)
        }
        .frame(width: canvasRect.width, height: canvasRect.height)
        .rotationEffect(.radians(Double(annotation.rotation)))
        .position(geometry.canvasPoint(from: rect.center))
        .help(AppLocalization.text("圆角"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(AppLocalization.text("圆角"))
        .accessibilityValue("\(Int((annotation.cornerRadius ?? 0).rounded()))")
        .accessibilityAdjustableAction { direction in
            let current = annotation.cornerRadius ?? 0
            let next: CGFloat
            switch direction {
            case .increment: next = current + 1
            case .decrement: next = current - 1
            @unknown default: return
            }
            model.annotationCornerRadius = ScreenshotRoundedCornerGeometry.clampedRadius(next, in: rect.size)
            model.applySelectedStyle(to: annotation.id, cornerRadius: model.annotationCornerRadius)
        }
        .onDisappear {
            model.endAnnotationCornerRadiusAdjustment()
            annotationCornerRadiusDragStart = nil
        }
    }

    private func inlineTextField(
        _ annotation: ScreenshotAnnotation,
        geometry: ScreenshotCanvasGeometry
    ) -> some View {
        let rect = inlineTextRect(for: annotation)
        let canvasRect = geometry.canvasRect(from: rect)
        let height = ScreenshotInlineTextLayout.contentHeight(
            for: textDraft,
            fontSize: annotation.fontSize * geometry.scale,
            width: canvasRect.width
        )
        return ScreenshotInlineTextEditor(
            text: $textDraft,
            isFocused: $inlineTextFocused,
            color: annotation.color,
            placeholderColor: inlineTextPlaceholderColor,
            fontSize: annotation.fontSize * geometry.scale,
            width: canvasRect.width,
            onCancel: cancelInlineText,
            onTextChange: updateInlineTextDraft
        )
        .frame(width: canvasRect.width, height: height)
        .position(x: canvasRect.midX, y: canvasRect.minY + height / 2)
        .onChange(of: inlineTextFocused) { _, isFocused in
            selectionState.isInlineTextEditing = isFocused && inlineTextID != nil
            if !isFocused { commitInlineText() }
        }
        .onAppear {
            DispatchQueue.main.async { inlineTextFocused = true }
        }
    }

    private func inlineTextPreview(_ annotation: ScreenshotAnnotation) -> ScreenshotAnnotation {
        guard inlineTextID == annotation.id, annotation.kind == .text else { return annotation }
        let rect = inlineTextRect(for: annotation)
        let height = ScreenshotInlineTextLayout.contentHeight(
            for: textDraft,
            fontSize: annotation.fontSize,
            width: rect.width
        )
        var preview = annotation
        preview.rect = CGRect(
            x: rect.minX,
            y: rect.minY,
            width: rect.width,
            height: height
        )
        return preview
    }

    private func inlineTextRect(for annotation: ScreenshotAnnotation) -> CGRect {
        let rect = ScreenshotAnnotationGeometry.bounds(for: annotation)
        return CGRect(
            x: rect.minX,
            y: rect.minY,
            width: ScreenshotInlineTextLayout.width(
                for: textDraft,
                fontSize: annotation.fontSize,
                from: rect.minX,
                to: model.image.size.width
            ),
            height: rect.height
        )
    }

    private func beginInlineTextEditing(
        _ annotation: ScreenshotAnnotation,
        isNew: Bool = false,
        placeholderColor: ScreenshotRGBA? = nil
    ) {
        selectionState.selectedAnnotationID = annotation.id
        selectionState.isInlineTextEditing = true
        inlineTextID = annotation.id
        inlineTextIsNew = isNew
        inlineTextPlaceholderColor = placeholderColor ?? textPlaceholderColor(for: annotation)
        textDraft = annotation.text
        model.beginTextDraft(id: annotation.id, text: annotation.text, isNew: isNew)
        DispatchQueue.main.async { inlineTextFocused = true }
    }

    private func updateInlineTextDraft(_ text: String) {
        guard let inlineTextID else { return }
        model.updateTextDraft(id: inlineTextID, text: text, isNew: inlineTextIsNew)
    }

    private func textPlaceholderColor(for annotation: ScreenshotAnnotation) -> ScreenshotRGBA {
        guard let point = annotation.points.first,
              let cgImage = model.image.cgImage(forProposedRect: nil, context: nil, hints: nil),
              let background = ScreenshotCaptureService.pixelColor(
                  at: point,
                  in: cgImage,
                  screenSize: model.image.size
              )
        else { return .black }
        return ScreenshotRGBA.contrastingTextColor(for: background)
    }

    private func commitInlineText() {
        guard let inlineTextID else {
            selectionState.isInlineTextEditing = false
            return
        }
        if model.pendingTextDraft?.id != inlineTextID {
            model.beginTextDraft(id: inlineTextID, text: textDraft, isNew: inlineTextIsNew)
        }
        model.commitPendingTextDraft()
        self.inlineTextID = nil
        inlineTextIsNew = false
        inlineTextFocused = false
        selectionState.isInlineTextEditing = false
    }

    private func cancelInlineText() {
        model.discardPendingTextDraft()
        if inlineTextIsNew, let inlineTextID {
            model.remove(id: inlineTextID, saveUndo: false)
        }
        inlineTextID = nil
        inlineTextIsNew = false
        inlineTextFocused = false
        selectionState.isInlineTextEditing = false
    }

    @ViewBuilder
    private func draftAnnotation(geometry: ScreenshotCanvasGeometry, canvasBounds: CGRect) -> some View {
        if model.isSmartRegionEnabled, let smartRegionDraft {
            annotationView(smartRegionDraft, geometry: geometry)
        } else if model.tool == .rectangle || model.tool == .ellipse,
                  draftRect.width > 1, draftRect.height > 1 {
            let rect = geometry.canvasRect(from: draftRect)
            ZStack(alignment: .topLeading) {
                if model.tool == .rectangle {
                    RoundedRectangle(
                        cornerRadius: ScreenshotRoundedCornerGeometry.clampedRadius(
                            model.annotationCornerRadius, in: draftRect.size
                        ) * geometry.scale,
                        style: .circular
                    )
                    .fill(model.fillColor?.swiftUIColor ?? .clear)
                    .stroke(
                        model.color.swiftUIColor,
                        style: StrokeStyle(
                            lineWidth: max(1, model.lineWidth * geometry.scale),
                            dash: ScreenshotCanvasStyle.draftDashPattern
                        )
                    )
                    .frame(width: rect.width, height: rect.height)
                    .position(geometry.canvasPoint(from: draftRect.standardized.center))
                } else {
                    Ellipse()
                        .fill(model.fillColor?.swiftUIColor ?? .clear)
                        .stroke(
                            model.color.swiftUIColor,
                            style: StrokeStyle(
                                lineWidth: max(1, model.lineWidth * geometry.scale),
                                dash: ScreenshotCanvasStyle.draftDashPattern
                            )
                        )
                        .frame(width: rect.width, height: rect.height)
                        .position(geometry.canvasPoint(from: draftRect.standardized.center))
                }

                if draftRect.width > 12, draftRect.height > 12 {
                    let label = "\(Int(draftRect.width.rounded())) × \(Int(draftRect.height.rounded()))"
                    let pillX = min(max(rect.midX, canvasBounds.minX + 36), max(canvasBounds.minX + 36, canvasBounds.maxX - 36))
                    let preferredY = rect.minY - 14
                    let pillY = preferredY >= canvasBounds.minY + 12
                        ? preferredY
                        : min(canvasBounds.maxY - 12, rect.minY + 14)
                    Text(label)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(height: 18)
                        .background(Color.accentColor, in: Capsule())
                        .overlay(Capsule().stroke(Color.white.opacity(0.35), lineWidth: 0.75))
                        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        .fixedSize()
                        .position(x: pillX, y: pillY)
                }
            }
            .allowsHitTesting(false)
        } else if model.tool == .highlighter, draftRect.width > 1, draftRect.height > 1 {
            annotationView(ScreenshotAnnotation(
                kind: .highlighter,
                rect: draftRect,
                color: model.color,
                lineWidth: model.lineWidth,
                highlighterShowsMarkers: model.highlighterShowsMarkers
            ), geometry: geometry)
        } else if (model.tool == .brush || model.tool == .arrow), !draftPoints.isEmpty {
            if model.tool == .brush {
                strokePath(
                    draftPoints,
                    geometry: geometry,
                    color: model.color.swiftUIColor,
                    lineWidth: model.lineWidth
                )
            } else if model.tool == .arrow {
                arrowView(
                    draftPoints,
                    geometry: geometry,
                    color: model.color.swiftUIColor,
                    lineWidth: model.lineWidth,
                    style: model.arrowStyle
                )
            }
        }
    }

    private var mosaicDraftAnnotation: ScreenshotAnnotation? {
        // Dragging or resizing a committed region only updates `editPreview`, so feed it through the
        // obscure pass to keep the pixels following the frame instead of snapping on mouse-up.
        if let editPreview, editPreview.kind == .mosaic { return editPreview }
        guard model.tool == .mosaic, !model.isSmartRedactionEnabled else { return nil }
        switch model.obscureShape {
        case .rectangle:
            guard draftRect.width > 1, draftRect.height > 1 else { return nil }
            return ScreenshotAnnotation(
                kind: .mosaic,
                rect: draftRect,
                lineWidth: model.lineWidth,
                obscureShape: .rectangle,
                obscureEffect: model.obscureEffect,
                obscureStrength: model.obscureStrength,
                obscureBlurStrength: model.obscureBlurStrength
            )
        case .brush:
            guard draftPoints.count > 1 else { return nil }
            return ScreenshotAnnotation(
                kind: .mosaic,
                points: draftPoints,
                lineWidth: model.lineWidth,
                obscureShape: .brush,
                obscureEffect: model.obscureEffect,
                obscureStrength: model.obscureStrength,
                obscureBlurStrength: model.obscureBlurStrength
            )
        }
    }

    private func strokePath(
        _ points: [CGPoint],
        geometry: ScreenshotCanvasGeometry,
        color: Color,
        lineWidth: CGFloat
    ) -> some View {
        Path { path in
            guard let first = points.first else { return }
            path.move(to: geometry.canvasPoint(from: first))
            for point in points.dropFirst() {
                path.addLine(to: geometry.canvasPoint(from: point))
            }
        }
        .stroke(
            color,
            style: StrokeStyle(
                lineWidth: max(1, lineWidth * geometry.scale),
                lineCap: .round,
                lineJoin: .round
            )
        )
    }

    @ViewBuilder
    private func arrowView(
        _ points: [CGPoint],
        geometry: ScreenshotCanvasGeometry,
        color: Color,
        lineWidth: CGFloat,
        style: ScreenshotArrowStyle,
        rotation: CGFloat = 0,
        rotationCenter: CGPoint? = nil
    ) -> some View {
        if let start = points.first, let end = points.last {
            let rotatedStart = rotationCenter.map {
                ScreenshotAnnotationGeometry.rotatedPoint(start, around: $0, by: rotation)
            } ?? start
            let rotatedEnd = rotationCenter.map {
                ScreenshotAnnotationGeometry.rotatedPoint(end, around: $0, by: rotation)
            } ?? end
            let startPoint = geometry.canvasPoint(from: rotatedStart)
            let endPoint = geometry.canvasPoint(from: rotatedEnd)
            let scaledLineWidth = max(1, lineWidth * geometry.scale)
            let headPoints = ScreenshotArrowGeometry.headPoints(
                from: startPoint,
                to: endPoint,
                lineWidth: scaledLineWidth,
                minimumLength: 8
            )
            if style == .tapered,
               let shaftPoints = ScreenshotArrowGeometry.taperedShaftPoints(
                   from: startPoint,
                   to: endPoint,
                   lineWidth: scaledLineWidth
               ) {
                Path { path in
                    path.move(to: shaftPoints[0])
                    for point in shaftPoints.dropFirst() {
                        path.addLine(to: point)
                    }
                    path.closeSubpath()
                }
                .fill(color)
            } else {
                Path { path in
                    path.move(to: startPoint)
                    path.addLine(to: endPoint)
                }
                .stroke(
                    color,
                    style: StrokeStyle(
                        lineWidth: scaledLineWidth,
                        lineCap: .round,
                        lineJoin: .round
                    )
                )
            }
            Path { path in
                path.move(to: headPoints.tip)
                path.addLine(to: headPoints.left)
                path.move(to: headPoints.tip)
                path.addLine(to: headPoints.right)
            }
            .stroke(
                color,
                style: StrokeStyle(
                    lineWidth: scaledLineWidth,
                    lineCap: .round,
                    lineJoin: .round
                )
            )
        }
    }

    private func handleCanvasDrag(
        from startLocation: CGPoint,
        to currentLocation: CGPoint,
        isComplete: Bool,
        geometry: ScreenshotCanvasGeometry
    ) {
        let start = geometry.imagePoint(from: startLocation)
        let point = geometry.imagePoint(from: currentLocation)

        if model.tool == .extraction {
            guard model.extractionMode == .lasso else { return }
            selectionState.deselect()
            if draftPoints.isEmpty { appendDraftPoint(start) }
            appendDraftPoint(point)
            model.updateExtractionRegion(draftPoints, isComplete: isComplete)
            if isComplete { draftPoints.removeAll(keepingCapacity: true) }
            return
        }

        if activeAnnotationEdit == nil,
           editPreview == nil,
           !isComplete,
           let hit = editableAnnotation(at: start) {
            selectionState.selectedAnnotationID = hit.id
            activeAnnotationEdit = ActiveAnnotationEdit(
                id: hit.id,
                original: hit,
                handle: ScreenshotAnnotationGeometry.handle(at: start, in: hit),
                startPoint: start
            )
            editPreview = hit
            return
        }

        if let activeAnnotationEdit {
            let current = ScreenshotAnnotationGeometry.transform(
                activeAnnotationEdit.original,
                handle: activeAnnotationEdit.handle,
                from: activeAnnotationEdit.startPoint,
                to: point,
                textRightEdge: model.image.size.width
            )
            editPreview = current
            guard isComplete else {
                model.updatePendingAnnotationDraft(
                    current == activeAnnotationEdit.original ? nil : current
                )
                return
            }
            model.discardPendingAnnotationDraft()
            if current != activeAnnotationEdit.original {
                model.add(current)
            }
            self.activeAnnotationEdit = nil
            self.editPreview = nil
            return
        }

        if !isComplete {
            selectionState.deselect()
        }

        switch model.tool {
        case .rectangle, .ellipse, .highlighter:
            draftRect = CGRect(
                x: min(start.x, point.x),
                y: min(start.y, point.y),
                width: abs(point.x - start.x),
                height: abs(point.y - start.y)
            )
        case .mosaic:
            guard !model.isSmartRedactionEnabled else { return }
            switch model.obscureShape {
            case .rectangle:
                draftRect = CGRect(
                    x: min(start.x, point.x),
                    y: min(start.y, point.y),
                    width: abs(point.x - start.x),
                    height: abs(point.y - start.y)
                )
            case .brush:
                appendDraftPoint(point)
            }
        case .brush:
            appendDraftPoint(point)
        case .arrow:
            draftPoints = [start, point]
        case .number, .text, .extraction:
            break
        }

        if model.isSmartRegionEnabled {
            if let selection = ScreenshotDetectedRegionGeometry.dragTextSelection(from: start, to: point, in: model.detectedRegions) {
                smartRegionDraft = model.outlineAnnotation(padding: 4, textSelection: selection)
            } else {
                let rows = ScreenshotDetectedRegionGeometry.dragRows(from: start, to: point, in: model.detectedRegions)
                smartRegionDraft = rows.flatMap { model.outlineAnnotation(in: $0, padding: 4) }
            }
        } else {
            smartRegionDraft = nil
        }

        guard isComplete else {
            model.updatePendingAnnotationDraft(committableDraftAnnotation(at: point))
            return
        }
        model.discardPendingAnnotationDraft()
        defer {
            draftPoints.removeAll(keepingCapacity: true)
            draftRect = .zero
            smartRegionDraft = nil
        }

        if model.isSmartRegionEnabled, startLocation.distance(to: currentLocation) < 3,
           geometry.canvasRect(from: CGRect(origin: .zero, size: model.image.size)).contains(currentLocation),
           let candidate = ScreenshotDetectedRegionGeometry.preferredRegion(at: point, in: model.detectedRegions) {
            addDetectedRegion(candidate)
            return
        }
        switch model.tool {
        case .rectangle, .ellipse, .highlighter, .mosaic, .brush, .arrow, .number:
            guard let annotation = committableDraftAnnotation(at: point) else { return }
            model.add(annotation)
            triggerAnnotationSettlePulse(for: annotation)
            if smartRegionDraft != nil { selectionState.selectedAnnotationID = annotation.id }
        case .text:
            let placeholderColor: ScreenshotRGBA
            if let cgImage = model.image.cgImage(forProposedRect: nil, context: nil, hints: nil),
               let background = ScreenshotCaptureService.pixelColor(
                   at: point,
                   in: cgImage,
                   screenSize: model.image.size
               ) {
                placeholderColor = ScreenshotRGBA.contrastingTextColor(for: background)
            } else {
                placeholderColor = .black
            }
            let width = ScreenshotInlineTextLayout.width(
                for: "",
                fontSize: model.fontSize,
                from: point.x,
                to: model.image.size.width
            )
            let height = ScreenshotInlineTextLayout.lineHeight(for: model.fontSize)
            let annotation = ScreenshotAnnotation(
                kind: .text,
                points: [point],
                rect: CGRect(
                    x: point.x,
                    y: point.y - height / 2,
                    width: width,
                    height: height
                ),
                text: "",
                color: model.color,
                lineWidth: model.lineWidth,
                fontSize: model.fontSize
            )
            model.add(annotation, saveUndo: false)
            beginInlineTextEditing(annotation, isNew: true, placeholderColor: placeholderColor)
        case .extraction:
            break
        }
    }

    /// The annotation the current draft would produce, or `nil` while it stays below the commit
    /// thresholds. Shared by the drag handler and the export fallback so both agree on what counts
    /// as a finished annotation.
    private func committableDraftAnnotation(at point: CGPoint) -> ScreenshotAnnotation? {
        switch model.tool {
        case .rectangle, .highlighter:
            return smartRegionDraft ?? model.outlineAnnotation(in: [draftRect])
        case .ellipse:
            guard draftRect.width > 2, draftRect.height > 2 else { return nil }
            return ScreenshotAnnotation(
                kind: .ellipse,
                rect: draftRect,
                color: model.color,
                fillColor: model.fillColor,
                lineWidth: model.lineWidth
            )
        case .mosaic:
            guard !model.isSmartRedactionEnabled else { return nil }
            switch model.obscureShape {
            case .rectangle:
                guard draftRect.width > 2, draftRect.height > 2 else { return nil }
            case .brush:
                guard draftPoints.count > 1 else { return nil }
            }
            return ScreenshotAnnotation(
                kind: .mosaic,
                points: draftPoints,
                rect: draftRect,
                color: model.color,
                lineWidth: model.lineWidth,
                obscureShape: model.obscureShape,
                obscureEffect: model.obscureEffect,
                obscureStrength: model.obscureStrength,
                obscureBlurStrength: model.obscureBlurStrength
            )
        case .brush:
            guard draftPoints.count > 1 else { return nil }
            return ScreenshotAnnotation(
                kind: .brush,
                points: draftPoints,
                color: model.color,
                lineWidth: model.lineWidth
            )
        case .arrow:
            guard draftPoints.count == 2 else { return nil }
            return ScreenshotAnnotation(
                kind: .arrow,
                points: draftPoints,
                color: model.color,
                lineWidth: model.lineWidth,
                arrowStyle: model.arrowStyle
            )
        case .number:
            return model.numberAnnotation(at: point)
        case .text, .extraction:
            return nil
        }
    }

    private func editableAnnotation(at point: CGPoint) -> ScreenshotAnnotation? {
        let expectedKinds: Set<ScreenshotAnnotation.Kind> = switch model.tool {
        case .rectangle: [.rectangle]
        case .ellipse: [.ellipse]
        case .brush: [.brush]
        case .highlighter: [.highlighter]
        case .arrow: [.arrow]
        case .number: [.number]
        case .text: [.text]
        case .mosaic: [.mosaic]
        case .extraction: []
        }
        if let selected = model.annotations.first(where: { $0.id == selectionState.selectedAnnotationID }),
           expectedKinds.contains(selected.kind), ScreenshotAnnotationGeometry.handle(at: point, in: selected) != nil {
            return selected
        }
        return model.annotations.reversed().first {
            guard expectedKinds.contains($0.kind) else { return false }
            return ScreenshotAnnotationGeometry.contains(point, in: $0)
                || ScreenshotAnnotationGeometry.handle(at: point, in: $0) != nil
        }
    }

    private func appendDraftPoint(_ point: CGPoint) {
        if draftPoints.last != point {
            draftPoints.append(point)
        }
    }

    private func addDetectedRegion(_ region: ScreenshotDetectedRegion) {
        let textSelection = ScreenshotDetectedRegionGeometry.textSelection(for: region, in: model.detectedRegions)
        guard let annotation = model.outlineAnnotation(in: region.rows, padding: 4, textSelection: textSelection) else { return }
        model.add(annotation)
        triggerAnnotationSettlePulse(for: annotation)
        selectionState.selectedAnnotationID = annotation.id
        regionPointer = nil
    }

    private func triggerAnnotationSettlePulse(for annotation: ScreenshotAnnotation) {
        guard !reduceMotion,
              annotation.kind == .rectangle || annotation.kind == .ellipse || annotation.kind == .highlighter
        else { return }
        settledAnnotationID = annotation.id
        settledAnnotationToken += 1
    }

    private func extractionSelectionOverlay(geometry: ScreenshotCanvasGeometry) -> some View {
        Canvas { context, _ in
            for points in model.extractionRegions + [model.pendingExtractionRegion] where !points.isEmpty {
                var path = Path()
                path.move(to: geometry.canvasPoint(from: points[0]))
                for point in points.dropFirst() { path.addLine(to: geometry.canvasPoint(from: point)) }
                path.closeSubpath()
                context.fill(path, with: .color(.accentColor.opacity(0.18)), style: FillStyle(eoFill: true))
                context.stroke(path, with: .color(.accentColor), style: StrokeStyle(lineWidth: 1.5))
            }
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder
    private func toolbar(
        viewportWidth: CGFloat,
        popoverEdge: Edge = .bottom,
        showsDragHandle: Bool = true,
        isFloating: Bool = true
    ) -> some View {
        let clampedViewportWidth = max(0, viewportWidth)
        let hdrSlotWidth = model.hdrSlotWidth
        let contentWidth = ScreenshotToolbarLayout.contentWidth(
            forControlCount: toolbarControlCount,
            statusMessage: model.statusMessage,
            includesDragHandle: showsDragHandle,
            hdrSlotWidth: hdrSlotWidth
        )
        // Separate trailing actions only when the docked bar has enough slack for Spacer plus one HStack gap.
        let splitsTrailingActions = !isFloating
            && clampedViewportWidth >= contentWidth + ScreenshotToolbarLayout.spacing
        let rowWidth = max(
            0,
            (isFloating ? contentWidth : max(clampedViewportWidth, contentWidth))
                - ScreenshotToolbarLayout.horizontalPadding * 2
        )
        let scrollContent = ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ScreenshotToolbarLayout.spacing) {
                if showsDragHandle {
                    toolbarDragHandle
                }
                ForEach(ScreenshotTool.allCases.filter { $0 != .mosaic && $0 != .extraction }) { tool in
                    toolButtonWithMenu(tool, popoverEdge: popoverEdge)
                }
                obscureButton(popoverEdge: popoverEdge)
                extractionButton(popoverEdge: popoverEdge)
                cornerRadiusButton(popoverEdge: popoverEdge)
                beautifierButton(popoverEdge: popoverEdge)
                stashedScreenshotColorSampler
                if let hdrSlotWidth { hdrButton.frame(width: hdrSlotWidth, alignment: .leading) }
                if model.canUndo {
                    iconButton("arrow.uturn.backward", title: AppLocalization.text("撤销")) { model.undo() }
                }
                if model.canRedo {
                    iconButton("arrow.uturn.forward", title: AppLocalization.text("重做")) { model.redo() }
                }
                recognitionMenu
                if let message = model.statusMessage {
                    Text(message)
                        .font(.system(size: 11))
                        .lineLimit(1)
                        .frame(width: ScreenshotToolbarLayout.statusWidth(for: message), alignment: .leading)
                        .help(message)
                }
                if mode == .screenshot {
                    iconButton(
                        model.isLongCapturePreviewing
                            ? (model.longCaptureAutoScroll.isRunning ? "pause.fill" : "play.fill")
                            : "rectangle.on.rectangle",
                        title: model.isLongCapturePreviewing
                            ? (model.longCaptureAutoScroll.isRunning
                                ? AppLocalization.text("暂停滚动") : AppLocalization.text("自动滚动"))
                            : AppLocalization.text("长截图")
                    ) { onLongCapture() }
                    if model.isLongCapturePreviewing {
                        longCaptureDirectionMenu
                        iconButton("checkmark", title: AppLocalization.text("完成")) { onLongCaptureFinish() }
                    }
                }
                if mode != .localImage && model.hasLongCaptureResult {
                    iconButton("minus.magnifyingglass", title: AppLocalization.text("缩小")) {
                        updateCanvasZoom(to: canvasZoom - 0.1)
                    }
                    iconButton("plus.magnifyingglass", title: AppLocalization.text("放大")) {
                        updateCanvasZoom(to: canvasZoom + 0.1)
                    }
                }
                if splitsTrailingActions {
                    Spacer(minLength: 0)
                }
                if mode == .screenshot {
                    iconButton(model.isPinned ? "pin.fill" : "pin", title: model.isPinned ? AppLocalization.text("取消置顶") : AppLocalization.text("钉图"),
                               disabled: model.isRedacting) {
                        commitInlineText()
                        model.isPinned.toggle()
                        onPinToggle(model.isPinned)
                    }
                    iconButton("tray.and.arrow.down", title: AppLocalization.text("暂存"), disabled: model.isRedacting) {
                        commitInlineText()
                        onStash()
                    }
                }
                let exportDisabled = mode == .screenshot ? model.isRedacting : model.isExtracting || model.isRecognizing
                iconButton("doc.on.doc", title: AppLocalization.text("复制"), disabled: exportDisabled) {
                    commitInlineText()
                    onCopy()
                }
                iconButton(mode == .screenshot ? "square.and.arrow.down" : "checkmark",
                           title: AppLocalization.text(mode == .screenshot ? "保存" : "应用编辑"),
                           disabled: exportDisabled) {
                    commitInlineText()
                    onSave()
                }
                iconButton("xmark", title: AppLocalization.text("关闭")) { onClose() }
            }
            .frame(
                width: rowWidth,
                height: ScreenshotToolbarLayout.height,
                alignment: isFloating ? .center : .leading
            )
            .padding(.horizontal, ScreenshotToolbarLayout.horizontalPadding)
            .fixedSize(horizontal: true, vertical: false)
            .animation(reduceMotion ? nil : ZislaMotion.selection, value: model.tool)
        }
        .frame(width: clampedViewportWidth, height: ScreenshotToolbarLayout.height)

        if isFloating {
            scrollContent
                .background(.ultraThinMaterial, in: RoundedRectangle(
                    cornerRadius: ScreenshotToolbarLayout.cornerRadius,
                    style: .continuous
                ))
                .overlay {
                    RoundedRectangle(
                        cornerRadius: ScreenshotToolbarLayout.cornerRadius,
                        style: .continuous
                    )
                    .stroke(.white.opacity(ScreenshotToolbarLayout.borderOpacity), lineWidth: 1)
                }
                .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
        } else {
            scrollContent
        }
    }

    private func updateCanvasZoom(to proposedZoom: CGFloat) {
        canvasZoom = min(
            max(proposedZoom, Self.canvasZoomRange.lowerBound),
            Self.canvasZoomRange.upperBound
        )
    }

    private func adjustCanvasZoom(by magnification: CGFloat) {
        updateCanvasZoom(to: ScreenshotPinnedInteraction.scale(
            current: canvasZoom,
            magnification: magnification,
            range: Self.canvasZoomRange
        ))
    }

    private var longCaptureDirectionMenu: some View {
        Menu {
            ForEach(ScreenshotLongCaptureDirection.allCases) { direction in
                Button {
                    model.longCaptureDirection = direction
                } label: {
                    if model.longCaptureDirection == direction {
                        Label(AppLocalization.text(direction.title), systemImage: "checkmark")
                    } else {
                        Label(AppLocalization.text(direction.title), systemImage: direction.symbol)
                    }
                }
            }
        } label: {
            toolbarControlLabel(
                symbol: model.longCaptureDirection.symbol,
                title: model.longCaptureDirection.title,
                selected: true
            )
        }
        .menuStyle(.borderlessButton)
        .disabled(model.longCaptureAutoScroll.isRunning)
        .help(AppLocalization.text("长截图方向"))
    }

    private var toolbarDragHandle: some View {
        ScreenshotToolbarDragDots()
            .frame(
                width: ScreenshotToolbarLayout.dragHandleWidth,
                height: ScreenshotToolbarLayout.controlHeight
            )
            .contentShape(Rectangle())
            .allowsHitTesting(false)
    }

    @ViewBuilder
    private func toolbarSelectionBackground(
        isSelected: Bool,
        cornerRadius: CGFloat,
        matchedToToolRail: Bool = false
    ) -> some View {
        if isSelected {
            let pill = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(Color.fillCard)
                .shadow(color: Color.black.opacity(0.15), radius: 2, x: 0, y: 1)
            if matchedToToolRail {
                pill.matchedGeometryEffect(id: "screenshot-tool-selection", in: toolbarSelectionNamespace)
            } else {
                pill
            }
        }
    }

    private func toolButtonWithMenu(_ tool: ScreenshotTool, popoverEdge: Edge) -> some View {
        Button {
            selectTool(tool)
            activeToolMenuID = tool
        } label: {
            HStack(spacing: 3) {
                Image(systemName: tool.symbol)
                    .font(.system(size: 12, weight: .semibold))
                if ScreenshotToolbarLayout.showsControlTitles {
                    Text(AppLocalization.text(tool.title))
                        .fitsSingleLine()
                        .font(.system(size: 10, weight: .medium))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 6, weight: .bold))
            }
            .frame(
                width: ScreenshotToolbarLayout.controlWidth,
                height: ScreenshotToolbarLayout.controlHeight
            )
            .background {
                toolbarSelectionBackground(
                    isSelected: model.tool == tool,
                    cornerRadius: 6,
                    matchedToToolRail: true
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(AppLocalization.text(tool.title))
        .help(shortcutHelp(tool.title, hotkey: shortcutSettings.settings.screenshotToolHotkeys[tool.rawValue]))
        .popover(isPresented: Binding(
            get: { activeToolMenuID == tool },
            set: { if !$0 { activeToolMenuID = nil } }
        ), arrowEdge: popoverEdge) {
            toolAttributesMenu(for: tool)
        }
    }

    @ViewBuilder
    func toolAttributesMenu(for tool: ScreenshotTool) -> some View {
        ScreenshotToolAttributesRow(spacing: tool.supportsSmartRegion ? 6 : 10) {
            switch tool {
            case .rectangle, .highlighter:
                colorPicker(compact: true, shape: tool == .rectangle)
                Divider().frame(height: 24)
                lineWidthSlider(compact: true)
                Divider().frame(height: 24)
                if tool == .rectangle {
                    annotationCornerRadiusSlider
                } else {
                    Toggle(AppLocalization.text("保留左右标记"), isOn: $model.highlighterShowsMarkers)
                        .toggleStyle(GlassCheckboxStyle())
                }
                smartRegionControl
            case .ellipse, .brush:
                colorPicker(shape: tool == .ellipse)
                Divider().frame(height: 24)
                lineWidthSlider()
            case .arrow:
                colorPicker()
                Divider().frame(height: 24)
                IslandOutlinedPicker(
                    selection: $model.arrowStyle,
                    options: ScreenshotArrowStyle.allCases,
                    title: { AppLocalization.text($0.title) },
                    selectionID: "screenshot-arrow-style",
                    symbol: \.symbol,
                    fontSize: 10,
                    height: 32
                )
                .help(AppLocalization.text("箭头样式：%@", AppLocalization.text(model.arrowStyle.title)))
                Divider().frame(height: 24)
                lineWidthSlider()
            case .number:
                colorPicker()
                Divider().frame(height: 24)
                HStack(spacing: 6) {
                    Text(AppLocalization.text("大小")).font(.system(size: 12, weight: .semibold))
                    Slider(value: $model.lineWidth, in: 1...12, step: 1)
                        .frame(width: 130)
                    Text("\(Int(model.lineWidth.rounded()))")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 16, alignment: .leading)
                }
            case .text:
                colorPicker()
                Divider().frame(height: 24)
                fontSizeSlider
            case .mosaic, .extraction:
                EmptyView()
            }
        }
    }

    private var smartRegionControl: some View {
        let title = AppLocalization.text("智能框选")
        return Button {
            model.toggleSmartRegion()
        } label: {
            toolbarControlLabel(
                symbol: model.isSmartRegionEnabled ? "viewfinder.circle.fill" : "viewfinder",
                title: title
            )
        }
        .buttonStyle(.plain)
        .disabled(model.isLongCapturePreviewing)
        .accessibilityLabel(title)
        .help(shortcutHelp("智能框选", hotkey: shortcutSettings.settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID]))
    }

    private var annotationCornerRadiusSlider: some View {
        HStack(spacing: 4) {
            Text(AppLocalization.text("圆角"))
                .font(.system(size: 12, weight: .semibold))
            Slider(value: annotationCornerRadiusBinding, in: 0...annotationMaximumRadius, step: 1,
                   onEditingChanged: { editing in
                       if editing { model.beginAnnotationCornerRadiusAdjustment() }
                       else { model.endAnnotationCornerRadiusAdjustment() }
                   })
                   .frame(width: 56)
                   .accessibilityLabel(AppLocalization.text("圆角"))
                   .onDisappear { model.endAnnotationCornerRadiusAdjustment() }
            Text("\(Int(annotationCornerRadiusBinding.wrappedValue.rounded()))")
                .font(.system(size: 12, design: .monospaced))
                .frame(minWidth: 16, alignment: .leading)
        }
    }

    private var annotationMaximumRadius: CGFloat {
        let size = selectionState.selectedAnnotationID.flatMap { selectedID in
            model.annotations.first { $0.id == selectedID && $0.kind == .rectangle }?.rect.standardized.size
        } ?? model.image.size
        return max(model.annotationCornerRadius, ScreenshotRoundedCornerGeometry.maximumRadius(for: size))
    }

    private var annotationCornerRadiusBinding: Binding<CGFloat> {
        Binding(get: {
            if let selectedID = selectionState.selectedAnnotationID,
               let annotation = model.annotations.first(where: { $0.id == selectedID && $0.kind == .rectangle }) {
                return ScreenshotRoundedCornerGeometry.clampedRadius(annotation.cornerRadius ?? 0, in: annotation.rect.standardized.size)
            }
            return model.annotationCornerRadius
        }, set: { radius in
            model.annotationCornerRadius = radius
            if let selectedID = selectionState.selectedAnnotationID {
                model.applySelectedStyle(to: selectedID, cornerRadius: radius)
            }
        })
    }

    private func colorPicker(compact: Bool = false, shape: Bool = false) -> some View {
        ScreenshotColorPicker(
            model: model,
            compact: compact,
            shape: shape,
            presets: Self.colorPresets,
            paletteColors: Self.paletteColors,
            onSampleColor: { receive in sampleColor(receive) }
        )
    }

    static let paletteColors: [ScreenshotRGBA] = (0..<120).map { index in
        let row = index / 12
        let column = CGFloat(index % 12)
        if row == 0 {
            let gray = column / 11
            return ScreenshotRGBA(red: gray, green: gray, blue: gray)
        }
        return ScreenshotRGBA.hsb(
            hue: column / 12, saturation: min(1, CGFloat(row) / 5),
            brightness: min(1, CGFloat(10 - row) / 5)
        )
    }

    @ViewBuilder
    private var stashedScreenshotColorSampler: some View {
        if mode == .stashedScreenshot {
            iconButton("eyedropper", title: AppLocalization.text("取色")) {
                sampleColor(onSampledColor)
            }
            .accessibilityLabel(AppLocalization.text("取色"))
        }
    }

    private func sampleColor(_ receiveColor: @escaping @MainActor (NSColor) -> Void) {
        activeToolMenuID = nil
        NSColorSampler().show { color in
            guard let color else { return }
            Task { @MainActor in receiveColor(color) }
        }
    }

    private func lineWidthSlider(compact: Bool = false) -> some View {
        HStack(spacing: compact ? 4 : 6) {
            Text(AppLocalization.text("粗细")).font(.system(size: 12, weight: .semibold))
            Slider(value: $model.lineWidth, in: 1...12, step: 1)
                .frame(width: compact ? 56 : 130)
            Text("\(Int(model.lineWidth.rounded()))")
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 16, alignment: .leading)
        }
    }

    private var fontSizeSlider: some View {
        HStack(spacing: 6) {
            Text(AppLocalization.text("字号")).font(.system(size: 12, weight: .semibold))
            Slider(value: $model.fontSize, in: 3...72, step: 1)
                .frame(width: 130)
            Text("\(Int(model.fontSize.rounded()))")
                .font(.system(size: 12, design: .monospaced))
                .frame(width: 20, alignment: .leading)
        }
    }

    private func selectTool(_ tool: ScreenshotTool) {
        if model.tool != tool {
            commitInlineText()
            model.commitPendingAnnotationDraft()
            selectionState.deselect()
        }
        model.tool = tool
    }

    private struct ScreenshotColorPicker: View {
        @ObservedObject var model: ScreenshotEditorModel
        let compact: Bool
        let shape: Bool
        let presets: [ScreenshotRGBA]
        let paletteColors: [ScreenshotRGBA]
        let onSampleColor: (@escaping @MainActor (NSColor) -> Void) -> Void
        @State private var showingColorPalette = false

        var body: some View {
            let fill = shape && model.isEditingFillColor
            let selected: ScreenshotRGBA? = fill
                ? model.fillColor
                : (model.color.alpha == 0 ? nil : model.color)
            let value = selected?.hex ?? AppLocalization.text("透明")
            let swatchSize: CGFloat = compact ? 16 : 20
            let customSelected = selected.map { !presets.contains($0) } ?? false
            let choose: (ScreenshotRGBA) -> Void = { color in
                if fill {
                    model.fillColor = color
                } else {
                    model.color = ScreenshotRGBA(red: color.red, green: color.green, blue: color.blue)
                }
            }
            return HStack(spacing: compact ? 5 : 8) {
                Text(AppLocalization.text("颜色")).font(.system(size: 12, weight: .semibold))
                if shape {
                    HStack(spacing: compact ? 4 : 6) {
                        colorTarget(fill: false)
                        colorTarget(fill: true)
                    }
                }
                HStack(spacing: compact ? 4 : 8) {
                    if shape {
                        Button {
                            if fill {
                                model.fillColor = nil
                            } else {
                                model.color.alpha = 0
                            }
                        } label: {
                            transparentSwatch(size: swatchSize, selected: selected == nil)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(AppLocalization.text("透明"))
                        .help(AppLocalization.text("透明"))
                    }
                    ForEach(Array(presets.enumerated()), id: \.offset) { _, preset in
                        Button {
                            choose(preset)
                        } label: {
                            Circle()
                                .fill(preset.swiftUIColor)
                                .frame(width: swatchSize, height: swatchSize)
                                .overlay(Circle().stroke(
                                    selected == preset ? Color.accentColor : .white.opacity(0.65),
                                    lineWidth: selected == preset ? 2 : 1
                                ))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(preset.hex)
                    }
                }
                Button { showingColorPalette.toggle() } label: {
                    Image(systemName: "paintpalette.fill")
                        .symbolRenderingMode(.multicolor)
                        .font(.system(size: compact ? 13 : 14))
                        .frame(width: compact ? 20 : 22, height: compact ? 20 : 22)
                        .background(customSelected ? Color.accentColor.opacity(0.18) : .clear, in: Circle())
                        .overlay(Circle().stroke(customSelected ? Color.accentColor : .clear, lineWidth: 1.25))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppLocalization.text("色板"))
                .help(AppLocalization.text("色板"))
                .popover(isPresented: $showingColorPalette) {
                    VStack(alignment: .leading, spacing: 8) {
                        LazyVGrid(columns: Array(repeating: GridItem(.fixed(20), spacing: 2), count: 12), spacing: 2) {
                            ForEach(Array(paletteColors.enumerated()), id: \.offset) { _, color in
                                Button {
                                    choose(color)
                                    showingColorPalette = false
                                } label: {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(color.swiftUIColor)
                                        .frame(width: 20, height: 20)
                                        .overlay {
                                            if color == selected {
                                                Image(systemName: "checkmark")
                                                    .font(.system(size: 10, weight: .bold))
                                                    .foregroundStyle(ScreenshotRGBA.contrastingTextColor(for: color).swiftUIColor)
                                            }
                                        }
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(color.hex)
                                .help(color.hex)
                            }
                        }
                        if shape {
                            Button {
                                if fill {
                                    model.fillColor = nil
                                } else {
                                    model.color.alpha = 0
                                }
                                showingColorPalette = false
                            } label: {
                                HStack(spacing: 6) {
                                    transparentSwatch(size: 16, selected: selected == nil)
                                    Text(AppLocalization.text("透明"))
                                        .font(.system(size: 12))
                                    Spacer()
                                    if selected == nil {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                    }
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(width: 262)
                    .padding(10)
                }
                Button {
                    showingColorPalette = false
                    onSampleColor { choose(ScreenshotRGBA($0)) }
                } label: {
                    if compact {
                        Image(systemName: "eyedropper")
                            .font(.system(size: 11, weight: .medium))
                    } else {
                        Label(value, systemImage: "eyedropper")
                            .font(.system(size: 11, weight: .medium))
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(AppLocalization.text("取色"))
                .accessibilityValue(value)
                .help(value)
            }
        }

        private func transparentSwatch(size: CGFloat, selected: Bool, cornerRadius: CGFloat? = nil) -> some View {
            let slash = Path { path in
                path.move(to: CGPoint(x: size * 0.22, y: size * 0.78))
                path.addLine(to: CGPoint(x: size * 0.78, y: size * 0.22))
            }
            return ZStack {
                if let cornerRadius {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .stroke(.primary.opacity(0.35), lineWidth: 1)
                    slash.stroke(.red, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                } else {
                    Circle()
                        .fill(.white.opacity(0.9))
                    slash.stroke(.red, style: StrokeStyle(lineWidth: 1.5, lineCap: .round))
                    Circle()
                        .stroke(selected ? Color.accentColor : .white.opacity(0.65), lineWidth: selected ? 2 : 1)
                }
            }
            .frame(width: size, height: size)
        }

        private func colorTarget(fill: Bool) -> some View {
            let title = AppLocalization.text(fill ? "填充颜色" : "边框颜色")
            let value = fill
                ? (model.fillColor?.hex ?? AppLocalization.text("透明"))
                : (model.color.alpha == 0 ? AppLocalization.text("透明") : model.color.hex)
            return Button {
                model.isEditingFillColor = fill
            } label: {
                Group {
                    if !fill && model.color.alpha != 0 {
                        RoundedRectangle(cornerRadius: 3)
                            .stroke(model.color.swiftUIColor, lineWidth: 2.5)
                            .frame(width: 13, height: 13)
                            .overlay(RoundedRectangle(cornerRadius: 3.5).stroke(.primary.opacity(0.22), lineWidth: 0.5))
                    } else if !fill {
                        transparentSwatch(size: 14, selected: false, cornerRadius: 3)
                    } else if let fillColor = model.fillColor {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(fillColor.swiftUIColor)
                            .frame(width: 14, height: 14)
                            .overlay(RoundedRectangle(cornerRadius: 3).stroke(.primary.opacity(0.22), lineWidth: 0.5))
                    } else {
                        transparentSwatch(size: 14, selected: false, cornerRadius: 3)
                    }
                }
                .frame(width: 22, height: 24)
                .background(model.isEditingFillColor == fill ? Color.accentColor.opacity(0.22) : .clear,
                            in: RoundedRectangle(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5)
                    .stroke(model.isEditingFillColor == fill ? Color.accentColor : .clear, lineWidth: 1.25))
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(title)
            .accessibilityValue(value)
            .accessibilityAddTraits(model.isEditingFillColor == fill ? .isSelected : [])
            .help(title)
        }
    }

    private func extractionButton(popoverEdge: Edge) -> some View {
        Button {
            selectTool(.extraction)
            activeToolMenuID = .extraction
        } label: {
            HStack(spacing: 4) {
                Image(systemName: ScreenshotTool.extraction.symbol)
                    .font(.system(size: 12, weight: .semibold))
                if ScreenshotToolbarLayout.showsControlTitles {
                    Text(AppLocalization.text("提取"))
                        .fitsSingleLine()
                        .font(.system(size: 10, weight: .medium))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .frame(width: ScreenshotToolbarLayout.controlWidth, height: ScreenshotToolbarLayout.controlHeight)
            .background {
                toolbarSelectionBackground(
                    isSelected: model.tool == .extraction,
                    cornerRadius: 6,
                    matchedToToolRail: true
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .help(shortcutHelp("提取", hotkey: shortcutSettings.settings.screenshotToolHotkeys["extraction"]))
        .popover(isPresented: Binding(
            get: { activeToolMenuID == .extraction },
            set: { if !$0 { activeToolMenuID = nil } }
        ), arrowEdge: popoverEdge) {
            ScreenshotExtractionControls(model: model, onSelectMode: { mode in
                draftPoints.removeAll(keepingCapacity: true)
                commitInlineText()
                selectionState.deselect()
                model.selectExtractionMode(mode)
            })
        }
    }

    private func obscureButton(popoverEdge: Edge) -> some View {
        Button {
            selectTool(.mosaic)
            activeToolMenuID = .mosaic
        } label: {
            HStack(spacing: 4) {
                Image(systemName: model.obscureEffect == .pixelate ? "square.grid.3x3" : "aqi.medium")
                    .font(.system(size: 12, weight: .semibold))
                if ScreenshotToolbarLayout.showsControlTitles {
                    Text(AppLocalization.text(model.obscureEffect.title))
                        .fitsSingleLine()
                        .font(.system(size: 10, weight: .medium))
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 7, weight: .bold))
            }
            .frame(
                width: ScreenshotToolbarLayout.controlWidth,
                height: ScreenshotToolbarLayout.controlHeight
            )
            .background {
                toolbarSelectionBackground(
                    isSelected: model.tool == .mosaic,
                    cornerRadius: 6,
                    matchedToToolRail: true
                )
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .help(shortcutHelp("模糊", hotkey: shortcutSettings.settings.screenshotToolHotkeys["mosaic"]))
        .popover(isPresented: Binding(
            get: { activeToolMenuID == .mosaic },
            set: { if !$0 { activeToolMenuID = nil } }
        ), arrowEdge: popoverEdge) {
            obscurePopoverContent
        }
    }

    var obscurePopoverContent: some View {
        HStack(spacing: 10) {
            IslandOutlinedPicker(
                selection: Binding<ScreenshotObscureShape?>(
                    get: { model.isSmartRedactionEnabled ? nil : model.obscureShape },
                    set: { shape in
                        selectTool(.mosaic)
                        selectionState.deselect()
                        model.selectObscureShape(shape)
                    }
                ),
                options: [.rectangle, .brush, nil],
                title: { AppLocalization.text($0?.title ?? "智能打码") },
                selectionID: "screenshot-obscure-shape",
                symbol: { $0?.symbol ?? "wand.and.stars" },
                fontSize: 10,
                height: 28,
                trackStyle: .toolbar
            )

            Divider().frame(height: 24)

            Picker(AppLocalization.text("处理效果"), selection: $model.obscureEffect) {
                ForEach(ScreenshotObscureEffect.allCases) { effect in
                    Text(AppLocalization.text(effect.title)).tag(effect)
                }
            }
            .settingsGlassMenuPicker()
            .labelsHidden()
            .frame(width: 92)

            Divider().frame(height: 24)

            if !model.isSmartRedactionEnabled && model.obscureShape == .brush {
                Text(AppLocalization.text("粗细"))
                    .font(.system(size: 11, weight: .medium))
                    .frame(width: ScreenshotToolbarLayout.obscureStrengthLabelWidth, alignment: .leading)
                Slider(value: $model.lineWidth, in: 1...12, step: 1)
                    .frame(width: 90)
                    .help(AppLocalization.text("画笔粗细"))
                Text("\(Int(model.lineWidth.rounded()))")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(width: 18, alignment: .trailing)

                Divider().frame(height: 24)
            }

            if model.obscureEffect == .pixelate {
                obscureStrengthControl(
                    title: ScreenshotObscureEffect.pixelate.strengthTitle,
                    value: $model.pixelateStrength,
                    range: 1...12
                )

                Divider().frame(height: 24)
            }

            obscureStrengthControl(
                title: ScreenshotObscureEffect.blur.strengthTitle,
                value: model.obscureEffect == .pixelate
                    ? $model.mosaicBlurStrength
                    : $model.blurStrength,
                // A mosaic may skip the blur entirely; the blur effect has to blur something.
                range: model.obscureEffect == .pixelate
                    ? 0...ScreenshotAnnotation.obscureStrengthUpperBound
                    : 1...ScreenshotAnnotation.obscureStrengthUpperBound
            )

            if model.isSmartRedactionEnabled {
                Divider().frame(height: 24)
                Menu {
                    ForEach(ScreenshotRedactionCategory.allCases) { category in
                        Toggle(AppLocalization.text(category.title), isOn: Binding(
                            get: { model.smartRedactionCategories.contains(category) },
                            set: { model.setRedactionCategory(category, enabled: $0) }
                        ))
                    }
                } label: {
                    Text(AppLocalization.text("打码类别"))
                        .font(.system(size: 11, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background { ControlGlassBackground(isCapsule: true) }
                .disabled(model.isRecognizing)
            }
        }
        .frame(height: ScreenshotToolbarLayout.height)
        .padding(.horizontal, 10)
        .environment(\.islandVisualStyle, shortcutSettings.settings.islandVisualStyle)
        .onChange(of: model.obscureEffect) { _, _ in selectTool(.mosaic) }
    }

    private func obscureStrengthControl(
        title: String,
        value: Binding<CGFloat>,
        range: ClosedRange<CGFloat>
    ) -> some View {
        HStack(spacing: 10) {
            Text(AppLocalization.text(title))
                .font(.system(size: 11, weight: .medium))
                .frame(width: ScreenshotToolbarLayout.obscureStrengthLabelWidth, alignment: .leading)
            Slider(value: value, in: range, step: 1)
                .frame(width: 90)
                .help(AppLocalization.text(title))
            Text("\(Int(value.wrappedValue.rounded()))")
                .font(.system(size: 11, design: .monospaced))
                .frame(width: 18, alignment: .trailing)
        }
    }

    private func applyObscureStrength(
        _ strength: CGFloat,
        ifSelectedRegionUses effect: ScreenshotObscureEffect
    ) {
        if model.isSmartRedactionEnabled && selectionState.selectedAnnotationID == nil && model.obscureEffect == effect {
            model.applySmartRedactionStyle()
            return
        }
        guard let annotationID = selectedObscureAnnotationID(usingEffect: effect) else { return }
        model.applySelectedStyle(to: annotationID, obscureStrength: strength)
    }

    private func applyObscureBlurStrength(
        _ strength: CGFloat,
        ifSelectedRegionUses effect: ScreenshotObscureEffect
    ) {
        if model.isSmartRedactionEnabled && selectionState.selectedAnnotationID == nil && model.obscureEffect == effect {
            model.applySmartRedactionStyle()
            return
        }
        guard let annotationID = selectedObscureAnnotationID(usingEffect: effect) else { return }
        model.applySelectedStyle(to: annotationID, obscureBlurStrength: strength)
    }

    private func selectedObscureAnnotationID(
        usingEffect effect: ScreenshotObscureEffect
    ) -> UUID? {
        guard let annotationID = selectionState.selectedAnnotationID,
              model.annotations.first(where: { $0.id == annotationID })?.obscureEffect == effect
        else { return nil }
        return annotationID
    }

    private func cornerRadiusButton(popoverEdge: Edge) -> some View {
        Button {
            commitInlineText()
            activeToolMenuID = nil
            isBeautifierPopoverPresented = false
            isCornerRadiusPopoverPresented = true
        } label: {
            toolbarControlLabel(symbol: "rectangle.roundedtop", title: "圆角", selected: model.cornerRadius > 0)
        }
        .buttonStyle(.plain)
        .help(AppLocalization.text("圆角"))
        .popover(isPresented: $isCornerRadiusPopoverPresented, arrowEdge: popoverEdge) {
            HStack(spacing: 10) {
                Text(AppLocalization.text("圆角"))
                    .font(.system(size: 11, weight: .medium))
                Slider(
                    value: Binding(get: { model.cornerRadius }, set: { model.setCornerRadius($0) }),
                    in: 0...ScreenshotRoundedCornerGeometry.maximumRadius(for: model.image.size),
                    onEditingChanged: { isEditing in
                        if isEditing { model.beginCornerRadiusAdjustment() }
                        else { model.endCornerRadiusAdjustment() }
                    }
                )
                .frame(width: 150)
                .accessibilityLabel(AppLocalization.text("圆角"))
                Text("\(Int(model.cornerRadius.rounded()))")
                    .font(.system(size: 11, design: .monospaced))
                    .frame(minWidth: 24, alignment: .trailing)
            }
            .padding(.horizontal, 12)
            .frame(height: ScreenshotToolbarLayout.height)
            .onDisappear { model.endCornerRadiusAdjustment() }
        }
    }

    private func beautifierButton(popoverEdge: Edge) -> some View {
        Button {
            commitInlineText()
            activeToolMenuID = nil
            isCornerRadiusPopoverPresented = false
            model.activateBeautifier()
            isBeautifierPopoverPresented = true
        } label: {
            toolbarControlLabel(symbol: "laptopcomputer", title: "套壳", selected: model.beautifierStyle.isEnabled)
        }
        .buttonStyle(.plain)
        .help(AppLocalization.text("套壳"))
        .accessibilityLabel(AppLocalization.text("套壳"))
        .accessibilityValue(AppLocalization.text(model.beautifierStyle.isEnabled ? "已开启" : "已关闭"))
        .popover(isPresented: $isBeautifierPopoverPresented, arrowEdge: popoverEdge) {
            ScreenshotBeautifierPopoverView(model: model)
                .environment(\.islandVisualStyle, shortcutSettings.settings.islandVisualStyle)
        }
    }

    var hdrButton: some View {
        Button {
            commitInlineText()
            model.preservesHDR.toggle()
        } label: {
            Text("HDR")
                .font(.system(size: 11, weight: .semibold))
                .frame(width: ScreenshotToolbarLayout.hdrButtonWidth, height: ScreenshotToolbarLayout.controlHeight)
                .background { toolbarSelectionBackground(isSelected: model.preservesHDR, cornerRadius: 6) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(AppLocalization.text("保留 HDR"))
        .accessibilityLabel(AppLocalization.text("保留 HDR"))
        .accessibilityValue(AppLocalization.text(model.preservesHDR ? "已开启" : "已关闭"))
    }

    private var recognitionMenu: some View {
        Menu {
            Button { recognize(.text) } label: {
                Label(AppLocalization.text("识图 / OCR"), systemImage: "text.viewfinder")
            }
            if mode == .screenshot {
                Button { recognize(.translate) } label: {
                    Label(AppLocalization.text("翻译并复制"), systemImage: "character.bubble")
                }
            }
            Button { recognize(.table) } label: {
                Label(AppLocalization.text("表格识别"), systemImage: "tablecells")
            }
        } label: {
            toolbarControlLabel(symbol: "text.viewfinder", title: "识图")
                .opacity(model.isRecognizing ? 0 : 1)
                .overlay {
                    if model.isRecognizing {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(AppLocalization.text("正在识别..."))
                    }
                }
        }
        .menuStyle(.borderlessButton)
        .disabled(model.isRecognizing)
        .help(AppLocalization.text("识别图片中的文字或表格"))
    }

    private static let colorPresets: [ScreenshotRGBA] = [
        ScreenshotRGBA(red: 1, green: 0.25, blue: 0.2),
        ScreenshotRGBA(red: 1, green: 0.55, blue: 0.1),
        ScreenshotRGBA(red: 0.95, green: 0.8, blue: 0.1),
        ScreenshotRGBA(red: 0.2, green: 0.75, blue: 0.35),
        ScreenshotRGBA(red: 0.2, green: 0.5, blue: 1),
        ScreenshotRGBA(red: 0.55, green: 0.3, blue: 0.9),
        ScreenshotRGBA(red: 1, green: 1, blue: 1),
    ]

    private func iconButton(
        _ symbol: String,
        title: String,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            toolbarControlLabel(symbol: symbol, title: title)
        }
        .buttonStyle(.plain)
        .foregroundStyle(disabled ? .secondary : .primary)
        .disabled(disabled)
        .help(actionShortcutHelp(symbol: symbol, title: title))
    }

    private func shortcutHelp(_ title: String, hotkey: VoiceInputHotkeyPreset?) -> String {
        let title = AppLocalization.text(title)
        guard mode != .localImage else { return title }
        return hotkey.map { "\(title) (\($0.settingsDisplayName))" } ?? title
    }

    private func actionShortcutHelp(symbol: String, title: String) -> String {
        if mode == .stashedScreenshot, symbol == "checkmark" { return "\(title) (⌘S)" }
        guard mode == .screenshot else { return title }
        let settings = shortcutSettings.settings
        switch symbol {
        case "pin", "pin.fill": return shortcutHelp(title, hotkey: settings.screenshotPinHotkey)
        case "tray.and.arrow.down": return shortcutHelp(title, hotkey: settings.screenshotStashHotkey)
        case "rectangle.on.rectangle", "arrow.clockwise", "checkmark":
            return shortcutHelp(title, hotkey: settings.screenshotEditorLongHotkey)
        default:
            if let fixed = ScreenshotEditorWindow.fixedShortcuts.first(where: { $0.symbol == symbol }) {
                return "\(title) (\(fixed.displayName))"
            }
            return title
        }
    }

    private func toolbarControlLabel(
        symbol: String,
        title: String,
        selected: Bool = false
    ) -> some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
            if ScreenshotToolbarLayout.showsControlTitles {
                AppLocalizedText(title)
                    .font(.system(size: 10, weight: .medium))
                    .fitsSingleLine()
            }
        }
        .frame(
            width: ScreenshotToolbarLayout.controlWidth,
            height: ScreenshotToolbarLayout.controlHeight
        )
        .background {
            toolbarSelectionBackground(isSelected: selected, cornerRadius: 6)
        }
        .contentShape(Rectangle())
    }

    func chooseTableDestination(panel: NSSavePanel = NSSavePanel(), _ completion: @escaping (URL?) -> Void) {
        if let directory = tableDirectory() { panel.directoryURL = directory }
        panel.nameFieldStringValue = AppLocalization.text("识别表格.xlsx")
        panel.allowedContentTypes = [UTType(filenameExtension: "xlsx") ?? .spreadsheet]
        panel.canCreateDirectories = true
        let response: (NSApplication.ModalResponse) -> Void = { response in
            completion(response == .OK ? panel.url : nil)
        }
        ScreenshotDialogPresentation.present(panel, completionHandler: response)
    }

    private func recognize(_ mode: ScreenshotRecognitionMode) {
        model.recognize(mode, chooseTableDestination: {
            await withCheckedContinuation { continuation in
                chooseTableDestination { continuation.resume(returning: $0) }
            }
        }) { text, operation in
            model.presentRecognitionResult(text, mode: mode, operation: operation)
        }
    }
}

extension CGRect {
    fileprivate var center: CGPoint {
        CGPoint(x: midX, y: midY)
    }
}

final class ScreenshotPinnedFocusState: ObservableObject {
    @Published var isSelected = false
    @Published var isPointerInside = false
    @Published var windowIsKey = true

    var isActive: Bool {
        isSelected && isPointerInside && windowIsKey
    }
}

struct ScreenshotPointerInteractionView: NSViewRepresentable {
    let onDrag: (CGPoint, CGPoint, Bool) -> Void
    var onDragBegan: (() -> Void)? = nil
    var usesScreenCoordinatesForDrag = false
    var onDoubleClick: ((CGPoint) -> Void)? = nil
    var onMagnify: ((CGFloat) -> Void)? = nil
    var onScroll: ((CGFloat) -> Void)? = nil
    var onScrollPan: ((CGSize) -> Void)? = nil
    var onResize: ((ScreenshotPinnedResizeCorner, CGPoint, CGPoint, Bool) -> Void)? = nil
    var onPointerFocusChange: ((Bool) -> Void)? = nil
    var onPointerClick: (() -> Void)? = nil
    var onPointerMove: ((CGPoint?) -> Void)? = nil

    func makeNSView(context: Context) -> ScreenshotPointerInteractionNSView {
        ScreenshotPointerInteractionNSView()
    }

    func updateNSView(_ nsView: ScreenshotPointerInteractionNSView, context: Context) {
        nsView.onDrag = onDrag
        nsView.onDragBegan = onDragBegan
        nsView.usesScreenCoordinatesForDrag = usesScreenCoordinatesForDrag
        nsView.onDoubleClick = onDoubleClick
        nsView.onMagnify = onMagnify
        nsView.onScroll = onScroll
        nsView.onScrollPan = onScrollPan
        nsView.onResize = onResize
        nsView.onPointerFocusChange = onPointerFocusChange
        nsView.onPointerClick = onPointerClick
        nsView.onPointerMove = onPointerMove
        nsView.window?.invalidateCursorRects(for: nsView)
    }
}

@MainActor
final class ScreenshotPointerInteractionNSView: NSView {
    var onDrag: ((CGPoint, CGPoint, Bool) -> Void)?
    var onDragBegan: (() -> Void)?
    var usesScreenCoordinatesForDrag = false
    var onDoubleClick: ((CGPoint) -> Void)?
    var onMagnify: ((CGFloat) -> Void)?
    var onScroll: ((CGFloat) -> Void)?
    var onScrollPan: ((CGSize) -> Void)?
    var onResize: ((ScreenshotPinnedResizeCorner, CGPoint, CGPoint, Bool) -> Void)?
    var onPointerFocusChange: ((Bool) -> Void)?
    var onPointerClick: (() -> Void)?
    var onPointerMove: ((CGPoint?) -> Void)?

    private var dragStart: CGPoint?
    private var resizeCorner: ScreenshotPinnedResizeCorner?
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard onResize != nil else { return }

        let radius = ScreenshotPinnedInteraction.cornerHitRadius
        for corner in ScreenshotPinnedResizeCorner.allCases {
            let rect = CGRect(
                x: corner.isLeft ? bounds.minX : bounds.maxX - radius,
                y: corner.isTop ? bounds.minY : bounds.maxY - radius,
                width: radius,
                height: radius
            )
            addCursorRect(rect, cursor: resizeCursor(for: corner))
        }
    }

    private func resizeCursor(for corner: ScreenshotPinnedResizeCorner) -> NSCursor {
        if #available(macOS 15.0, *) {
            let position: NSCursor.FrameResizePosition = switch corner {
            case .topLeft: .topLeft
            case .topRight: .topRight
            case .bottomRight: .bottomRight
            case .bottomLeft: .bottomLeft
            }
            return .frameResize(position: position, directions: .all)
        }

        let symbol = corner.isLeft == corner.isTop
            ? "arrow.up.left.and.arrow.down.right"
            : "arrow.up.right.and.arrow.down.left"
        let configuration = NSImage.SymbolConfiguration(pointSize: 18, weight: .medium)
        guard let image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)
        else { return .crosshair }
        return NSCursor(
            image: image,
            hotSpot: CGPoint(x: image.size.width / 2, y: image.size.height / 2)
        )
    }

    override func mouseDown(with event: NSEvent) {
        activateWindowForInteraction()
        let localPoint = convert(event.locationInWindow, from: nil)
        onPointerClick?()
        if event.clickCount >= 2 {
            onDoubleClick?(localPoint)
            dragStart = nil
            resizeCorner = nil
            return
        }
        resizeCorner = onResize == nil
            ? nil
            : ScreenshotPinnedInteraction.resizeCorner(at: localPoint, in: bounds)
        let point = resizeCorner == nil ? dragPoint(for: event) : localPoint
        dragStart = point
        if let resizeCorner {
            onResize?(resizeCorner, point, point, false)
        } else {
            onDragBegan?()
            onDrag?(point, point, false)
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let dragStart else { return }
        let current = resizeCorner == nil
            ? dragPoint(for: event)
            : convert(event.locationInWindow, from: nil)
        if let resizeCorner {
            onResize?(resizeCorner, dragStart, current, false)
        } else {
            onDrag?(dragStart, current, false)
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let dragStart else { return }
        let current = resizeCorner == nil
            ? dragPoint(for: event)
            : convert(event.locationInWindow, from: nil)
        if let resizeCorner {
            onResize?(resizeCorner, dragStart, current, true)
        } else {
            onDrag?(dragStart, current, true)
        }
        self.dragStart = nil
        resizeCorner = nil
    }

    private func dragPoint(for event: NSEvent) -> CGPoint {
        if usesScreenCoordinatesForDrag, let screenPoint = event.cgEvent?.location {
            return screenPoint
        }
        return convert(event.locationInWindow, from: nil)
    }

    override func mouseEntered(with event: NSEvent) {
        onPointerFocusChange?(true)
        onPointerMove?(convert(event.locationInWindow, from: nil))
    }

    override func mouseMoved(with event: NSEvent) {
        onPointerMove?(convert(event.locationInWindow, from: nil))
    }

    override func mouseExited(with event: NSEvent) {
        onPointerFocusChange?(false)
        onPointerMove?(nil)
    }

    override func magnify(with event: NSEvent) {
        activateWindowForInteraction()
        handleMagnification(event.magnification)
    }

    override func scrollWheel(with event: NSEvent) {
        activateWindowForInteraction()
        handleScroll(
            deltaX: event.scrollingDeltaX,
            deltaY: event.scrollingDeltaY,
            directionInverted: event.isDirectionInvertedFromDevice,
            precise: event.hasPreciseScrollingDeltas
        )
    }

    func handleMagnification(_ magnification: CGFloat) {
        onMagnify?(magnification)
    }

    func handleScroll(
        deltaX: CGFloat = 0,
        deltaY: CGFloat,
        directionInverted: Bool,
        precise: Bool
    ) {
        let scale: CGFloat = precise ? 1 : 12
        let deviceDelta = CGSize(
            width: (directionInverted ? -deltaX : deltaX) * scale,
            height: (directionInverted ? -deltaY : deltaY) * scale
        )
        onScrollPan?(deviceDelta)
        onScroll?(deviceDelta.height)
    }

    private func activateWindowForInteraction() {
        guard let window, window.isVisible, !window.isKeyWindow else { return }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

enum ScreenshotPinnedLayout {
    static let toolbarHeight: CGFloat = 30
    static let verticalSpacing: CGFloat = 4
    static let controlHeight: CGFloat = 22
    static let dragHandleWidth = ScreenshotToolbarLayout.dragHandleWidth
    static let buttonWidth: CGFloat = 46
    static let scaleLabelWidth: CGFloat = 32
    /// The Chinese opacity label (27pt) fits the 98pt baseline, but the Russian translation runs to 67pt
    /// and would squeeze the 54pt slider out of the row. Widen the pill by exactly
    /// the overflow so the Chinese layout keeps its original 98pt.
    static var opacityControlWidth: CGFloat {
        opacityControlWidth(for: AppLocalization.currentLanguage)
    }

    static func opacityControlWidth(for language: AppLanguage) -> CGFloat {
        let font = NSFont.systemFont(ofSize: 9, weight: .medium)
        func width(_ language: AppLanguage) -> CGFloat {
            ceil((AppLocalization.string("透明度", language: language) as NSString)
                .size(withAttributes: [.font: font]).width)
        }
        return 98 + max(0, width(language) - width(.simplifiedChinese))
    }
    static let spacing: CGFloat = 2
    static let horizontalPadding: CGFloat = 4
    static let toolbarCornerRadius: CGFloat = 10
    static let toolbarBorderOpacity: Double = 0.08

    static var footerHeight: CGFloat { footerHeight(toolbarVisible: true) }

    static func footerHeight(toolbarVisible: Bool) -> CGFloat {
        toolbarVisible ? verticalSpacing + toolbarHeight : 0
    }
    static var contentWidth: CGFloat {
        horizontalPadding * 2
            + dragHandleWidth
            + buttonWidth * 3
            + scaleLabelWidth
            + opacityControlWidth
            + spacing * 5
    }

    static func windowWidth(forImageWidth imageWidth: CGFloat, toolbarVisible: Bool) -> CGFloat {
        toolbarVisible ? max(imageWidth, contentWidth) : imageWidth
    }
}

enum ScreenshotPinnedInteraction {
    static let opacityRange: ClosedRange<CGFloat> = 0.2...1
    static let cornerHitRadius: CGFloat = 14

    static func scale(
        current: CGFloat,
        magnification: CGFloat,
        range: ClosedRange<CGFloat>
    ) -> CGFloat {
        let proposed = current * max(0.01, 1 + magnification)
        return min(max(proposed, range.lowerBound), range.upperBound)
    }

    static func opacity(current: CGFloat, deviceScrollDelta: CGFloat) -> CGFloat {
        let proposed = current + deviceScrollDelta * 0.006
        return min(max(proposed, opacityRange.lowerBound), opacityRange.upperBound)
    }

    static func resizeCorner(at point: CGPoint, in bounds: CGRect) -> ScreenshotPinnedResizeCorner? {
        let candidates: [(ScreenshotPinnedResizeCorner, CGPoint)] = [
            (.topLeft, CGPoint(x: bounds.minX, y: bounds.minY)),
            (.topRight, CGPoint(x: bounds.maxX, y: bounds.minY)),
            (.bottomRight, CGPoint(x: bounds.maxX, y: bounds.maxY)),
            (.bottomLeft, CGPoint(x: bounds.minX, y: bounds.maxY)),
        ]
        return candidates.first {
            abs(point.x - $0.1.x) <= cornerHitRadius
                && abs(point.y - $0.1.y) <= cornerHitRadius
        }?.0
    }

    static func resizeScale(
        baseScale: CGFloat,
        corner: ScreenshotPinnedResizeCorner,
        translation: CGSize,
        imageSize: CGSize,
        range: ClosedRange<CGFloat>
    ) -> CGFloat {
        let horizontalDirection: CGFloat = corner.isLeft ? -1 : 1
        let verticalDirection: CGFloat = corner.isTop ? -1 : 1
        let widthChange = translation.width * horizontalDirection / max(imageSize.width, 1)
        let heightChange = translation.height * verticalDirection / max(imageSize.height, 1)
        let proposed = baseScale * (1 + max(widthChange, heightChange))
        return min(max(proposed, range.lowerBound), range.upperBound)
    }
}

enum ScreenshotPinnedResizeCorner: CaseIterable, Hashable {
    case topLeft
    case topRight
    case bottomRight
    case bottomLeft

    var isLeft: Bool { self == .topLeft || self == .bottomLeft }
    var isTop: Bool { self == .topLeft || self == .topRight }
}

struct ScreenshotPinnedImageView: View {
    let image: NSImage
    let scaleRange: ClosedRange<CGFloat>
    let onScaleChange: (CGFloat) -> Void
    let onOpacityChange: (CGFloat) -> Void
    let onMove: (CGSize, Bool) -> Void
    let onResize: (ScreenshotPinnedResizeCorner, CGFloat, Bool) -> Void
    let onClose: () -> Void
    let toolbarVisible: Bool

    @ObservedObject private var focusState: ScreenshotPinnedFocusState
    @State private var scale: CGFloat
    @State private var imageOpacity: CGFloat
    @State private var resizeStartScale: CGFloat?

    init(
        image: NSImage,
        initialScale: CGFloat,
        scaleRange: ClosedRange<CGFloat>,
        initialOpacity: CGFloat,
        onScaleChange: @escaping (CGFloat) -> Void,
        onOpacityChange: @escaping (CGFloat) -> Void,
        onMove: @escaping (CGSize, Bool) -> Void,
        onClose: @escaping () -> Void,
        toolbarVisible: Bool = true,
        focusState: ScreenshotPinnedFocusState = ScreenshotPinnedFocusState(),
        onResize: @escaping (ScreenshotPinnedResizeCorner, CGFloat, Bool) -> Void = { _, _, _ in }
    ) {
        self.image = image
        self.scaleRange = scaleRange
        self.onScaleChange = onScaleChange
        self.onOpacityChange = onOpacityChange
        self.onMove = onMove
        self.onResize = onResize
        self.onClose = onClose
        self.toolbarVisible = toolbarVisible
        _focusState = ObservedObject(wrappedValue: focusState)
        _scale = State(initialValue: initialScale)
        _imageOpacity = State(initialValue: initialOpacity)
    }

    private var borderColor: Color {
        focusState.isActive ? Color.blue.opacity(0.72) : Color.gray.opacity(0.55)
    }

    private var borderWidth: CGFloat {
        focusState.isActive ? 1.2 : 1
    }

    private var glowRadius: CGFloat {
        focusState.isActive ? 2 : 0
    }

    private var glowColor: Color {
        focusState.isActive ? Color.blue.opacity(0.16) : .clear
    }

    var body: some View {
        let imageSize = CGSize(
            width: image.size.width * scale,
            height: image.size.height * scale
        )
        let windowWidth = ScreenshotPinnedLayout.windowWidth(
            forImageWidth: imageSize.width,
            toolbarVisible: toolbarVisible
        )
        VStack(spacing: toolbarVisible ? ScreenshotPinnedLayout.verticalSpacing : 0) {
            ZStack {
                ScreenshotBackingImage(image: image, preservesHDR: true, opacity: imageOpacity)
                    .frame(width: imageSize.width, height: imageSize.height)
                    .allowsHitTesting(false)

                ScreenshotPointerInteractionView(
                    onDrag: { start, current, isComplete in
                        onMove(
                            CGSize(
                                width: current.x - start.x,
                                height: current.y - start.y
                            ),
                            isComplete
                        )
                    },
                    usesScreenCoordinatesForDrag: true,
                    onMagnify: { magnification in
                        updateScale(ScreenshotPinnedInteraction.scale(
                            current: scale,
                            magnification: magnification,
                            range: scaleRange
                        ))
                    },
                    onScroll: { deviceDelta in
                        updateOpacity(ScreenshotPinnedInteraction.opacity(
                            current: imageOpacity,
                            deviceScrollDelta: deviceDelta
                        ))
                    },
                    onResize: { corner, start, current, isComplete in
                        if resizeStartScale == nil { resizeStartScale = scale }
                        let translation = CGSize(
                            width: current.x - start.x,
                            height: current.y - start.y
                        )
                        let nextScale = ScreenshotPinnedInteraction.resizeScale(
                            baseScale: resizeStartScale ?? scale,
                            corner: corner,
                            translation: translation,
                            imageSize: image.size,
                            range: scaleRange
                        )
                        scale = nextScale
                        onResize(corner, nextScale, isComplete)
                        if isComplete { resizeStartScale = nil }
                    },
                    onPointerFocusChange: { isInside in
                        focusState.isPointerInside = isInside
                    },
                    onPointerClick: {
                        focusState.isSelected = true
                        focusState.isPointerInside = true
                    }
                )
            }
            .frame(width: imageSize.width, height: imageSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .stroke(borderColor, lineWidth: borderWidth)
                    .shadow(color: glowColor, radius: glowRadius)
                    .allowsHitTesting(false)
            }

            if toolbarVisible {
                pinnedToolbar
                    .frame(
                        width: ScreenshotPinnedLayout.contentWidth,
                        height: ScreenshotPinnedLayout.toolbarHeight
                    )
            }
        }
        .frame(
            width: windowWidth,
            height: imageSize.height + ScreenshotPinnedLayout.footerHeight(toolbarVisible: toolbarVisible)
        )
    }

    private var pinnedToolbar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: ScreenshotPinnedLayout.spacing) {
                pinnedDragHandle

                pinnedButton("minus.magnifyingglass", title: AppLocalization.text("缩小")) {
                    updateScale(scale - 0.1)
                }

                Text("\(Int((scale * 100).rounded()))%")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .frame(width: ScreenshotPinnedLayout.scaleLabelWidth)

                pinnedButton("plus.magnifyingglass", title: AppLocalization.text("放大")) {
                    updateScale(scale + 0.1)
                }

                HStack(spacing: 3) {
                    Image(systemName: "circle.lefthalf.filled")
                    Text(AppLocalization.text("透明度"))
                        .fitsSingleLine()
                    Slider(
                        value: Binding(
                            get: { imageOpacity },
                            set: { updateOpacity($0) }
                        ),
                        in: ScreenshotPinnedInteraction.opacityRange
                    )
                    .frame(width: 54)
                }
                .font(.system(size: 9, weight: .medium))
                .frame(width: ScreenshotPinnedLayout.opacityControlWidth)

                pinnedButton("xmark", title: AppLocalization.text("关闭"), action: onClose)
            }
            .padding(.horizontal, ScreenshotPinnedLayout.horizontalPadding)
            .frame(height: ScreenshotPinnedLayout.toolbarHeight)
            .fixedSize(horizontal: true, vertical: false)
        }
        .background(.ultraThinMaterial, in: RoundedRectangle(
            cornerRadius: ScreenshotPinnedLayout.toolbarCornerRadius,
            style: .continuous
        ))
        .overlay {
            RoundedRectangle(
                cornerRadius: ScreenshotPinnedLayout.toolbarCornerRadius,
                style: .continuous
            )
            .stroke(.white.opacity(ScreenshotPinnedLayout.toolbarBorderOpacity), lineWidth: 1)
            .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
    }

    private var pinnedDragHandle: some View {
        ZStack {
            ScreenshotToolbarDragDots()
                .allowsHitTesting(false)

            ScreenshotPointerInteractionView(
                onDrag: { start, current, isComplete in
                    onMove(
                        CGSize(
                            width: current.x - start.x,
                            height: current.y - start.y
                        ),
                        isComplete
                    )
                },
                usesScreenCoordinatesForDrag: true
            )
        }
        .frame(
            width: ScreenshotPinnedLayout.dragHandleWidth,
            height: ScreenshotPinnedLayout.controlHeight
        )
        .help(AppLocalization.text("拖动钉图位置"))
    }

    private func pinnedButton(
        _ symbol: String,
        title: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 9, weight: .medium))
                .frame(
                    width: ScreenshotPinnedLayout.buttonWidth,
                    height: ScreenshotPinnedLayout.controlHeight
                )
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(title)
    }

    private func updateScale(_ proposedScale: CGFloat) {
        let nextScale = min(max(proposedScale, scaleRange.lowerBound), scaleRange.upperBound)
        guard nextScale != scale else { return }
        scale = nextScale
        onScaleChange(nextScale)
    }

    private func updateOpacity(_ proposedOpacity: CGFloat) {
        let nextOpacity = min(
            max(proposedOpacity, ScreenshotPinnedInteraction.opacityRange.lowerBound),
            ScreenshotPinnedInteraction.opacityRange.upperBound
        )
        guard nextOpacity != imageOpacity else { return }
        imageOpacity = nextOpacity
        onOpacityChange(nextOpacity)
    }
}

@MainActor
private final class ScreenshotInteractiveHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

enum ScreenshotLongCaptureRangeGeometry {
    static func windowFrame(selection: CGRect, screenFrame: CGRect) -> CGRect {
        let normalized = selection.standardized
        return CGRect(
            x: screenFrame.minX + normalized.minX,
            y: screenFrame.maxY - normalized.maxY,
            width: normalized.width,
            height: normalized.height
        )
    }

    static func outsideRects(selection: CGRect, screenSize: CGSize) -> [CGRect] {
        let bounds = CGRect(origin: .zero, size: screenSize)
        let selected = selection.standardized.intersection(bounds)
        return [
            CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width, height: selected.minY),
            CGRect(x: bounds.minX, y: selected.maxY, width: bounds.width, height: bounds.maxY - selected.maxY),
            CGRect(x: bounds.minX, y: selected.minY, width: selected.minX, height: selected.height),
            CGRect(x: selected.maxX, y: selected.minY, width: bounds.maxX - selected.maxX, height: selected.height),
        ]
    }
}

enum ScreenshotWindowGeometry {
    static func localContentRect(for frame: CGRect, on screenFrame: CGRect) -> CGRect {
        frame.offsetBy(dx: -screenFrame.minX, dy: -screenFrame.minY)
    }
}

enum ScreenshotLongCapturePreviewGeometry {
    private static let gap: CGFloat = 12
    private static let minimumWidth: CGFloat = 120
    private static let maximumWidth: CGFloat = 220
    private static let minimumHeight: CGFloat = 96

    static func frame(
        selectionFrame: CGRect,
        availableFrame: CGRect,
        imageSize: CGSize
    ) -> CGRect {
        let available = availableFrame.standardized
        guard available.width > 0, available.height > 0,
              imageSize.width > 0, imageSize.height > 0
        else { return .zero }

        let selection = selectionFrame.standardized
        let leftSpace = max(0, selection.minX - available.minX - gap)
        let rightSpace = max(0, available.maxX - selection.maxX - gap)
        let placeOnRight = rightSpace >= leftSpace
        let sideSpace = max(leftSpace, rightSpace)
        let desiredWidth = min(maximumWidth, max(minimumWidth, available.width * 0.18))
        let fitsOutside = sideSpace >= minimumWidth
        let width = min(desiredWidth, fitsOutside ? sideSpace : available.width)
        let height = min(
            available.height,
            max(minimumHeight, width * imageSize.height / imageSize.width)
        )
        let x: CGFloat
        if fitsOutside {
            x = placeOnRight ? selection.maxX + gap : selection.minX - gap - width
        } else {
            x = placeOnRight ? available.maxX - width : available.minX
        }
        let y = min(
            max(selection.midY - height / 2, available.minY),
            available.maxY - height
        )
        return CGRect(x: x, y: y, width: width, height: height)
    }
}

private struct ScreenshotLongCaptureRangeView: View {
    let selection: CGRect

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(
                    Array(ScreenshotLongCaptureRangeGeometry.outsideRects(
                        selection: selection,
                        screenSize: proxy.size
                    ).enumerated()),
                    id: \.offset
                ) { _, rect in
                    Color.black.opacity(0.42)
                        .frame(width: rect.width, height: rect.height)
                        .position(rect.center)
                }

                BorderBeamOverlay(
                    shape: Rectangle(),
                    palette: .zislaBlue,
                    lineWidth: 3,
                    arcFraction: 0.26,
                    duration: 2.2,
                    showsBaseStroke: true,
                    baseStrokeOpacity: 0.55
                )
                .frame(width: selection.width, height: selection.height)
                .position(selection.center)
                .shadow(color: .black.opacity(0.7), radius: 2)
            }
        }
        .allowsHitTesting(false)
        .ignoresSafeArea()
    }
}

struct ScreenshotLongCapturePreviewView: View {
    @ObservedObject var model: ScreenshotEditorModel

    var body: some View {
        VStack(spacing: 6) {
            ScreenshotBackingImage(image: model.displayImage, preservesHDR: model.hdrEnabled)
                .aspectRatio(model.displayImage.size.width / model.displayImage.size.height, contentMode: .fit)
                .accessibilityHidden(true)
            if let message = model.statusMessage {
                Text(message)
                    .font(.system(size: 11))
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(6)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6)
                .stroke(Color.white.opacity(0.35), lineWidth: 1)
        }
    }
}

@MainActor
private final class ScreenshotLongCaptureRangeWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

@MainActor
final class ScreenshotEditorWindow: NSWindow {
    static let fixedShortcuts: [(title: String, symbol: String, displayName: String)] = [
        ("复制", "doc.on.doc", "Enter"),
        ("保存", "square.and.arrow.down", "⌘S"),
        ("撤销", "arrow.uturn.backward", "⌘Z"),
        ("重做", "arrow.uturn.forward", "⌘⇧Z"),
    ]
    var onConfirm: (() -> Void)?
    var onCommitText: (() -> Void)?
    var onCancelEditing: (() -> Void)?
    var onUndo: (() -> Void)?
    var onRedo: (() -> Void)?
    var onDelete: (() -> Bool)?
    var onSave: (() -> Void)?
    /// Returns false while editing so ⌘C stays with the inline text editor; only the pinned image copies here.
    var onCopyImage: (() -> Bool)?
    var onToolHotkey: ((UInt32, UInt32) -> Bool)?
    var onEditorHotkey: ((NSEvent) -> Bool)?

    static func reservedAction(for hotkey: VoiceInputHotkeyPreset) -> String? {
        switch (hotkey.keyCode, hotkey.carbonModifiers) {
        case (UInt32(kVK_Return), 0), (UInt32(kVK_ANSI_KeypadEnter), 0),
             (UInt32(kVK_ANSI_C), 0x0100): "复制"
        case (UInt32(kVK_Escape), 0): "关闭"
        case (UInt32(kVK_Delete), 0), (UInt32(kVK_ForwardDelete), 0): "删除"
        case (UInt32(kVK_ANSI_Z), 0x0100): "撤销"
        case (UInt32(kVK_ANSI_Z), 0x0300): "重做"
        case (UInt32(kVK_ANSI_S), 0x0100): "保存"
        default: nil
        }
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }

    override func performClose(_ sender: Any?) {
        close()
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if handleImageShortcut(event) { return true }
        // sendAction(_:to:from:) raises NSInvalidArgumentException when the explicit target lacks the selector,
        // which happens whenever no text editor holds focus.
        if let action = Self.editingAction(for: event),
           let firstResponder,
           firstResponder.responds(to: action),
           NSApp.sendAction(action, to: firstResponder, from: self) {
            return true
        }
        return handleEditingKey(event) || handleToolHotkey(event) || super.performKeyEquivalent(with: event)
    }

    override func keyDown(with event: NSEvent) {
        if handleImageShortcut(event) { return }
        if handleEditingKey(event) { return }
        if handleToolHotkey(event) { return }
        super.keyDown(with: event)
    }

    override func sendEvent(_ event: NSEvent) {
        // NSTextView consumes Return before it can reach the window's keyDown handler.
        if event.type == .keyDown,
           event.keyCode == UInt16(kVK_Return) || event.keyCode == UInt16(kVK_ANSI_KeypadEnter),
           firstResponder is NSTextView,
           handleEditingKey(event) { return }
        super.sendEvent(event)
    }

    override func flagsChanged(with event: NSEvent) {
        let pressedModifiers = GlobalHotkeyManager.modifierSides(
            from: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
        )
        if pressedModifiers.count == 1,
           pressedModifiers.first?.keyCode == UInt32(event.keyCode),
           handleToolHotkey(event) { return }
        super.flagsChanged(with: event)
    }

    override func cancelOperation(_ sender: Any?) {
        onCancelEditing?()
    }

    private static func editingAction(for event: NSEvent) -> Selector? {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        let key = event.charactersIgnoringModifiers?.lowercased()

        return switch (key, modifiers) {
        case ("a", .command): #selector(NSResponder.selectAll(_:))
        case ("c", .command): #selector(NSText.copy(_:))
        case ("v", .command): #selector(NSText.paste(_:))
        case ("x", .command): #selector(NSText.cut(_:))
        default: nil
        }
    }

    private func handleImageShortcut(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        guard modifiers == [.command] else { return false }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "s":
            guard let onSave else { return false }
            onSave()
            return true
        case "c":
            return onCopyImage?() ?? false
        default:
            return false
        }
    }

    private func handleEditingKey(_ event: NSEvent) -> Bool {
        let modifiers = event.modifierFlags
            .intersection(.deviceIndependentFlagsMask)
            .subtracting([.capsLock, .numericPad, .function])
        if event.keyCode == UInt16(kVK_ANSI_Z) {
            if modifiers == [.command] {
                onUndo?()
                return true
            }
            if modifiers == [.command, .shift] {
                onRedo?()
                return true
            }
        }
        guard modifiers.isEmpty else { return false }
        switch event.keyCode {
        case UInt16(kVK_Return), UInt16(kVK_ANSI_KeypadEnter):
            if let text = firstResponder as? NSTextView {
                guard !text.hasMarkedText(), !text.isFieldEditor else { return false }
                onCommitText?()
                makeFirstResponder(nil)
                return true
            }
            onConfirm?()
            return true
        case UInt16(kVK_Escape):
            onCancelEditing?()
            return true
        case UInt16(kVK_Delete), UInt16(kVK_ForwardDelete):
            return onDelete?() ?? false
        default:
            return false
        }
    }

    private func handleToolHotkey(_ event: NSEvent) -> Bool {
        if firstResponder is NSTextView,
           GlobalHotkeyManager.carbonModifiers(from: event.modifierFlags) == 0 { return false }
        if let onEditorHotkey { return onEditorHotkey(event) }
        return onToolHotkey?(
            UInt32(event.keyCode),
            GlobalHotkeyManager.carbonModifiers(from: event.modifierFlags)
        ) ?? false
    }
}

enum ScreenshotHotkeyContext {
    static func isScreenshotSessionActive(selecting: Bool, editorPinnedStates: [Bool]) -> Bool {
        selecting || editorPinnedStates.contains(false)
    }

    static func shouldSuspend(selecting: Bool, editors: [(pinned: Bool, key: Bool)]) -> Bool {
        selecting || editors.contains { !$0.pinned || $0.key }
    }

    @MainActor
    static func update(
        selecting: Bool,
        editors: [ScreenshotEditorWindowController],
        globalManagers: [GlobalHotkeyManager]
    ) {
        let captureSuspended = isScreenshotSessionActive(
            selecting: selecting,
            editorPinnedStates: editors.map(\.isPinnedPresentation)
        )
        for manager in globalManagers {
            manager.setSuspended(captureSuspended, reason: "screenshotEditor")
        }
        let suspended = shouldSuspend(
            selecting: selecting,
            editors: editors.map { ($0.isPinnedPresentation, $0.window?.isKeyWindow == true) }
        )
        for manager in editors.map(\.pinnedEscapeHotkeyManager) {
            manager.setSuspended(suspended, reason: "screenshotEditor")
        }
    }
}

@MainActor
final class ScreenshotEditorWindowController: NSWindowController, NSWindowDelegate {
    /// Presents the PNG save panel; `nil` in the status callback means the panel closed without writing a file.
    typealias PresentSavePanel = @MainActor (Data, @escaping @MainActor (String?) -> Void) -> Void
    typealias CaptureScreen = @MainActor (NSScreen, Bool) async throws -> (image: NSImage, cgImage: CGImage, hdrCGImage: CGImage?)

    private let model: ScreenshotEditorModel
    private let annotationSelectionState: ScreenshotAnnotationSelectionState
    private let shortcutSettings: FeatureSettingsStore
    /// SF Symbols such as `textformat` render a localized glyph, so this window needs the
    /// interface locale even when every string already goes through AppLocalization.
    private let languageStore = AppLanguageStore()
    private var onCloseHandler: (() -> Void)?
    private var currentScreen: NSScreen?
    private var currentDisplayID: CGDirectDisplayID?
    private let screenImage: NSImage
    private let screenCGImage: CGImage
    private let hdrScreenCGImage: CGImage?
    private var captureRect: CGRect
    private let capturedApplication: NSRunningApplication?
    private let sourceSnapshot: ScreenshotSourceSnapshot
    private let initialCaptureRect: CGRect
    private let capturedScreenFrame: CGRect?
    private let capturedDisplayIdentifier: UInt32?
    private let isEditingStashedScreenshot: Bool
    private let onStash: (Data, ShelfScreenshotMetadata, Data?) throws -> Void
    private let writeImageToPasteboard: (Data) -> Bool
    private let writeColorToPasteboard: (String) -> Bool
    private let onCopyFeedback: () -> Void
    private let presentSavePanel: PresentSavePanel
    private let captureScreen: CaptureScreen
    private let scheduleLongCaptureWork: @MainActor (TimeInterval, DispatchWorkItem) -> Void
    private let hasLongCaptureInputAccess: @MainActor () -> Bool
    private let postLongCaptureEvent: @MainActor (CGEvent, pid_t) -> Bool
    private var isLongCaptureInProgress = false
    private var longCaptureSessionID = 0
    #if DEBUG
        /// Number of frames written by the current session's debug dump. See `dumpLongCaptureFrame`.
        private var longCaptureFrameIndex = 0
    #endif
    private var longCaptureCaptureWorkItem: DispatchWorkItem?
    private var longCaptureRangeWindow: ScreenshotLongCaptureRangeWindow?
    private var longCapturePreviewWindow: ScreenshotLongCaptureRangeWindow?
    private var isLongCaptureCaptureInFlight = false
    private var shouldFinishLongCaptureAfterCurrentFrame = false
    private var isClosed = false
    private var isPinnedImagePresentation = false
    private var pinnedImage: NSImage?
    private var pinnedDragStartFrame: CGRect?
    private var pinnedResizeStartFrame: CGRect?
    let pinnedEscapeHotkeyManager = GlobalHotkeyManager()
    private let pinnedFocusState = ScreenshotPinnedFocusState()
    private(set) var pinnedScale: CGFloat = 1
    private(set) var pinnedOpacity: CGFloat = 1
    let pinnedScaleRange: ClosedRange<CGFloat> = 0.2...3
    let pinnedToolbarVisible: Bool
    var onHotkeyContextChanged: (() -> Void)?

    var isPinnedPresentation: Bool {
        isPinnedImagePresentation && model.isPinned
    }

    /// After display reconfiguration (wake from sleep, external display changes, or resolution changes), a retained NSScreen becomes stale,
    /// its frame reads as .zero, and every window position derived from it collapses to the lower-left screen origin.
    /// Re-resolve it by displayID before using its geometry and never fall back to .zero.
    private var activeScreen: NSScreen? {
        let liveScreens = NSScreen.screens
        if let currentScreen, liveScreens.contains(where: { $0 === currentScreen }) {
            return currentScreen
        }
        if let currentDisplayID,
           let refreshed = liveScreens.first(where: {
               ScreenshotCaptureService.displayID(for: $0) == currentDisplayID
           }) {
            currentScreen = refreshed
            return refreshed
        }
        let fallback = WindowPlacement.screenUnderMouse() ?? NSScreen.main ?? liveScreens.first
        if let fallback {
            currentScreen = fallback
            currentDisplayID = ScreenshotCaptureService.displayID(for: fallback)
        }
        return fallback
    }

    init(
        image: NSImage,
        screenImage: NSImage,
        screenCGImage: CGImage,
        hdrScreenCGImage: CGImage? = nil,
        screen: NSScreen?,
        captureRect: CGRect,
        capturedApplication: NSRunningApplication?,
        settingsStore: FeatureSettingsStore = AppModel.shared.settingsStore,
        sourceSnapshot: ScreenshotSourceSnapshot? = nil,
        restoredScreenshot: (model: ScreenshotEditorModel, metadata: ShelfScreenshotMetadata)? = nil,
        onStash: @escaping (Data, ShelfScreenshotMetadata, Data?) throws -> Void = { data, metadata, editData in
            try AppModel.shared.stashScreenshot(data, metadata: metadata, editData: editData)
        },
        writeImageToPasteboard: @escaping (Data) -> Bool = {
            ClipboardHistoryPasteboard.write(.image($0))
        },
        writeColorToPasteboard: @escaping (String) -> Bool = { ClipboardHistoryPasteboard.write(.text($0)) },
        onCopyFeedback: @escaping () -> Void = {},
        presentSavePanel: @escaping PresentSavePanel = { data, status in
            ScreenshotImageExport.presentSavePanel(for: data, status: status)
        },
        captureScreen: @escaping CaptureScreen = { screen, includeHDR in
            try await ScreenshotCaptureService.capture(
                screen: screen,
                excludingApplicationWithProcessIdentifier: ProcessInfo.processInfo.processIdentifier,
                includeHDR: includeHDR
            )
        },
        scheduleLongCaptureWork: @escaping @MainActor (TimeInterval, DispatchWorkItem) -> Void = { delay, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        },
        hasLongCaptureInputAccess: @escaping @MainActor () -> Bool = AccessibilityPermission.promptIfNeeded,
        postLongCaptureEvent: @escaping @MainActor (CGEvent, pid_t) -> Bool = {
            ScreenshotLongCaptureAutoScroll.post($0, to: $1)
        },
        onClose: @escaping () -> Void,
        pinnedToolbarVisible: Bool = true
    ) {
        let hdrImage = hdrScreenCGImage.flatMap {
            ScreenshotCaptureService.image(from: $0, cropInScreenPoints: captureRect, screenSize: screenImage.size)
        }
        isEditingStashedScreenshot = restoredScreenshot != nil
        model = restoredScreenshot?.model ?? ScreenshotEditorModel(image: hdrImage ?? image, sdrImage: hdrImage == nil ? nil : image)
        annotationSelectionState = ScreenshotAnnotationSelectionState()
        shortcutSettings = settingsStore
        self.screenImage = screenImage
        self.screenCGImage = screenCGImage
        self.hdrScreenCGImage = hdrScreenCGImage
        currentScreen = screen
        currentDisplayID = screen.flatMap(ScreenshotCaptureService.displayID(for:))
        self.captureRect = captureRect
        self.capturedApplication = capturedApplication
        self.sourceSnapshot = restoredScreenshot?.metadata.source ?? sourceSnapshot ?? ScreenshotSourceSnapshot(
            applicationName: capturedApplication?.localizedName,
            bundleIdentifier: capturedApplication?.bundleIdentifier,
            processIdentifier: capturedApplication?.processIdentifier
        )
        initialCaptureRect = restoredScreenshot?.metadata.initialCaptureRect ?? captureRect
        capturedScreenFrame = restoredScreenshot?.metadata.screenFrame ?? screen?.frame
        capturedDisplayIdentifier = restoredScreenshot?.metadata.displayIdentifier ?? screen.flatMap(ScreenshotCaptureService.displayID(for:))
        self.onStash = onStash
        self.writeImageToPasteboard = writeImageToPasteboard
        self.writeColorToPasteboard = writeColorToPasteboard
        self.onCopyFeedback = onCopyFeedback
        self.presentSavePanel = presentSavePanel
        self.captureScreen = captureScreen
        self.scheduleLongCaptureWork = scheduleLongCaptureWork
        self.hasLongCaptureInputAccess = hasLongCaptureInputAccess
        self.postLongCaptureEvent = postLongCaptureEvent
        self.pinnedToolbarVisible = pinnedToolbarVisible
        onCloseHandler = onClose
        let overlayFrame = screen?.frame ?? CGRect(origin: .zero, size: screenImage.size)
        let window = ScreenshotEditorWindow(
            // The initializer with screen: treats contentRect as local to that screen. The other three call sites use
            // localContentRect, so keep this consistent or external displays with negative origins will be offset.
            contentRect: isEditingStashedScreenshot ? CGRect(x: 0, y: 0, width: 780, height: 540) : ScreenshotWindowGeometry.localContentRect(
                for: overlayFrame,
                on: screen?.frame ?? overlayFrame
            ),
            styleMask: isEditingStashedScreenshot ? [.titled, .closable, .resizable] : [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.isReleasedWhenClosed = false
        if isEditingStashedScreenshot {
            window.title = AppLocalization.text("截图编辑")
            WindowPlacement.center(window)
        } else {
            window.level = .screenSaver
            window.isOpaque = true
            window.backgroundColor = .black
            window.hasShadow = false
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        }
        window.hidesOnDeactivate = false
        super.init(window: window)
        window.onConfirm = { [weak self] in
            guard let self else { return }
            if self.model.pendingTextDraft != nil {
                self.model.commitPendingTextDraft()
                return
            }
            if self.isEditingStashedScreenshot {
                self.stashImage()
            } else {
                self.copyFromEditor()
            }
        }
        window.onCancelEditing = { [weak self] in self?.close() }
        window.onCommitText = { [weak self] in self?.model.commitPendingTextDraft() }
        window.onUndo = { [weak self] in self?.model.undo() }
        window.onRedo = { [weak self] in self?.model.redo() }
        window.onDelete = { [weak self] in self?.deleteSelectedAnnotation() ?? false }
        window.onSave = { [weak self] in self?.saveImage() }
        window.onCopyImage = { [weak self] in self?.copyPinnedImage() ?? false }
        window.onEditorHotkey = { [weak self] event in
            guard let self else { return false }
            return self.performEditorShortcut(
                keyCode: UInt32(event.keyCode),
                modifiers: GlobalHotkeyManager.carbonModifiers(from: event.modifierFlags),
                modifierSides: GlobalHotkeyManager.modifierSides(
                    from: CGEventFlags(rawValue: UInt64(event.modifierFlags.rawValue))
                ),
                isRepeat: event.type == .keyDown && event.isARepeat
            )
        }
        configureOverlayView(in: window)
        window.delegate = self
    }

    convenience init(
        editData: Data,
        metadata: ShelfScreenshotMetadata,
        settingsStore: FeatureSettingsStore,
        onStash: @escaping (Data, ShelfScreenshotMetadata, Data?) throws -> Void,
        writeImageToPasteboard: @escaping (Data) -> Bool = { ClipboardHistoryPasteboard.write(.image($0)) },
        writeColorToPasteboard: @escaping (String) -> Bool = { ClipboardHistoryPasteboard.write(.text($0)) },
        onCopyFeedback: @escaping () -> Void = {},
        onClose: @escaping () -> Void
    ) throws {
        let model = try ScreenshotEditorModel(editData: editData, isLongScreenshot: metadata.isLongScreenshot)
        guard let pixels = model.image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.init(image: model.image, screenImage: model.image, screenCGImage: pixels, screen: nil,
                  captureRect: metadata.captureRect, capturedApplication: nil, settingsStore: settingsStore,
                  restoredScreenshot: (model, metadata), onStash: onStash,
                  writeImageToPasteboard: writeImageToPasteboard, writeColorToPasteboard: writeColorToPasteboard,
                  onCopyFeedback: onCopyFeedback, onClose: onClose)
    }

    func performEditorShortcut(keyCode: UInt32, modifiers: UInt32, modifierSides: Set<VoiceInputModifier>? = nil,
                               isRepeat: Bool = false) -> Bool {
        guard !isClosed else { return false }
        let settings = shortcutSettings.settings
        func matches(_ hotkey: VoiceInputHotkeyPreset) -> Bool {
            guard hotkey.keyCode == keyCode && hotkey.carbonModifiers == modifiers else { return false }
            if hotkey.requiresInputMonitoring, let modifierSides {
                return hotkey.matches(keyCode: keyCode, modifierSides: modifierSides)
            }
            return true
        }
        if settings.screenshotEnabled, isPinnedPresentation,
           matches(settings.screenshotHotkey) || matches(settings.screenshotLongHotkey) {
            return false
        }
        if !isEditingStashedScreenshot, matches(settings.screenshotPinHotkey) {
            model.commitPendingTextDraft()
            togglePinned()
            return true
        }
        if matches(settings.screenshotStashHotkey) {
            stashImage()
            return true
        }
        if !isEditingStashedScreenshot, !isPinnedImagePresentation, matches(settings.screenshotEditorLongHotkey) {
            model.commitPendingTextDraft()
            if isLongCaptureInProgress { finishLongCapture() } else { captureNextScreen() }
            return true
        }
        guard !isPinnedImagePresentation else { return false }
        if settings.screenshotToolHotkeys[ScreenshotHotkeyDefaults.smartRegionID].map(matches) == true {
            guard !annotationSelectionState.isInlineTextEditing else { return false }
            return model.toggleSmartRegion(isRepeat: isRepeat)
        }
        guard let tool = ScreenshotTool.allCases.first(where: {
            settings.screenshotToolHotkeys[$0.rawValue].map(matches) ?? false
        })
        else { return false }
        model.commitPendingTextDraft()
        model.commitPendingAnnotationDraft()
        if model.tool != tool {
            annotationSelectionState.deselect()
        }
        model.tool = tool
        return true
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func present() {
        isClosed = false
        if !isEditingStashedScreenshot, let screen = activeScreen {
            window?.setFrame(screen.frame, display: true)
        }
        showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        isClosed = true
        model.cancelRecognition()
        model.cancelExtraction()
        invalidateLongCaptureSession()
        window?.ignoresMouseEvents = false
        pinnedEscapeHotkeyManager.unregister()
        pinnedFocusState.isSelected = false
        pinnedFocusState.isPointerInside = false
        pinnedFocusState.windowIsKey = false
        // AppKit can still composite the overlay while a tool popover finishes closing.
        // Retire its black backdrop before releasing the hosting view.
        window?.orderOut(nil)
        window?.isOpaque = false
        window?.backgroundColor = .clear
        window?.contentView = nil
        onCloseHandler?()
        onCloseHandler = nil
    }

    func windowDidBecomeKey(_ notification: Notification) {
        guard let notificationWindow = notification.object as? NSWindow,
              notificationWindow === window else { return }
        pinnedFocusState.windowIsKey = true
        onHotkeyContextChanged?()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard let notificationWindow = notification.object as? NSWindow,
              notificationWindow === window else { return }
        pinnedFocusState.windowIsKey = false
        onHotkeyContextChanged?()
    }

    func setPinned(_ pinned: Bool) {
        guard !model.isRedacting else { return }
        model.commitPendingTextDraft()
        if pinned {
            guard let window, !isPinnedImagePresentation else { return }
            guard let pinnedImage = try? model.renderedImage(requireCompleteRendering: true) else {
                model.isPinned = false
                model.statusMessage = AppLocalization.text("图片生成失败")
                onHotkeyContextChanged?()
                return
            }
            if model.isLongCapturePreviewing {
                invalidateLongCaptureSession(preservingLongCaptureResult: true)
            }
            model.isPinned = true
            switchToPinnedImagePresentation(pinnedImage, in: window)
        } else if isPinnedImagePresentation {
            close()
        } else {
            model.isPinned = false
            window?.level = WindowPlacement.modalWindowLevel
        }
        onHotkeyContextChanged?()
    }

    func togglePinned() {
        setPinned(!model.isPinned)
    }

    private func configureOverlayView(in window: NSWindow) {
        let overlayConfiguration: ScreenshotEditorOverlayConfiguration? = isEditingStashedScreenshot ? nil : ScreenshotEditorOverlayConfiguration(
            backgroundImage: hdrScreenCGImage.map { NSImage(cgImage: $0, size: screenImage.size) } ?? screenImage,
            initialSelection: captureRect,
            cropImage: { [weak self] rect in self?.updateCaptureRect(rect) },
            cropSDRImage: { [weak self] rect in
                guard let self else { return nil }
                return ScreenshotCaptureService.image(from: screenCGImage, cropInScreenPoints: rect,
                                                      screenSize: screenImage.size)
            }
        )
        window.contentView = ScreenshotInteractiveHostingView(
            rootView: AppLanguageEnvironment(
                languageStore: languageStore,
                content: ScreenshotEditorView(
                    model: model,
                    selectionState: annotationSelectionState,
                    settingsStore: shortcutSettings,
                    overlayConfiguration: overlayConfiguration,
                    mode: isEditingStashedScreenshot ? .stashedScreenshot : .screenshot,
                    onClose: { [weak self] in self?.close() },
                    onCopy: { [weak self] in self?.copyFromEditor() },
                    onSampledColor: { [weak self] in self?.copySampledColor($0) },
                    onStash: { [weak self] in self?.stashImage() },
                    onSave: { [weak self] in self?.saveImage() },
                    onPinToggle: { [weak self] pinned in self?.setPinned(pinned) },
                    onLongCapture: { [weak self] in self?.captureNextScreen() },
                    onLongCaptureFinish: { [weak self] in self?.finishLongCapture() }
                )
            )
        )
    }

    private func configureLongCaptureToolbar(in window: NSWindow) {
        window.contentView = ScreenshotInteractiveHostingView(
            rootView: AppLanguageEnvironment(
                languageStore: languageStore,
                content: ScreenshotEditorView(
                    model: model,
                    selectionState: annotationSelectionState,
                    settingsStore: shortcutSettings,
                    toolbarOnly: true,
                    onClose: { [weak self] in self?.close() },
                    onCopy: { [weak self] in self?.copyFromEditor() },
                    onStash: { [weak self] in self?.stashImage() },
                    onSave: { [weak self] in self?.saveImage() },
                    onPinToggle: { [weak self] pinned in self?.setPinned(pinned) },
                    onLongCapture: { [weak self] in self?.captureNextScreen() },
                    onLongCaptureFinish: { [weak self] in self?.finishLongCapture() }
                )
            )
        )
    }

    private func switchToPinnedImagePresentation(_ pinnedImage: NSImage, in window: NSWindow) {
        guard !isPinnedImagePresentation else { return }
        isPinnedImagePresentation = true
        pinnedFocusState.isSelected = false
        pinnedFocusState.isPointerInside = false
        pinnedFocusState.windowIsKey = window.isKeyWindow
        self.pinnedImage = pinnedImage
        pinnedScale = initialPinnedScale(for: pinnedImage.size)
        pinnedOpacity = 1
        let pinnedSize = pinnedWindowSize(for: pinnedImage.size, scale: pinnedScale)
        let pinnedFrame = pinnedWindowFrame(size: pinnedSize)

        window.styleMask = [.borderless]
        window.level = .screenSaver
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.ignoresMouseEvents = false
        window.isMovableByWindowBackground = true
        window.contentView = ScreenshotInteractiveHostingView(
            rootView: ScreenshotPinnedImageView(
                image: pinnedImage,
                initialScale: pinnedScale,
                scaleRange: pinnedScaleRange,
                initialOpacity: pinnedOpacity,
                onScaleChange: { [weak self] in self?.setPinnedScale($0) },
                onOpacityChange: { [weak self] in self?.setPinnedOpacity($0) },
                onMove: { [weak self] translation, isComplete in
                    self?.movePinnedWindow(by: translation, isComplete: isComplete)
                },
                onClose: { [weak self] in self?.close() },
                toolbarVisible: pinnedToolbarVisible,
                focusState: pinnedFocusState,
                onResize: { [weak self] corner, scale, isComplete in
                    self?.resizePinnedWindow(corner: corner, scale: scale, isComplete: isComplete)
                }
            )
        )
        window.setFrame(pinnedFrame, display: true)
        registerPinnedEscapeHotkey()
        capturedApplication?.activate()
    }

    private func registerPinnedEscapeHotkey() {
        guard let window, window.isVisible else { return }
        pinnedEscapeHotkeyManager.register(
            keyCode: UInt32(kVK_Escape),
            modifiers: 0,
            action: { [weak self] in
                Task { @MainActor [weak self] in self?.close() }
            }
        )
    }

    private func initialPinnedScale(for imageSize: CGSize) -> CGFloat {
        guard let screen = activeScreen else { return 1 }
        let visibleSize = screen.visibleFrame.size
        return min(max(min(
            1,
            visibleSize.width / max(imageSize.width, 1),
            max(0, visibleSize.height - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible))
                / max(imageSize.height, 1)
        ), pinnedScaleRange.lowerBound), pinnedScaleRange.upperBound)
    }

    private func pinnedWindowSize(for imageSize: CGSize, scale: CGFloat) -> CGSize {
        CGSize(
            width: ScreenshotPinnedLayout.windowWidth(
                forImageWidth: imageSize.width * scale,
                toolbarVisible: pinnedToolbarVisible
            ),
            height: imageSize.height * scale + ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)
        )
    }

    private func pinnedWindowFrame(size: CGSize) -> CGRect {
        guard let screen = activeScreen else {
            // Keep the current window position when no screen is available; falling back to .zero would place it at the main screen's lower-left corner.
            return CGRect(origin: window?.frame.origin ?? .zero, size: size)
        }
        let selectionFrame = CGRect(
            x: screen.frame.minX + captureRect.minX,
            y: screen.frame.maxY - captureRect.maxY,
            width: captureRect.width,
            height: captureRect.height
        )
        let proposed = CGRect(
            x: selectionFrame.midX - size.width / 2,
            y: selectionFrame.midY
                - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)
                - (size.height - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)) / 2,
            width: size.width,
            height: size.height
        )
        return proposed
    }

    func setPinnedScale(_ scale: CGFloat) {
        guard let window, let pinnedImage else { return }
        let nextScale = min(max(scale, pinnedScaleRange.lowerBound), pinnedScaleRange.upperBound)
        guard nextScale != pinnedScale else { return }
        pinnedScale = nextScale
        let size = pinnedWindowSize(for: pinnedImage.size, scale: nextScale)
        let currentFrame = window.frame
        let currentImageCenterY = currentFrame.minY
            + ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)
            + (currentFrame.height - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)) / 2
        let proposed = CGRect(
            x: currentFrame.midX - size.width / 2,
            y: currentImageCenterY
                - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)
                - (size.height - ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)) / 2,
            width: size.width,
            height: size.height
        )
        window.setFrame(proposed, display: false, animate: false)
    }

    private func resizePinnedWindow(
        corner: ScreenshotPinnedResizeCorner,
        scale: CGFloat,
        isComplete: Bool
    ) {
        guard let window, let pinnedImage else { return }
        let startFrame = pinnedResizeStartFrame ?? window.frame
        if pinnedResizeStartFrame == nil { pinnedResizeStartFrame = startFrame }
        pinnedScale = min(max(scale, pinnedScaleRange.lowerBound), pinnedScaleRange.upperBound)
        let footer = ScreenshotPinnedLayout.footerHeight(toolbarVisible: pinnedToolbarVisible)
        let size = pinnedWindowSize(for: pinnedImage.size, scale: pinnedScale)
        let anchor: CGPoint
        let proposed: CGRect
        switch corner {
        case .topLeft:
            anchor = CGPoint(x: startFrame.maxX, y: startFrame.minY + footer)
            proposed = CGRect(x: anchor.x - size.width, y: anchor.y - footer, width: size.width, height: size.height)
        case .topRight:
            anchor = CGPoint(x: startFrame.minX, y: startFrame.minY + footer)
            proposed = CGRect(x: anchor.x, y: anchor.y - footer, width: size.width, height: size.height)
        case .bottomRight:
            anchor = CGPoint(x: startFrame.minX, y: startFrame.maxY)
            proposed = CGRect(x: anchor.x, y: anchor.y - size.height, width: size.width, height: size.height)
        case .bottomLeft:
            anchor = CGPoint(x: startFrame.maxX, y: startFrame.maxY)
            proposed = CGRect(x: anchor.x - size.width, y: anchor.y - size.height, width: size.width, height: size.height)
        }
        window.setFrame(proposed, display: false, animate: false)
        if isComplete { pinnedResizeStartFrame = nil }
    }

    func setPinnedOpacity(_ opacity: CGFloat) {
        pinnedOpacity = min(
            max(opacity, ScreenshotPinnedInteraction.opacityRange.lowerBound),
            ScreenshotPinnedInteraction.opacityRange.upperBound
        )
    }

    func movePinnedWindow(by translation: CGSize, isComplete: Bool) {
        guard let window else { return }
        let startFrame = pinnedDragStartFrame ?? window.frame
        if pinnedDragStartFrame == nil { pinnedDragStartFrame = startFrame }
        let proposedOrigin = CGPoint(
            x: startFrame.minX + translation.width,
            y: startFrame.minY - translation.height
        )
        window.setFrameOrigin(proposedOrigin)
        if isComplete { pinnedDragStartFrame = nil }
    }

    private func updateCaptureRect(_ rect: CGRect) -> NSImage? {
        let screenSize = activeScreen?.frame.size ?? screenImage.size
        let bounds = CGRect(origin: .zero, size: screenSize)
        let normalized = rect.standardized.intersection(bounds)
        guard let image = ScreenshotCaptureService.image(
            from: hdrScreenCGImage ?? screenCGImage,
            cropInScreenPoints: normalized,
            screenSize: screenSize
        ) else { return nil }
        captureRect = normalized
        return image
    }

    /// Shared by the toolbar's save button and ⌘S in both the editor and the pinned image.
    private func saveImage() {
        guard !model.isRedacting else { return }
        if isEditingStashedScreenshot {
            stashImage()
            return
        }
        model.longCaptureAutoScroll.stop()
        model.commitPendingTextDraft()
        guard let data = model.pngData(requireCompleteRendering: true) else {
            model.statusMessage = AppLocalization.text("图片生成失败")
            return
        }
        // The pinned image keeps a global Escape hotkey, which would close it instead of dismissing the panel.
        let suspendsPinnedEscapeHotkey = isPinnedImagePresentation
        if suspendsPinnedEscapeHotkey {
            pinnedEscapeHotkeyManager.unregister()
        }
        presentSavePanel(data) { [weak self] message in
            guard let self else { return }
            if suspendsPinnedEscapeHotkey {
                registerPinnedEscapeHotkey()
            }
            if let message {
                model.statusMessage = message
            }
        }
    }

    /// ⌘C copies the pinned image and keeps it on screen, unlike the editor's Enter shortcut.
    private func copyPinnedImage() -> Bool {
        guard isPinnedPresentation else { return false }
        _ = copyImage()
        return true
    }

    @discardableResult
    func stashImage() -> Bool {
        guard !isClosed, !model.isRedacting else { return false }
        if isEditingStashedScreenshot, model.isExtracting || model.isRecognizing { return false }
        model.commitPendingTextDraft()
        guard let data = model.pngData(requireCompleteRendering: true) else {
            model.statusMessage = AppLocalization.text("图片生成失败")
            return false
        }
        do {
            let dimensions = try FileShelfStore.screenshotDimensions(data)
            let metadata = ShelfScreenshotMetadata(source: sourceSnapshot,
                                                   isLongScreenshot: model.hasLongCaptureResult || model.isLongCapturePreviewing,
                                                   initialCaptureRect: initialCaptureRect, captureRect: captureRect,
                                                   screenFrame: capturedScreenFrame, displayIdentifier: capturedDisplayIdentifier,
                                                   pixelWidth: dimensions.width, pixelHeight: dimensions.height,
                                                   beautifierStyle: model.beautifierStyle.isEnabled ? model.beautifierStyle : nil)
            let keepsEditData = isEditingStashedScreenshot || shortcutSettings.settings.screenshotEditableStashEnabled
            let editData = keepsEditData ? try model.editableStashData() : nil
            try onStash(data, metadata, editData)
            if isEditingStashedScreenshot {
                model.statusMessage = AppLocalization.text("已保存到 %@", AppLocalization.text("中转站"))
            } else {
                close()
            }
            return true
        } catch {
            model.statusMessage = error.localizedDescription
            return false
        }
    }

    private func copyFromEditor() {
        guard !model.isRedacting else { return }
        if isEditingStashedScreenshot {
            guard !model.isExtracting, !model.isRecognizing else { return }
            if copyImage() { reportCopySuccess() }
        } else {
            invalidateLongCaptureSession()
            if copyImage() { close() }
        }
    }

    private func copySampledColor(_ color: NSColor) {
        guard !isClosed else { return }
        guard writeColorToPasteboard(ScreenshotRGBA(color).hex) else {
            model.statusMessage = AppLocalization.text("粘贴板写入失败")
            return
        }
        reportCopySuccess()
    }

    private func reportCopySuccess() {
        model.statusMessage = nil
        onCopyFeedback()
    }

    private func copyImage() -> Bool {
        guard let data = model.pngData(requireCompleteRendering: true) else {
            model.statusMessage = AppLocalization.text("图片生成失败")
            return false
        }
        guard writeImageToPasteboard(data) else {
            model.statusMessage = AppLocalization.text("粘贴板写入失败")
            return false
        }
        return true
    }

    private func deleteSelectedAnnotation() -> Bool {
        annotationSelectionState.deleteSelectedAnnotation(from: model)
    }

    private func invalidateLongCaptureSession(preservingLongCaptureResult: Bool = false) {
        longCaptureSessionID += 1
        isLongCaptureInProgress = false
        longCaptureCaptureWorkItem?.cancel()
        longCaptureCaptureWorkItem = nil
        isLongCaptureCaptureInFlight = false
        shouldFinishLongCaptureAfterCurrentFrame = false
        dismissLongCaptureOverlays()
        if preservingLongCaptureResult {
            model.completeLongCapturePreview()
        } else {
            model.endLongCapturePreview()
        }
        window?.ignoresMouseEvents = false
    }

    func finishLongCapture() {
        guard !isClosed else { return }
        guard model.isLongCapturePreviewing || isLongCaptureInProgress else { return }
        guard let screen = activeScreen else {
            completeLongCapture()
            return
        }
        model.longCaptureAutoScroll.stop()
        longCaptureCaptureWorkItem?.cancel()
        longCaptureCaptureWorkItem = nil
        shouldFinishLongCaptureAfterCurrentFrame = true
        if !isLongCaptureCaptureInFlight {
            scheduleLongCapture(
                screen: screen, sessionID: longCaptureSessionID,
                after: ScreenshotLongCaptureAutoScroll.settleDelay
            )
        }
    }

    private func completeLongCapture() {
        invalidateLongCaptureSession(preservingLongCaptureResult: true)
        model.statusMessage = AppLocalization.text("长截图已完成")
        restoreEditorPresentation()
    }

    func captureNextScreen() {
        guard !isClosed else { return }
        guard let screen = activeScreen else {
            model.statusMessage = AppLocalization.text("找不到显示器")
            return
        }
        if isLongCaptureInProgress {
            toggleLongCaptureAutoScroll(on: screen)
            return
        }
        let isContinuing = model.isLongCapturePreviewing
        if !isContinuing {
            model.beginLongCapturePreview()
            #if DEBUG
                Self.resetLongCaptureDump()
                longCaptureFrameIndex = 0
            #endif
        }
        isLongCaptureInProgress = true
        longCaptureSessionID += 1
        let sessionID = longCaptureSessionID
        model.statusMessage = AppLocalization.text("请滚动页面，停止后自动拼接")
        let showOverlays = DispatchWorkItem { [weak self] in
            guard let self,
                  !self.isClosed,
                  self.longCaptureSessionID == sessionID
            else { return }
            self.capturedApplication?.activate()
            self.showLongCaptureRangeOverlay(on: screen)
            self.scheduleLongCapture(screen: screen, sessionID: sessionID, after: 0.35)
        }
        scheduleLongCaptureWork(0.35, showOverlays)
    }

    private func toggleLongCaptureAutoScroll(on screen: NSScreen) {
        guard !shouldFinishLongCaptureAfterCurrentFrame else { return }
        if model.longCaptureAutoScroll.isRunning {
            model.longCaptureAutoScroll.stop()
            model.statusMessage = AppLocalization.text("自动滚动已暂停，可手动滚动或点击“完成”")
            return
        }
        guard hasLongCaptureInputAccess() else {
            model.statusMessage = AppLocalization.text("自动滚动需要在系统设置中允许辅助功能")
            return
        }
        model.longCaptureAutoScroll.start()
        capturedApplication?.activate()
        model.statusMessage = AppLocalization.text("正在自动滚动并拼接")
        if !isLongCaptureCaptureInFlight {
            scheduleLongCapture(
                screen: screen, sessionID: longCaptureSessionID,
                after: ScreenshotLongCaptureAutoScroll.settleDelay
            )
        }
    }

    private func scrollLongCapturePage(on screen: NSScreen) -> Bool {
        guard let application = capturedApplication, !application.isTerminated,
              let displayID = ScreenshotCaptureService.displayID(for: screen),
              let event = ScreenshotLongCaptureAutoScroll.event(
                  selection: captureRect,
                  displayBounds: CGDisplayBounds(displayID),
                  direction: model.longCaptureDirection,
                  placement: model.autoScrollPlacement
              ), postLongCaptureEvent(event, application.processIdentifier)
        else {
            model.longCaptureAutoScroll.scrollFailed()
            model.statusMessage = AppLocalization.text("无法自动滚动，请手动滚动页面")
            return false
        }
        return true
    }

    private func showLongCaptureRangeOverlay(on screen: NSScreen) {
        guard let window else { return }
        let rangeWindow = ScreenshotLongCaptureRangeWindow(
            contentRect: ScreenshotWindowGeometry.localContentRect(
                for: screen.frame,
                on: screen.frame
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        rangeWindow.level = .screenSaver
        rangeWindow.isReleasedWhenClosed = false
        rangeWindow.isOpaque = false
        rangeWindow.backgroundColor = .clear
        rangeWindow.hasShadow = false
        rangeWindow.sharingType = .none
        rangeWindow.ignoresMouseEvents = true
        rangeWindow.hidesOnDeactivate = false
        rangeWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        rangeWindow.contentView = ScreenshotInteractiveHostingView(
            rootView: ScreenshotLongCaptureRangeView(selection: captureRect)
        )
        longCaptureRangeWindow = rangeWindow

        let previewFrame = longCapturePreviewFrame(on: screen)
        let previewWindow = ScreenshotLongCaptureRangeWindow(
            contentRect: ScreenshotWindowGeometry.localContentRect(
                for: previewFrame,
                on: screen.frame
            ),
            styleMask: [.borderless],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        previewWindow.level = .screenSaver
        previewWindow.isReleasedWhenClosed = false
        previewWindow.isOpaque = false
        previewWindow.backgroundColor = .clear
        previewWindow.hasShadow = true
        previewWindow.sharingType = .none
        previewWindow.ignoresMouseEvents = true
        previewWindow.hidesOnDeactivate = false
        previewWindow.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        previewWindow.contentView = ScreenshotInteractiveHostingView(
            rootView: ScreenshotLongCapturePreviewView(model: model)
        )
        longCapturePreviewWindow = previewWindow

        window.isOpaque = false
        window.backgroundColor = .clear
        window.sharingType = .none
        window.ignoresMouseEvents = false
        configureLongCaptureToolbar(in: window)
        window.setFrame(longCaptureToolbarFrame(on: screen), display: true)
        rangeWindow.orderFrontRegardless()
        previewWindow.orderFrontRegardless()
        window.orderFrontRegardless()
    }

    private func longCapturePreviewFrame(on screen: NSScreen) -> CGRect {
        let visibleFrame = screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let toolbarFrame = longCaptureToolbarFrame(on: screen)
        let availableFrame = CGRect(
            x: visibleFrame.minX,
            y: max(visibleFrame.minY, toolbarFrame.maxY + 12),
            width: visibleFrame.width,
            height: max(0, visibleFrame.maxY - max(visibleFrame.minY, toolbarFrame.maxY + 12))
        )
        return ScreenshotLongCapturePreviewGeometry.frame(
            selectionFrame: ScreenshotLongCaptureRangeGeometry.windowFrame(
                selection: captureRect,
                screenFrame: screen.frame
            ),
            availableFrame: availableFrame,
            imageSize: model.image.size
        )
    }

    private func updateLongCapturePreviewFrame(on screen: NSScreen) {
        longCapturePreviewWindow?.setFrame(
            longCapturePreviewFrame(on: screen),
            display: true,
            animate: false
        )
    }

    func longCaptureToolbarFrame(on screen: NSScreen) -> CGRect {
        let controlCount = ScreenshotToolbarLayout.controlCount
            + (model.canPreserveHDR ? 1 : 0)
            + (model.canUndo ? 1 : 0)
            + (model.canRedo ? 1 : 0)
        let visibleFrame = screen.visibleFrame.insetBy(dx: 12, dy: 12)
        let width = ScreenshotToolbarLayout.viewportWidth(
            availableWidth: screen.visibleFrame.width,
            controlCount: controlCount,
            statusMessage: model.statusMessage,
            hdrSlotWidth: model.hdrSlotWidth
        )
        let selectionFrame = ScreenshotLongCaptureRangeGeometry.windowFrame(
            selection: captureRect,
            screenFrame: screen.frame
        )
        let gap: CGFloat = 10
        let belowY = selectionFrame.minY - gap - ScreenshotToolbarLayout.height
        let aboveY = selectionFrame.maxY + gap
        let y: CGFloat
        if belowY >= visibleFrame.minY {
            y = min(belowY, visibleFrame.maxY - ScreenshotToolbarLayout.height)
        } else if aboveY <= visibleFrame.maxY - ScreenshotToolbarLayout.height {
            y = aboveY
        } else {
            y = min(
                max(selectionFrame.midY - ScreenshotToolbarLayout.height / 2, visibleFrame.minY),
                visibleFrame.maxY - ScreenshotToolbarLayout.height
            )
        }
        return CGRect(
            x: min(
                max(selectionFrame.midX - width / 2, visibleFrame.minX),
                visibleFrame.maxX - width
            ),
            y: y,
            width: width,
            height: ScreenshotToolbarLayout.height
        )
    }

    private func restoreEditorPresentation() {
        guard let window, !isClosed else { return }
        dismissLongCaptureOverlays()
        window.sharingType = .readWrite
        if let screen = activeScreen {
            window.setFrame(screen.frame, display: true)
        }
        configureOverlayView(in: window)
        // Same reason: turn the window opaque only once the editor view is back, or the frame where the
        // long-capture toolbar is stretched over the whole screen renders as solid black.
        window.isOpaque = true
        window.backgroundColor = .black
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func dismissLongCaptureOverlays() {
        longCaptureRangeWindow?.orderOut(nil)
        longCaptureRangeWindow?.contentView = nil
        longCaptureRangeWindow = nil
        longCapturePreviewWindow?.orderOut(nil)
        longCapturePreviewWindow?.contentView = nil
        longCapturePreviewWindow = nil
    }

    #if DEBUG
        /// Clears the frame dump left by the previous session. A long-capture bug can only be reproduced by a
        /// human scrolling a real page, so the last session's frames are kept on disk: that turns "the result
        /// looks wrong" into the exact frames and decisions that produced it.
        private static func resetLongCaptureDump() {
            guard let directory = longCaptureDumpDirectory else { return }
            try? FileManager.default.removeItem(at: directory)
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }

        private static func dumpLongCaptureFrame(
            _ image: NSImage,
            index: Int,
            didAppend: Bool,
            status: String
        ) {
            guard let directory = longCaptureDumpDirectory,
                  let cgImage = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
            else { return }
            try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let name = String(
                format: "frame-%03d-%@.png",
                index,
                didAppend ? "appended" : "skipped"
            )
            if let data = NSBitmapImageRep(cgImage: cgImage).representation(using: .png, properties: [:]) {
                try? data.write(to: directory.appendingPathComponent(name))
            }
            let record = "\(name) size=\(cgImage.width)x\(cgImage.height) status=\(status)\n"
            let logURL = directory.appendingPathComponent("session.log")
            if let handle = try? FileHandle(forWritingTo: logURL) {
                handle.seekToEndOfFile()
                handle.write(Data(record.utf8))
                try? handle.close()
            } else {
                try? Data(record.utf8).write(to: logURL)
            }
        }

        private static var longCaptureDumpDirectory: URL? {
            FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask)
                .first?
                .appendingPathComponent("zisla-debug", isDirectory: true)
                .appendingPathComponent("long-capture", isDirectory: true)
        }
    #endif

    private func scheduleLongCapture(screen: NSScreen, sessionID: Int, after delay: TimeInterval) {
        longCaptureCaptureWorkItem?.cancel()
        let workItem = DispatchWorkItem { [weak self] in
            DispatchQueue.main.async { [weak self] in
                guard let self,
                      !self.isClosed,
                      self.longCaptureSessionID == sessionID,
                      self.model.isLongCapturePreviewing
                else { return }
                self.captureLongCaptureScreen(on: screen, sessionID: sessionID)
            }
        }
        longCaptureCaptureWorkItem = workItem
        scheduleLongCaptureWork(delay, workItem)
    }

    @discardableResult
    func captureLongCaptureScreen(on screen: NSScreen, sessionID: Int) -> Task<Void, Never>? {
        guard !isClosed,
              longCaptureSessionID == sessionID,
              model.isLongCapturePreviewing,
              !isLongCaptureCaptureInFlight
        else { return nil }
        longCaptureCaptureWorkItem = nil
        isLongCaptureCaptureInFlight = true
        return Task { @MainActor [weak self] in
            guard let self,
                  !self.isClosed,
                  self.longCaptureSessionID == sessionID,
                  self.model.isLongCapturePreviewing
            else { return }
            do {
                let capture = try await self.captureScreen(screen, self.model.canPreserveHDR)
                guard !self.isClosed,
                      self.longCaptureSessionID == sessionID,
                      self.model.isLongCapturePreviewing
                else { return }
                guard let nextImage = ScreenshotCaptureService.image(
                    from: capture.hdrCGImage ?? capture.cgImage,
                    cropInScreenPoints: self.captureRect,
                    screenSize: screen.frame.size
                ) else {
                    self.isLongCaptureCaptureInFlight = false
                    self.model.statusMessage = AppLocalization.text("长截图选区无效")
                    self.invalidateLongCaptureSession()
                    self.restoreEditorPresentation()
                    return
                }
                let previousStatus = self.model.statusMessage
                let didAppend = self.model.append(
                    image: nextImage,
                    direction: self.model.longCaptureDirection
                )
                #if DEBUG
                    // Long capture is the one place where a bug can only be reproduced by a human scrolling a
                    // real page. Keeping the last session's frames on disk turns "it looks wrong" into data.
                    self.longCaptureFrameIndex += 1
                    Self.dumpLongCaptureFrame(
                        nextImage,
                        index: self.longCaptureFrameIndex,
                        didAppend: didAppend,
                        status: self.model.statusMessage ?? ""
                    )
                #endif
                if didAppend {
                    self.updateLongCapturePreviewFrame(on: screen)
                }
                self.isLongCaptureCaptureInFlight = false
                if self.shouldFinishLongCaptureAfterCurrentFrame {
                    self.completeLongCapture()
                } else {
                    let step = self.model.longCaptureAutoScroll.nextStep(
                        after: self.model.lastLongCaptureFrameResult
                    )
                    switch step {
                    case .scroll:
                        if self.scrollLongCapturePage(on: screen) {
                            self.model.statusMessage = AppLocalization.text("正在自动滚动并拼接")
                        }
                    case .capture:
                        self.model.statusMessage = AppLocalization.text("正在自动滚动并拼接")
                    case .pause:
                        self.model.statusMessage = AppLocalization.text("自动滚动已暂停，可手动滚动或点击“完成”")
                    case .none:
                        self.model.statusMessage = didAppend
                            ? AppLocalization.text("已自动拼接，继续滚动或点击“完成”")
                            : previousStatus
                    }
                    self.scheduleLongCapture(
                        screen: screen, sessionID: sessionID,
                        after: step == .none ? 0.35 : ScreenshotLongCaptureAutoScroll.settleDelay
                    )
                }
            } catch {
                guard !self.isClosed,
                      self.longCaptureSessionID == sessionID,
                      self.model.isLongCapturePreviewing
                else { return }
                self.isLongCaptureCaptureInFlight = false
                self.model.statusMessage = (error as? LocalizedError)?.errorDescription
                    ?? error.localizedDescription
                self.invalidateLongCaptureSession()
                self.restoreEditorPresentation()
            }
        }
    }
}
