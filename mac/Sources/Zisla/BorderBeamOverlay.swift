import AppKit
import QuartzCore
import SwiftUI

/// Luminous color palettes shared across GPU and static perimeter light beams.
enum BorderBeamPalette: Equatable, Sendable {
    case zislaBlue
    case recordingRed

    static let coreBlue = BorderBeamPalette.zislaBlue.coreColor
    static let trailSky = BorderBeamPalette.zislaBlue.trailColor
    static let headIce = BorderBeamPalette.zislaBlue.headColor

    static let nsHalo = BorderBeamPalette.zislaBlue.nsHalo
    static let nsBody = BorderBeamPalette.zislaBlue.nsBody
    static let nsHead = BorderBeamPalette.zislaBlue.nsHead
    static let nsBase = BorderBeamPalette.zislaBlue.nsBase

    var coreColor: Color {
        switch self {
        case .zislaBlue: Color(red: 0.04, green: 0.52, blue: 1.0)
        case .recordingRed: Color(red: 1.0, green: 0.23, blue: 0.19)
        }
    }

    var trailColor: Color {
        switch self {
        case .zislaBlue: Color(red: 0.34, green: 0.74, blue: 1.0)
        case .recordingRed: Color(red: 1.0, green: 0.45, blue: 0.40)
        }
    }

    var headColor: Color {
        switch self {
        case .zislaBlue: Color(red: 0.86, green: 0.96, blue: 1.0)
        case .recordingRed: Color(red: 1.0, green: 0.88, blue: 0.84)
        }
    }

    var steadyColor: Color { coreColor }

    var nsHalo: NSColor {
        switch self {
        case .zislaBlue: NSColor(calibratedRed: 0.04, green: 0.52, blue: 1.0, alpha: 0.22)
        case .recordingRed: NSColor(calibratedRed: 1.0, green: 0.23, blue: 0.19, alpha: 0.24)
        }
    }

    var nsBody: NSColor {
        switch self {
        case .zislaBlue: NSColor(calibratedRed: 0.34, green: 0.74, blue: 1.0, alpha: 0.82)
        case .recordingRed: NSColor(calibratedRed: 1.0, green: 0.44, blue: 0.38, alpha: 0.86)
        }
    }

    var nsHead: NSColor {
        switch self {
        case .zislaBlue: NSColor(calibratedRed: 0.88, green: 0.97, blue: 1.0, alpha: 0.96)
        case .recordingRed: NSColor(calibratedRed: 1.0, green: 0.90, blue: 0.86, alpha: 0.96)
        }
    }

    var nsBase: NSColor {
        switch self {
        case .zislaBlue: NSColor(calibratedRed: 0.04, green: 0.52, blue: 1.0, alpha: 1.0)
        case .recordingRed: NSColor(calibratedRed: 1.0, green: 0.23, blue: 0.19, alpha: 1.0)
        }
    }
}

/// Pure perimeter phase, wrap-safe trimming, and doubled-path builders for GPU border beams.
enum BorderBeamGeometry {
    struct TrimSegment: Equatable, Sendable {
        let start: CGFloat
        let end: CGFloat
    }

    /// Returns a continuous normalized phase in `[0, 1)`.
    static func phase(at time: TimeInterval, duration: TimeInterval) -> Double {
        guard time.isFinite, duration.isFinite, duration > 0 else { return 0 }
        let wrapped = time.truncatingRemainder(dividingBy: duration) / duration
        return wrapped < 0 ? wrapped + 1 : wrapped
    }

    /// Splits a wrapping perimeter arc `[phase, phase + arcFraction]` into 1 or 2 `0...1` segments
    /// so `Path.trimmedPath(from:to:)` crosses the `1.0 -> 0.0` seam without blinking.
    static func trimSegments(phase rawPhase: Double, arcFraction rawArc: Double) -> [TrimSegment] {
        guard rawPhase.isFinite, rawArc.isFinite else { return [] }
        let arc = min(max(rawArc, 0), 1)
        guard arc > 0 else { return [] }
        if arc >= 1 {
            return [TrimSegment(start: 0, end: 1)]
        }
        var start = rawPhase.truncatingRemainder(dividingBy: 1)
        if start < 0 { start += 1 }
        let end = start + arc
        if end <= 1 {
            return [TrimSegment(start: CGFloat(start), end: CGFloat(end))]
        }
        return [
            TrimSegment(start: CGFloat(start), end: 1),
            TrimSegment(start: 0, end: CGFloat(end - 1)),
        ]
    }

    /// Appends `path` twice back-to-back so a `CAShapeLayer` animating `strokeStart` (`0 -> 0.5`)
    /// and `strokeEnd` (`arc/2 -> 0.5 + arc/2`) wraps seamlessly around the closed perimeter on GPU.
    static func doubledPerimeterPath(from path: CGPath) -> CGPath {
        guard !path.isEmpty else { return CGMutablePath() }
        let doubled = CGMutablePath()
        doubled.addPath(path)
        doubled.addPath(path)
        return doubled
    }

    /// Evaluates a point along a clockwise rectangular perimeter at normalized fraction `0...1`.
    static func perimeterPoint(at rawFraction: Double, in rect: CGRect) -> CGPoint {
        let normalized = rect.standardized
        let perimeter = (normalized.width + normalized.height) * 2
        guard perimeter > 0, rawFraction.isFinite else { return normalized.origin }
        var fraction = rawFraction.truncatingRemainder(dividingBy: 1)
        if fraction < 0 { fraction += 1 }
        var distance = CGFloat(fraction) * perimeter
        if distance <= normalized.width {
            return CGPoint(x: normalized.minX + distance, y: normalized.minY)
        }
        distance -= normalized.width
        if distance <= normalized.height {
            return CGPoint(x: normalized.maxX, y: normalized.minY + distance)
        }
        distance -= normalized.height
        if distance <= normalized.width {
            return CGPoint(x: normalized.maxX - distance, y: normalized.maxY)
        }
        distance -= normalized.width
        return CGPoint(x: normalized.minX, y: normalized.maxY - min(distance, normalized.height))
    }

    /// Samples a polyline along a rectangular perimeter.
    static func perimeterPolyline(
        in rect: CGRect,
        phase rawPhase: Double,
        arcFraction rawArc: Double,
        steps: Int = 24
    ) -> [CGPoint] {
        let normalized = rect.standardized
        guard normalized.width > 0, normalized.height > 0, steps >= 2,
              rawPhase.isFinite, rawArc.isFinite else { return [] }
        let arc = min(max(rawArc, 0), 1)
        guard arc > 0 else { return [] }
        return (0...steps).map { index in
            let progress = Double(index) / Double(steps)
            return perimeterPoint(at: rawPhase + arc * progress, in: normalized)
        }
    }

    /// Attaches or updates synchronized `strokeStart`/`strokeEnd` GPU animations for one doubled-path beam layer.
    static func applyStrokeAnimation(
        to layer: CAShapeLayer,
        arcFraction: Double,
        duration: TimeInterval,
        key: String,
        phaseOffsetFraction: Double = 0
    ) {
        let clampedArc = min(max(arcFraction.isFinite ? arcFraction : 0.25, 0.01), 0.99)
        let clampedOffset = min(max(phaseOffsetFraction.isFinite ? phaseOffsetFraction : 0, 0), 1 - clampedArc)
        let safeDuration = max(0.2, duration.isFinite ? duration : 2.0)
        let halfArc = clampedArc * 0.5
        let halfOffset = clampedOffset * 0.5

        let startAnim = CABasicAnimation(keyPath: "strokeStart")
        startAnim.fromValue = halfOffset
        startAnim.toValue = 0.5 + halfOffset

        let endAnim = CABasicAnimation(keyPath: "strokeEnd")
        endAnim.fromValue = halfOffset + halfArc
        endAnim.toValue = 0.5 + halfOffset + halfArc

        let group = CAAnimationGroup()
        group.animations = [startAnim, endAnim]
        group.duration = safeDuration
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .linear)
        group.isRemovedOnCompletion = false
        layer.add(group, forKey: key)
    }
}

/// GPU-composited `CAShapeLayer` host that runs traveling border beams entirely on the render server
/// with zero `TimelineView` / `CADisplayLink` CPU wakeups.
@MainActor
private struct BorderBeamGPULayerView: NSViewRepresentable {
    let cgPath: CGPath
    let size: CGSize
    let palette: BorderBeamPalette
    let lineWidth: CGFloat
    let arcFraction: Double
    let duration: TimeInterval
    let showsBaseStroke: Bool
    let baseStrokeOpacity: Double
    let reduceTransparency: Bool

    func makeNSView(context: Context) -> BorderBeamHostView {
        BorderBeamHostView()
    }

    func updateNSView(_ view: BorderBeamHostView, context: Context) {
        view.configure(
            cgPath: cgPath,
            size: size,
            palette: palette,
            lineWidth: lineWidth,
            arcFraction: arcFraction,
            duration: duration,
            showsBaseStroke: showsBaseStroke,
            baseStrokeOpacity: baseStrokeOpacity,
            reduceTransparency: reduceTransparency
        )
    }

    static func dismantleNSView(_ view: BorderBeamHostView, coordinator: ()) {
        view.stopAnimations()
    }
}

@MainActor
private final class BorderBeamHostView: NSView {
    private let baseLayer = CAShapeLayer()
    private let haloLayer = CAShapeLayer()
    private let bodyLayer = CAShapeLayer()
    private let headLayer = CAShapeLayer()

    private var lastBoundsSize: CGSize = .zero
    private var lastPalette: BorderBeamPalette?
    private var lastLineWidth: CGFloat = 0
    private var lastArcFraction: Double = 0
    private var lastDuration: TimeInterval = 0
    private var lastShowsBase = false
    private var lastBaseOpacity: Double = 0
    private var lastReduceTransparency = false
    private var lastPath: CGPath?
    private var animationsInstalled = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        for sublayer in [baseLayer, haloLayer, bodyLayer, headLayer] {
            sublayer.fillColor = nil
            sublayer.lineCap = .round
            sublayer.lineJoin = .round
            layer?.addSublayer(sublayer)
        }
        haloLayer.strokeColor = BorderBeamPalette.zislaBlue.nsHalo.cgColor
        bodyLayer.strokeColor = BorderBeamPalette.zislaBlue.nsBody.cgColor
        headLayer.strokeColor = BorderBeamPalette.zislaBlue.nsHead.cgColor
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil {
            stopAnimations()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, let lastPath, !lastPath.isEmpty {
            installAnimationsIfNeeded()
        }
    }

    func configure(
        cgPath: CGPath,
        size: CGSize,
        palette: BorderBeamPalette,
        lineWidth: CGFloat,
        arcFraction: Double,
        duration: TimeInterval,
        showsBaseStroke: Bool,
        baseStrokeOpacity: Double,
        reduceTransparency: Bool
    ) {
        let sizeChanged = lastBoundsSize != size
        let pathChanged = lastPath != cgPath
        let transparencyChanged = lastReduceTransparency != reduceTransparency
        let strokeChanged = lastPalette != palette
            || lastLineWidth != lineWidth
            || lastShowsBase != showsBaseStroke
            || lastBaseOpacity != baseStrokeOpacity
            || transparencyChanged
        let timingChanged = lastArcFraction != arcFraction || lastDuration != duration

        guard sizeChanged || pathChanged || strokeChanged || timingChanged || !animationsInstalled else {
            return
        }

        lastBoundsSize = size
        lastPath = cgPath
        lastPalette = palette
        lastLineWidth = lineWidth
        lastArcFraction = arcFraction
        lastDuration = duration
        lastShowsBase = showsBaseStroke
        lastBaseOpacity = baseStrokeOpacity
        lastReduceTransparency = reduceTransparency

        CATransaction.begin()
        CATransaction.setDisableActions(true)

        let layerBounds = CGRect(origin: .zero, size: size)
        for sublayer in [baseLayer, haloLayer, bodyLayer, headLayer] {
            sublayer.frame = layerBounds
        }

        baseLayer.isHidden = !showsBaseStroke
        baseLayer.strokeColor = palette.nsBase.withAlphaComponent(baseStrokeOpacity).cgColor
        baseLayer.lineWidth = max(1, lineWidth * 0.75)
        baseLayer.path = showsBaseStroke ? cgPath : nil

        let doubled = BorderBeamGeometry.doubledPerimeterPath(from: cgPath)
        haloLayer.isHidden = reduceTransparency
        haloLayer.strokeColor = palette.nsHalo.cgColor
        haloLayer.lineWidth = lineWidth * 2.5
        haloLayer.path = reduceTransparency ? nil : doubled

        bodyLayer.strokeColor = palette.nsBody.cgColor
        bodyLayer.lineWidth = lineWidth * 1.25
        bodyLayer.path = doubled

        headLayer.strokeColor = palette.nsHead.cgColor
        headLayer.lineWidth = lineWidth * 1.05
        headLayer.path = doubled

        CATransaction.commit()

        if timingChanged || transparencyChanged || !animationsInstalled {
            stopAnimations()
            installAnimationsIfNeeded()
        }
    }

    private func installAnimationsIfNeeded() {
        guard window != nil, !animationsInstalled, lastArcFraction > 0, lastDuration > 0 else { return }
        if !lastReduceTransparency {
            BorderBeamGeometry.applyStrokeAnimation(
                to: haloLayer,
                arcFraction: lastArcFraction,
                duration: lastDuration,
                key: "borderBeamHalo",
                phaseOffsetFraction: 0
            )
        }
        BorderBeamGeometry.applyStrokeAnimation(
            to: bodyLayer,
            arcFraction: lastArcFraction * 0.72,
            duration: lastDuration,
            key: "borderBeamBody",
            phaseOffsetFraction: lastArcFraction * 0.28
        )
        BorderBeamGeometry.applyStrokeAnimation(
            to: headLayer,
            arcFraction: lastArcFraction * 0.30,
            duration: lastDuration,
            key: "borderBeamHead",
            phaseOffsetFraction: lastArcFraction * 0.70
        )
        animationsInstalled = true
    }

    func stopAnimations() {
        haloLayer.removeAnimation(forKey: "borderBeamHalo")
        bodyLayer.removeAnimation(forKey: "borderBeamBody")
        headLayer.removeAnimation(forKey: "borderBeamHead")
        animationsInstalled = false
    }
}

/// Luminous Zisla Blue light ribbon running along any `InsettableShape` border.
///
/// Live animation runs on GPU `CAShapeLayer`s with zero CPU frame loops; static snapshots and
/// Reduce Motion use a single-pass Metal-backed `Canvas` (`.drawingGroup()`) with no offscreen blur.
struct BorderBeamOverlay<BeamShape: InsettableShape>: View {
    let shape: BeamShape
    var palette: BorderBeamPalette = .zislaBlue
    var lineWidth: CGFloat = 2
    var arcFraction: Double = 0.28
    var duration: TimeInterval = 2.4
    var showsBaseStroke = true
    var baseStrokeOpacity = 0.56
    var staticTime: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceMotion {
                steadyBeam
            } else if let staticTime {
                staticCanvasBeam(at: staticTime)
            } else {
                GeometryReader { proxy in
                    let rect = CGRect(origin: .zero, size: proxy.size)
                    let path = shape.inset(by: lineWidth / 2).path(in: rect).cgPath
                    BorderBeamGPULayerView(
                        cgPath: path,
                        size: proxy.size,
                        palette: palette,
                        lineWidth: lineWidth,
                        arcFraction: arcFraction,
                        duration: duration,
                        showsBaseStroke: showsBaseStroke,
                        baseStrokeOpacity: baseStrokeOpacity,
                        reduceTransparency: reduceTransparency
                    )
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var steadyBeam: some View {
        ZStack {
            if !reduceTransparency {
                shape
                    .strokeBorder(palette.steadyColor.opacity(0.24), lineWidth: lineWidth * 2.1)
            }
            shape
                .strokeBorder(palette.steadyColor.opacity(0.92), lineWidth: lineWidth)
        }
    }

    /// Single-pass blur-free Metal-backed renderer for deterministic pixel assertions.
    private func staticCanvasBeam(at time: TimeInterval) -> some View {
        let phase = BorderBeamGeometry.phase(at: time, duration: duration)
        return Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            guard size.width > 0, size.height > 0 else { return }
            let rect = CGRect(origin: .zero, size: size)
            let insetPath = shape.inset(by: lineWidth / 2).path(in: rect)

            if showsBaseStroke {
                context.stroke(
                    insetPath,
                    with: .color(palette.coreColor.opacity(baseStrokeOpacity)),
                    style: StrokeStyle(lineWidth: max(1, lineWidth * 0.75), lineCap: .round, lineJoin: .round)
                )
            }

            let layers: [(offset: Double, arc: Double, color: Color, width: CGFloat, isHalo: Bool)] = [
                (0, arcFraction, palette.coreColor.opacity(0.22), lineWidth * 2.5, true),
                (arcFraction * 0.28, arcFraction * 0.72, palette.trailColor.opacity(0.82), lineWidth * 1.25, false),
                (arcFraction * 0.70, arcFraction * 0.30, palette.headColor.opacity(0.96), lineWidth * 1.05, false),
            ]
            for layer in layers {
                if layer.isHalo && reduceTransparency { continue }
                let style = StrokeStyle(lineWidth: layer.width, lineCap: .round, lineJoin: .round)
                for segment in BorderBeamGeometry.trimSegments(phase: phase + layer.offset, arcFraction: layer.arc) {
                    context.stroke(
                        insetPath.trimmedPath(from: segment.start, to: segment.end),
                        with: .color(layer.color),
                        style: style
                    )
                }
            }
        }
        .drawingGroup()
    }
}
