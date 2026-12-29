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

    static func resolve(
        from snapshot: WeatherSnapshot?,
        weatherEnabled: Bool,
        debugOverride: SettingsWeatherEffectKind? = nil
    ) -> SettingsWeatherEffectKind {
        if let debugOverride { return debugOverride }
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

/// Debug-only environment override (`ZISLA_DEBUG_SETTINGS_WEATHER`) for previewing Settings weather trims.
enum SettingsWeatherDebug {
    static let overrideEffect: SettingsWeatherEffectKind? = {
        #if DEBUG
            effect(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)
        #else
            nil
        #endif
    }()

    static func effect(environment: [String: String], isDebugBuild: Bool) -> SettingsWeatherEffectKind? {
        guard isDebugBuild,
              let raw = environment["ZISLA_DEBUG_SETTINGS_WEATHER"]?
                  .trimmingCharacters(in: .whitespacesAndNewlines)
                  .lowercased(),
              !raw.isEmpty else {
            return nil
        }
        return switch raw {
        case "snow": .snow
        case "frost": .frost
        case "rain": .rain
        case "storm": .storm
        case "sunny": .sunny
        case "clearnight", "clear-night", "night": .clearNight
        case "mist": .mist
        case "none": SettingsWeatherEffectKind.none
        default: nil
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

    /// Soft wavy snow/frost cap hugging the top rim of an input box or capsule search field.
    static func topRidgePath(in rect: CGRect, amplitude: CGFloat = 2.0, isCapsule: Bool = false) -> CGPath {
        let path = CGMutablePath()
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              amplitude.isFinite,
              rect.width > 12, rect.height > 8 else {
            return path
        }
        let horizontalInset: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let spanWidth = rect.width - horizontalInset * 2
        guard spanWidth > 8 else { return path }

        let startX = rect.minX + horizontalInset
        let endX = rect.maxX - horizontalInset
        let ridgeThickness = max(1.8, min(amplitude, 3.4))
        let segments = max(4, min(16, Int((spanWidth / 28).rounded())))
        let step = spanWidth / CGFloat(segments)

        path.move(to: CGPoint(x: startX, y: rect.minY))
        for index in 0..<segments {
            let x0 = startX + CGFloat(index) * step
            let x1 = x0 + step
            let wave = CGFloat(0.45 + 0.55 * sin(Double(index) * 1.9 + 0.4))
            let peak = ridgeThickness * wave
            path.addQuadCurve(
                to: CGPoint(x: x1, y: rect.minY + ridgeThickness * 0.35),
                control: CGPoint(x: (x0 + x1) * 0.5, y: rect.minY + peak)
            )
        }
        path.addLine(to: CGPoint(x: endX, y: rect.minY))
        path.closeSubpath()
        return path
    }

    /// Fine crystalline frost tendrils tucked strictly into outer corners (`<= 28%` width)
    /// so central placeholder and typed text stay unobstructed.
    static func frostCornerBranches(
        in rect: CGRect,
        isLeadingBottom: Bool,
        isCapsule: Bool = false
    ) -> [FrostBranch] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 28, rect.height >= 18 else {
            return []
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 1
        let insetY: CGFloat = isCapsule ? 1.5 : 1
        let maxOuterSpan = max(0, rect.width * 0.28 - insetX)
        let spanX = min(rect.width * 0.24, 34, maxOuterSpan)
        let spanY = min(rect.height * 0.62, 26)
        let origin = isLeadingBottom
            ? CGPoint(x: rect.minX + insetX, y: rect.maxY - insetY)
            : CGPoint(x: rect.maxX - insetX, y: rect.minY + insetY)
        let dx: CGFloat = isLeadingBottom ? 1 : -1
        let dy: CGFloat = isLeadingBottom ? -1 : 1

        func pt(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + dx * spanX * ux, y: origin.y + dy * spanY * uy)
        }

        return [
            FrostBranch(start: pt(0, 0), end: pt(0.82, 0.72), lineWidth: 1.0),
            FrostBranch(start: pt(0.32, 0.28), end: pt(0.72, 0.16), lineWidth: 0.75),
            FrostBranch(start: pt(0.45, 0.40), end: pt(0.30, 0.86), lineWidth: 0.7),
            FrostBranch(start: pt(0.05, 0.22), end: pt(0.56, 0.95), lineWidth: 0.75),
            FrostBranch(start: pt(0.24, 0.56), end: pt(0.10, 0.92), lineWidth: 0.6),
            FrostBranch(start: pt(0.22, 0.04), end: pt(1.0, 0.34), lineWidth: 0.75),
            FrostBranch(start: pt(0.60, 0.18), end: pt(0.92, 0.58), lineWidth: 0.6),
            FrostBranch(start: pt(0.58, 0.50), end: pt(0.94, 0.72), lineWidth: 0.55),
            FrostBranch(start: pt(0.74, 0.28), end: pt(0.96, 0.18), lineWidth: 0.5),
            FrostBranch(start: pt(0.36, 0.68), end: pt(0.64, 0.90), lineWidth: 0.5),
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

/// Pure SwiftUI vector weather rim and delicate corner frost overlay for Settings inputs.
/// Avoids `.drawingGroup()` / offscreen Metal backing so macOS 26 `.glassEffect()` stays stable.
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
        let dark = colorScheme == .dark
        GeometryReader { proxy in
            let size = proxy.size
            if effect == .none || size.width < 24 || size.height < 16 {
                Color.clear
            } else {
                let rect = CGRect(origin: .zero, size: size)
                ZStack {
                    switch effect {
                    case .none:
                        Color.clear
                    case .snow, .frost:
                        frostDecoration(in: rect, dark: dark)
                    case .rain, .storm:
                        rainDecoration(in: rect, dark: dark, storm: effect == .storm)
                    case .sunny:
                        sunnyDecoration(in: rect, dark: dark)
                    case .clearNight:
                        nightDecoration(in: rect, dark: dark)
                    case .mist:
                        mistDecoration(in: rect, dark: dark)
                    }
                }
                .clipShape(
                    isCapsule
                        ? AnyShape(Capsule())
                        : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                )
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func frostDecoration(in rect: CGRect, dark: Bool) -> some View {
        let ridgeGradient = LinearGradient(
            colors: dark
                ? [
                    Color(red: 0.56, green: 0.82, blue: 1.0).opacity(reduceTransparency ? 0.82 : 0.66),
                    Color(red: 0.80, green: 0.93, blue: 1.0).opacity(reduceTransparency ? 0.82 : 0.66),
                ]
                : [
                    Color(red: 0.32, green: 0.64, blue: 0.98).opacity(reduceTransparency ? 0.88 : 0.78),
                    Color(red: 0.68, green: 0.88, blue: 1.0).opacity(reduceTransparency ? 0.88 : 0.78),
                ],
            startPoint: .top,
            endPoint: .bottom
        )
        let frostTint = dark
            ? Color(red: 0.78, green: 0.92, blue: 1.0)
            : Color(red: 0.36, green: 0.66, blue: 0.98)
        let washAlpha = reduceTransparency ? 0.12 : (dark ? 0.22 : 0.28)
        let strokeAlpha = dark ? 0.58 : 0.66
        let washRadius = min(rect.width * 0.24, 38)
        let leadingBranches = SettingsWeatherGeometry.frostCornerBranches(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
        let trailingBranches = SettingsWeatherGeometry.frostCornerBranches(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0

        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 3.0, isCapsule: isCapsule))
                .fill(ridgeGradient)

            cornerGlow(
                center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY),
                radius: washRadius,
                color: frostTint.opacity(washAlpha)
            )
            cornerGlow(
                center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY),
                radius: washRadius,
                color: frostTint.opacity(washAlpha)
            )

            ForEach(Array((leadingBranches + trailingBranches).enumerated()), id: \.offset) { _, branch in
                Path { path in
                    path.move(to: branch.start)
                    path.addLine(to: branch.end)
                }
                .stroke(
                    frostTint.opacity(strokeAlpha),
                    style: StrokeStyle(lineWidth: branch.lineWidth, lineCap: .round)
                )
            }
        }
    }

    private func rainDecoration(in rect: CGRect, dark: Bool, storm: Bool) -> some View {
        let tint = storm
            ? Color(red: 0.44, green: 0.54, blue: 0.92)
            : Color(red: 0.24, green: 0.64, blue: 0.98)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.2)
        let dropOffsets = [rect.minX + insetX + 10, rect.maxX - insetX - 18, rect.maxX - insetX - 8]
        return ZStack(alignment: .topLeading) {
            Path(rimRect).fill(tint.opacity(dark ? 0.58 : 0.62))
            ForEach(Array(dropOffsets.enumerated()), id: \.offset) { _, x in
                Path(ellipseIn: CGRect(x: x, y: rect.minY + 2.6, width: 2.6, height: 4.0))
                    .fill(tint.opacity(dark ? 0.64 : 0.68))
            }
        }
    }

    private func sunnyDecoration(in rect: CGRect, dark: Bool) -> some View {
        let gold = Color(red: 1.0, green: 0.78, blue: 0.28)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let glowCenter = CGPoint(x: rect.maxX - insetX - 4, y: rect.minY + 2)
        let radius = min(rect.width * 0.26, 36)
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.2)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: glowCenter, radius: radius, color: gold.opacity(dark ? 0.28 : 0.32))
            Path(rimRect).fill(gold.opacity(dark ? 0.52 : 0.55))
        }
    }

    private func nightDecoration(in rect: CGRect, dark: Bool) -> some View {
        let indigo = dark
            ? Color(red: 0.64, green: 0.78, blue: 1.0)
            : Color(red: 0.34, green: 0.48, blue: 0.88)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.0)
        let stars = [CGPoint(x: rect.maxX - insetX - 10, y: rect.minY + 6), CGPoint(x: rect.maxX - insetX - 20, y: rect.minY + 11)]
        return ZStack(alignment: .topLeading) {
            Path(rimRect).fill(indigo.opacity(dark ? 0.48 : 0.52))
            ForEach(Array(stars.enumerated()), id: \.offset) { _, point in
                Path(ellipseIn: CGRect(x: point.x - 1.3, y: point.y - 1.3, width: 2.6, height: 2.6))
                    .fill(indigo.opacity(0.76))
            }
        }
    }

    private func mistDecoration(in rect: CGRect, dark: Bool) -> some View {
        let mist = dark ? Color.white.opacity(0.20) : Color(white: 0.62).opacity(0.24)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 1.8)
        let radius = min(rect.width * 0.25, 34)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: CGPoint(x: rect.minX + insetX, y: rect.maxY), radius: radius, color: mist)
            cornerGlow(center: CGPoint(x: rect.maxX - insetX, y: rect.minY), radius: radius, color: mist)
            Path(rimRect).fill(mist)
        }
    }

    private func cornerGlow(center: CGPoint, radius: CGFloat, color: Color) -> some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [color, .clear],
                    center: .center,
                    startRadius: 0,
                    endRadius: radius
                )
            )
            .frame(width: radius * 2, height: radius * 2)
            .position(center)
    }
}

/// Sparse pure-SwiftUI ambient weather motes drifting subtly in the top band of the Settings detail pane.
/// Avoids AppKit `CAEmitterLayer` / `.drawingGroup()` overlays over `SettingsSplitView` glass surfaces.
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
                    ambientCanvas(at: reduceMotion ? SettingsWeatherGeometry.heroTime : (staticTime ?? SettingsWeatherGeometry.heroTime))
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                        ambientCanvas(at: context.date.timeIntervalSinceReferenceDate)
                    }
                }
            }
            .frame(height: 96)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func ambientCanvas(at time: TimeInterval) -> some View {
        let dark = colorScheme == .dark
        let tint: Color = switch effect {
        case .snow, .frost: dark ? Color(red: 0.78, green: 0.90, blue: 1.0) : Color(red: 0.36, green: 0.62, blue: 0.92)
        case .rain, .storm: dark ? Color(red: 0.56, green: 0.78, blue: 1.0) : Color(red: 0.22, green: 0.58, blue: 0.94)
        case .sunny: Color(red: 1.0, green: 0.78, blue: 0.30)
        case .clearNight: dark ? Color(red: 0.72, green: 0.84, blue: 1.0) : Color(red: 0.36, green: 0.50, blue: 0.88)
        case .mist: dark ? Color.white : Color(white: 0.55)
        case .none: .clear
        }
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
    }
}
