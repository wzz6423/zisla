import SwiftUI

/// Material presets matching `libraries.dev/metal` (MetalFxKit, MIT).
public enum LiquidMetalRimPreset: Equatable, Sendable {
    case chromatic
    case amber
    case silver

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
                tint: SIMD4(1.0, 0.74, 0.24, 0.82),
                speed: 0.95,
                repetition: 2.0,
                softness: 0.08,
                shiftRed: 0.65,
                shiftBlue: 0.28,
                distortion: 0.12,
                contour: 0.42,
                angle: 90,
                opacity: 1.0
            )
        case .silver:
            Parameters(
                tint: SIMD4(1.0, 1.0, 1.0, 0.40),
                speed: 0.90,
                repetition: 1.5,
                softness: 0.06,
                shiftRed: 0.30,
                shiftBlue: 0.30,
                distortion: 0.10,
                contour: 0.40,
                angle: 90,
                opacity: 0.88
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
                    let hotspotTint: Color = preset == .amber
                        ? Color(red: 1.0, green: 0.82, blue: 0.42)
                        : Color(red: 0.72, green: 0.88, blue: 1.0)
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
        }
        let gradient = AngularGradient(colors: colors, center: .center, angle: angle)
        return ZStack {
            if glowOpacity > 0.01 {
                shape
                    .stroke(gradient, lineWidth: glowWidth)
                    .blur(radius: glowRadius)
                    .opacity(glowOpacity)
            }
            shape
                .strokeBorder(gradient, lineWidth: lineWidth)
                .opacity(ringOpacity)
        }
    }
}
