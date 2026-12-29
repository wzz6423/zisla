import SwiftUI
import ZislaCore
import ZislaKit

/// Live weather and seasonal atmospheric accent applied to Settings inputs and bottom ambient band.
enum SettingsWeatherEffectKind: Equatable, Sendable {
    case none
    case snow
    case frost
    case rain
    case storm
    case sunny
    case clearNight
    case mist
    case spring
    case summer
    case autumn

    static func forSeason(_ season: IslandSeason) -> SettingsWeatherEffectKind {
        switch season {
        case .spring: .spring
        case .summer: .summer
        case .autumn: .autumn
        case .winter: .frost
        }
    }

    /// Resolves ambient Settings particles strictly from live weather (or explicit weather debug override).
    static func resolveLiveWeather(
        from snapshot: WeatherSnapshot?,
        weatherEnabled: Bool,
        weatherDebugOverride: SettingsWeatherEffectKind? = nil
    ) -> SettingsWeatherEffectKind {
        if let weatherDebugOverride { return weatherDebugOverride }
        guard weatherEnabled, let snapshot else { return .none }
        switch snapshot.condition.symbolName {
        case "snowflake", "cloud.snow.fill", "cloud.sleet.fill", "cloud.hail.fill":
            return .snow
        case "cloud.bolt.rain.fill":
            return .storm
        case "cloud.drizzle.fill", "cloud.rain.fill", "cloud.heavyrain.fill":
            return .rain
        case "cloud.fog.fill", "cloud.fill":
            return .mist
        case "sun.max.fill", "cloud.sun.fill":
            return .sunny
        case "moon.stars.fill", "moon.fill", "cloud.moon.fill":
            return .clearNight
        default:
            return .none
        }
    }

    /// Resolves Settings input rim/corner trims from live weather plus seasonal scenery fallbacks.
    static func resolveInputDecoration(
        from snapshot: WeatherSnapshot?,
        weatherEnabled: Bool,
        scenerySeason: IslandSeason? = nil,
        sceneryEnabled: Bool = false,
        sceneryDebugOverride: IslandSceneryDebug.Override? = nil,
        weatherDebugOverride: SettingsWeatherEffectKind? = nil
    ) -> SettingsWeatherEffectKind {
        if let weatherDebugOverride { return weatherDebugOverride }
        if sceneryDebugOverride != nil, let scenerySeason {
            return forSeason(scenerySeason)
        }
        if weatherEnabled, let snapshot {
            switch snapshot.condition.symbolName {
            case "snowflake", "cloud.snow.fill", "cloud.sleet.fill", "cloud.hail.fill":
                return .snow
            case "cloud.bolt.rain.fill":
                return .storm
            case "cloud.drizzle.fill", "cloud.rain.fill", "cloud.heavyrain.fill":
                return .rain
            case "cloud.fog.fill", "cloud.fill":
                if snapshot.temperature <= 0 { return .frost }
                return .mist
            case "moon.stars.fill", "moon.fill", "cloud.moon.fill":
                if snapshot.temperature <= 0 { return .frost }
            case "sun.max.fill", "cloud.sun.fill":
                if snapshot.temperature <= 0 { return .frost }
            default:
                break
            }
        }
        if sceneryEnabled, let scenerySeason {
            return forSeason(scenerySeason)
        }
        if weatherEnabled, let snapshot {
            switch snapshot.condition.symbolName {
            case "sun.max.fill", "cloud.sun.fill":
                return .sunny
            case "moon.stars.fill", "moon.fill", "cloud.moon.fill":
                return .clearNight
            default:
                return .none
            }
        }
        return .none
    }
}

/// Debug-only environment override (`ZISLA_DEBUG_SETTINGS_WEATHER`) for previewing Settings weather & seasonal trims.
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
        case "frost", "winter": .frost
        case "rain": .rain
        case "storm": .storm
        case "sunny": .sunny
        case "clearnight", "clear-night", "night": .clearNight
        case "mist": .mist
        case "spring": .spring
        case "summer": .summer
        case "autumn": .autumn
        case "none": SettingsWeatherEffectKind.none
        default: nil
        }
    }
}

private struct SettingsWeatherEffectKey: EnvironmentKey {
    static let defaultValue: SettingsWeatherEffectKind = .none
}

private struct SettingsInputDecorationKey: EnvironmentKey {
    static let defaultValue: SettingsWeatherEffectKind = .none
}

extension EnvironmentValues {
    var settingsWeatherEffect: SettingsWeatherEffectKind {
        get { self[SettingsWeatherEffectKey.self] }
        set { self[SettingsWeatherEffectKey.self] = newValue }
    }

    var settingsInputDecoration: SettingsWeatherEffectKind {
        get { self[SettingsInputDecorationKey.self] }
        set { self[SettingsInputDecorationKey.self] = newValue }
    }
}

/// Pure, deterministic geometry for weather- and season-reactive input corner trims and ambient motes.
enum SettingsWeatherGeometry {
    struct FrostBranch: Equatable, Sendable {
        let start: CGPoint
        let end: CGPoint
        let lineWidth: CGFloat
    }

    struct LeafAccent: Equatable, Sendable {
        let center: CGPoint
        let size: CGSize
        let rotationRadians: Double
        let isSecondary: Bool
    }

    struct ParticleSample: Equatable, Sendable {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let opacity: Double
        let streakLength: CGFloat
        let rotationRadians: Double
    }

    static let heroTime: TimeInterval = 3.2
    /// Bottom 1/5–1/4 band height relative to `SettingsWindowLayout.height` (680pt).
    static let ambientBandHeight: CGFloat = 148

    /// Soft wavy cap hugging the top rim of an input box or capsule search field.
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
        let ridgeThickness = max(1.8, min(amplitude, 4.0))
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
        let spanX = min(rect.width * 0.22, 30, maxOuterSpan)
        let spanY = min(rect.height * 0.58, 24)
        let origin = isLeadingBottom
            ? CGPoint(x: rect.minX + insetX, y: rect.maxY - insetY)
            : CGPoint(x: rect.maxX - insetX, y: rect.minY + insetY)
        let dx: CGFloat = isLeadingBottom ? 1 : -1
        let dy: CGFloat = isLeadingBottom ? -1 : 1

        func pt(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + dx * spanX * ux, y: origin.y + dy * spanY * uy)
        }

        return [
            FrostBranch(start: pt(0, 0), end: pt(0.82, 0.72), lineWidth: 1.10),
            FrostBranch(start: pt(0.32, 0.28), end: pt(0.72, 0.16), lineWidth: 0.85),
            FrostBranch(start: pt(0.45, 0.40), end: pt(0.30, 0.86), lineWidth: 0.80),
            FrostBranch(start: pt(0.05, 0.22), end: pt(0.56, 0.95), lineWidth: 0.90),
            FrostBranch(start: pt(0.24, 0.56), end: pt(0.10, 0.92), lineWidth: 0.72),
            FrostBranch(start: pt(0.22, 0.04), end: pt(1.0, 0.34), lineWidth: 0.90),
            FrostBranch(start: pt(0.60, 0.18), end: pt(0.92, 0.58), lineWidth: 0.76),
            FrostBranch(start: pt(0.58, 0.50), end: pt(0.94, 0.72), lineWidth: 0.70),
            FrostBranch(start: pt(0.74, 0.28), end: pt(0.96, 0.18), lineWidth: 0.70),
            FrostBranch(start: pt(0.36, 0.68), end: pt(0.64, 0.90), lineWidth: 0.72),
        ]
    }

    /// Corner petals or leaves bounded strictly inside outer `<= 28%` width.
    static func seasonalCornerAccents(
        in rect: CGRect,
        isLeadingBottom: Bool,
        isCapsule: Bool = false
    ) -> [LeafAccent] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 28, rect.height >= 18 else {
            return []
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 4
        let insetY: CGFloat = isCapsule ? 5 : 4
        let maxOuterSpan = max(0, rect.width * 0.26 - insetX)
        let spanX = min(rect.width * 0.20, 26, maxOuterSpan)
        let spanY = min(rect.height * 0.54, 18)
        let origin = isLeadingBottom
            ? CGPoint(x: rect.minX + insetX, y: rect.maxY - insetY)
            : CGPoint(x: rect.maxX - insetX, y: rect.minY + insetY)
        let dx: CGFloat = isLeadingBottom ? 1 : -1
        let dy: CGFloat = isLeadingBottom ? -1 : 1

        func pt(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
            CGPoint(x: origin.x + dx * spanX * ux, y: origin.y + dy * spanY * uy)
        }

        return [
            LeafAccent(center: pt(0.18, 0.16), size: CGSize(width: 8.2, height: 5.4), rotationRadians: -0.45 * Double(dx), isSecondary: false),
            LeafAccent(center: pt(0.56, 0.28), size: CGSize(width: 6.4, height: 4.2), rotationRadians: 0.35 * Double(dx), isSecondary: true),
            LeafAccent(center: pt(0.34, 0.66), size: CGSize(width: 5.8, height: 4.0), rotationRadians: -0.82 * Double(dx), isSecondary: false),
            LeafAccent(center: pt(0.84, 0.18), size: CGSize(width: 4.8, height: 3.4), rotationRadians: 0.65 * Double(dx), isSecondary: true),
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
        return (0..<count).map { index in
            let seed = Double(index)
            let cycle = kind == .rain || kind == .storm ? 2.2 + Double(index % 4) * 0.35 : 7.0 + Double(index % 4) * 1.5
            let offset = (seed * 0.317).truncatingRemainder(dividingBy: 1.0)
            let raw = (effectiveTime / cycle + offset).truncatingRemainder(dividingBy: 1.0)
            let progress = raw < 0 ? raw + 1 : raw
            let baseX = 0.04 + ((seed * 0.271).truncatingRemainder(dividingBy: 0.92))
            let sway: Double = switch kind {
            case .rain, .storm:
                0.0
            case .sunny, .clearNight, .mist, .frost:
                sin(effectiveTime * 0.7 + seed * 1.8) * 4.0
            default:
                sin(effectiveTime * 0.9 + seed * 1.8) * 8.0
            }
            let x = size.width * CGFloat(baseX) + CGFloat(sway)
            let y: CGFloat = switch kind {
            case .sunny, .clearNight, .mist, .frost:
                size.height * CGFloat(0.24 + 0.66 * ((seed * 0.43).truncatingRemainder(dividingBy: 1.0)))
            case .summer:
                size.height * CGFloat(0.92 - progress * 0.84) + CGFloat(cos(effectiveTime * 1.2 + seed) * 5.0)
            default:
                size.height * CGFloat(0.02 + progress * 0.96)
            }
            let clampedY = min(max(y, 0), size.height)
            let normalizedY = Double(clampedY / size.height)
            // Softly fade particles in near the top of the bottom strip without an extra compositing mask.
            let topFade = min(max((normalizedY - 0.08) / 0.26, 0.0), 1.0)
            let fade = min(min(progress / 0.14, 1), min((1 - progress) / 0.18, 1))
            let pulse = (kind == .sunny || kind == .clearNight || kind == .summer || kind == .frost)
                ? (0.42 + 0.58 * abs(sin(effectiveTime * 1.35 + seed * 1.7)))
                : fade
            let particleSize = CGFloat(3.0 + Double(index % 4) * 0.65)
            let streak: CGFloat = switch kind {
            case .rain, .storm: CGFloat(8.0 + Double(index % 3) * 1.5)
            default: 0
            }
            let direction = index.isMultiple(of: 2) ? 1.0 : -1.0
            let rotation: Double = switch kind {
            case .snow, .spring, .autumn:
                effectiveTime * 0.6 * direction + seed * 0.9
            default:
                sin(effectiveTime * 0.9 + seed) * 0.18
            }
            return ParticleSample(
                x: min(max(x, 0), size.width),
                y: clampedY,
                size: particleSize,
                opacity: (0.28 + 0.38 * max(0, pulse)) * topFade,
                streakLength: streak,
                rotationRadians: rotation
            )
        }
    }
}

/// Pure SwiftUI vector weather and seasonal rim/corner overlay for Settings inputs.
/// Avoids `.drawingGroup()` / offscreen Metal backing so macOS 26 `.glassEffect()` stays stable.
struct SettingsWeatherInputDecoration: View {
    var cornerRadius: CGFloat = 6
    var isCapsule: Bool = false
    var effectOverride: SettingsWeatherEffectKind? = nil

    @Environment(\.settingsInputDecoration) private var environmentEffect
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
                    case .spring:
                        springDecoration(in: rect, dark: dark)
                    case .summer:
                        summerDecoration(in: rect, dark: dark)
                    case .autumn:
                        autumnDecoration(in: rect, dark: dark)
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
                    Color(red: 0.56, green: 0.82, blue: 1.0).opacity(reduceTransparency ? 0.86 : 0.72),
                    Color(red: 0.82, green: 0.94, blue: 1.0).opacity(reduceTransparency ? 0.86 : 0.72),
                ]
                : [
                    Color(red: 0.28, green: 0.62, blue: 0.98).opacity(reduceTransparency ? 0.90 : 0.82),
                    Color(red: 0.68, green: 0.89, blue: 1.0).opacity(reduceTransparency ? 0.90 : 0.82),
                ],
            startPoint: .top,
            endPoint: .bottom
        )
        let frostTint = dark
            ? Color(red: 0.80, green: 0.93, blue: 1.0)
            : Color(red: 0.34, green: 0.65, blue: 0.98)
        let washAlpha = reduceTransparency ? 0.14 : (dark ? 0.24 : 0.30)
        let strokeAlpha = dark ? 0.62 : 0.70
        let washRadius = min(rect.width * 0.28, 44)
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

    private func springDecoration(in rect: CGRect, dark: Bool) -> some View {
        let blossomPink = Color(red: 0.98, green: 0.56, blue: 0.72)
        let blush = Color(red: 1.0, green: 0.78, blue: 0.86)
        let leafGreen = Color(red: 0.42, green: 0.78, blue: 0.46)
        let ridgeGradient = LinearGradient(
            colors: [blossomPink.opacity(dark ? 0.68 : 0.78), blush.opacity(dark ? 0.58 : 0.72)],
            startPoint: .top,
            endPoint: .bottom
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let washRadius = min(rect.width * 0.26, 40)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
            + SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.8, isCapsule: isCapsule))
                .fill(ridgeGradient)
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius, color: blossomPink.opacity(dark ? 0.24 : 0.28))
            cornerGlow(center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY), radius: washRadius, color: blush.opacity(dark ? 0.22 : 0.28))
            ForEach(Array(accents.enumerated()), id: \.offset) { _, accent in
                if accent.isSecondary {
                    Ellipse()
                        .fill(leafGreen.opacity(dark ? 0.72 : 0.76))
                        .frame(width: accent.size.width, height: accent.size.height)
                        .rotationEffect(.radians(accent.rotationRadians))
                        .position(accent.center)
                } else {
                    miniBlossom(size: accent.size.width, color: blossomPink.opacity(dark ? 0.82 : 0.86))
                        .position(accent.center)
                }
            }
        }
    }

    private func summerDecoration(in rect: CGRect, dark: Bool) -> some View {
        let emerald = Color(red: 0.24, green: 0.76, blue: 0.50)
        let sunlitGold = Color(red: 0.98, green: 0.84, blue: 0.32)
        let ridgeGradient = LinearGradient(
            colors: [emerald.opacity(dark ? 0.64 : 0.72), sunlitGold.opacity(dark ? 0.56 : 0.64)],
            startPoint: .leading,
            endPoint: .trailing
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let washRadius = min(rect.width * 0.26, 40)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
            + SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.6, isCapsule: isCapsule))
                .fill(ridgeGradient)
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius, color: emerald.opacity(dark ? 0.24 : 0.28))
            cornerGlow(center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY), radius: washRadius, color: sunlitGold.opacity(dark ? 0.26 : 0.30))
            ForEach(Array(accents.enumerated()), id: \.offset) { _, accent in
                if accent.isSecondary {
                    Circle()
                        .fill(sunlitGold.opacity(0.88))
                        .frame(width: 4.4, height: 4.4)
                        .shadow(color: sunlitGold.opacity(0.55), radius: 2.5)
                        .position(accent.center)
                } else {
                    Ellipse()
                        .fill(emerald.opacity(dark ? 0.76 : 0.80))
                        .frame(width: accent.size.width, height: accent.size.height)
                        .rotationEffect(.radians(accent.rotationRadians))
                        .position(accent.center)
                }
            }
        }
    }

    private func autumnDecoration(in rect: CGRect, dark: Bool) -> some View {
        let amber = Color(red: 0.94, green: 0.56, blue: 0.16)
        let crimson = Color(red: 0.86, green: 0.28, blue: 0.18)
        let ridgeGradient = LinearGradient(
            colors: [amber.opacity(dark ? 0.68 : 0.76), crimson.opacity(dark ? 0.60 : 0.68)],
            startPoint: .top,
            endPoint: .bottom
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let washRadius = min(rect.width * 0.26, 40)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: true, isCapsule: isCapsule)
            + SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isLeadingBottom: false, isCapsule: isCapsule)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.8, isCapsule: isCapsule))
                .fill(ridgeGradient)
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius, color: amber.opacity(dark ? 0.24 : 0.28))
            cornerGlow(center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY), radius: washRadius, color: crimson.opacity(dark ? 0.22 : 0.26))
            ForEach(Array(accents.enumerated()), id: \.offset) { _, accent in
                Ellipse()
                    .fill((accent.isSecondary ? crimson : amber).opacity(dark ? 0.78 : 0.82))
                    .frame(width: accent.size.width, height: accent.size.height)
                    .rotationEffect(.radians(accent.rotationRadians))
                    .position(accent.center)
            }
        }
    }

    private func miniBlossom(size: CGFloat, color: Color) -> some View {
        let petal = size * 0.42
        return ZStack {
            ForEach(0..<5, id: \.self) { index in
                let angle = Double(index) * (.pi * 2.0 / 5.0)
                Circle()
                    .fill(color)
                    .frame(width: petal, height: petal)
                    .offset(x: CGFloat(cos(angle)) * petal * 0.56, y: CGFloat(sin(angle)) * petal * 0.56)
            }
            Circle()
                .fill(Color(red: 1.0, green: 0.92, blue: 0.54))
                .frame(width: petal * 0.55, height: petal * 0.55)
        }
    }

    private func rainDecoration(in rect: CGRect, dark: Bool, storm: Bool) -> some View {
        let tint = storm
            ? Color(red: 0.44, green: 0.54, blue: 0.92)
            : Color(red: 0.24, green: 0.64, blue: 0.98)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.8)
        let dropOffsets = [rect.minX + insetX + 10, rect.maxX - insetX - 20, rect.maxX - insetX - 9]
        return ZStack(alignment: .topLeading) {
            Path(rimRect).fill(tint.opacity(dark ? 0.64 : 0.68))
            ForEach(Array(dropOffsets.enumerated()), id: \.offset) { _, x in
                Path(ellipseIn: CGRect(x: x, y: rect.minY + 3.0, width: 3.0, height: 4.8))
                    .fill(tint.opacity(dark ? 0.70 : 0.74))
            }
        }
    }

    private func sunnyDecoration(in rect: CGRect, dark: Bool) -> some View {
        let gold = Color(red: 1.0, green: 0.78, blue: 0.28)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let glowCenter = CGPoint(x: rect.maxX - insetX - 4, y: rect.minY + 2)
        let radius = min(rect.width * 0.28, 42)
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.6)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: glowCenter, radius: radius, color: gold.opacity(dark ? 0.32 : 0.38))
            Path(rimRect).fill(gold.opacity(dark ? 0.58 : 0.62))
        }
    }

    private func nightDecoration(in rect: CGRect, dark: Bool) -> some View {
        let indigo = dark
            ? Color(red: 0.64, green: 0.78, blue: 1.0)
            : Color(red: 0.34, green: 0.48, blue: 0.88)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.4)
        let stars = [CGPoint(x: rect.maxX - insetX - 10, y: rect.minY + 7), CGPoint(x: rect.maxX - insetX - 22, y: rect.minY + 12)]
        return ZStack(alignment: .topLeading) {
            Path(rimRect).fill(indigo.opacity(dark ? 0.54 : 0.58))
            ForEach(Array(stars.enumerated()), id: \.offset) { _, point in
                Path(ellipseIn: CGRect(x: point.x - 1.6, y: point.y - 1.6, width: 3.2, height: 3.2))
                    .fill(indigo.opacity(0.82))
            }
        }
    }

    private func mistDecoration(in rect: CGRect, dark: Bool) -> some View {
        let mist = dark ? Color.white.opacity(0.24) : Color(white: 0.60).opacity(0.28)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.32, 11) : 0
        let rimRect = CGRect(x: rect.minX + insetX, y: rect.minY, width: max(0, rect.width - insetX * 2), height: 2.4)
        let radius = min(rect.width * 0.26, 38)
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

/// Pure-SwiftUI live weather particles drifting across the bottom 1/5–1/4 band of Settings panes.
/// Avoids AppKit `CAEmitterLayer` / `.drawingGroup()` overlays over `SettingsSplitView` glass surfaces.
struct SettingsWeatherAmbientOverlay: View {
    var effectOverride: SettingsWeatherEffectKind? = nil
    var staticTime: TimeInterval? = nil
    var height: CGFloat = SettingsWeatherGeometry.ambientBandHeight
    var particleCount: Int = 11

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
            .frame(height: height)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func ambientCanvas(at time: TimeInterval) -> some View {
        let dark = colorScheme == .dark
        return Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            let samples = SettingsWeatherGeometry.ambientParticleSamples(
                in: size,
                at: time,
                count: particleCount,
                kind: effect,
                reduceMotion: reduceMotion
            )
            for (index, sample) in samples.enumerated() where sample.opacity > 0.001 {
                Self.drawParticle(in: context, sample: sample, index: index, effect: effect, dark: dark)
            }
        }
    }

    static func drawParticle(
        in context: GraphicsContext,
        sample: SettingsWeatherGeometry.ParticleSample,
        index: Int,
        effect: SettingsWeatherEffectKind,
        dark: Bool
    ) {
        var pctx = context
        pctx.opacity = sample.opacity
        pctx.translateBy(x: sample.x, y: sample.y)
        pctx.rotate(by: .radians(sample.rotationRadians))
        let s = sample.size

        switch effect {
        case .none:
            break
        case .snow:
            let tint = dark ? Color(red: 0.80, green: 0.92, blue: 1.0) : Color(red: 0.34, green: 0.62, blue: 0.96)
            if index.isMultiple(of: 2) {
                for spoke in 0..<3 {
                    let angle = Double(spoke) * (.pi / 3.0)
                    let dx = CGFloat(cos(angle)) * s * 0.55
                    let dy = CGFloat(sin(angle)) * s * 0.55
                    var line = Path()
                    line.move(to: CGPoint(x: -dx, y: -dy))
                    line.addLine(to: CGPoint(x: dx, y: dy))
                    pctx.stroke(line, with: .color(tint), style: StrokeStyle(lineWidth: 0.85, lineCap: .round))
                }
                pctx.fill(Path(ellipseIn: CGRect(x: -0.8, y: -0.8, width: 1.6, height: 1.6)), with: .color(.white.opacity(0.9)))
            } else {
                let diamond = Path { p in
                    p.move(to: CGPoint(x: 0, y: -s * 0.45))
                    p.addLine(to: CGPoint(x: s * 0.34, y: 0))
                    p.addLine(to: CGPoint(x: 0, y: s * 0.45))
                    p.addLine(to: CGPoint(x: -s * 0.34, y: 0))
                    p.closeSubpath()
                }
                pctx.fill(diamond, with: .color(tint.opacity(0.85)))
            }
        case .frost:
            let tint = dark ? Color(red: 0.76, green: 0.92, blue: 1.0) : Color(red: 0.38, green: 0.68, blue: 0.96)
            pctx.fill(
                Path(ellipseIn: CGRect(x: -s * 0.72, y: -s * 0.72, width: s * 1.44, height: s * 1.44)),
                with: .radialGradient(
                    Gradient(colors: [tint.opacity(0.32), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: s * 0.72
                )
            )
            let glint = Path { p in
                p.move(to: CGPoint(x: 0, y: -s * 0.42))
                p.addQuadCurve(to: CGPoint(x: s * 0.42, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: s * 0.42), control: .zero)
                p.addQuadCurve(to: CGPoint(x: -s * 0.42, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.42), control: .zero)
            }
            pctx.fill(glint, with: .color(tint.opacity(0.85)))
        case .spring:
            let pink = index.isMultiple(of: 3)
                ? Color(red: 1.0, green: 0.78, blue: 0.86)
                : Color(red: 0.98, green: 0.56, blue: 0.72)
            let petal = Path { p in
                p.move(to: CGPoint(x: -s * 0.52, y: 0))
                p.addQuadCurve(to: CGPoint(x: s * 0.52, y: 0), control: CGPoint(x: 0, y: -s * 0.46))
                p.addQuadCurve(to: CGPoint(x: -s * 0.52, y: 0), control: CGPoint(x: 0, y: s * 0.34))
                p.closeSubpath()
            }
            pctx.fill(petal, with: .color(pink))
        case .summer:
            if index.isMultiple(of: 2) {
                let gold = Color(red: 1.0, green: 0.88, blue: 0.36)
                pctx.fill(
                    Path(ellipseIn: CGRect(x: -s * 0.78, y: -s * 0.78, width: s * 1.56, height: s * 1.56)),
                    with: .radialGradient(
                        Gradient(colors: [gold.opacity(0.62), .clear]),
                        center: .zero,
                        startRadius: 0,
                        endRadius: s * 0.78
                    )
                )
                pctx.fill(Path(ellipseIn: CGRect(x: -s * 0.21, y: -s * 0.21, width: s * 0.42, height: s * 0.42)), with: .color(.white.opacity(0.92)))
            } else {
                let emerald = Color(red: 0.28, green: 0.78, blue: 0.52)
                let leaf = Path { p in
                    p.move(to: CGPoint(x: -s * 0.52, y: 0))
                    p.addQuadCurve(to: CGPoint(x: s * 0.52, y: 0), control: CGPoint(x: 0, y: -s * 0.42))
                    p.addQuadCurve(to: CGPoint(x: -s * 0.52, y: 0), control: CGPoint(x: 0, y: s * 0.42))
                    p.closeSubpath()
                }
                pctx.fill(leaf, with: .color(emerald.opacity(0.80)))
            }
        case .autumn:
            let leafColor = index.isMultiple(of: 2)
                ? Color(red: 0.94, green: 0.56, blue: 0.16)
                : Color(red: 0.86, green: 0.28, blue: 0.18)
            let leaf = Path { p in
                p.move(to: CGPoint(x: -s * 0.56, y: 0))
                p.addQuadCurve(to: CGPoint(x: s * 0.56, y: 0), control: CGPoint(x: 0, y: -s * 0.48))
                p.addQuadCurve(to: CGPoint(x: -s * 0.56, y: 0), control: CGPoint(x: 0, y: s * 0.48))
                p.closeSubpath()
            }
            pctx.fill(leaf, with: .color(leafColor.opacity(0.84)))
        case .rain, .storm:
            let tint = effect == .storm
                ? (dark ? Color(red: 0.58, green: 0.68, blue: 0.98) : Color(red: 0.34, green: 0.46, blue: 0.88))
                : (dark ? Color(red: 0.56, green: 0.78, blue: 1.0) : Color(red: 0.20, green: 0.56, blue: 0.94))
            var path = Path()
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: -1.6, y: sample.streakLength))
            pctx.stroke(path, with: .color(tint), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
        case .sunny:
            let gold = dark
                ? Color(red: 1.0, green: 0.80, blue: 0.30)
                : Color(red: 0.96, green: 0.70, blue: 0.16)
            pctx.fill(
                Path(ellipseIn: CGRect(x: -s * 0.85, y: -s * 0.85, width: s * 1.7, height: s * 1.7)),
                with: .radialGradient(
                    Gradient(colors: [gold.opacity(dark ? 0.55 : 0.48), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: s * 0.85
                )
            )
            pctx.fill(Path(ellipseIn: CGRect(x: -s * 0.22, y: -s * 0.22, width: s * 0.44, height: s * 0.44)), with: .color(gold.opacity(0.65)))
        case .clearNight:
            let tint = dark ? Color(red: 0.78, green: 0.88, blue: 1.0) : Color(red: 0.34, green: 0.48, blue: 0.90)
            let star = Path { p in
                p.move(to: CGPoint(x: 0, y: -s * 0.48))
                p.addQuadCurve(to: CGPoint(x: s * 0.48, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: s * 0.48), control: .zero)
                p.addQuadCurve(to: CGPoint(x: -s * 0.48, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.48), control: .zero)
            }
            pctx.fill(star, with: .color(tint))
        case .mist:
            let mist = dark ? Color.white.opacity(0.22) : Color(white: 0.56).opacity(0.26)
            pctx.fill(Path(ellipseIn: CGRect(x: -s * 1.05, y: -s * 0.32, width: s * 2.1, height: s * 0.64)), with: .color(mist))
        }
    }
}
