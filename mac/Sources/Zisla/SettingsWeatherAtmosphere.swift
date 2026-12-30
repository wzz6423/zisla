import SwiftUI
import ZislaCore
import ZislaKit

/// Live weather and seasonal atmospheric accent applied to the Settings search field and bottom ambient band.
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
    case festivalChristmas
    case festivalLanterns
    case festivalSparks
    case festivalConfetti

    static func forSeason(_ season: IslandSeason) -> SettingsWeatherEffectKind {
        switch season {
        case .spring: .spring
        case .summer: .summer
        case .autumn: .autumn
        case .winter: .frost
        }
    }

    static func forFestival(_ festival: IslandFestival) -> SettingsWeatherEffectKind {
        switch festival.particleStyle {
        case .lanterns: .festivalLanterns
        case .snowSparkles: .festivalChristmas
        case .cherryPetals: .spring
        case .waterDroplets: .rain
        case .autumnLeaves: .autumn
        case .goldenSparks: .festivalSparks
        case .confetti: .festivalConfetti
        }
    }

    /// Resolves ambient Settings particles strictly from live weather when both `islandSceneryEnabled` and `weatherEnabled` are on (or explicit debug override).
    static func resolveLiveWeather(
        from snapshot: WeatherSnapshot?,
        weatherEnabled: Bool,
        sceneryEnabled: Bool,
        weatherDebugOverride: SettingsWeatherEffectKind? = nil
    ) -> SettingsWeatherEffectKind {
        if let weatherDebugOverride { return weatherDebugOverride }
        guard sceneryEnabled, weatherEnabled, let snapshot else { return .none }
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

    /// Resolves Settings search-field rim/corner trims as part of Seasons & Festivals (`islandSceneryEnabled`).
    static func resolveInputDecoration(
        from snapshot: WeatherSnapshot?,
        weatherEnabled: Bool,
        scenerySeason: IslandSeason? = nil,
        sceneryFestival: IslandFestival? = nil,
        sceneryEnabled: Bool = false,
        sceneryDebugOverride: IslandSceneryDebug.Override? = nil,
        weatherDebugOverride: SettingsWeatherEffectKind? = nil
    ) -> SettingsWeatherEffectKind {
        if let weatherDebugOverride { return weatherDebugOverride }
        if sceneryDebugOverride != nil {
            if let sceneryFestival { return forFestival(sceneryFestival) }
            if let scenerySeason { return forSeason(scenerySeason) }
        }
        guard sceneryEnabled else { return .none }
        if let sceneryFestival { return forFestival(sceneryFestival) }
        let live = resolveLiveWeather(from: snapshot, weatherEnabled: weatherEnabled, sceneryEnabled: sceneryEnabled)
        if live != .none { return live }
        if let scenerySeason { return forSeason(scenerySeason) }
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
    struct FrostCrystal: Equatable, Sendable {
        let center: CGPoint
        let radius: CGFloat
        let rotationRadians: Double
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

    struct GroundScatterSample: Equatable, Sendable {
        let x: CGFloat
        let y: CGFloat
        let size: CGSize
        let rotationRadians: Double
        let variant: Int
    }

    struct RainSplashSample: Equatable, Sendable {
        let x: CGFloat
        let y: CGFloat
        let rippleWidth: CGFloat
        let dropletLift: CGFloat
        let spraySpread: CGFloat
        let phase: Double
        let opacity: Double
    }

    static let heroTime: TimeInterval = 3.2
    /// Bottom 1/5 band height relative to `SettingsWindowLayout.height` (680pt).
    static let ambientBandHeight: CGFloat = 136

    /// Closed puffy snowdrift contour resting strictly above `rect.minY`, tapering smoothly at both shoulders.
    static func roofCapPath(in rect: CGRect, maxHeight: CGFloat = 3.8, isCapsule: Bool = false) -> CGPath {
        let path = CGMutablePath()
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              maxHeight.isFinite,
              rect.width > 16, rect.height > 8, maxHeight > 0.5 else {
            return path
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.34, 11) : 2
        let spanWidth = rect.width - insetX * 2
        guard spanWidth > 8 else { return path }

        let startX = rect.minX + insetX
        let endX = rect.maxX - insetX
        let baseY = rect.minY + 0.6
        let steps = max(12, min(48, Int((spanWidth / 7).rounded())))
        var points: [CGPoint] = []
        points.reserveCapacity(steps + 1)
        for index in 0...steps {
            let t = Double(index) / Double(steps)
            let x = startX + spanWidth * CGFloat(t)
            let taper = sin(Double.pi * t)
            let wave = max(0.28, 0.56 + 0.24 * sin(t * 17.0 + 0.6) + 0.20 * sin(t * 31.0 + 1.9))
            let lift = maxHeight * CGFloat(taper * wave)
            points.append(CGPoint(x: x, y: rect.minY - lift))
        }

        path.move(to: CGPoint(x: startX, y: baseY))
        path.addLine(to: points[0])
        for index in 1..<points.count {
            let prev = points[index - 1]
            let curr = points[index]
            let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        path.addLine(to: CGPoint(x: endX, y: baseY))
        path.closeSubpath()
        return path
    }

    /// Closed undulating ground accumulation contour (snowbank, frost crust, or fog bank) flush along `y = size.height`.
    static func groundDriftPath(in size: CGSize, maxHeight: CGFloat = 8.5, phaseOffset: Double = 0) -> CGPath {
        let path = CGMutablePath()
        guard size.width.isFinite, size.height.isFinite,
              maxHeight.isFinite, phaseOffset.isFinite,
              size.width > 12, size.height > 12, maxHeight > 0.5 else {
            return path
        }
        let segments = max(6, min(20, Int((size.width / 34).rounded())))
        var points: [CGPoint] = []
        points.reserveCapacity(segments + 1)
        for index in 0...segments {
            let t = Double(index) / Double(segments)
            let x = size.width * CGFloat(t)
            let wave = 0.5 + 0.30 * sin(t * 9.5 + phaseOffset) + 0.20 * sin(t * 17.0 + phaseOffset * 1.4)
            let height = maxHeight * CGFloat(0.35 + 0.65 * max(0, min(1, wave)))
            points.append(CGPoint(x: x, y: size.height - height))
        }
        path.move(to: CGPoint(x: 0, y: size.height))
        path.addLine(to: points[0])
        for index in 1..<points.count {
            let prev = points[index - 1]
            let curr = points[index]
            let mid = CGPoint(x: (prev.x + curr.x) * 0.5, y: (prev.y + curr.y) * 0.5)
            path.addQuadCurve(to: mid, control: prev)
        }
        if let last = points.last {
            path.addLine(to: last)
        }
        path.addLine(to: CGPoint(x: size.width, y: size.height))
        path.closeSubpath()
        return path
    }

    static func groundScatterSamples(in size: CGSize, count: Int) -> [GroundScatterSample] {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0 else {
            return []
        }
        return (0..<count).map { index in
            let seed = Double(index)
            let x = size.width * CGFloat(0.04 + 0.92 * ((seed * 0.371).truncatingRemainder(dividingBy: 1.0)))
            let y = size.height - CGFloat(2.0 + Double(index % 4) * 1.4)
            let width = CGFloat(5.0 + Double(index % 4) * 0.9)
            let height = CGFloat(2.6 + Double(index % 3) * 0.7)
            let rotation = -0.55 + Double(index % 5) * 0.275
            return GroundScatterSample(
                x: x,
                y: y,
                size: CGSize(width: width, height: height),
                rotationRadians: rotation,
                variant: index
            )
        }
    }

    static func rainSplashSamples(
        in size: CGSize,
        at time: TimeInterval,
        count: Int,
        reduceMotion: Bool
    ) -> [RainSplashSample] {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0 else {
            return []
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? heroTime : time
        return (0..<count).map { index in
            let seed = Double(index)
            let cycle = 1.15 + Double(index % 3) * 0.25
            let raw = (effectiveTime / cycle + seed * 0.29).truncatingRemainder(dividingBy: 1.0)
            let phase = raw < 0 ? raw + 1.0 : raw
            let x = size.width * CGFloat(0.08 + 0.84 * ((seed * 0.371).truncatingRemainder(dividingBy: 1.0)))
            let y = size.height - 2.2
            let rippleWidth = CGFloat(6.0 + phase * 14.0)
            let dropletLift = CGFloat(sin(phase * Double.pi) * (5.8 + Double(index % 3) * 1.8))
            let spraySpread = CGFloat(1.8 + phase * 5.2)
            let opacity = sin(phase * Double.pi) * 0.56
            return RainSplashSample(
                x: x,
                y: y,
                rippleWidth: rippleWidth,
                dropletLift: dropletLift,
                spraySpread: spraySpread,
                phase: phase,
                opacity: opacity
            )
        }
    }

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

    /// Radius of the curved trailing-edge glass sheen, capped so wide inputs never stretch a flat bar across the top.
    static func trailingRimSheenRadius(for rect: CGRect) -> CGFloat {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 24, rect.height >= 16 else {
            return 0
        }
        return min(rect.width * 0.36, 76)
    }

    /// Soft diagonal sunlit shafts radiating from the trailing sun corner without encroaching on leading text.
    static func sunbeamPaths(in rect: CGRect, isCapsule: Bool = false) -> [CGPath] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 24, rect.height >= 16 else {
            return []
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let originX = rect.maxX - insetX
        let span = min(rect.width * 0.36, 74)
        let specs: [(topLead: CGFloat, topTrail: CGFloat, botLead: CGFloat, botTrail: CGFloat)] = [
            (0.24, 0.04, 0.68, 0.38),
            (0.56, 0.38, 0.96, 0.76),
        ]
        return specs.map { spec in
            let path = CGMutablePath()
            path.move(to: CGPoint(x: originX - span * spec.topLead, y: rect.minY))
            path.addLine(to: CGPoint(x: originX - span * spec.topTrail, y: rect.minY))
            path.addLine(to: CGPoint(x: originX - span * spec.botTrail, y: rect.maxY))
            path.addLine(to: CGPoint(x: originX - span * spec.botLead, y: rect.maxY))
            path.closeSubpath()
            return path
        }
    }

    /// Delicate miniature frost crystals tucked strictly into the trailing outer corner (`<= 26%` width)
    /// so leading icons, placeholder text, and typed content remain unobstructed.
    static func frostCornerCrystals(
        in rect: CGRect,
        isCapsule: Bool = false
    ) -> [FrostCrystal] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 28, rect.height >= 18 else {
            return []
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 5
        let maxOuterSpan = max(0, rect.width * 0.24 - insetX)
        let spanX = min(rect.width * 0.18, 22, maxOuterSpan)
        let spanY = min(rect.height * 0.56, 16)
        let originX = rect.maxX - insetX
        let originY = rect.minY + max(4, rect.height * 0.22)
        return [
            FrostCrystal(center: CGPoint(x: originX - spanX * 0.18, y: originY + spanY * 0.22), radius: 3.4, rotationRadians: 0),
            FrostCrystal(center: CGPoint(x: originX - spanX * 0.62, y: originY + spanY * 0.58), radius: 2.5, rotationRadians: 0.45),
            FrostCrystal(center: CGPoint(x: originX - spanX * 0.92, y: originY + spanY * 0.20), radius: 2.0, rotationRadians: 0.9),
        ]
    }

    /// Corner petals or leaves bounded strictly inside the trailing outer `<= 26%` width.
    static func seasonalCornerAccents(
        in rect: CGRect,
        isCapsule: Bool = false
    ) -> [LeafAccent] {
        guard rect.origin.x.isFinite, rect.origin.y.isFinite,
              rect.width.isFinite, rect.height.isFinite,
              rect.width >= 28, rect.height >= 18 else {
            return []
        }
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 5
        let maxOuterSpan = max(0, rect.width * 0.24 - insetX)
        let spanX = min(rect.width * 0.18, 24, maxOuterSpan)
        let spanY = min(rect.height * 0.54, 18)
        let originX = rect.maxX - insetX
        let originY = rect.minY + max(4, rect.height * 0.24)

        func pt(_ ux: CGFloat, _ uy: CGFloat) -> CGPoint {
            CGPoint(x: originX - spanX * ux, y: originY + spanY * uy)
        }

        return [
            LeafAccent(center: pt(0.20, 0.20), size: CGSize(width: 7.4, height: 5.0), rotationRadians: 0.45, isSecondary: false),
            LeafAccent(center: pt(0.58, 0.42), size: CGSize(width: 5.8, height: 4.0), rotationRadians: -0.35, isSecondary: true),
            LeafAccent(center: pt(0.88, 0.18), size: CGSize(width: 4.8, height: 3.4), rotationRadians: -0.65, isSecondary: true),
        ]
    }

    /// Closed crescent moon silhouette bounded strictly within `center ± radius` (Y-down SwiftUI coordinates).
    static func crescentPath(center: CGPoint, radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        guard center.x.isFinite, center.y.isFinite, radius.isFinite, radius > 0.5 else {
            return path
        }
        let r = radius
        let topCusp = CGPoint(x: center.x + 0.28 * r, y: center.y - 0.92 * r)
        let bottomCusp = CGPoint(x: center.x + 0.78 * r, y: center.y + 0.58 * r)
        path.move(to: topCusp)
        path.addCurve(
            to: bottomCusp,
            control1: CGPoint(x: center.x - 0.98 * r, y: center.y - 0.82 * r),
            control2: CGPoint(x: center.x - 0.88 * r, y: center.y + 0.96 * r)
        )
        path.addCurve(
            to: topCusp,
            control1: CGPoint(x: center.x - 0.10 * r, y: center.y + 0.46 * r),
            control2: CGPoint(x: center.x - 0.22 * r, y: center.y - 0.36 * r)
        )
        path.closeSubpath()
        return path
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
                opacity: (0.18 + 0.28 * max(0, pulse)) * topFade,
                streakLength: streak,
                rotationRadians: rotation
            )
        }
    }
}

/// Pure SwiftUI vector weather and seasonal rim/corner overlay for the Settings search field.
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
                    innerDecoration(in: rect, dark: dark)
                        .clipShape(
                            isCapsule
                                ? AnyShape(Capsule())
                                : AnyShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                        )
                    // Outer roof cap sits above the input rim without clipping so piled snow/petals rest naturally on top.
                    outerRoofCap(in: rect, dark: dark)
                }
            }
        }
        .flipsForRightToLeftLayoutDirection(true)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func innerDecoration(in rect: CGRect, dark: Bool) -> some View {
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
        case .festivalChristmas:
            christmasDecoration(in: rect, dark: dark)
        case .festivalLanterns:
            lanternDecoration(in: rect, dark: dark)
        case .festivalSparks:
            sparksDecoration(in: rect, dark: dark)
        case .festivalConfetti:
            confettiDecoration(in: rect, dark: dark)
        }
    }

    @ViewBuilder
    private func outerRoofCap(in rect: CGRect, dark: Bool) -> some View {
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.34, 11) : 2
        let span = max(0, rect.width - insetX * 2)
        switch effect {
        case .snow, .frost, .festivalChristmas:
            let capPath = Path(SettingsWeatherGeometry.roofCapPath(in: rect, maxHeight: 3.6, isCapsule: isCapsule))
            capPath
                .fill(
                    LinearGradient(
                        colors: dark
                            ? [Color(red: 0.94, green: 0.98, blue: 1.0), Color(red: 0.80, green: 0.90, blue: 0.99)]
                            : [.white, Color(red: 0.82, green: 0.91, blue: 1.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay {
                    capPath.stroke(
                        Color(red: 0.62, green: 0.80, blue: 0.98).opacity(dark ? 0.45 : 0.65),
                        lineWidth: 0.55
                    )
                }
        case .rain, .storm:
            let tint = effect == .storm
                ? Color(red: 0.48, green: 0.60, blue: 0.96)
                : Color(red: 0.30, green: 0.68, blue: 0.99)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    let bx = rect.minX + insetX + span * CGFloat(0.22 + Double(index) * 0.28)
                    Circle()
                        .fill(tint.opacity(dark ? 0.88 : 0.90))
                        .frame(width: 2.8, height: 2.8)
                        .position(x: bx, y: rect.minY - 1.5)
                    Path { p in
                        p.move(to: CGPoint(x: bx - 1.6, y: rect.minY - 0.6))
                        p.addLine(to: CGPoint(x: bx - 3.2, y: rect.minY - 3.0))
                        p.move(to: CGPoint(x: bx + 1.6, y: rect.minY - 0.6))
                        p.addLine(to: CGPoint(x: bx + 3.2, y: rect.minY - 2.8))
                    }
                    .stroke(tint.opacity(0.65), style: StrokeStyle(lineWidth: 0.7, lineCap: .round))
                }
            }
        case .spring:
            let pink = Color(red: 0.98, green: 0.58, blue: 0.74)
            let blush = Color(red: 1.0, green: 0.80, blue: 0.88)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    let px = rect.minX + insetX + span * CGFloat(0.18 + Double(index) * 0.32)
                    Ellipse()
                        .fill(index == 1 ? blush : pink)
                        .frame(width: 7.4, height: 4.4)
                        .rotationEffect(.radians(index == 1 ? -0.18 : 0.22))
                        .position(x: px, y: rect.minY - 1.8)
                }
            }
        case .autumn:
            let amber = Color(red: 0.94, green: 0.56, blue: 0.16)
            let crimson = Color(red: 0.86, green: 0.28, blue: 0.18)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    let lx = rect.minX + insetX + span * CGFloat(0.20 + Double(index) * 0.30)
                    Ellipse()
                        .fill(index == 1 ? crimson : amber)
                        .frame(width: 7.8, height: 4.4)
                        .rotationEffect(.radians(index == 0 ? 0.24 : -0.20))
                        .position(x: lx, y: rect.minY - 1.8)
                }
            }
        case .summer:
            let emerald = Color(red: 0.24, green: 0.76, blue: 0.50)
            let gold = Color(red: 0.98, green: 0.84, blue: 0.32)
            ZStack(alignment: .topLeading) {
                Ellipse()
                    .fill(emerald.opacity(0.90))
                    .frame(width: 7.0, height: 4.0)
                    .rotationEffect(.radians(-0.22))
                    .position(x: rect.minX + insetX + span * 0.24, y: rect.minY - 1.6)
                Ellipse()
                    .fill(emerald.opacity(0.84))
                    .frame(width: 6.4, height: 3.6)
                    .rotationEffect(.radians(0.26))
                    .position(x: rect.minX + insetX + span * 0.76, y: rect.minY - 1.6)
                Circle()
                    .fill(gold.opacity(0.92))
                    .frame(width: 3.6, height: 3.6)
                    .position(x: rect.minX + insetX + span * 0.52, y: rect.minY - 1.8)
            }
        case .festivalLanterns:
            let gold = Color(red: 1.0, green: 0.80, blue: 0.32)
            ZStack(alignment: .topLeading) {
                ForEach(0..<2, id: \.self) { index in
                    Circle()
                        .fill(gold.opacity(0.92))
                        .frame(width: 3.4, height: 3.4)
                        .shadow(color: gold.opacity(0.55), radius: 2.0)
                        .position(x: rect.minX + insetX + span * CGFloat(0.28 + Double(index) * 0.44), y: rect.minY - 1.5)
                }
            }
        case .festivalSparks:
            let gold = Color(red: 1.0, green: 0.84, blue: 0.36)
            ZStack(alignment: .topLeading) {
                ForEach(0..<3, id: \.self) { index in
                    fourPointStar(
                        center: CGPoint(x: rect.minX + insetX + span * CGFloat(0.22 + Double(index) * 0.28), y: rect.minY - 1.8),
                        radius: index == 1 ? 3.2 : 2.4
                    )
                    .fill(gold.opacity(0.92))
                }
            }
        case .festivalConfetti:
            let colors = [
                Color(red: 0.94, green: 0.30, blue: 0.36),
                Color(red: 1.0, green: 0.78, blue: 0.24),
                Color(red: 0.26, green: 0.64, blue: 0.98),
                Color(red: 0.28, green: 0.78, blue: 0.50),
            ]
            ZStack(alignment: .topLeading) {
                ForEach(0..<4, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 1)
                        .fill(colors[index % colors.count])
                        .frame(width: 5.0, height: 2.6)
                        .rotationEffect(.radians(index.isMultiple(of: 2) ? 0.35 : -0.30))
                        .position(x: rect.minX + insetX + span * CGFloat(0.18 + Double(index) * 0.21), y: rect.minY - 1.6)
                }
            }
        case .sunny, .clearNight, .mist, .none:
            Color.clear
        }
    }

    private func frostDecoration(in rect: CGRect, dark: Bool) -> some View {
        let frostTint = dark
            ? Color(red: 0.82, green: 0.94, blue: 1.0)
            : Color(red: 0.32, green: 0.64, blue: 0.98)
        let washAlpha = reduceTransparency ? 0.14 : (dark ? 0.22 : 0.28)
        let washRadius = min(rect.width * 0.26, 38)
        let crystals = SettingsWeatherGeometry.frostCornerCrystals(in: rect, isCapsule: isCapsule)
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0

        return ZStack(alignment: .topLeading) {
            cornerGlow(
                center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY),
                radius: washRadius * 0.85,
                color: frostTint.opacity(washAlpha * 0.45)
            )
            cornerGlow(
                center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY),
                radius: washRadius,
                color: frostTint.opacity(washAlpha)
            )

            ForEach(Array(crystals.enumerated()), id: \.offset) { _, crystal in
                miniSnowflake(
                    center: crystal.center,
                    radius: crystal.radius,
                    rotationRadians: crystal.rotationRadians,
                    color: frostTint.opacity(dark ? 0.84 : 0.86)
                )
            }
        }
    }

    private func miniSnowflake(
        center: CGPoint,
        radius: CGFloat,
        rotationRadians: Double = 0,
        color: Color
    ) -> some View {
        ZStack {
            ForEach(0..<3, id: \.self) { spoke in
                let angle = Double(spoke) * (.pi / 3.0) + rotationRadians
                let dx = CGFloat(cos(angle)) * radius
                let dy = CGFloat(sin(angle)) * radius
                Path { path in
                    path.move(to: CGPoint(x: center.x - dx, y: center.y - dy))
                    path.addLine(to: CGPoint(x: center.x + dx, y: center.y + dy))
                }
                .stroke(color, style: StrokeStyle(lineWidth: 0.75, lineCap: .round))
            }
            Circle()
                .fill(Color.white.opacity(0.92))
                .frame(width: 1.3, height: 1.3)
                .position(center)
        }
    }

    private func fourPointStar(center: CGPoint, radius: CGFloat) -> Path {
        Path { p in
            p.move(to: CGPoint(x: center.x, y: center.y - radius))
            p.addQuadCurve(to: CGPoint(x: center.x + radius, y: center.y), control: center)
            p.addQuadCurve(to: CGPoint(x: center.x, y: center.y + radius), control: center)
            p.addQuadCurve(to: CGPoint(x: center.x - radius, y: center.y), control: center)
            p.addQuadCurve(to: CGPoint(x: center.x, y: center.y - radius), control: center)
        }
    }

    private func springDecoration(in rect: CGRect, dark: Bool) -> some View {
        let blossomPink = Color(red: 0.98, green: 0.56, blue: 0.72)
        let blush = Color(red: 1.0, green: 0.78, blue: 0.86)
        let leafGreen = Color(red: 0.42, green: 0.78, blue: 0.46)
        let ridgeGradient = trailingRidgeGradient(
            in: rect,
            leading: blossomPink.opacity(dark ? 0.48 : 0.54),
            trailing: blush.opacity(dark ? 0.60 : 0.68)
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let washRadius = min(rect.width * 0.24, 36)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isCapsule: isCapsule)
        let sheenAnchor = CGPoint(x: rect.maxX - cornerInsetX - 6, y: rect.minY + rect.height * 0.32)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.2, isCapsule: isCapsule))
                .fill(ridgeGradient)
            trailingRimSheen(in: rect, anchor: sheenAnchor, color: blossomPink.opacity(dark ? 0.54 : 0.50))
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius * 0.8, color: blossomPink.opacity(dark ? 0.10 : 0.12))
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
        let ridgeGradient = trailingRidgeGradient(
            in: rect,
            leading: emerald.opacity(dark ? 0.48 : 0.54),
            trailing: sunlitGold.opacity(dark ? 0.54 : 0.62)
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let washRadius = min(rect.width * 0.24, 36)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isCapsule: isCapsule)
        let sheenAnchor = CGPoint(x: rect.maxX - cornerInsetX - 6, y: rect.minY + rect.height * 0.32)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.2, isCapsule: isCapsule))
                .fill(ridgeGradient)
            trailingRimSheen(in: rect, anchor: sheenAnchor, color: sunlitGold.opacity(dark ? 0.54 : 0.50))
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius * 0.8, color: emerald.opacity(dark ? 0.10 : 0.12))
            cornerGlow(center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY), radius: washRadius, color: sunlitGold.opacity(dark ? 0.24 : 0.28))
            ForEach(Array(accents.enumerated()), id: \.offset) { _, accent in
                if accent.isSecondary {
                    Circle()
                        .fill(sunlitGold.opacity(0.88))
                        .frame(width: 4.2, height: 4.2)
                        .shadow(color: sunlitGold.opacity(0.5), radius: 2.2)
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
        let ridgeGradient = trailingRidgeGradient(
            in: rect,
            leading: amber.opacity(dark ? 0.52 : 0.58),
            trailing: crimson.opacity(dark ? 0.54 : 0.62)
        )
        let cornerInsetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let washRadius = min(rect.width * 0.24, 36)
        let accents = SettingsWeatherGeometry.seasonalCornerAccents(in: rect, isCapsule: isCapsule)
        let sheenAnchor = CGPoint(x: rect.maxX - cornerInsetX - 6, y: rect.minY + rect.height * 0.32)
        return ZStack(alignment: .topLeading) {
            Path(SettingsWeatherGeometry.topRidgePath(in: rect, amplitude: 2.2, isCapsule: isCapsule))
                .fill(ridgeGradient)
            trailingRimSheen(in: rect, anchor: sheenAnchor, color: amber.opacity(dark ? 0.56 : 0.52))
            cornerGlow(center: CGPoint(x: rect.minX + cornerInsetX, y: rect.maxY), radius: washRadius * 0.8, color: amber.opacity(dark ? 0.10 : 0.12))
            cornerGlow(center: CGPoint(x: rect.maxX - cornerInsetX, y: rect.minY), radius: washRadius, color: crimson.opacity(dark ? 0.20 : 0.24))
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
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let anchor = CGPoint(x: rect.maxX - insetX - 8, y: rect.minY + rect.height * 0.30)
        let drops = [
            CGPoint(x: rect.maxX - insetX - 7, y: rect.minY + 6.5),
            CGPoint(x: rect.maxX - insetX - 15, y: rect.minY + 10.5),
            CGPoint(x: rect.maxX - insetX - 23, y: rect.minY + 6.5),
        ]
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: CGPoint(x: rect.maxX - insetX, y: rect.minY), radius: min(rect.width * 0.24, 34), color: tint.opacity(dark ? 0.20 : 0.24))
            trailingRimSheen(in: rect, anchor: anchor, color: tint.opacity(dark ? 0.60 : 0.56))
            ForEach(Array(drops.enumerated()), id: \.offset) { _, pt in
                Path { p in
                    p.move(to: pt)
                    p.addLine(to: CGPoint(x: pt.x - 1.8, y: pt.y + 5.2))
                }
                .stroke(tint.opacity(dark ? 0.80 : 0.84), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
            if storm {
                let bx = rect.maxX - insetX - 11
                let by = rect.minY + 5.5
                Path { p in
                    p.move(to: CGPoint(x: bx + 1.5, y: by))
                    p.addLine(to: CGPoint(x: bx - 1.5, y: by + 4.8))
                    p.addLine(to: CGPoint(x: bx + 1.0, y: by + 4.8))
                    p.addLine(to: CGPoint(x: bx - 1.8, y: by + 9.5))
                }
                .stroke(Color(red: 1.0, green: 0.82, blue: 0.28).opacity(0.9), style: StrokeStyle(lineWidth: 1.1, lineCap: .round, lineJoin: .round))
            }
        }
    }

    private func sunnyDecoration(in rect: CGRect, dark: Bool) -> some View {
        let gold = dark
            ? Color(red: 1.0, green: 0.80, blue: 0.28)
            : Color(red: 0.96, green: 0.68, blue: 0.14)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let sunCenter = CGPoint(x: rect.maxX - insetX - 8, y: rect.midY)
        let radius = min(rect.width * 0.28, 40)
        let shafts = SettingsWeatherGeometry.sunbeamPaths(in: rect, isCapsule: isCapsule)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: sunCenter, radius: radius, color: gold.opacity(dark ? 0.28 : 0.32))
            ForEach(Array(shafts.enumerated()), id: \.offset) { index, shaft in
                Path(shaft)
                    .fill(
                        LinearGradient(
                            colors: [
                                gold.opacity(index == 0 ? (dark ? 0.13 : 0.14) : (dark ? 0.09 : 0.10)),
                                gold.opacity(index == 0 ? 0.05 : 0.04),
                                .clear,
                            ],
                            startPoint: .topTrailing,
                            endPoint: .bottomLeading
                        )
                    )
            }
            trailingRimSheen(in: rect, anchor: sunCenter, color: gold.opacity(dark ? 0.62 : 0.58))
            ForEach(0..<8, id: \.self) { index in
                let angle = Double(index) * (.pi / 4.0)
                Path { p in
                    p.move(to: CGPoint(x: sunCenter.x + CGFloat(cos(angle)) * 3.8, y: sunCenter.y + CGFloat(sin(angle)) * 3.8))
                    p.addLine(to: CGPoint(x: sunCenter.x + CGFloat(cos(angle)) * 5.6, y: sunCenter.y + CGFloat(sin(angle)) * 5.6))
                }
                .stroke(gold.opacity(dark ? 0.86 : 0.88), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            }
            Circle()
                .fill(gold.opacity(dark ? 0.90 : 0.92))
                .frame(width: 6.0, height: 6.0)
                .position(sunCenter)
        }
    }

    private func nightDecoration(in rect: CGRect, dark: Bool) -> some View {
        let indigo = dark
            ? Color(red: 0.62, green: 0.76, blue: 1.0)
            : Color(red: 0.34, green: 0.46, blue: 0.88)
        let moonTint = dark
            ? Color(red: 0.92, green: 0.95, blue: 1.0)
            : Color(red: 0.36, green: 0.48, blue: 0.86)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let moonCenter = CGPoint(x: rect.maxX - insetX - 7, y: rect.midY)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: moonCenter, radius: min(rect.width * 0.26, 36), color: indigo.opacity(dark ? 0.24 : 0.22))
            trailingRimSheen(in: rect, anchor: moonCenter, color: indigo.opacity(dark ? 0.56 : 0.52))
            Path(SettingsWeatherGeometry.crescentPath(center: moonCenter, radius: 5.0))
                .fill(moonTint.opacity(dark ? 0.88 : 0.86))
            fourPointStar(center: CGPoint(x: rect.maxX - insetX - 17, y: rect.minY + 7.5), radius: 2.2)
                .fill(moonTint.opacity(0.84))
            fourPointStar(center: CGPoint(x: rect.maxX - insetX - 21, y: rect.maxY - 8.0), radius: 1.6)
                .fill(indigo.opacity(0.78))
        }
    }

    private func mistDecoration(in rect: CGRect, dark: Bool) -> some View {
        let mist = dark ? Color.white.opacity(0.28) : Color(white: 0.52).opacity(0.32)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let radius = min(rect.width * 0.24, 34)
        let anchor = CGPoint(x: rect.maxX - insetX - 8, y: rect.midY)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: CGPoint(x: rect.maxX - insetX, y: rect.minY), radius: radius, color: mist)
            trailingRimSheen(in: rect, anchor: anchor, color: mist)
            Capsule()
                .fill(mist.opacity(0.9))
                .frame(width: 14, height: 4.5)
                .position(x: rect.maxX - insetX - 10, y: rect.midY - 2)
            Capsule()
                .fill(mist.opacity(0.72))
                .frame(width: 18, height: 4.2)
                .position(x: rect.maxX - insetX - 15, y: rect.midY + 3)
        }
    }

    private func christmasDecoration(in rect: CGRect, dark: Bool) -> some View {
        let hollyGreen = Color(red: 0.18, green: 0.56, blue: 0.32)
        let berryRed = Color(red: 0.88, green: 0.22, blue: 0.24)
        let starGold = Color(red: 1.0, green: 0.82, blue: 0.32)
        let frostTint = dark
            ? Color(red: 0.82, green: 0.94, blue: 1.0)
            : Color(red: 0.32, green: 0.64, blue: 0.98)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let anchor = CGPoint(x: rect.maxX - insetX - 10, y: rect.midY + 1)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: CGPoint(x: rect.maxX - insetX, y: rect.minY), radius: min(rect.width * 0.26, 36), color: frostTint.opacity(dark ? 0.22 : 0.24))
            Ellipse()
                .fill(hollyGreen.opacity(0.88))
                .frame(width: 8.4, height: 4.2)
                .rotationEffect(.radians(-0.45))
                .position(x: anchor.x - 4, y: anchor.y + 1)
            Ellipse()
                .fill(hollyGreen.opacity(0.82))
                .frame(width: 8.0, height: 4.0)
                .rotationEffect(.radians(0.42))
                .position(x: anchor.x + 3, y: anchor.y + 1.5)
            Circle()
                .fill(berryRed)
                .frame(width: 3.4, height: 3.4)
                .position(x: anchor.x - 1.5, y: anchor.y)
            Circle()
                .fill(berryRed)
                .frame(width: 3.0, height: 3.0)
                .position(x: anchor.x + 2.0, y: anchor.y + 0.5)
            fourPointStar(center: CGPoint(x: rect.maxX - insetX - 22, y: rect.minY + 7.5), radius: 2.8)
                .fill(starGold.opacity(0.92))
        }
    }

    private func lanternDecoration(in rect: CGRect, dark: Bool) -> some View {
        let crimson = Color(red: 0.90, green: 0.24, blue: 0.22)
        let gold = Color(red: 1.0, green: 0.78, blue: 0.28)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let center = CGPoint(x: rect.maxX - insetX - 10, y: rect.midY)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: center, radius: min(rect.width * 0.26, 36), color: crimson.opacity(dark ? 0.28 : 0.24))
            trailingRimSheen(in: rect, anchor: center, color: gold.opacity(dark ? 0.64 : 0.60))
            Ellipse()
                .fill(LinearGradient(colors: [crimson, Color(red: 0.98, green: 0.44, blue: 0.24)], startPoint: .top, endPoint: .bottom))
                .frame(width: 8.6, height: 10.6)
                .position(center)
            RoundedRectangle(cornerRadius: 0.8)
                .fill(gold)
                .frame(width: 5.0, height: 1.8)
                .position(x: center.x, y: center.y - 5.6)
            Path { p in
                p.move(to: CGPoint(x: center.x, y: center.y + 5.3))
                p.addLine(to: CGPoint(x: center.x, y: center.y + 9.2))
            }
            .stroke(gold, style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
        }
    }

    private func sparksDecoration(in rect: CGRect, dark: Bool) -> some View {
        let gold = Color(red: 1.0, green: 0.80, blue: 0.30)
        let amber = Color(red: 0.98, green: 0.58, blue: 0.22)
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let center = CGPoint(x: rect.maxX - insetX - 8, y: rect.midY)
        return ZStack(alignment: .topLeading) {
            cornerGlow(center: center, radius: min(rect.width * 0.26, 36), color: gold.opacity(dark ? 0.26 : 0.28))
            trailingRimSheen(in: rect, anchor: center, color: gold.opacity(dark ? 0.66 : 0.62))
            fourPointStar(center: CGPoint(x: rect.maxX - insetX - 9, y: rect.midY - 2), radius: 4.8)
                .fill(gold.opacity(0.92))
            fourPointStar(center: CGPoint(x: rect.maxX - insetX - 19, y: rect.midY + 4), radius: 3.0)
                .fill(amber.opacity(0.86))
        }
    }

    private func confettiDecoration(in rect: CGRect, dark: Bool) -> some View {
        let palette = [
            Color(red: 0.94, green: 0.30, blue: 0.36),
            Color(red: 1.0, green: 0.78, blue: 0.24),
            Color(red: 0.26, green: 0.64, blue: 0.98),
            Color(red: 0.28, green: 0.78, blue: 0.50),
        ]
        let insetX: CGFloat = isCapsule ? min(rect.height * 0.36, 12) : 0
        let anchor = CGPoint(x: rect.maxX - insetX - 10, y: rect.midY)
        let positions = [
            CGPoint(x: rect.maxX - insetX - 7, y: rect.midY - 4),
            CGPoint(x: rect.maxX - insetX - 15, y: rect.midY + 3),
            CGPoint(x: rect.maxX - insetX - 21, y: rect.midY - 3),
            CGPoint(x: rect.maxX - insetX - 10, y: rect.midY + 6),
        ]
        return ZStack(alignment: .topLeading) {
            trailingRimSheen(in: rect, anchor: anchor, color: palette[1].opacity(dark ? 0.56 : 0.52))
            ForEach(0..<positions.count, id: \.self) { index in
                RoundedRectangle(cornerRadius: 0.8)
                    .fill(palette[index].opacity(0.92))
                    .frame(width: 4.8, height: 2.6)
                    .rotationEffect(.radians(index.isMultiple(of: 2) ? 0.42 : -0.35))
                    .position(positions[index])
            }
        }
    }

    private func trailingRidgeGradient(in rect: CGRect, leading: Color, trailing: Color) -> LinearGradient {
        let radius = SettingsWeatherGeometry.trailingRimSheenRadius(for: rect)
        let fadeStart = 1.0 - Double(radius / rect.width)
        let midStop = fadeStart + (1.0 - fadeStart) * 0.55
        let peakStop = fadeStart + (1.0 - fadeStart) * 0.84
        return LinearGradient(
            stops: [
                .init(color: .clear, location: 0.0),
                .init(color: .clear, location: fadeStart),
                .init(color: leading, location: midStop),
                .init(color: trailing, location: peakStop),
                .init(color: .clear, location: 1.0),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    @ViewBuilder
    private func trailingRimSheen(
        in rect: CGRect,
        anchor: CGPoint,
        color: Color
    ) -> some View {
        let radius = SettingsWeatherGeometry.trailingRimSheenRadius(for: rect)
        let gradient = RadialGradient(
            stops: [
                .init(color: color, location: 0.0),
                .init(color: color.opacity(0.32), location: 0.45),
                .init(color: .clear, location: 1.0),
            ],
            center: UnitPoint(
                x: anchor.x / rect.width,
                y: anchor.y / rect.height
            ),
            startRadius: 0,
            endRadius: radius
        )
        if isCapsule {
            Capsule().strokeBorder(gradient, lineWidth: 1.0)
        } else {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(gradient, lineWidth: 1.0)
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
        let effectiveTime = (reduceMotion || !time.isFinite) ? SettingsWeatherGeometry.heroTime : time
        return Canvas(opaque: false, rendersAsynchronously: false) { context, size in
            Self.drawBackdropAtmosphere(
                in: context,
                size: size,
                time: effectiveTime,
                effect: effect,
                dark: dark,
                reduceMotion: reduceMotion
            )
            let samples = SettingsWeatherGeometry.ambientParticleSamples(
                in: size,
                at: effectiveTime,
                count: particleCount,
                kind: effect,
                reduceMotion: reduceMotion
            )
            for (index, sample) in samples.enumerated() where sample.opacity > 0.001 {
                Self.drawParticle(in: context, sample: sample, index: index, effect: effect, dark: dark)
            }
        }
    }

    /// Subtle horizon wash and landmark weather cues anchored inside the lower band (top 25% stays clear).
    static func drawBackdropAtmosphere(
        in context: GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        effect: SettingsWeatherEffectKind,
        dark: Bool,
        reduceMotion: Bool
    ) {
        guard effect != .none, size.width.isFinite, size.height.isFinite, size.width > 12, size.height > 12 else {
            return
        }
        let washColor: Color = switch effect {
        case .none, .festivalChristmas, .festivalLanterns, .festivalSparks, .festivalConfetti:
            .clear
        case .clearNight:
            (dark ? Color(red: 0.36, green: 0.50, blue: 0.92) : Color(red: 0.32, green: 0.44, blue: 0.86)).opacity(dark ? 0.055 : 0.04)
        case .sunny:
            (dark ? Color(red: 1.0, green: 0.78, blue: 0.28) : Color(red: 0.96, green: 0.68, blue: 0.16)).opacity(dark ? 0.05 : 0.04)
        case .rain, .storm:
            (dark ? Color(red: 0.34, green: 0.58, blue: 0.96) : Color(red: 0.22, green: 0.52, blue: 0.90)).opacity(dark ? 0.045 : 0.035)
        case .snow, .frost:
            (dark ? Color(red: 0.68, green: 0.86, blue: 1.0) : Color(red: 0.38, green: 0.68, blue: 0.96)).opacity(dark ? 0.045 : 0.035)
        case .mist:
            (dark ? Color.white : Color(white: 0.56)).opacity(dark ? 0.055 : 0.045)
        case .spring:
            Color(red: 0.98, green: 0.56, blue: 0.72).opacity(0.04)
        case .summer:
            Color(red: 0.28, green: 0.78, blue: 0.52).opacity(0.04)
        case .autumn:
            Color(red: 0.94, green: 0.54, blue: 0.18).opacity(0.04)
        }
        context.fill(
            Path(CGRect(origin: .zero, size: size)),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.42),
                    .init(color: washColor, location: 1.0),
                ]),
                startPoint: CGPoint(x: size.width * 0.5, y: 0),
                endPoint: CGPoint(x: size.width * 0.5, y: size.height)
            )
        )

        let effectiveTime = (reduceMotion || !time.isFinite) ? SettingsWeatherGeometry.heroTime : time
        let isWide = size.width >= 260
        switch effect {
        case .snow:
            let backPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: 7.5, phaseOffset: 0.7))
            let backTint = (dark ? Color(red: 0.74, green: 0.86, blue: 0.98) : Color(red: 0.76, green: 0.88, blue: 1.0))
                .opacity(dark ? 0.28 : 0.34)
            context.fill(backPath, with: .color(backTint))

            let frontPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: 4.8, phaseOffset: 0))
            context.fill(
                frontPath,
                with: .linearGradient(
                    Gradient(colors: dark
                        ? [Color(red: 0.96, green: 0.98, blue: 1.0).opacity(0.56), Color(red: 0.85, green: 0.91, blue: 1.0).opacity(0.56)]
                        : [Color.white.opacity(0.56), Color(red: 0.82, green: 0.90, blue: 1.0).opacity(0.56)]),
                    startPoint: CGPoint(x: 0, y: size.height - 4.8),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(frontPath, with: .color(Color.white.opacity(dark ? 0.32 : 0.42)), lineWidth: 0.6)
        case .frost:
            let crustPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: 3.0, phaseOffset: 0.4))
            context.fill(
                crustPath,
                with: .color((dark ? Color(red: 0.76, green: 0.91, blue: 1.0) : Color(red: 0.52, green: 0.78, blue: 0.98)).opacity(0.18))
            )
        case .rain, .storm:
            let tint = dark
                ? Color(red: 0.60, green: 0.80, blue: 1.0)
                : Color(red: 0.22, green: 0.56, blue: 0.92)
            if effect == .storm {
                let flashPhase = (effectiveTime * 0.35).truncatingRemainder(dividingBy: 1.0)
                let flashAlpha = flashPhase > 0.92 ? (flashPhase - 0.92) * 0.65 : 0.0
                if flashAlpha > 0.001 {
                    context.fill(
                        Path(CGRect(origin: .zero, size: size)),
                        with: .linearGradient(
                            Gradient(stops: [
                                .init(color: .clear, location: 0.0),
                                .init(color: .clear, location: 0.42),
                                .init(color: Color(red: 0.82, green: 0.90, blue: 1.0).opacity(flashAlpha), location: 1.0),
                            ]),
                            startPoint: CGPoint(x: size.width * 0.5, y: 0),
                            endPoint: CGPoint(x: size.width * 0.5, y: size.height)
                        )
                    )
                }
            }
            Self.drawRainSplashes(
                in: context,
                size: size,
                time: effectiveTime,
                tint: tint,
                count: isWide ? 6 : 3,
                reduceMotion: reduceMotion
            )
        case .spring:
            let petals = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isWide ? 14 : 7)
            for petal in petals {
                var pctx = context
                pctx.translateBy(x: petal.x, y: petal.y)
                pctx.rotate(by: .radians(petal.rotationRadians))
                let color = petal.variant.isMultiple(of: 2)
                    ? Color(red: 0.98, green: 0.58, blue: 0.74).opacity(0.56)
                    : Color(red: 1.0, green: 0.80, blue: 0.88).opacity(0.60)
                pctx.fill(
                    Path(ellipseIn: CGRect(
                        x: -petal.size.width * 0.5,
                        y: -petal.size.height * 0.5,
                        width: petal.size.width,
                        height: petal.size.height
                    )),
                    with: .color(color)
                )
            }
        case .autumn:
            let leaves = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isWide ? 14 : 7)
            for leaf in leaves {
                var lctx = context
                lctx.translateBy(x: leaf.x, y: leaf.y)
                lctx.rotate(by: .radians(leaf.rotationRadians))
                let color: Color = switch leaf.variant % 3 {
                case 0: Color(red: 0.94, green: 0.56, blue: 0.16).opacity(0.58)
                case 1: Color(red: 0.86, green: 0.28, blue: 0.18).opacity(0.56)
                default: Color(red: 0.98, green: 0.76, blue: 0.24).opacity(0.54)
                }
                let hw = leaf.size.width * 0.58
                let hh = leaf.size.height * 0.55
                let shape = Path { p in
                    p.move(to: CGPoint(x: -hw, y: 0))
                    p.addQuadCurve(to: CGPoint(x: hw, y: 0), control: CGPoint(x: 0, y: -hh))
                    p.addQuadCurve(to: CGPoint(x: -hw, y: 0), control: CGPoint(x: 0, y: hh))
                    p.closeSubpath()
                }
                lctx.fill(shape, with: .color(color))
            }
        case .summer:
            let tufts = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isWide ? 12 : 6)
            for tuft in tufts {
                let bladeHeight = CGFloat(4.0 + Double(tuft.variant % 3) * 2.0)
                let color = Color(red: 0.26, green: 0.76, blue: 0.50).opacity(0.40)
                var blade = Path()
                blade.move(to: CGPoint(x: tuft.x, y: size.height))
                blade.addQuadCurve(
                    to: CGPoint(x: tuft.x + CGFloat(sin(Double(tuft.variant)) * 3.0), y: size.height - bladeHeight),
                    control: CGPoint(x: tuft.x - 1.5, y: size.height - bladeHeight * 0.5)
                )
                context.stroke(blade, with: .color(color), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
            }
        case .mist:
            let fogPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: 16, phaseOffset: effectiveTime * 0.25))
            context.fill(
                fogPath,
                with: .linearGradient(
                    Gradient(colors: [
                        .clear,
                        (dark ? Color.white : Color(white: 0.56)).opacity(dark ? 0.11 : 0.12),
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height - 16),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
        case .clearNight:
            context.fill(
                Path(CGRect(x: 0, y: size.height - 2.0, width: size.width, height: 2.0)),
                with: .color((dark ? Color(red: 0.76, green: 0.86, blue: 1.0) : Color(red: 0.34, green: 0.46, blue: 0.86)).opacity(0.06))
            )
            if isWide {
                let moonCenter = CGPoint(x: size.width - 20, y: size.height - 20)
                let haloAlpha = 0.07 + 0.03 * sin(effectiveTime * 0.9)
                let haloColor = dark
                    ? Color(red: 0.64, green: 0.78, blue: 1.0)
                    : Color(red: 0.34, green: 0.46, blue: 0.86)
                context.fill(
                    Path(ellipseIn: CGRect(x: moonCenter.x - 15, y: moonCenter.y - 15, width: 30, height: 30)),
                    with: .radialGradient(
                        Gradient(colors: [haloColor.opacity(haloAlpha), .clear]),
                        center: moonCenter,
                        startRadius: 0,
                        endRadius: 15
                    )
                )
                let moonTint = dark
                    ? Color(red: 0.94, green: 0.96, blue: 1.0).opacity(0.36)
                    : Color(red: 0.34, green: 0.46, blue: 0.86).opacity(0.32)
                context.fill(Path(SettingsWeatherGeometry.crescentPath(center: moonCenter, radius: 6.2)), with: .color(moonTint))
            }
        case .sunny:
            let gold = dark
                ? Color(red: 1.0, green: 0.82, blue: 0.34)
                : Color(red: 0.96, green: 0.68, blue: 0.16)
            for idx in 0..<3 {
                let px = size.width * CGFloat(0.18 + Double(idx) * 0.32)
                context.fill(
                    Path(ellipseIn: CGRect(x: px - 18, y: size.height - 4.5, width: 36, height: 4.5)),
                    with: .radialGradient(
                        Gradient(colors: [gold.opacity(0.12), .clear]),
                        center: CGPoint(x: px, y: size.height - 2.2),
                        startRadius: 0,
                        endRadius: 18
                    )
                )
            }
            if isWide {
                let pulse = 0.04 + 0.02 * abs(sin(effectiveTime * 0.75))
                for offset in [CGFloat(0), CGFloat(24)] {
                    var ray = Path()
                    ray.move(to: CGPoint(x: size.width - 48 + offset, y: size.height))
                    ray.addLine(to: CGPoint(x: size.width - 28 + offset, y: size.height))
                    ray.addLine(to: CGPoint(x: size.width - 4 + offset * 0.3, y: size.height * 0.36))
                    ray.addLine(to: CGPoint(x: size.width - 22 + offset * 0.3, y: size.height * 0.36))
                    ray.closeSubpath()
                    context.fill(
                        ray,
                        with: .linearGradient(
                            Gradient(colors: [.clear, gold.opacity(pulse)]),
                            startPoint: CGPoint(x: size.width - 14, y: size.height * 0.36),
                            endPoint: CGPoint(x: size.width - 36, y: size.height)
                        )
                    )
                }
            }
        case .festivalChristmas, .festivalLanterns, .festivalSparks, .festivalConfetti, .none:
            break
        }
    }

    /// Subtle bottom wet sheen, expanding concentric ripples, incoming streaks, and rebounding droplets.
    static func drawRainSplashes(
        in context: GraphicsContext,
        size: CGSize,
        time: TimeInterval,
        tint: Color,
        count: Int,
        reduceMotion: Bool
    ) {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0 else {
            return
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? SettingsWeatherGeometry.heroTime : time
        context.fill(
            Path(CGRect(x: 0, y: size.height - 2.2, width: size.width, height: 2.2)),
            with: .color(tint.opacity(0.14))
        )
        let splashes = SettingsWeatherGeometry.rainSplashSamples(
            in: size,
            at: effectiveTime,
            count: count,
            reduceMotion: reduceMotion
        )
        for splash in splashes {
            var rctx = context
            rctx.opacity = splash.opacity
            let rippleHeight = 2.0 + CGFloat(splash.phase) * 1.1
            rctx.stroke(
                Path(ellipseIn: CGRect(
                    x: splash.x - splash.rippleWidth * 0.5,
                    y: splash.y - rippleHeight * 0.5,
                    width: splash.rippleWidth,
                    height: rippleHeight
                )),
                with: .color(tint),
                lineWidth: 0.9
            )
            if splash.phase > 0.24 {
                let echoWidth = splash.rippleWidth * 0.52
                var echoCtx = context
                echoCtx.opacity = splash.opacity * 0.55
                echoCtx.stroke(
                    Path(ellipseIn: CGRect(
                        x: splash.x - echoWidth * 0.5,
                        y: splash.y - 0.7,
                        width: echoWidth,
                        height: 1.4
                    )),
                    with: .color(tint),
                    lineWidth: 0.65
                )
            }
            if splash.phase < 0.22 {
                var streak = Path()
                streak.move(to: CGPoint(x: splash.x - 0.8, y: splash.y - 5.5))
                streak.addLine(to: CGPoint(x: splash.x, y: splash.y))
                rctx.stroke(
                    streak,
                    with: .color(tint.opacity(0.72)),
                    style: StrokeStyle(lineWidth: 0.85, lineCap: .round)
                )
            }
            if splash.dropletLift > 0.35 {
                for dx in [-splash.spraySpread, CGFloat(0), splash.spraySpread] {
                    let liftScale: CGFloat = dx == 0 ? 1.0 : 0.78
                    rctx.fill(
                        Path(ellipseIn: CGRect(
                            x: splash.x + dx - 0.85,
                            y: splash.y - splash.dropletLift * liftScale - 0.85,
                            width: 1.7,
                            height: 1.7
                        )),
                        with: .color(tint.opacity(0.92))
                    )
                }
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
        case .none, .festivalChristmas, .festivalLanterns, .festivalSparks, .festivalConfetti:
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
                    Gradient(colors: [gold.opacity(dark ? 0.32 : 0.28), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: s * 0.85
                )
            )
            pctx.fill(Path(ellipseIn: CGRect(x: -s * 0.22, y: -s * 0.22, width: s * 0.44, height: s * 0.44)), with: .color(gold.opacity(0.45)))
        case .clearNight:
            let tint = dark ? Color(red: 0.82, green: 0.90, blue: 1.0) : Color(red: 0.34, green: 0.48, blue: 0.90)
            pctx.fill(
                Path(ellipseIn: CGRect(x: -s * 0.85, y: -s * 0.85, width: s * 1.7, height: s * 1.7)),
                with: .radialGradient(
                    Gradient(colors: [tint.opacity(0.13), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: s * 0.85
                )
            )
            let star = Path { p in
                p.move(to: CGPoint(x: 0, y: -s * 0.56))
                p.addQuadCurve(to: CGPoint(x: s * 0.56, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: s * 0.56), control: .zero)
                p.addQuadCurve(to: CGPoint(x: -s * 0.56, y: 0), control: .zero)
                p.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.56), control: .zero)
            }
            pctx.fill(star, with: .color(tint.opacity(0.85)))
        case .mist:
            let mist = dark ? Color.white.opacity(0.24) : Color(white: 0.54).opacity(0.26)
            pctx.scaleBy(x: 1.0, y: 0.27)
            let r = s * 2.1
            pctx.fill(
                Path(ellipseIn: CGRect(x: -r, y: -r, width: r * 2, height: r * 2)),
                with: .radialGradient(
                    Gradient(colors: [mist, .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: r
                )
            )
        }
    }
}
