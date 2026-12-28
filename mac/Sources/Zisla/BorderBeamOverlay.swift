import AppKit
import SwiftUI

/// Color palettes for traveling perimeter light beams, inspired by LeiBox's Border Beam.
enum BorderBeamPalette: Equatable, Sendable {
    case accent
    case spectrum
    case ocean
    case emerald

    func trailColors(accent: Color) -> [Color] {
        switch self {
        case .accent:
            [
                accent.opacity(0.0),
                accent.opacity(0.45),
                Color(red: 0.36, green: 0.78, blue: 1.0).opacity(0.92),
                Color.white.opacity(0.96),
            ]
        case .spectrum:
            [
                Color(red: 0.71, green: 0.59, blue: 0.99).opacity(0.0),
                Color(red: 0.47, green: 0.59, blue: 1.0).opacity(0.65),
                Color(red: 0.34, green: 0.82, blue: 0.72).opacity(0.9),
                Color(red: 0.95, green: 0.65, blue: 0.42).opacity(0.95),
                Color.white.opacity(0.95),
            ]
        case .ocean:
            [
                Color.cyan.opacity(0.0),
                Color(red: 0.24, green: 0.58, blue: 1.0).opacity(0.55),
                Color.cyan.opacity(0.92),
                Color.white.opacity(0.96),
            ]
        case .emerald:
            [
                Color.green.opacity(0.0),
                Color(red: 0.22, green: 0.78, blue: 0.54).opacity(0.6),
                Color(red: 0.44, green: 0.95, blue: 0.72).opacity(0.92),
                Color.white.opacity(0.95),
            ]
        }
    }

    func steadyColor(accent: Color) -> Color {
        switch self {
        case .accent: accent
        case .spectrum: Color(red: 0.55, green: 0.62, blue: 1.0)
        case .ocean: Color.cyan
        case .emerald: Color.green
        }
    }
}

/// Pure perimeter phase and wrap-safe trimming math for traveling border beams.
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
    /// so `Shape.trim(from:to:)` crosses the `1.0 -> 0.0` seam without blinking.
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

    /// Samples a polyline along a rectangular perimeter for AppKit beam rendering.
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
}

/// A restrained traveling light ribbon that runs along any `InsettableShape` border.
///
/// Honors Reduce Motion (steady border with no ticking timeline) and Reduce Transparency
/// (solid stroke with no blur bloom). Mount only while active so idle surfaces incur zero cost.
struct BorderBeamOverlay<BeamShape: InsettableShape>: View {
    let shape: BeamShape
    var palette: BorderBeamPalette = .accent
    var lineWidth: CGFloat = 2
    var arcFraction: Double = 0.28
    var duration: TimeInterval = 2.4
    var showsBaseStroke = true
    var baseStrokeOpacity = 0.42
    var staticTime: TimeInterval? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        Group {
            if reduceMotion {
                steadyBeam
            } else if let staticTime {
                animatedBeam(at: staticTime)
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0)) { context in
                    animatedBeam(at: context.date.timeIntervalSinceReferenceDate)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private var steadyColor: Color {
        palette.steadyColor(accent: .accentColor)
    }

    private var steadyBeam: some View {
        ZStack {
            if !reduceTransparency {
                shape
                    .strokeBorder(steadyColor.opacity(0.32), lineWidth: lineWidth * 2.1)
                    .blur(radius: 2.4)
            }
            shape
                .strokeBorder(steadyColor.opacity(0.92), lineWidth: lineWidth)
        }
    }

    private func animatedBeam(at time: TimeInterval) -> some View {
        let phase = BorderBeamGeometry.phase(at: time, duration: duration)
        let insetShape = shape.inset(by: lineWidth / 2)
        let layers = beamLayers(phase: phase)
        return ZStack {
            if showsBaseStroke {
                shape
                    .strokeBorder(steadyColor.opacity(baseStrokeOpacity), lineWidth: max(1, lineWidth * 0.75))
            }
            ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                ForEach(Array(layer.segments.enumerated()), id: \.offset) { _, segment in
                    let trimmed = insetShape.trim(from: segment.start, to: segment.end)
                    if !reduceTransparency, layer.glowRadius > 0 {
                        trimmed
                            .stroke(
                                layer.color.opacity(layer.glowOpacity),
                                style: StrokeStyle(lineWidth: lineWidth * layer.glowWidthScale, lineCap: .round, lineJoin: .round)
                            )
                            .blur(radius: layer.glowRadius)
                    }
                    trimmed
                        .stroke(
                            layer.color.opacity(layer.opacity),
                            style: StrokeStyle(lineWidth: lineWidth * layer.widthScale, lineCap: .round, lineJoin: .round)
                        )
                }
            }
        }
    }

    private struct BeamLayer {
        let segments: [BorderBeamGeometry.TrimSegment]
        let color: Color
        let opacity: Double
        let widthScale: CGFloat
        let glowRadius: CGFloat
        let glowOpacity: Double
        let glowWidthScale: CGFloat
    }

    /// Layers overlapping tapered trims along the exact perimeter path so the luminous head and
    /// colorful trail stay aligned on any aspect ratio without polar-angle distortion.
    private func beamLayers(phase: Double) -> [BeamLayer] {
        let colors = palette.trailColors(accent: .accentColor)
        let tailColor = colors.count > 1 ? colors[1] : steadyColor
        let bodyColor = colors.count > 2 ? colors[colors.count - 2] : steadyColor
        let headColor = colors.last ?? .white
        return [
            BeamLayer(
                segments: BorderBeamGeometry.trimSegments(phase: phase, arcFraction: arcFraction),
                color: tailColor,
                opacity: 0.48,
                widthScale: 0.92,
                glowRadius: 3.4,
                glowOpacity: 0.36,
                glowWidthScale: 2.3
            ),
            BeamLayer(
                segments: BorderBeamGeometry.trimSegments(
                    phase: phase + arcFraction * 0.34,
                    arcFraction: arcFraction * 0.66
                ),
                color: bodyColor,
                opacity: 0.84,
                widthScale: 1.0,
                glowRadius: 2.6,
                glowOpacity: 0.48,
                glowWidthScale: 1.9
            ),
            BeamLayer(
                segments: BorderBeamGeometry.trimSegments(
                    phase: phase + arcFraction * 0.72,
                    arcFraction: arcFraction * 0.28
                ),
                color: headColor,
                opacity: 0.96,
                widthScale: 1.08,
                glowRadius: 1.8,
                glowOpacity: 0.52,
                glowWidthScale: 1.5
            ),
        ]
    }
}
