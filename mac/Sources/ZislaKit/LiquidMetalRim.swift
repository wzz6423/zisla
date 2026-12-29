import SwiftUI

/// Material presets matching `libraries.dev/metal` (MetalFxKit, MIT).
public enum LiquidMetalRimPreset: Equatable, Sendable {
    case chromatic
    case amber
    case silver
    case cyan
    case crimson
    case emerald

    struct Parameters: Equatable, Sendable {
        let tint: SIMD4<Float>
        let speed: Double
        let repetition: Float
        let softness: Float
        let shiftRed: Float
        let shiftBlue: Float
        let distortion: Float
        let contour: Float
        let angle: Float
        let opacity: Float
    }

    var parameters: Parameters {
        switch self {
        case .chromatic:
            Parameters(
                tint: SIMD4(0.58, 0.82, 1.0, 0.30),
                speed: 1.1,
                repetition: 2.2,
                softness: 0.08,
                shiftRed: 0.95,
                shiftBlue: 0.95,
                distortion: 0.14,
                contour: 0.42,
                angle: 90,
                opacity: 1.0
            )
        case .amber:
            Parameters(
                tint: SIMD4(1.0, 0.78, 0.36, 0.56),
                speed: 0.85,
                repetition: 1.3,
                softness: 0.22,
                shiftRed: 0,
                shiftBlue: 0,
                distortion: 0.08,
                contour: 0.36,
                angle: 90,
                opacity: 0.82
            )
        case .silver:
            Parameters(
                tint: SIMD4(1.0, 1.0, 1.0, 0.36),
                speed: 0.85,
                repetition: 1.2,
                softness: 0.22,
                shiftRed: 0,
                shiftBlue: 0,
                distortion: 0.08,
                contour: 0.36,
                angle: 90,
                opacity: 0.80
            )
        case .cyan:
            Parameters(
                tint: SIMD4(0.64, 0.86, 1.0, 0.44),
                speed: 0.85,
                repetition: 1.2,
                softness: 0.22,
                shiftRed: 0,
                shiftBlue: 0,
                distortion: 0.08,
                contour: 0.36,
                angle: 90,
                opacity: 0.76
            )
        case .crimson:
            Parameters(
                tint: SIMD4(1.0, 0.44, 0.48, 0.56),
                speed: 0.90,
                repetition: 1.3,
                softness: 0.22,
                shiftRed: 0,
                shiftBlue: 0,
                distortion: 0.08,
                contour: 0.36,
                angle: 90,
                opacity: 0.82
            )
        case .emerald:
            Parameters(
                tint: SIMD4(0.32, 0.90, 0.72, 0.50),
                speed: 0.85,
                repetition: 1.3,
                softness: 0.22,
                shiftRed: 0,
                shiftBlue: 0,
                distortion: 0.08,
                contour: 0.36,
                angle: 90,
                opacity: 0.82
            )
        }
    }
}

public enum LiquidMetalRimShader {
    public static var isAvailable: Bool {
        DraggableGlassLensShader.library != nil
    }

    public static func shader(
        size: CGSize,
        time: Double,
        preset: LiquidMetalRimPreset,
        strength: Double = 1.0,
        shaderScale: Float = 1.0
    ) -> Shader? {
        guard let library = DraggableGlassLensShader.library else { return nil }
        let p = preset.parameters
        let width = max(1, Float(size.width))
        let height = max(1, Float(size.height))
        let span: Float = 0.76 * max(0.35, min(1.0, shaderScale))
        let inset = (1.0 - span) * 0.5
        let uvOrigin = CGPoint(x: Double(inset), y: Double(inset))
        let uvScale = CGPoint(x: Double(span / width), y: Double(span / height))
        let wrappedTime = Float((time * p.speed).truncatingRemainder(dividingBy: 3600))
        return Shader(
            function: ShaderFunction(library: library, name: "mfxLiquidMetal"),
            arguments: [
                .float2(uvOrigin),
                .float2(uvScale),
                .float(wrappedTime),
                .float4(p.tint.x, p.tint.y, p.tint.z, p.tint.w),
                .float(p.repetition),
                .float(p.softness),
                .float(p.shiftRed),
                .float(p.shiftBlue),
                .float(p.distortion),
                .float(p.contour),
                .float(p.angle),
                .float(p.opacity * Float(min(1, max(0, strength)))),
            ]
        )
    }
}

/// GPU-accelerated liquid-metal perimeter glare (crisp molten chrome rim + soft ambient halo).
/// Pauses its timeline automatically when `isAnimated` is false or Reduce Motion is enabled.
public struct LiquidMetalPerimeterGlow<S: InsettableShape>: View {
    public let shape: S
    public var preset: LiquidMetalRimPreset
    public var lineWidth: CGFloat
    public var glowWidth: CGFloat
    public var glowRadius: CGFloat
    public var glowOpacity: Double
    public var ringOpacity: Double
    public var innerHighlight: Bool
    public var isAnimated: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(
        shape: S,
        preset: LiquidMetalRimPreset = .chromatic,
        lineWidth: CGFloat = 1.6,
        glowWidth: CGFloat? = nil,
        glowRadius: CGFloat = 3.5,
        glowOpacity: Double = 0.65,
        ringOpacity: Double = 0.95,
        innerHighlight: Bool = false,
        isAnimated: Bool = true
    ) {
        self.shape = shape
        self.preset = preset
        self.lineWidth = lineWidth
        self.glowWidth = glowWidth ?? (lineWidth * 2.6)
        self.glowRadius = glowRadius
        self.glowOpacity = glowOpacity
        self.ringOpacity = ringOpacity
        self.innerHighlight = innerHighlight
        self.isAnimated = isAnimated
    }

    public var body: some View {
        let shouldAnimate = isAnimated && !reduceMotion
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !shouldAnimate)) { context in
                let time = shouldAnimate ? context.date.timeIntervalSinceReferenceDate : 1.2
                if let shader = LiquidMetalRimShader.shader(
                    size: proxy.size,
                    time: time,
                    preset: preset,
                    strength: 1.0
                ) {
                    let sweepAngle = Angle.degrees((time.truncatingRemainder(dividingBy: 4.2) / 4.2) * 360)
                    let hotspotTint: Color = switch preset {
                    case .amber: Color(red: 1.0, green: 0.82, blue: 0.42)
                    case .cyan: Color(red: 0.56, green: 0.90, blue: 1.0)
                    case .crimson: Color(red: 1.0, green: 0.54, blue: 0.58)
                    case .emerald: Color(red: 0.42, green: 0.95, blue: 0.78)
                    case .chromatic: Color(red: 0.72, green: 0.88, blue: 1.0)
                    case .silver: Color.white.opacity(0.92)
                    }
                    let hotspot = AngularGradient(
                        stops: [
                            .init(color: .clear, location: 0.00),
                            .init(color: hotspotTint.opacity(0.45), location: 0.12),
                            .init(color: .white.opacity(0.95), location: 0.20),
                            .init(color: hotspotTint.opacity(0.45), location: 0.28),
                            .init(color: .clear, location: 0.40),
                            .init(color: hotspotTint.opacity(0.28), location: 0.66),
                            .init(color: .white.opacity(0.65), location: 0.74),
                            .init(color: .clear, location: 0.86),
                            .init(color: .clear, location: 1.00),
                        ],
                        center: .center,
                        angle: sweepAngle
                    )
                    ZStack {
                        if glowOpacity > 0.01 {
                            shape
                                .strokeBorder(Color.white, lineWidth: glowWidth)
                                .colorEffect(shader)
                                .blur(radius: glowRadius)
                                .blendMode(.plusLighter)
                                .opacity(glowOpacity)
                            shape
                                .strokeBorder(Color.white, lineWidth: lineWidth * 1.75)
                                .colorEffect(shader)
                                .blur(radius: glowRadius * 0.38)
                                .blendMode(.plusLighter)
                                .opacity(glowOpacity * 0.85)
                            shape
                                .strokeBorder(hotspot, lineWidth: glowWidth * 0.65)
                                .blur(radius: glowRadius * 0.75)
                                .blendMode(.plusLighter)
                                .opacity(glowOpacity * 0.72)
                        }
                        shape
                            .strokeBorder(Color.white, lineWidth: lineWidth)
                            .colorEffect(shader)
                            .opacity(ringOpacity)
                        if innerHighlight {
                            shape
                                .strokeBorder(hotspot, lineWidth: max(1.0, lineWidth * 0.55))
                                .blendMode(.plusLighter)
                                .opacity(0.65)
                        }
                    }
                } else {
                    fallbackRing(time: time)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func fallbackRing(time: Double) -> some View {
        let angle = Angle.degrees((time.truncatingRemainder(dividingBy: 5.0) / 5.0) * 360)
        let colors: [Color] = switch preset {
        case .chromatic:
            [.white.opacity(0.95), Color(red: 0.45, green: 0.72, blue: 1.0).opacity(0.75), .white.opacity(0.35),
             Color(red: 0.85, green: 0.55, blue: 1.0).opacity(0.65), .white.opacity(0.95)]
        case .amber:
            [.white.opacity(0.92), Color.orange.opacity(0.85), Color.yellow.opacity(0.6), .orange.opacity(0.45), .white.opacity(0.92)]
        case .silver:
            [.white.opacity(0.9), .white.opacity(0.25), .white.opacity(0.75), .white.opacity(0.2), .white.opacity(0.9)]
        case .cyan:
            [.white.opacity(0.92), Color(red: 0.56, green: 0.86, blue: 1.0).opacity(0.75),
             Color(red: 0.72, green: 0.92, blue: 1.0).opacity(0.45), Color(red: 0.48, green: 0.78, blue: 0.96).opacity(0.38), .white.opacity(0.92)]
        case .crimson:
            [.white.opacity(0.92), Color(red: 1.0, green: 0.36, blue: 0.40).opacity(0.75),
             Color(red: 1.0, green: 0.58, blue: 0.52).opacity(0.45), Color(red: 0.92, green: 0.28, blue: 0.36).opacity(0.38), .white.opacity(0.92)]
        case .emerald:
            [.white.opacity(0.92), Color(red: 0.32, green: 0.90, blue: 0.72).opacity(0.80),
             Color(red: 0.58, green: 0.96, blue: 0.84).opacity(0.48), Color(red: 0.24, green: 0.78, blue: 0.64).opacity(0.40), .white.opacity(0.92)]
        }
        let gradient = AngularGradient(colors: colors, center: .center, angle: angle)
        return ZStack {
            if glowOpacity > 0.01 {
                shape
                    .strokeBorder(gradient, lineWidth: glowWidth)
                    .blur(radius: glowRadius)
                    .opacity(glowOpacity)
            }
            shape
                .strokeBorder(gradient, lineWidth: lineWidth)
                .opacity(ringOpacity)
        }
    }
}

public struct IridescentPerimeterHalo<S: InsettableShape>: View {
    private let shape: S
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(shape: S) {
        self.shape = shape
    }

    public var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduceMotion)) { context in
            let t = reduceMotion ? 0.8 : context.date.timeIntervalSinceReferenceDate
            let angle = Angle.degrees((t.truncatingRemainder(dividingBy: 6.5) / 6.5) * 360)
            let secondary = Angle.degrees(((-t * 0.65).truncatingRemainder(dividingBy: 6.5) / 6.5) * 360)
            let spectrum = AngularGradient(
                stops: [
                    .init(color: Color(red: 0.72, green: 0.62, blue: 1.00), location: 0.00),
                    .init(color: Color(red: 0.96, green: 0.64, blue: 0.88), location: 0.18),
                    .init(color: Color(red: 1.00, green: 0.82, blue: 0.70), location: 0.36),
                    .init(color: Color(red: 0.64, green: 0.94, blue: 0.86), location: 0.56),
                    .init(color: Color(red: 0.58, green: 0.82, blue: 1.00), location: 0.78),
                    .init(color: Color(red: 0.72, green: 0.62, blue: 1.00), location: 1.00),
                ],
                center: .center,
                angle: angle
            )
            let shimmer = AngularGradient(
                stops: [
                    .init(color: .clear, location: 0.00),
                    .init(color: .white.opacity(0.60), location: 0.14),
                    .init(color: .clear, location: 0.30),
                    .init(color: Color(red: 0.95, green: 0.74, blue: 1.00).opacity(0.45), location: 0.62),
                    .init(color: .clear, location: 0.82),
                    .init(color: .clear, location: 1.00),
                ],
                center: .center,
                angle: secondary
            )
            ZStack {
                shape
                    .strokeBorder(spectrum, lineWidth: 4.5)
                    .blur(radius: 5)
                    .blendMode(.plusLighter)
                    .opacity(0.48)
                shape
                    .strokeBorder(shimmer, lineWidth: 3)
                    .blur(radius: 3)
                    .blendMode(.plusLighter)
                    .opacity(0.36)
                shape
                    .strokeBorder(spectrum, lineWidth: 1.1)
                    .opacity(0.72)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
