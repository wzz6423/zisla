import AppKit
import QuartzCore
import SwiftUI
import ZislaCore
import ZislaKit

/// Live atmospheric weather accent applied to Settings inputs and the detail header strip.
enum SettingsWeatherEffectKind: Equatable, Sendable {
    case none
    case snow
    case frost
    case rain
    case storm
    case sunny
    case clearNight
    case mist

    static func resolve(from snapshot: WeatherSnapshot?, weatherEnabled: Bool) -> SettingsWeatherEffectKind {
        guard weatherEnabled, let snapshot else { return .none }
        switch snapshot.condition.symbolName {
        case "snowflake", "cloud.snow.fill", "cloud.sleet.fill", "cloud.hail.fill":
            return .snow
        case "cloud.bolt.rain.fill":
            return .storm
        case "cloud.drizzle.fill", "cloud.rain.fill", "cloud.heavyrain.fill":
            return .rain
        case "cloud.fog.fill", "cloud.fill":
            return snapshot.temperature <= 0 ? .frost : .mist
        case "moon.stars.fill", "moon.fill", "cloud.moon.fill":
            return snapshot.temperature <= 0 ? .frost : .clearNight
        case "sun.max.fill", "cloud.sun.fill":
            return snapshot.temperature <= 0 ? .frost : .sunny
        default:
            return .none
        }
    }
}

private struct SettingsWeatherEffectKey: EnvironmentKey {
    static let defaultValue: SettingsWeatherEffectKind = .none
}

extension EnvironmentValues {
    var settingsWeatherEffect: SettingsWeatherEffectKind {
        get { self[SettingsWeatherEffectKey.self] }
        set { self[SettingsWeatherEffectKey.self] = newValue }
    }
}

/// Pure, deterministic geometry for weather-reactive input corner trims and ambient motes.
enum SettingsWeatherGeometry {
    struct FrostBranch: Equatable, Sendable {
        let start: CGPoint
        let end: CGPoint
        let lineWidth: CGFloat
    }

    struct ParticleSample: Equatable, Sendable {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let opacity: Double
        let streakLength: CGFloat
    }

    static let heroTime: TimeInterval = 3.2

    /// Soft wavy snow/frost cap hugging the top rim of an input box.
    static func topRidgePath(in rect: CGRect, amplitude: CGFloat = 2.0) -> CGPath {
        let path = CGMutablePath()
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              amplitude.isFinite,
              rect.width > 12, rect.height > 8 else {
            return path
        }
        let ridgeThickness = max(1.4, min(amplitude, 2.8))
        let segments = max(4, min(16, Int((rect.width / 28).rounded())))
        let step = rect.width / CGFloat(segments)

        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        for index in 0..<segments {
            let x0 = rect.minX + CGFloat(index) * step
            let x1 = x0 + step
            let wave = CGFloat(0.45 + 0.55 * sin(Double(index) * 1.9 + 0.4))
            let peak = ridgeThickness * wave
            path.addQuadCurve(
                to: CGPoint(x: x1, y: rect.minY + ridgeThickness * 0.35),
                control: CGPoint(x: (x0 + x1) * 0.5, y: rect.minY + peak)
            )
        }
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }

    /// Fine crystalline frost tendrils tucked strictly into outer corners (`<= 28%` width)
    /// so central placeholder and typed text stay unobstructed.
    static func frostCornerBranches(in rect: CGRect, isLeadingBottom: Bool) -> [FrostBranch] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 28, rect.height >= 18 else {
            return []
        }
        let spanX = min(rect.width * 0.24, 34)
        let spanY = min(rect.height * 0.62, 26)
        let origin = isLeadingBottom
            ? CGPoint(x: rect.minX + 1, y: rect.maxY - 1)
            : CGPoint(x: rect.maxX - 1, y: rect.minY + 1)
        let dx: CGFloat = isLeadingBottom ? 1 : -1
        let dy: CGFloat = isLeadingBottom ? -1 : 1

        func pt(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + dx * spanX * ux, y: origin.y + dy * spanY * uy)
        }

        return [
            FrostBranch(start: pt(0, 0), end: pt(0.82, 0.72), lineWidth: 0.9),
            FrostBranch(start: pt(0.32, 0.28), end: pt(0.72, 0.16), lineWidth: 0.65),
            FrostBranch(start: pt(0.45, 0.40), end: pt(0.30, 0.86), lineWidth: 0.6),
            FrostBranch(start: pt(0.05, 0.22), end: pt(0.56, 0.95), lineWidth: 0.7),
            FrostBranch(start: pt(0.24, 0.56), end: pt(0.10, 0.92), lineWidth: 0.5),
            FrostBranch(start: pt(0.22, 0.04), end: pt(1.0, 0.34), lineWidth: 0.65),
            FrostBranch(start: pt(0.60, 0.18), end: pt(0.92, 0.58), lineWidth: 0.5),
        ]
    }

    static func ambientParticleSamples(
        in size: CGSize,
        at time: TimeInterval,
        count: Int,
        kind: SettingsWeatherEffectKind,
        reduceMotion: Bool
    ) -> [ParticleSample] {
        guard kind != .none,
              size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0 else {
            return []
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? heroTime : time
        let streak: CGFloat = switch kind {
        case .rain, .storm: 8
        default: 0
        }
        return (0..<count).map { index in
            let seed = Double(index)
            let cycle = kind == .rain || kind == .storm ? 2.4 + Double(index % 4) * 0.4 : 7.0 + Double(index % 4) * 1.5
            let offset = (seed * 0.317).truncatingRemainder(dividingBy: 1.0)
            let raw = (effectiveTime / cycle + offset).truncatingRemainder(dividingBy: 1.0)
            let progress = raw < 0 ? raw + 1 : raw
            let baseX = 0.04 + ((seed * 0.271).truncatingRemainder(dividingBy: 0.92))
            let sway = (kind == .rain || kind == .storm) ? 0.0 : sin(effectiveTime * 0.9 + seed * 1.8) * 8.0
            let x = size.width * CGFloat(baseX) + CGFloat(sway)
            let y = (kind == .sunny || kind == .clearNight)
                ? size.height * CGFloat(0.18 + 0.62 * ((seed * 0.43).truncatingRemainder(dividingBy: 1.0)))
                : size.height * CGFloat(-0.08 + progress * 1.16)
            let fade = min(min(progress / 0.16, 1), min((1 - progress) / 0.22, 1))
            let pulse = (kind == .sunny || kind == .clearNight)
                ? (0.45 + 0.55 * abs(sin(effectiveTime * 1.4 + seed * 1.7)))
                : fade
            let dotSize = CGFloat(1.6 + Double(index % 3) * 0.7)
            return ParticleSample(
                x: min(max(x, 0), size.width),
                y: min(max(y, 0), size.height),
                size: dotSize,
                opacity: 0.28 + 0.42 * max(0, pulse),
                streakLength: streak
            )
        }
    }
}

/// Static Metal-cached (`.drawingGroup()`) weather rim and delicate corner frost overlay for Settings inputs.
/// Consumes 0% CPU while idle or typing and leaves central text fully legible.
struct SettingsWeatherInputDecoration: View {
    var cornerRadius: CGFloat = 6
    var isCapsule: Bool = false
    var effectOverride: SettingsWeatherEffectKind? = nil

    @Environment(\.settingsWeatherEffect) private var environmentEffect
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var effect: SettingsWeatherEffectKind {
        effectOverride ?? environmentEffect
    }

    var body: some View {
        if effect != .none {
            let dark = colorScheme == .dark
            Canvas(opaque: false, rendersAsynchronously: false) { context, size in
                guard size.width >= 24, size.height >= 16 else { return }
                let rect = CGRect(origin: .zero, size: size)
                let radius = isCapsule ? size.height / 2 : cornerRadius
                let clipPath = Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
                context.clip(to: clipPath)

                switch effect {
                case .none:
                    break
                case .snow, .frost:
                    drawFrostDecoration(in: &context, rect: rect, dark: dark)
                case .rain, .storm:
                    drawRainDecoration(in: &context, rect: rect, dark: dark, storm: effect == .storm)
                case .sunny:
                    drawSunnyDecoration(in: &context, rect: rect, dark: dark)
                case .clearNight:
                    drawNightDecoration(in: &context, rect: rect, dark: dark)
                case .mist:
                    drawMistDecoration(in: &context, rect: rect, dark: dark)
                }
            }
            .drawingGroup()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func drawFrostDecoration(in context: inout GraphicsContext, rect: CGRect, dark: Bool) {
        let ridgeColor = dark
            ? Color(red: 0.72, green: 0.88, blue: 1.0).opacity(reduceTransparency ? 0.65 : 0.45)
            : Color(red: 0.34, green: 0.64, blue: 0.96).opacity(reduceTransparency ? 0.62 : 0.50)
        let ridgePath = Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.2))
        context.fill(ridgePath, with: .color(ridgeColor))

        let frostTint = dark
            ? Color(red: 0.76, green: 0.90, blue: 1.0)
            : Color(red: 0.40, green: 0.68, blue: 0.95)
        let washAlpha = reduceTransparency ? 0.08 : (dark ? 0.14 : 0.18)

        for cornerCenter in [CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)] {
            let washRadius = min(rect.width * 0.24, 38)
            context.fill(
                Path(ellipseIn: CGRect(
                    x: cornerCenter.x - washRadius,
                    y: cornerCenter.y - washRadius,
                    width: washRadius * 2,
                    height: washRadius * 2
                )),
                with: .radialGradient(
                    Gradient(colors: [frostTint.opacity(washAlpha), .clear]),
                    center: cornerCenter,
                    startRadius: 0,
                    endRadius: washRadius
                )
            )
        }

        let strokeAlpha = dark ? 0.36 : 0.42
        for isLeadingBottom in [true, false] {
            for branch in SettingsWeatherGeometry.frostCornerBranches(in: rect, isLeadingBottom: isLeadingBottom) {
                var path = Path()
                path.move(to: branch.start)
                path.addLine(to: branch.end)
                context.stroke(
                    path,
                    with: .color(frostTint.opacity(strokeAlpha)),
                    style: StrokeStyle(lineWidth: branch.lineWidth, lineCap: .round)
                )
            }
        }
    }

    private func drawRainDecoration(in context: inout GraphicsContext, rect: CGRect, dark: Bool, storm: Bool) {
        let tint = storm
            ? Color(red: 0.44, green: 0.54, blue: 0.92)
            : Color(red: 0.24, green: 0.64, blue: 0.98)
        let rim = Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1.8))
        context.fill(rim, with: .color(tint.opacity(dark ? 0.42 : 0.38)))
        for offset in [rect.minX + 10, rect.maxX - 18, rect.maxX - 8] {
            let drop = CGRect(x: offset, y: rect.minY + 2.2, width: 2.2, height: 3.4)
            context.fill(Path(ellipseIn: drop), with: .color(tint.opacity(dark ? 0.48 : 0.44)))
        }
    }

    private func drawSunnyDecoration(in context: inout GraphicsContext, rect: CGRect, dark: Bool) {
        let gold = Color(red: 1.0, green: 0.78, blue: 0.28)
        let glowCenter = CGPoint(x: rect.maxX - 4, y: rect.minY + 2)
        let radius = min(rect.width * 0.26, 36)
        context.fill(
            Path(ellipseIn: CGRect(
                x: glowCenter.x - radius,
                y: glowCenter.y - radius,
                width: radius * 2,
                height: radius * 2
            )),
            with: .radialGradient(
                Gradient(colors: [gold.opacity(dark ? 0.22 : 0.24), .clear]),
                center: glowCenter,
                startRadius: 0,
                endRadius: radius
            )
        )
        let rim = Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1.2))
        context.fill(rim, with: .color(gold.opacity(dark ? 0.34 : 0.30)))
    }

    private func drawNightDecoration(in context: inout GraphicsContext, rect: CGRect, dark: Bool) {
        let indigo = dark
            ? Color(red: 0.64, green: 0.78, blue: 1.0)
            : Color(red: 0.34, green: 0.48, blue: 0.88)
        let rim = Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: 1.2))
        context.fill(rim, with: .color(indigo.opacity(0.32)))
        for point in [CGPoint(x: rect.maxX - 10, y: rect.minY + 6), CGPoint(x: rect.maxX - 20, y: rect.minY + 11)] {
            context.fill(
                Path(ellipseIn: CGRect(x: point.x - 1.1, y: point.y - 1.1, width: 2.2, height: 2.2)),
                with: .color(indigo.opacity(0.55))
            )
        }
    }

    private func drawMistDecoration(in context: inout GraphicsContext, rect: CGRect, dark: Bool) {
        let mist = dark ? Color.white.opacity(0.10) : Color(white: 0.65).opacity(0.14)
        for center in [CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.maxX, y: rect.minY)] {
            let r = min(rect.width * 0.25, 34)
            context.fill(
                Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                with: .radialGradient(
                    Gradient(colors: [mist, .clear]),
                    center: center,
                    startRadius: 0,
                    endRadius: r
                )
            )
        }
    }
}

/// Sparse GPU-accelerated ambient weather motes drifting subtly in the top band of the Settings detail pane.
struct SettingsWeatherAmbientOverlay: View {
    var effectOverride: SettingsWeatherEffectKind? = nil
    var staticTime: TimeInterval? = nil

    @Environment(\.settingsWeatherEffect) private var environmentEffect
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var effect: SettingsWeatherEffectKind {
        effectOverride ?? environmentEffect
    }

    var body: some View {
        if effect != .none {
            Group {
                if reduceMotion || staticTime != nil {
                    staticAmbientCanvas
                } else {
                    SettingsWeatherEmitterView(effect: effect, isDark: colorScheme == .dark)
                }
            }
            .frame(height: 96)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private var staticAmbientCanvas: some View {
        let dark = colorScheme == .dark
        let tint: Color = switch effect {
        case .snow, .frost: dark ? Color(red: 0.78, green: 0.90, blue: 1.0) : Color(red: 0.36, green: 0.62, blue: 0.92)
        case .rain, .storm: dark ? Color(red: 0.56, green: 0.78, blue: 1.0) : Color(red: 0.22, green: 0.58, blue: 0.94)
        case .sunny: Color(red: 1.0, green: 0.78, blue: 0.30)
        case .clearNight: dark ? Color(red: 0.72, green: 0.84, blue: 1.0) : Color(red: 0.36, green: 0.50, blue: 0.88)
        case .mist: dark ? Color.white : Color(white: 0.55)
        case .none: .clear
        }
        let time = reduceMotion ? SettingsWeatherGeometry.heroTime : (staticTime ?? SettingsWeatherGeometry.heroTime)
        return Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            let samples = SettingsWeatherGeometry.ambientParticleSamples(
                in: size,
                at: time,
                count: 10,
                kind: effect,
                reduceMotion: reduceMotion
            )
            for sample in samples {
                if sample.streakLength > 0 {
                    var path = Path()
                    path.move(to: CGPoint(x: sample.x, y: sample.y))
                    path.addLine(to: CGPoint(x: sample.x - 1.5, y: sample.y + sample.streakLength))
                    context.stroke(
                        path,
                        with: .color(tint.opacity(sample.opacity)),
                        style: StrokeStyle(lineWidth: 1.0, lineCap: .round)
                    )
                } else {
                    context.fill(
                        Path(ellipseIn: CGRect(
                            x: sample.x - sample.size / 2,
                            y: sample.y - sample.size / 2,
                            width: sample.size,
                            height: sample.size
                        )),
                        with: .color(tint.opacity(sample.opacity))
                    )
                }
            }
        }
        .drawingGroup()
    }
}

@MainActor
private struct SettingsWeatherEmitterView: NSViewRepresentable {
    let effect: SettingsWeatherEffectKind
    let isDark: Bool

    func makeNSView(context: Context) -> SettingsWeatherEmitterHostView {
        SettingsWeatherEmitterHostView()
    }

    func updateNSView(_ view: SettingsWeatherEmitterHostView, context: Context) {
        view.configure(effect: effect, isDark: isDark)
    }

    static func dismantleNSView(_ view: SettingsWeatherEmitterHostView, coordinator: ()) {
        view.stop()
    }
}

@MainActor
private final class SettingsWeatherEmitterHostView: NSView {
    private let emitterLayer = CAEmitterLayer()
    private var lastEffect: SettingsWeatherEffectKind = .none
    private var lastIsDark = false
    private var lastSize: CGSize = .zero

    private static let dotSprite: CGImage? = makeCircleSprite(diameter: 8)
    private static let streakSprite: CGImage? = makeStreakSprite(width: 3, height: 18)

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.masksToBounds = true
        emitterLayer.renderMode = .unordered
        layer?.addSublayer(emitterLayer)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        if newWindow == nil { stop() }
    }

    override func layout() {
        super.layout()
        updateGeometry()
    }

    func configure(effect: SettingsWeatherEffectKind, isDark: Bool) {
        guard effect != .none else {
            stop()
            return
        }
        if effect != lastEffect || isDark != lastIsDark {
            lastEffect = effect
            lastIsDark = isDark
            emitterLayer.emitterCells = [makeCell(for: effect, isDark: isDark)]
        }
        emitterLayer.birthRate = 1
        updateGeometry()
    }

    private func updateGeometry() {
        guard bounds.width > 0, bounds.height > 0, lastSize != bounds.size else { return }
        lastSize = bounds.size
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitterLayer.frame = bounds
        emitterLayer.emitterShape = .line
        let isFloating = lastEffect == .sunny || lastEffect == .clearNight || lastEffect == .mist
        emitterLayer.emitterPosition = CGPoint(x: bounds.midX, y: isFloating ? bounds.midY : -4)
        emitterLayer.emitterSize = CGSize(width: bounds.width, height: isFloating ? bounds.height : 1)
        CATransaction.commit()
    }

    func stop() {
        emitterLayer.birthRate = 0
        lastEffect = .none
    }

    private func makeCell(for effect: SettingsWeatherEffectKind, isDark: Bool) -> CAEmitterCell {
        let cell = CAEmitterCell()
        switch effect {
        case .snow, .frost:
            cell.contents = Self.dotSprite
            cell.birthRate = 1.6
            cell.lifetime = 7.0
            cell.lifetimeRange = 2.0
            cell.velocity = 16
            cell.velocityRange = 8
            cell.emissionLongitude = .pi / 2
            cell.emissionRange = 0.35
            cell.xAcceleration = 3
            cell.scale = 0.30
            cell.scaleRange = 0.14
            cell.alphaSpeed = -0.11
            cell.color = (isDark
                ? NSColor(calibratedRed: 0.78, green: 0.90, blue: 1.0, alpha: 0.55)
                : NSColor(calibratedRed: 0.36, green: 0.62, blue: 0.92, alpha: 0.45)).cgColor
        case .rain, .storm:
            cell.contents = Self.streakSprite
            cell.birthRate = effect == .storm ? 3.8 : 2.6
            cell.lifetime = 1.8
            cell.velocity = 95
            cell.velocityRange = 20
            cell.emissionLongitude = .pi / 2 + 0.14
            cell.scale = 0.55
            cell.alphaSpeed = -0.45
            cell.color = (isDark
                ? NSColor(calibratedRed: 0.56, green: 0.78, blue: 1.0, alpha: 0.45)
                : NSColor(calibratedRed: 0.22, green: 0.58, blue: 0.94, alpha: 0.38)).cgColor
        case .sunny:
            cell.contents = Self.dotSprite
            cell.birthRate = 0.9
            cell.lifetime = 6.0
            cell.velocity = 6
            cell.velocityRange = 4
            cell.emissionRange = .pi
            cell.scale = 0.32
            cell.alphaSpeed = -0.14
            cell.color = NSColor(calibratedRed: 1.0, green: 0.78, blue: 0.30, alpha: isDark ? 0.36 : 0.32).cgColor
        case .clearNight:
            cell.contents = Self.dotSprite
            cell.birthRate = 0.8
            cell.lifetime = 6.0
            cell.velocity = 3
            cell.emissionRange = .pi
            cell.scale = 0.26
            cell.alphaSpeed = -0.14
            cell.color = (isDark
                ? NSColor(calibratedRed: 0.72, green: 0.84, blue: 1.0, alpha: 0.42)
                : NSColor(calibratedRed: 0.36, green: 0.50, blue: 0.88, alpha: 0.30)).cgColor
        case .mist, .none:
            cell.contents = Self.dotSprite
            cell.birthRate = 0.5
            cell.lifetime = 7.0
            cell.velocity = 5
            cell.emissionLongitude = 0
            cell.scale = 0.38
            cell.alphaSpeed = -0.12
            cell.color = (isDark
                ? NSColor(white: 1.0, alpha: 0.16)
                : NSColor(white: 0.55, alpha: 0.16)).cgColor
        }
        return cell
    }

    private static func makeCircleSprite(diameter: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: diameter,
            height: diameter,
            bitsPerComponent: 8,
            bytesPerRow: diameter * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 0, y: 0, width: diameter, height: diameter))
        return ctx.makeImage()
    }

    private static func makeStreakSprite(width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
        ctx.fill(CGRect(x: 1, y: 0, width: 1, height: height))
        return ctx.makeImage()
    }
}
