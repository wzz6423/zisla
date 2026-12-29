import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum IslandSceneryPresentationStyle: Equatable, Sendable {
    case islandBackdrop
    case settingsPreview
}

/// Transient vehicle animation played inside the Dynamic Island or Settings scenery preview when changing region.
struct IslandSceneryTransitTransition: Equatable, Identifiable {
    let id = UUID()
    let artwork: IslandSceneryTransitArtwork
    let startedAt: Date
    var duration: TimeInterval = 2.4
}

enum IslandSceneryGroundStyle: Equatable, Sendable {
    case snow
    case rain
    case petals
    case leaves
    case grass
    case confetti
    case warmGlow
}

struct IslandSceneryConfiguration: Equatable {
    let snapshot: IslandScenerySnapshot
    let artwork: IslandSceneryResolvedArtwork
    let presentation: IslandSceneryPresentationStyle
    var transitTransition: IslandSceneryTransitTransition?
    var liveWeather: SettingsWeatherEffectKind = .none

    init(
        snapshot: IslandScenerySnapshot,
        artwork: IslandSceneryResolvedArtwork,
        presentation: IslandSceneryPresentationStyle = .islandBackdrop,
        transitTransition: IslandSceneryTransitTransition? = nil,
        liveWeather: SettingsWeatherEffectKind = .none
    ) {
        self.snapshot = snapshot
        self.artwork = artwork
        self.presentation = presentation
        self.transitTransition = transitTransition
        self.liveWeather = liveWeather
    }
}

/// Pure, deterministic motion and particle physics for the Dynamic Island seasonal/festival backdrop.
enum IslandSceneryMotion {
    static let heroTime: TimeInterval = 4.2

    struct ParticleSample: Equatable, Sendable {
        let x: CGFloat
        let y: CGFloat
        let size: CGFloat
        let rotationRadians: Double
        let opacity: Double
        let variant: Int
    }

    static func swayRadians(at time: TimeInterval, reduceMotion: Bool) -> Double {
        guard !reduceMotion, time.isFinite else { return 0 }
        return sin(time * 0.85) * 0.018 + sin(time * 1.45 + 1.1) * 0.007
    }

    static func particleSamples(
        in size: CGSize,
        at time: TimeInterval,
        count: Int,
        motions: [IslandSceneryParticleMotion],
        verticalBand: ClosedRange<CGFloat> = 0.0...1.0,
        reduceMotion: Bool
    ) -> [ParticleSample] {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0, !motions.isEmpty else {
            return []
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? heroTime : time
        let bandTop = size.height * verticalBand.lowerBound
        let bandSpan = size.height * max(0.05, verticalBand.upperBound - verticalBand.lowerBound)
        let isCompactBand = (verticalBand.upperBound - verticalBand.lowerBound) < 0.5
        var samples: [ParticleSample] = []
        samples.reserveCapacity(count)

        for index in 0..<count {
            let motion = motions[index % motions.count]
            let seed = Double(index)
            let cycle = isCompactBand
                ? (5.5 + Double(index % 5) * 1.25)
                : (6.5 + Double(index % 5) * 1.45)
            let phaseOffset = (seed * 0.371).truncatingRemainder(dividingBy: 1.0)
            let rawProgress = (effectiveTime / cycle + phaseOffset).truncatingRemainder(dividingBy: 1.0)
            let progress = rawProgress < 0 ? rawProgress + 1.0 : rawProgress
            let edgeFade = min(smoothstep(progress / 0.14), smoothstep((1.0 - progress) / 0.18))
            let baseSize = CGFloat(3.4 + Double(index % 4) * 1.25)
            let directionSign = index.isMultiple(of: 2) ? 1.0 : -1.0

            let x: CGFloat
            let y: CGFloat
            let rotation: Double
            let opacity: Double

            switch motion {
            case .canopyFall:
                let originX = 0.02 + ((seed * 0.193).truncatingRemainder(dividingBy: 0.46))
                let flutter = sin(effectiveTime * (1.1 + Double(index % 4) * 0.25) + seed * 1.7) * 12.0
                x = size.width * CGFloat(originX + progress * 0.24) + CGFloat(flutter)
                y = isCompactBand
                    ? (bandTop + bandSpan * CGFloat(progress * 1.04))
                    : (bandTop + bandSpan * CGFloat(-0.06 + progress * 1.14))
                rotation = effectiveTime * 0.90 * directionSign + seed * 0.9
                opacity = edgeFade
            case .fullWidthFallTumble:
                let originX = 0.02 + ((seed * 0.317).truncatingRemainder(dividingBy: 0.92))
                let flutter = sin(effectiveTime * (0.9 + Double(index % 4) * 0.2) + seed * 1.7) * 10.0
                x = size.width * CGFloat(originX + progress * 0.08) + CGFloat(flutter)
                y = isCompactBand
                    ? (bandTop + bandSpan * CGFloat(progress * 1.04))
                    : (bandTop + bandSpan * CGFloat(-0.06 + progress * 1.14))
                rotation = effectiveTime * 0.55 * directionSign + seed * 0.9
                opacity = edgeFade
            case .fullWidthFallUpright:
                let originX = 0.04 + ((seed * 0.317).truncatingRemainder(dividingBy: 0.88))
                let flutter = sin(effectiveTime * 1.0 + seed * 1.5) * 8.0
                x = size.width * CGFloat(originX + progress * 0.06) + CGFloat(flutter)
                y = isCompactBand
                    ? (bandTop + bandSpan * CGFloat(progress * 1.04))
                    : (bandTop + bandSpan * CGFloat(-0.06 + progress * 1.14))
                rotation = sin(effectiveTime * 1.6 + seed * 1.3) * 0.14
                opacity = edgeFade
            case .risingUpright:
                let originX = 0.05 + ((seed * 0.317).truncatingRemainder(dividingBy: 0.88))
                let flutter = sin(effectiveTime * 0.95 + seed * 1.7) * 6.0
                x = size.width * CGFloat(originX + progress * 0.05) + CGFloat(flutter)
                y = isCompactBand
                    ? (bandTop + bandSpan * CGFloat(1.02 - progress * 1.02))
                    : (bandTop + bandSpan * CGFloat(1.06 - progress * 1.14))
                rotation = sin(effectiveTime * 1.2 + seed * 1.5) * 0.12
                opacity = edgeFade
            case .floatingFirefly:
                let originX = 0.04 + ((seed * 0.271).truncatingRemainder(dividingBy: 0.68))
                x = size.width * CGFloat(originX + progress * 0.06) + CGFloat(sin(effectiveTime * 0.9 + seed * 2.1) * 18.0)
                let wave = CGFloat(cos(effectiveTime * 1.3 + seed) * (isCompactBand ? min(bandSpan * 0.14, 6.0) : 10.0))
                y = isCompactBand
                    ? max(bandTop, bandTop + bandSpan * CGFloat(0.94 - progress * 0.84) + wave)
                    : (bandTop + bandSpan * CGFloat(0.96 - progress * 0.88) + wave)
                rotation = sin(effectiveTime * 1.4 + seed) * 0.14
                let pulse = 0.55 + 0.45 * (0.5 + 0.5 * sin(effectiveTime * 2.6 + seed * 2.3))
                opacity = edgeFade * pulse
            case .floatingSparkle:
                let originX = 0.05 + ((seed * 0.317).truncatingRemainder(dividingBy: 0.88))
                let flutter = sin(effectiveTime * 1.0 + seed * 1.9) * 5.0
                x = size.width * CGFloat(originX + progress * 0.04) + CGFloat(flutter)
                y = isCompactBand
                    ? (bandTop + bandSpan * CGFloat(1.00 - progress * 0.96))
                    : (bandTop + bandSpan * CGFloat(1.04 - progress * 1.10))
                rotation = effectiveTime * 0.35 * directionSign + seed * 0.9
                let twinkle = 0.62 + 0.38 * (0.5 + 0.5 * sin(effectiveTime * 3.1 + seed * 1.9))
                opacity = edgeFade * twinkle
            }

            samples.append(ParticleSample(
                x: x,
                y: y,
                size: baseSize,
                rotationRadians: rotation,
                opacity: opacity,
                variant: index
            ))
        }
        return samples
    }

    struct FireworkSample: Equatable, Sendable {
        let center: CGPoint
        let scale: CGFloat
        let opacity: Double
        let rotationRadians: Double
        let flashOpacity: Double
        let variant: Int
    }

    static func fireworkSamples(
        in size: CGSize,
        at time: TimeInterval,
        count: Int,
        avoidCenterNotch: Bool = false,
        reduceMotion: Bool
    ) -> [FireworkSample] {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 24, size.height > 24,
              count > 0 else {
            return []
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? heroTime : time
        var samples: [FireworkSample] = []
        samples.reserveCapacity(count)

        for index in 0..<count {
            let seed = Double(index)
            let cycle = 3.2 + Double(index % 3) * 0.75
            let offset = (seed * 0.41).truncatingRemainder(dividingBy: 1.0)
            let cyclePosition = effectiveTime / cycle + offset
            let cycleIndex = Int(floor(cyclePosition))
            let progress = cyclePosition - floor(cyclePosition)

            let hashA = UInt64(bitPattern: Int64(cycleIndex)) &* 2_654_435_761 ^ UInt64(index) &* 2_246_822_519
            let hashB = UInt64(bitPattern: Int64(cycleIndex &+ 17)) &* 1_597_334_677 ^ UInt64(index &+ 3) &* 3_812_015_801
            let unitA = Double(hashA % 1000) / 999.0
            let unitB = Double(hashB % 1000) / 999.0
            let jitterX = (unitA - 0.5) * 0.08
            let jitterY = (unitB - 0.5) * 0.08

            let inv = 1.0 - progress
            let eased = 1.0 - inv * inv * inv
            let scale = CGFloat(0.38 + eased * 0.66)
            let fadeIn = smoothstep(progress / 0.14)
            let fadeOut = smoothstep((1.0 - progress) / 0.42)
            let opacity = min(fadeIn, fadeOut)
            let flashOpacity = reduceMotion ? 0.22 : (smoothstep(progress / 0.10) * smoothstep((0.48 - progress) / 0.30))
            let rotationRadians = reduceMotion
                ? 0
                : (progress - 0.5) * 0.14 * (index.isMultiple(of: 2) ? 1.0 : -1.0)

            let xFraction: Double
            let baseYFraction: Double
            if avoidCenterNotch {
                // Keep bursts in the visible left/right upper sky bands outside the center hardware notch strip.
                if index.isMultiple(of: 2) {
                    xFraction = min(max(0.17 + ((index / 2).isMultiple(of: 2) ? 0.0 : 0.12) + jitterX, 0.10), 0.33)
                } else {
                    xFraction = min(max(0.71 + ((index / 2).isMultiple(of: 2) ? 0.10 : 0.0) + jitterX, 0.67), 0.88)
                }
                baseYFraction = 0.20 + Double((index / 2) % 2) * 0.13 + jitterY * 0.4
            } else {
                xFraction = count == 1
                    ? 0.52
                    : (0.18 + (Double(index) / Double(max(count - 1, 1))) * 0.64 + jitterX)
                baseYFraction = 0.24 + Double(index % 2) * 0.12 + jitterY * 0.4
            }
            let driftY = CGFloat(progress * 0.06) * size.height

            samples.append(FireworkSample(
                center: CGPoint(x: size.width * CGFloat(xFraction), y: size.height * CGFloat(baseYFraction) + driftY),
                scale: reduceMotion ? 0.88 : scale,
                opacity: reduceMotion ? 0.82 : opacity,
                rotationRadians: rotationRadians,
                flashOpacity: flashOpacity,
                variant: index
            ))
        }
        return samples
    }

    private static func smoothstep(_ raw: Double) -> Double {
        let t = min(max(raw, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

/// Pure layout and opacity tokens keeping expanded Dynamic Island scenery subtle and unobstructed.
enum IslandSceneryBackdropMetrics {
    static func artworkAlpha(isPreview: Bool, surfaceTone: IslandSurfaceTone, reduceTransparency: Bool) -> Double {
        if isPreview { return 0.78 }
        if reduceTransparency { return 0.18 }
        return surfaceTone == .day ? 0.24 : 0.22
    }

    static func topEffectAlpha(isPreview: Bool, reduceTransparency: Bool) -> Double {
        if isPreview { return 0.72 }
        return reduceTransparency ? 0.34 : 0.42
    }

    static func particleAlpha(isPreview: Bool) -> Double {
        isPreview ? 0.68 : 0.56
    }

    static func particleCount(isPreview: Bool) -> Int {
        isPreview ? 8 : 10
    }

    static func particleVerticalBand(isPreview: Bool) -> ClosedRange<CGFloat> {
        isPreview ? 0.0...1.0 : 0.78...1.0
    }

    static func particleScale(isPreview: Bool) -> CGFloat {
        isPreview ? 1.85 : 2.05
    }

    static func leftMaxSize(in size: CGSize, isPreview: Bool) -> CGSize {
        if isPreview {
            return CGSize(width: size.width * 0.30, height: size.height * 0.68)
        }
        return CGSize(width: min(size.width * 0.16, 120), height: min(size.height * 0.38, 86))
    }

    static func rightMaxSize(in size: CGSize, isPreview: Bool) -> CGSize {
        if isPreview {
            return CGSize(width: size.width * 0.34, height: size.height * 0.68)
        }
        return CGSize(width: min(size.width * 0.19, 140), height: min(size.height * 0.38, 86))
    }

    static func fireworkBurstCount(isPreview: Bool) -> Int {
        isPreview ? 2 : 2
    }

    static func fireworkBaseDimension(in size: CGSize, isPreview: Bool) -> CGFloat {
        isPreview ? min(size.height * 0.42, 48) : min(size.height * 0.22, 48)
    }

    static func garlandMaxHeight(in size: CGSize, isPreview: Bool) -> CGFloat {
        isPreview ? min(size.height * 0.24, 28) : min(size.height * 0.15, 38)
    }

    static func glowAlpha(isLeft: Bool, isPreview: Bool) -> Double {
        if isPreview { return isLeft ? 0.20 : 0.22 }
        return isLeft ? 0.09 : 0.10
    }
}

/// GPU-split seasonal/festival backdrop:
/// - Static corner foliage, regional artwork, atmosphere, and garlands are cached in a Metal `.drawingGroup()` texture.
/// - Foreground particles, fireworks, and transit run in a lightweight `TimelineView` overlay with a gentler top fade mask.
struct IslandSceneryBackdropView: View {
    let configuration: IslandSceneryConfiguration
    var isActive: Bool = true
    var surfaceTone: IslandSurfaceTone = .night
    var reduceTransparency: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
        let isPreview = configuration.presentation == .settingsPreview
        let hasFireworks = !configuration.artwork.fireworkImages.isEmpty
        let hasGarland = configuration.artwork.topGarlandImage != nil
        let hasTransit = configuration.transitTransition != nil
        Group {
            if reduceMotion || !isActive {
                IslandSceneryCanvas(
                    configuration: configuration,
                    time: IslandSceneryMotion.heroTime,
                    surfaceTone: surfaceTone,
                    reduceMotion: true,
                    reduceTransparency: reduceTransparency,
                    layoutDirection: layoutDirection
                )
            } else if isPreview {
                TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                    IslandSceneryCanvas(
                        configuration: configuration,
                        time: context.date.timeIntervalSinceReferenceDate,
                        surfaceTone: surfaceTone,
                        reduceMotion: false,
                        reduceTransparency: reduceTransparency,
                        layoutDirection: layoutDirection
                    )
                }
            } else {
                ZStack {
                    // Cached GPU texture: static corner art is never re-rasterized per frame.
                    IslandSceneryCanvas(
                        configuration: configuration,
                        time: IslandSceneryMotion.heroTime,
                        surfaceTone: surfaceTone,
                        reduceMotion: true,
                        reduceTransparency: reduceTransparency,
                        layoutDirection: layoutDirection,
                        drawsParticles: false,
                        drawsFireworks: false,
                        drawsTransit: false,
                        drawsGarland: false
                    )
                    TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                        IslandSceneryCanvas(
                            configuration: configuration,
                            time: context.date.timeIntervalSinceReferenceDate,
                            surfaceTone: surfaceTone,
                            reduceMotion: false,
                            reduceTransparency: reduceTransparency,
                            layoutDirection: layoutDirection,
                            drawsStaticLayers: false,
                            drawsParticles: true,
                            drawsFireworks: hasFireworks,
                            drawsTransit: hasTransit,
                            drawsGarland: hasGarland
                        )
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct IslandSceneryCanvas: View {
    let configuration: IslandSceneryConfiguration
    let time: TimeInterval
    var surfaceTone: IslandSurfaceTone = .night
    var reduceMotion: Bool = false
    var reduceTransparency: Bool = false
    var layoutDirection: LayoutDirection = .leftToRight
    var drawsStaticLayers: Bool = true
    var drawsParticles: Bool = true
    var drawsFireworks: Bool = true
    var drawsTransit: Bool = true
    var drawsGarland: Bool = true

    var body: some View {
        let snapshot = configuration.snapshot
        let isPreview = configuration.presentation == .settingsPreview
        let palette = SceneryPalette(season: snapshot.season, festival: snapshot.festival)
        let hasTopEffects = configuration.artwork.topGarlandImage != nil || !configuration.artwork.fireworkImages.isEmpty
        let artworkAlpha = IslandSceneryBackdropMetrics.artworkAlpha(
            isPreview: isPreview,
            surfaceTone: surfaceTone,
            reduceTransparency: reduceTransparency
        )
        let topEffectAlpha = IslandSceneryBackdropMetrics.topEffectAlpha(
            isPreview: isPreview,
            reduceTransparency: reduceTransparency
        )
        let particleAlpha = IslandSceneryBackdropMetrics.particleAlpha(isPreview: isPreview)

        Canvas(opaque: false, rendersAsynchronously: false) { baseContext, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 16, size.height > 16 else { return }

            var context = baseContext
            if layoutDirection == .rightToLeft {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }

            if drawsStaticLayers {
                drawAtmosphereGlow(in: &context, size: size, palette: palette, isPreview: isPreview)
            }
            if drawsFireworks {
                drawTopFireworks(in: &context, size: size, alpha: topEffectAlpha, isPreview: isPreview)
            }
            if drawsStaticLayers {
                drawRightSide(in: &context, size: size, palette: palette, alpha: artworkAlpha, isPreview: isPreview)
                drawLeftSide(in: &context, size: size, palette: palette, alpha: artworkAlpha, isPreview: isPreview)
            }
            if drawsTransit {
                drawTransitTransition(in: &context, size: size, isPreview: isPreview)
            }
            if drawsGarland {
                drawTopGarland(in: &context, size: size, alpha: topEffectAlpha, isPreview: isPreview)
            }
            if drawsParticles {
                Self.drawGroundEffect(
                    in: &context,
                    size: size,
                    snapshot: configuration.snapshot,
                    liveWeather: configuration.liveWeather,
                    accentColor: palette.accent,
                    time: time,
                    reduceMotion: reduceMotion,
                    isPreview: isPreview
                )
                drawParticles(in: &context, size: size, palette: palette, alpha: particleAlpha)
            }
        }
        .mask {
            if isPreview {
                Rectangle()
            } else if !drawsStaticLayers {
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.45), location: 0.0),
                        .init(color: .white.opacity(0.92), location: 0.14),
                        .init(color: .white, location: 0.26),
                        .init(color: .white, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else if hasTopEffects {
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.28), location: 0.0),
                        .init(color: .white.opacity(0.72), location: 0.16),
                        .init(color: .white.opacity(0.96), location: 0.36),
                        .init(color: .white, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.06), location: 0.0),
                        .init(color: .white.opacity(0.38), location: 0.22),
                        .init(color: .white.opacity(0.90), location: 0.44),
                        .init(color: .white, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
        .drawingGroup()
    }

    // MARK: - Top Fireworks & Festival Garlands

    private func drawTopFireworks(
        in context: inout GraphicsContext,
        size: CGSize,
        alpha: Double,
        isPreview: Bool
    ) {
        let fireworks = configuration.artwork.fireworkImages
        guard !fireworks.isEmpty else { return }
        let burstCount = IslandSceneryBackdropMetrics.fireworkBurstCount(isPreview: isPreview)
        let samples = IslandSceneryMotion.fireworkSamples(
            in: size,
            at: time,
            count: burstCount,
            avoidCenterNotch: !isPreview,
            reduceMotion: reduceMotion
        )
        let baseDimension = IslandSceneryBackdropMetrics.fireworkBaseDimension(in: size, isPreview: isPreview)

        for sample in samples {
            let image = fireworks[sample.variant % fireworks.count]
            let resolved = context.resolve(Image(nsImage: image))
            guard resolved.size.width > 0, resolved.size.height > 0 else { continue }
            let aspect = resolved.size.width / resolved.size.height
            let drawHeight = baseDimension * sample.scale
            let drawWidth = drawHeight * aspect

            if sample.flashOpacity > 0.005 {
                let flashRadius = max(drawWidth, drawHeight) * 0.78
                let flashRect = CGRect(
                    x: sample.center.x - flashRadius,
                    y: sample.center.y - flashRadius,
                    width: flashRadius * 2,
                    height: flashRadius * 2
                )
                context.fill(
                    Path(ellipseIn: flashRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            Color(red: 1.0, green: 0.78, blue: 0.42).opacity(sample.flashOpacity * alpha * 0.32),
                            .clear,
                        ]),
                        center: sample.center,
                        startRadius: 0,
                        endRadius: flashRadius
                    )
                )
            }

            var fctx = context
            fctx.opacity = sample.opacity * alpha
            fctx.translateBy(x: sample.center.x, y: sample.center.y)
            fctx.rotate(by: .radians(sample.rotationRadians))
            fctx.draw(resolved, in: CGRect(x: -drawWidth / 2, y: -drawHeight / 2, width: drawWidth, height: drawHeight))
        }
    }

    private func drawTopGarland(
        in context: inout GraphicsContext,
        size: CGSize,
        alpha: Double,
        isPreview: Bool
    ) {
        guard let garland = configuration.artwork.topGarlandImage else { return }
        let resolved = context.resolve(Image(nsImage: garland))
        guard resolved.size.width > 0, resolved.size.height > 0 else { return }
        let aspect = resolved.size.width / resolved.size.height
        let maxHeight = IslandSceneryBackdropMetrics.garlandMaxHeight(in: size, isPreview: isPreview)
        let singleWidth = maxHeight * aspect
        let sway = IslandSceneryMotion.swayRadians(at: time, reduceMotion: reduceMotion)

        if singleWidth < size.width * 0.72 {
            // Frame both top wings symmetrically and feather inner edges so cut-off pine/lantern textures dissolve cleanly.
            let wingWidth = min(singleWidth, size.width * 0.52)
            let wingHeight = wingWidth / aspect
            let wingFade = Gradient(stops: [
                .init(color: .white, location: 0.0),
                .init(color: .white, location: 0.52),
                .init(color: .white.opacity(0.62), location: 0.72),
                .init(color: .white.opacity(0.18), location: 0.88),
                .init(color: .clear, location: 0.99),
            ])

            context.drawLayer { layerCtx in
                layerCtx.translateBy(x: -2, y: -2)
                layerCtx.rotate(by: .radians(sway * 0.35))
                var imageCtx = layerCtx
                imageCtx.opacity = alpha
                imageCtx.draw(resolved, in: CGRect(x: 0, y: 0, width: wingWidth, height: wingHeight))
                layerCtx.blendMode = .destinationIn
                layerCtx.fill(
                    Path(CGRect(x: -4, y: -4, width: wingWidth + 8, height: wingHeight + 16)),
                    with: .linearGradient(
                        wingFade,
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: wingWidth, y: 0)
                    )
                )
            }

            context.drawLayer { layerCtx in
                layerCtx.translateBy(x: size.width + 2, y: -2)
                layerCtx.scaleBy(x: -1, y: 1)
                layerCtx.rotate(by: .radians(-sway * 0.35))
                var imageCtx = layerCtx
                imageCtx.opacity = alpha
                imageCtx.draw(resolved, in: CGRect(x: 0, y: 0, width: wingWidth, height: wingHeight))
                layerCtx.blendMode = .destinationIn
                layerCtx.fill(
                    Path(CGRect(x: -4, y: -4, width: wingWidth + 8, height: wingHeight + 16)),
                    with: .linearGradient(
                        wingFade,
                        startPoint: CGPoint(x: 0, y: 0),
                        endPoint: CGPoint(x: wingWidth, y: 0)
                    )
                )
            }
            return
        }

        let maxWidth = size.width * (isPreview ? 0.92 : 0.88)
        let drawWidth = min(maxWidth, singleWidth)
        let drawHeight = drawWidth / aspect
        let spanFade = Gradient(stops: [
            .init(color: .clear, location: 0.0),
            .init(color: .white, location: 0.10),
            .init(color: .white, location: 0.90),
            .init(color: .clear, location: 1.0),
        ])
        context.drawLayer { layerCtx in
            layerCtx.translateBy(x: size.width / 2, y: -2)
            layerCtx.rotate(by: .radians(sway * 0.45))
            var imageCtx = layerCtx
            imageCtx.opacity = alpha
            imageCtx.draw(resolved, in: CGRect(x: -drawWidth / 2, y: 0, width: drawWidth, height: drawHeight))
            layerCtx.blendMode = .destinationIn
            layerCtx.fill(
                Path(CGRect(x: -drawWidth / 2 - 4, y: -4, width: drawWidth + 8, height: drawHeight + 16)),
                with: .linearGradient(
                    spanFade,
                    startPoint: CGPoint(x: -drawWidth / 2, y: 0),
                    endPoint: CGPoint(x: drawWidth / 2, y: 0)
                )
            )
        }
    }

    private func drawTransitTransition(
        in context: inout GraphicsContext,
        size: CGSize,
        isPreview: Bool
    ) {
        guard let transit = configuration.transitTransition else { return }
        let elapsed = time - transit.startedAt.timeIntervalSinceReferenceDate
        let resolved = context.resolve(Image(nsImage: transit.artwork.image))
        let drawSize = LanguageSwitchTransitMotion.fittedSize(
            imageSize: resolved.size,
            in: size,
            kind: transit.artwork.kind
        )
        guard drawSize.width > 0, drawSize.height > 0 else { return }
        let sample = LanguageSwitchTransitMotion.sample(
            in: size,
            elapsed: elapsed,
            duration: transit.duration,
            kind: transit.artwork.kind,
            drawSize: drawSize,
            reduceMotion: reduceMotion
        )
        guard sample.opacity > 0.001 else { return }

        var tctx = context
        tctx.opacity = sample.opacity * (isPreview ? 0.94 : (reduceTransparency ? 0.72 : 0.84))
        tctx.translateBy(x: sample.center.x, y: sample.center.y)
        tctx.rotate(by: .radians(sample.rotationRadians))
        tctx.draw(resolved, in: CGRect(x: -drawSize.width / 2, y: -drawSize.height / 2, width: drawSize.width, height: drawSize.height))
    }

    // MARK: - Atmosphere

    private func drawAtmosphereGlow(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        isPreview: Bool
    ) {
        let leftCenter = CGPoint(x: size.width * 0.12, y: size.height * 0.72)
        let leftRadius = max(size.width * 0.26, size.height * 0.65)
        context.fill(
            Path(ellipseIn: CGRect(
                x: leftCenter.x - leftRadius, y: leftCenter.y - leftRadius,
                width: leftRadius * 2, height: leftRadius * 2
            )),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: palette.leftGlow.opacity(IslandSceneryBackdropMetrics.glowAlpha(isLeft: true, isPreview: isPreview)), location: 0),
                    .init(color: palette.leftGlow.opacity(0.02), location: 0.58),
                    .init(color: .clear, location: 1),
                ]),
                center: leftCenter,
                startRadius: 0,
                endRadius: leftRadius
            )
        )

        let rightCenter = CGPoint(x: size.width * 0.86, y: size.height * 0.74)
        let rightRadius = max(size.width * 0.26, size.height * 0.65)
        context.fill(
            Path(ellipseIn: CGRect(
                x: rightCenter.x - rightRadius, y: rightCenter.y - rightRadius,
                width: rightRadius * 2, height: rightRadius * 2
            )),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: palette.rightGlow.opacity(IslandSceneryBackdropMetrics.glowAlpha(isLeft: false, isPreview: isPreview)), location: 0),
                    .init(color: palette.rightGlow.opacity(0.02), location: 0.58),
                    .init(color: .clear, location: 1),
                ]),
                center: rightCenter,
                startRadius: 0,
                endRadius: rightRadius
            )
        )
    }

    // MARK: - Left Seasonal / Festival Tree

    private func drawLeftSide(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        alpha: Double,
        isPreview: Bool
    ) {
        let sway = IslandSceneryMotion.swayRadians(at: time, reduceMotion: reduceMotion)

        if let leftImage = configuration.artwork.leftImage {
            let resolved = context.resolve(Image(nsImage: leftImage))
            guard resolved.size.width > 0, resolved.size.height > 0 else { return }
            let aspect = resolved.size.width / resolved.size.height
            let maxBounds = IslandSceneryBackdropMetrics.leftMaxSize(in: size, isPreview: isPreview)
            let drawWidth = min(maxBounds.width, maxBounds.height * aspect)
            let drawHeight = drawWidth / aspect
            let anchor = CGPoint(x: 0, y: size.height)

            var imageContext = context
            imageContext.opacity = alpha
            imageContext.translateBy(x: anchor.x, y: anchor.y)
            imageContext.rotate(by: .radians(sway))
            let rect = CGRect(x: -4, y: -drawHeight + 2, width: drawWidth, height: drawHeight)
            imageContext.draw(resolved, in: rect)
            return
        }

        drawProceduralSeasonalTree(
            in: &context,
            size: size,
            season: configuration.snapshot.season,
            festival: configuration.snapshot.festival,
            palette: palette,
            sway: sway,
            alpha: alpha,
            isPreview: isPreview
        )
    }

    private func drawProceduralSeasonalTree(
        in context: inout GraphicsContext,
        size: CGSize,
        season: IslandSeason,
        festival: IslandFestival?,
        palette: SceneryPalette,
        sway: Double,
        alpha: Double,
        isPreview: Bool
    ) {
        let treeHeight = min(size.height * (isPreview ? 0.68 : 0.38), isPreview ? 82 : 86)
        let treeWidth = min(size.width * (isPreview ? 0.28 : 0.16), treeHeight * 1.48)
        let baseY = size.height + 2

        var treeContext = context
        treeContext.opacity = alpha
        treeContext.translateBy(x: 0, y: baseY)
        treeContext.rotate(by: .radians(sway))

        // Main sweeping trunk and secondary boughs anchored at bottom-left.
        let trunk = Path { path in
            path.move(to: CGPoint(x: -4, y: 0))
            path.addCurve(
                to: CGPoint(x: treeWidth * 0.42, y: -treeHeight * 0.68),
                control1: CGPoint(x: treeWidth * 0.08, y: -treeHeight * 0.32),
                control2: CGPoint(x: treeWidth * 0.18, y: -treeHeight * 0.56)
            )
            path.addCurve(
                to: CGPoint(x: treeWidth * 0.48, y: -treeHeight * 0.65),
                control1: CGPoint(x: treeWidth * 0.45, y: -treeHeight * 0.68),
                control2: CGPoint(x: treeWidth * 0.47, y: -treeHeight * 0.67)
            )
            path.addCurve(
                to: CGPoint(x: treeWidth * 0.14, y: 0),
                control1: CGPoint(x: treeWidth * 0.26, y: -treeHeight * 0.48),
                control2: CGPoint(x: treeWidth * 0.16, y: -treeHeight * 0.24)
            )
            path.closeSubpath()
        }
        treeContext.fill(trunk, with: .color(palette.bark))

        let branches: [(CGPoint, CGPoint, CGPoint, CGFloat)] = [
            (
                CGPoint(x: treeWidth * 0.18, y: -treeHeight * 0.44),
                CGPoint(x: treeWidth * 0.48, y: -treeHeight * 0.54),
                CGPoint(x: treeWidth * 0.84, y: -treeHeight * 0.50),
                max(2.2, treeHeight * 0.032)
            ),
            (
                CGPoint(x: treeWidth * 0.28, y: -treeHeight * 0.58),
                CGPoint(x: treeWidth * 0.54, y: -treeHeight * 0.78),
                CGPoint(x: treeWidth * 0.92, y: -treeHeight * 0.72),
                max(1.8, treeHeight * 0.025)
            ),
            (
                CGPoint(x: treeWidth * 0.10, y: -treeHeight * 0.34),
                CGPoint(x: treeWidth * 0.36, y: -treeHeight * 0.36),
                CGPoint(x: treeWidth * 0.62, y: -treeHeight * 0.28),
                max(1.6, treeHeight * 0.022)
            ),
            (
                CGPoint(x: treeWidth * 0.36, y: -treeHeight * 0.64),
                CGPoint(x: treeWidth * 0.46, y: -treeHeight * 0.88),
                CGPoint(x: treeWidth * 0.68, y: -treeHeight * 0.92),
                max(1.5, treeHeight * 0.020)
            ),
        ]

        for (start, control, end, width) in branches {
            let branchPath = Path { path in
                path.move(to: start)
                path.addQuadCurve(to: end, control: control)
            }
            treeContext.stroke(
                branchPath,
                with: .color(palette.bark),
                style: StrokeStyle(lineWidth: width, lineCap: .round)
            )
        }

        // Layered foliage or snow-capped clusters.
        let clusters: [(x: CGFloat, y: CGFloat, rx: CGFloat, ry: CGFloat, accent: Bool)] = [
            (0.18, -0.78, 0.24, 0.16, false),
            (0.42, -0.84, 0.28, 0.17, true),
            (0.66, -0.86, 0.24, 0.15, false),
            (0.84, -0.71, 0.20, 0.13, true),
            (0.56, -0.60, 0.25, 0.14, false),
            (0.78, -0.50, 0.19, 0.12, true),
            (0.32, -0.58, 0.20, 0.13, true),
            (0.58, -0.32, 0.16, 0.10, false),
        ]

        for (idx, c) in clusters.enumerated() {
            let rect = CGRect(
                x: treeWidth * (c.x - c.rx),
                y: treeHeight * (c.y - c.ry),
                width: treeWidth * c.rx * 2,
                height: treeHeight * c.ry * 2
            )
            let fillColor = c.accent ? palette.foliageSecondary : palette.foliagePrimary
            treeContext.fill(
                Path(ellipseIn: rect),
                with: .color(fillColor.opacity(idx.isMultiple(of: 2) ? 0.78 : 0.66))
            )

            // Seasonal highlights: spring petals, summer sun-leaf tips, autumn gold, winter snow cap.
            let highlightRect = CGRect(
                x: rect.minX + rect.width * 0.14,
                y: rect.minY + rect.height * 0.06,
                width: rect.width * 0.68,
                height: rect.height * (season == .winter ? 0.42 : 0.48)
            )
            treeContext.fill(
                Path(ellipseIn: highlightRect),
                with: .color(palette.foliageHighlight.opacity(season == .winter ? 0.78 : 0.46))
            )
        }

        // Delicate blossoms or buds along the branches in spring and winter plum season.
        if season == .spring || season == .winter || festival == .hanami {
            let bloomPoints: [(CGFloat, CGFloat, CGFloat)] = [
                (0.48, -0.74, 4.0), (0.64, -0.78, 3.6), (0.82, -0.68, 3.8),
                (0.72, -0.52, 3.5), (0.52, -0.54, 4.2), (0.34, -0.68, 3.6),
                (0.58, -0.30, 3.2), (0.88, -0.74, 3.0), (0.24, -0.82, 3.4),
            ]
            let bloomColor = season == .winter && festival != .hanami
                ? Color(red: 0.94, green: 0.34, blue: 0.42)
                : Color(red: 1.0, green: 0.82, blue: 0.88)
            for (bx, by, r) in bloomPoints {
                drawTinyBlossom(
                    in: &treeContext,
                    center: CGPoint(x: treeWidth * bx, y: treeHeight * by),
                    radius: r,
                    color: bloomColor
                )
            }
        }

        // Festival ornaments hung from the left tree branch.
        if let festival {
            drawLeftFestivalAccents(
                in: &treeContext,
                festival: festival,
                treeWidth: treeWidth,
                treeHeight: treeHeight
            )
        }
    }

    private func drawLeftFestivalAccents(
        in context: inout GraphicsContext,
        festival: IslandFestival,
        treeWidth: CGFloat,
        treeHeight: CGFloat
    ) {
        let pendulum = reduceMotion ? 0 : sin(time * 1.6) * 0.08
        switch festival.particleStyle {
        case .lanterns:
            let anchors = [
                CGPoint(x: treeWidth * 0.56, y: -treeHeight * 0.50),
                CGPoint(x: treeWidth * 0.80, y: -treeHeight * 0.48),
            ]
            for (index, anchor) in anchors.enumerated() {
                var lanternCtx = context
                lanternCtx.translateBy(x: anchor.x, y: anchor.y)
                lanternCtx.rotate(by: .radians(pendulum * (index == 0 ? 1.0 : -0.85)))
                let r = index == 0 ? max(7.0, treeHeight * 0.07) : max(5.5, treeHeight * 0.055)
                let stringLen = r * 1.2
                var cord = Path()
                cord.move(to: .zero)
                cord.addLine(to: CGPoint(x: 0, y: stringLen))
                lanternCtx.stroke(cord, with: .color(Color(red: 0.98, green: 0.82, blue: 0.38)), lineWidth: 1.0)

                let glowRect = CGRect(x: -r * 1.9, y: stringLen - r * 0.6, width: r * 3.8, height: r * 3.4)
                lanternCtx.fill(
                    Path(ellipseIn: glowRect),
                    with: .radialGradient(
                        Gradient(colors: [Color(red: 1.0, green: 0.52, blue: 0.20).opacity(0.55), .clear]),
                        center: CGPoint(x: 0, y: stringLen + r),
                        startRadius: 0,
                        endRadius: r * 1.9
                    )
                )
                let bodyColor = (festival == .ramadanNights || festival == .eidAlFitr || festival == .eidAlAdha)
                    ? Color(red: 0.96, green: 0.78, blue: 0.34)
                    : Color(red: 0.92, green: 0.22, blue: 0.18)
                lanternCtx.fill(
                    Path(ellipseIn: CGRect(x: -r, y: stringLen, width: r * 2, height: r * 1.85)),
                    with: .color(bodyColor)
                )
                lanternCtx.fill(
                    Path(CGRect(x: -r * 0.45, y: stringLen - 1.5, width: r * 0.9, height: 2.5)),
                    with: .color(Color(red: 0.98, green: 0.82, blue: 0.34))
                )
                lanternCtx.fill(
                    Path(CGRect(x: -r * 0.45, y: stringLen + r * 1.78, width: r * 0.9, height: 2.5)),
                    with: .color(Color(red: 0.98, green: 0.82, blue: 0.34))
                )
            }

        case .snowSparkles:
            let ornaments: [(CGFloat, CGFloat, Color)] = [
                (0.46, -0.56, Color(red: 0.92, green: 0.24, blue: 0.22)),
                (0.64, -0.64, Color(red: 0.98, green: 0.80, blue: 0.28)),
                (0.80, -0.52, Color(red: 0.92, green: 0.24, blue: 0.22)),
                (0.32, -0.74, Color(red: 0.98, green: 0.86, blue: 0.42)),
                (0.72, -0.76, Color(red: 0.42, green: 0.82, blue: 0.98)),
            ]
            for (index, item) in ornaments.enumerated() {
                let twinkle = reduceMotion ? 0.85 : 0.60 + 0.40 * sin(time * 2.8 + Double(index) * 1.3)
                let center = CGPoint(x: treeWidth * item.0, y: treeHeight * item.1)
                let r: CGFloat = 4.2
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - r * 2.2, y: center.y - r * 2.2, width: r * 4.4, height: r * 4.4)),
                    with: .radialGradient(
                        Gradient(colors: [item.2.opacity(0.55 * twinkle), .clear]),
                        center: center,
                        startRadius: 0,
                        endRadius: r * 2.2
                    )
                )
                context.fill(
                    Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                    with: .color(item.2.opacity(0.92))
                )
            }

        default:
            break
        }
    }

    private func drawTinyBlossom(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        for petal in 0..<5 {
            let angle = Double(petal) * (.pi * 2.0 / 5.0)
            let px = center.x + CGFloat(cos(angle)) * radius * 0.58
            let py = center.y + CGFloat(sin(angle)) * radius * 0.58
            context.fill(
                Path(ellipseIn: CGRect(
                    x: px - radius * 0.48,
                    y: py - radius * 0.48,
                    width: radius * 0.96,
                    height: radius * 0.96
                )),
                with: .color(color.opacity(0.85))
            )
        }
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius * 0.25, y: center.y - radius * 0.25,
                                   width: radius * 0.5, height: radius * 0.5)),
            with: .color(Color(red: 1.0, green: 0.92, blue: 0.58).opacity(0.90))
        )
    }

    // MARK: - Right Region / Festival Artwork

    private func drawRightSide(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        alpha: Double,
        isPreview: Bool
    ) {
        let driftX: CGFloat = reduceMotion ? 0 : CGFloat(sin(time * 0.55)) * 2.2

        if let rightImage = configuration.artwork.rightImage {
            let resolved = context.resolve(Image(nsImage: rightImage))
            guard resolved.size.width > 0, resolved.size.height > 0 else { return }
            let aspect = resolved.size.width / resolved.size.height
            let maxBounds = IslandSceneryBackdropMetrics.rightMaxSize(in: size, isPreview: isPreview)
            let drawWidth = min(maxBounds.width, maxBounds.height * aspect)
            let drawHeight = drawWidth / aspect
            let rect = CGRect(
                x: size.width - drawWidth + driftX + 4,
                y: size.height - drawHeight + 2,
                width: drawWidth,
                height: drawHeight
            )
            var imageContext = context
            imageContext.opacity = alpha
            imageContext.draw(resolved, in: rect)
            return
        }

        if let festival = configuration.snapshot.festival {
            drawProceduralFestivalCenterpiece(
                in: &context,
                size: size,
                festival: festival,
                palette: palette,
                alpha: alpha,
                isPreview: isPreview
            )
        } else {
            drawProceduralRegionFallback(
                in: &context,
                size: size,
                palette: palette,
                alpha: alpha
            )
        }
    }

    private func drawProceduralFestivalCenterpiece(
        in context: inout GraphicsContext,
        size: CGSize,
        festival: IslandFestival,
        palette: SceneryPalette,
        alpha: Double,
        isPreview: Bool
    ) {
        let h = min(size.height * (isPreview ? 0.66 : 0.38), isPreview ? 76 : 86)
        let cx = size.width - h * 0.72
        let baseY = size.height - 2
        var fctx = context
        fctx.opacity = alpha

        switch festival {
        case .christmas, .orthodoxChristmas:
            // Layered evergreen Christmas tree with golden star and glowing ornaments.
            let treeColors = [
                Color(red: 0.14, green: 0.42, blue: 0.28),
                Color(red: 0.18, green: 0.50, blue: 0.34),
                Color(red: 0.24, green: 0.58, blue: 0.40),
            ]
            fctx.fill(
                Path(roundedRect: CGRect(x: cx - h * 0.08, y: baseY - h * 0.14, width: h * 0.16, height: h * 0.14), cornerRadius: 2),
                with: .color(Color(red: 0.42, green: 0.26, blue: 0.18))
            )
            for tier in 0..<3 {
                let tierWidth = h * (0.78 - CGFloat(tier) * 0.18)
                let bottom = baseY - h * (0.12 + CGFloat(tier) * 0.22)
                let top = bottom - h * 0.36
                let triangle = Path { p in
                    p.move(to: CGPoint(x: cx, y: top))
                    p.addLine(to: CGPoint(x: cx + tierWidth / 2, y: bottom))
                    p.addLine(to: CGPoint(x: cx - tierWidth / 2, y: bottom))
                    p.closeSubpath()
                }
                fctx.fill(triangle, with: .color(treeColors[tier]))
            }
            let starCenter = CGPoint(x: cx, y: baseY - h * 0.94)
            drawStarburst(in: &fctx, center: starCenter, radius: h * 0.11, color: Color(red: 1.0, green: 0.86, blue: 0.36))
            let bulbs: [(CGFloat, CGFloat, Color)] = [
                (-0.14, -0.26, .red), (0.12, -0.32, .yellow), (0.0, -0.48, Color(red: 0.42, green: 0.84, blue: 1.0)),
                (-0.10, -0.58, .orange), (0.10, -0.68, .red), (-0.02, -0.78, .yellow),
            ]
            for (dx, dy, color) in bulbs {
                let pt = CGPoint(x: cx + h * dx, y: baseY + h * dy)
                fctx.fill(Path(ellipseIn: CGRect(x: pt.x - 3.5, y: pt.y - 3.5, width: 7, height: 7)), with: .color(color))
            }

        case .springFestival, .lanternFestival, .midAutumnFestival, .tet, .tetTrungThu, .loyKrathong, .obon:
            // Luminous moon or festive halo + pagoda eaves + paired hanging glowing lanterns.
            let moonCenter = CGPoint(x: cx + h * 0.12, y: baseY - h * 0.62)
            let moonRadius = h * 0.24
            fctx.fill(
                Path(ellipseIn: CGRect(
                    x: moonCenter.x - moonRadius * 1.9, y: moonCenter.y - moonRadius * 1.9,
                    width: moonRadius * 3.8, height: moonRadius * 3.8
                )),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 1.0, green: 0.82, blue: 0.42).opacity(0.45), .clear]),
                    center: moonCenter,
                    startRadius: 0,
                    endRadius: moonRadius * 1.9
                )
            )
            fctx.fill(
                Path(ellipseIn: CGRect(
                    x: moonCenter.x - moonRadius, y: moonCenter.y - moonRadius,
                    width: moonRadius * 2, height: moonRadius * 2
                )),
                with: .color(Color(red: 1.0, green: 0.90, blue: 0.62).opacity(0.88))
            )

            // Stylized eaves silhouette at bottom-right.
            let eave = Path { p in
                p.move(to: CGPoint(x: cx - h * 0.56, y: baseY - h * 0.22))
                p.addQuadCurve(
                    to: CGPoint(x: cx + h * 0.04, y: baseY - h * 0.42),
                    control: CGPoint(x: cx - h * 0.24, y: baseY - h * 0.24)
                )
                p.addQuadCurve(
                    to: CGPoint(x: cx + h * 0.64, y: baseY - h * 0.22),
                    control: CGPoint(x: cx + h * 0.32, y: baseY - h * 0.24)
                )
                p.addLine(to: CGPoint(x: cx + h * 0.44, y: baseY))
                p.addLine(to: CGPoint(x: cx - h * 0.36, y: baseY))
                p.closeSubpath()
            }
            fctx.fill(eave, with: .color(Color(red: 0.56, green: 0.14, blue: 0.14).opacity(0.88)))

            let lanternOffsets: [(CGFloat, CGFloat, CGFloat)] = [
                (-0.34, -0.20, h * 0.11),
                (0.28, -0.26, h * 0.13),
                (0.02, -0.14, h * 0.09),
            ]
            for (dx, dy, r) in lanternOffsets {
                let center = CGPoint(x: cx + h * dx, y: baseY + h * dy)
                fctx.fill(
                    Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r * 0.85, width: r * 2, height: r * 1.7)),
                    with: .color(Color(red: 0.94, green: 0.24, blue: 0.18))
                )
                fctx.fill(
                    Path(ellipseIn: CGRect(x: center.x - r * 0.45, y: center.y - r * 0.55, width: r * 0.9, height: r * 1.1)),
                    with: .color(Color(red: 1.0, green: 0.80, blue: 0.36).opacity(0.62))
                )
            }

        case .ramadanNights, .eidAlFitr, .eidAlAdha:
            // Crescent moon + warm dome silhouette + ornate hanging brass fanoos lantern.
            let crescentCenter = CGPoint(x: cx + h * 0.18, y: baseY - h * 0.68)
            let cr = h * 0.22
            let outer = Path(ellipseIn: CGRect(x: crescentCenter.x - cr, y: crescentCenter.y - cr, width: cr * 2, height: cr * 2))
            let inner = Path(ellipseIn: CGRect(x: crescentCenter.x - cr * 0.52, y: crescentCenter.y - cr * 1.12, width: cr * 1.85, height: cr * 1.85))
            fctx.fill(outer.subtracting(inner), with: .color(Color(red: 0.98, green: 0.84, blue: 0.44)))

            let dome = Path { p in
                p.move(to: CGPoint(x: cx - h * 0.46, y: baseY))
                p.addLine(to: CGPoint(x: cx - h * 0.46, y: baseY - h * 0.22))
                p.addQuadCurve(
                    to: CGPoint(x: cx + h * 0.02, y: baseY - h * 0.54),
                    control: CGPoint(x: cx - h * 0.40, y: baseY - h * 0.46)
                )
                p.addQuadCurve(
                    to: CGPoint(x: cx + h * 0.48, y: baseY - h * 0.22),
                    control: CGPoint(x: cx + h * 0.42, y: baseY - h * 0.46)
                )
                p.addLine(to: CGPoint(x: cx + h * 0.48, y: baseY))
                p.closeSubpath()
            }
            fctx.fill(dome, with: .color(Color(red: 0.72, green: 0.56, blue: 0.32).opacity(0.84)))
            drawStarburst(in: &fctx, center: CGPoint(x: cx - h * 0.18, y: baseY - h * 0.70), radius: h * 0.08,
                          color: Color(red: 1.0, green: 0.90, blue: 0.58))

        default:
            // Radiant festival starburst / fireworks + celebratory silhouette.
            let burstCenters = [
                (CGPoint(x: cx - h * 0.14, y: baseY - h * 0.62), h * 0.24, palette.accent),
                (CGPoint(x: cx + h * 0.24, y: baseY - h * 0.48), h * 0.18, palette.foliageHighlight),
                (CGPoint(x: cx + h * 0.06, y: baseY - h * 0.26), h * 0.15, palette.rightGlow),
            ]
            for (center, radius, color) in burstCenters {
                drawStarburst(in: &fctx, center: center, radius: radius, color: color)
            }
        }
    }

    private func drawProceduralRegionFallback(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        alpha: Double
    ) {
        let h = min(size.height * 0.70, 150)
        let baseY = size.height
        let startX = size.width * 0.58
        var ctx = context
        ctx.opacity = alpha * 0.75

        // Rolling skyline / mountain silhouette when no regional artwork image is available.
        let hill = Path { p in
            p.move(to: CGPoint(x: startX, y: baseY))
            p.addQuadCurve(
                to: CGPoint(x: size.width, y: baseY - h * 0.52),
                control: CGPoint(x: startX + (size.width - startX) * 0.52, y: baseY - h * 0.86)
            )
            p.addLine(to: CGPoint(x: size.width, y: baseY))
            p.closeSubpath()
        }
        ctx.fill(hill, with: .color(palette.rightGlow.opacity(0.42)))
    }

    private func drawStarburst(
        in context: inout GraphicsContext,
        center: CGPoint,
        radius: CGFloat,
        color: Color
    ) {
        context.fill(
            Path(ellipseIn: CGRect(x: center.x - radius * 1.2, y: center.y - radius * 1.2,
                                   width: radius * 2.4, height: radius * 2.4)),
            with: .radialGradient(
                Gradient(colors: [color.opacity(0.42), .clear]),
                center: center,
                startRadius: 0,
                endRadius: radius * 1.2
            )
        )
        let rayCount = 10
        for index in 0..<rayCount {
            let angle = Double(index) * (.pi * 2.0 / Double(rayCount))
            let end = CGPoint(
                x: center.x + CGFloat(cos(angle)) * radius,
                y: center.y + CGFloat(sin(angle)) * radius
            )
            var ray = Path()
            ray.move(to: center)
            ray.addLine(to: end)
            context.stroke(ray, with: .color(color.opacity(0.86)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round))
            context.fill(
                Path(ellipseIn: CGRect(x: end.x - 1.8, y: end.y - 1.8, width: 3.6, height: 3.6)),
                with: .color(.white.opacity(0.88))
            )
        }
    }

    // MARK: - Ambient Ground Effects & Drifting Particles

    static func resolveGroundStyle(
        snapshot: IslandScenerySnapshot,
        liveWeather: SettingsWeatherEffectKind
    ) -> IslandSceneryGroundStyle {
        if snapshot.festival == nil {
            switch liveWeather {
            case .rain, .storm:
                return .rain
            case .snow:
                return .snow
            default:
                break
            }
        }
        if let festivalStyle = snapshot.festival?.particleStyle {
            return switch festivalStyle {
            case .snowSparkles: .snow
            case .waterDroplets: .rain
            case .cherryPetals: .petals
            case .autumnLeaves: .leaves
            case .confetti: .confetti
            case .lanterns, .goldenSparks: .warmGlow
            }
        }
        return switch snapshot.season {
        case .winter: .snow
        case .spring: .petals
        case .autumn: .leaves
        case .summer: .grass
        }
    }

    static func drawGroundEffect(
        in context: inout GraphicsContext,
        size: CGSize,
        snapshot: IslandScenerySnapshot,
        liveWeather: SettingsWeatherEffectKind,
        accentColor: Color,
        time: TimeInterval,
        reduceMotion: Bool,
        isPreview: Bool
    ) {
        // Keep accumulation strictly inside the bottom 0-8pt floor so island controls stay clear.
        let style = resolveGroundStyle(
            snapshot: snapshot,
            liveWeather: liveWeather
        )
        switch style {
        case .snow:
            let backHeight: CGFloat = isPreview ? 5.2 : 7.0
            let frontHeight: CGFloat = isPreview ? 3.2 : 4.4
            let backPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: backHeight, phaseOffset: 0.7))
            context.fill(
                backPath,
                with: .color(Color(red: 0.78, green: 0.89, blue: 1.0).opacity(isPreview ? 0.22 : 0.16))
            )
            let frontPath = Path(SettingsWeatherGeometry.groundDriftPath(in: size, maxHeight: frontHeight, phaseOffset: 0))
            context.fill(
                frontPath,
                with: .linearGradient(
                    Gradient(colors: [
                        Color(red: 0.95, green: 0.98, blue: 1.0).opacity(isPreview ? 0.48 : 0.36),
                        Color(red: 0.84, green: 0.92, blue: 1.0).opacity(isPreview ? 0.42 : 0.28),
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height - frontHeight),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
            context.stroke(
                frontPath,
                with: .color(Color.white.opacity(isPreview ? 0.38 : 0.30)),
                lineWidth: 0.6
            )

        case .rain:
            SettingsWeatherAmbientOverlay.drawRainSplashes(
                in: context,
                size: size,
                time: time,
                tint: Color(red: 0.56, green: 0.84, blue: 1.0),
                count: isPreview ? 4 : 7,
                reduceMotion: reduceMotion
            )

        case .petals:
            let petals = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isPreview ? 8 : 14)
            for petal in petals {
                var pctx = context
                pctx.translateBy(x: petal.x, y: petal.y)
                pctx.rotate(by: .radians(petal.rotationRadians))
                let color = petal.variant.isMultiple(of: 2)
                    ? Color(red: 0.98, green: 0.58, blue: 0.74).opacity(0.42)
                    : Color(red: 1.0, green: 0.80, blue: 0.88).opacity(0.44)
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

        case .leaves:
            let leaves = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isPreview ? 8 : 14)
            for leaf in leaves {
                var lctx = context
                lctx.translateBy(x: leaf.x, y: leaf.y)
                lctx.rotate(by: .radians(leaf.rotationRadians))
                let color: Color = switch leaf.variant % 3 {
                case 0: Color(red: 0.94, green: 0.56, blue: 0.16).opacity(0.44)
                case 1: Color(red: 0.86, green: 0.28, blue: 0.18).opacity(0.44)
                default: Color(red: 0.98, green: 0.76, blue: 0.24).opacity(0.44)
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

        case .grass:
            let tufts = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isPreview ? 7 : 12)
            let color = Color(red: 0.28, green: 0.78, blue: 0.52).opacity(0.34)
            for tuft in tufts {
                let bladeHeight = CGFloat(3.5 + Double(tuft.variant % 4) * 1.0)
                var blade = Path()
                blade.move(to: CGPoint(x: tuft.x, y: size.height))
                blade.addQuadCurve(
                    to: CGPoint(x: tuft.x + CGFloat(sin(Double(tuft.variant)) * 2.8), y: size.height - bladeHeight),
                    control: CGPoint(x: tuft.x - 1.4, y: size.height - bladeHeight * 0.5)
                )
                context.stroke(blade, with: .color(color), style: StrokeStyle(lineWidth: 1.15, lineCap: .round))
            }

        case .confetti:
            let pieces = SettingsWeatherGeometry.groundScatterSamples(in: size, count: isPreview ? 8 : 14)
            let colors: [Color] = [
                Color(red: 0.98, green: 0.36, blue: 0.34),
                Color(red: 0.98, green: 0.80, blue: 0.26),
                Color(red: 0.34, green: 0.78, blue: 0.96),
                Color(red: 0.36, green: 0.82, blue: 0.54),
            ]
            for piece in pieces {
                var cctx = context
                cctx.translateBy(x: piece.x, y: piece.y)
                cctx.rotate(by: .radians(piece.rotationRadians))
                cctx.fill(
                    Path(roundedRect: CGRect(x: -2.2, y: -1.0, width: 4.4, height: 2.0), cornerRadius: 0.6),
                    with: .color(colors[piece.variant % colors.count].opacity(0.44))
                )
            }

        case .warmGlow:
            context.fill(
                Path(CGRect(x: 0, y: size.height - 5.0, width: size.width, height: 5.0)),
                with: .linearGradient(
                    Gradient(colors: [
                        .clear,
                        accentColor.opacity(isPreview ? 0.20 : 0.14),
                    ]),
                    startPoint: CGPoint(x: 0, y: size.height - 5.0),
                    endPoint: CGPoint(x: 0, y: size.height)
                )
            )
        }
    }

    private func drawParticles(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        alpha: Double
    ) {
        let festivalStyle = configuration.snapshot.festival?.particleStyle
        let particleSprites = configuration.artwork.particleSprites
        let motions: [IslandSceneryParticleMotion]
        if !particleSprites.isEmpty {
            motions = particleSprites.map(\.motion)
        } else if let festivalStyle {
            motions = switch festivalStyle {
            case .lanterns: [.risingUpright]
            case .goldenSparks: [.floatingSparkle]
            case .snowSparkles, .confetti: [.fullWidthFallTumble]
            case .waterDroplets: [.fullWidthFallUpright]
            case .cherryPetals, .autumnLeaves: [.canopyFall]
            }
        } else {
            motions = switch configuration.snapshot.season {
            case .spring, .autumn: [.canopyFall]
            case .summer: [.canopyFall, .floatingFirefly]
            case .winter: [.fullWidthFallTumble]
            }
        }

        let isPreview = configuration.presentation == .settingsPreview
        let count = IslandSceneryBackdropMetrics.particleCount(isPreview: isPreview)
        let band = IslandSceneryBackdropMetrics.particleVerticalBand(isPreview: isPreview)
        if configuration.snapshot.festival == nil,
           configuration.liveWeather == .rain
            || configuration.liveWeather == .storm
            || (configuration.liveWeather == .snow && configuration.snapshot.season != .winter) {
            let bandTop = size.height * band.lowerBound
            let bandHeight = size.height * max(0.05, band.upperBound - band.lowerBound)
            var bandContext = context
            bandContext.translateBy(x: 0, y: bandTop)
            let weatherSamples = SettingsWeatherGeometry.ambientParticleSamples(
                in: CGSize(width: size.width, height: bandHeight),
                at: time,
                count: count,
                kind: configuration.liveWeather,
                reduceMotion: reduceMotion
            )
            for (index, sample) in weatherSamples.enumerated() where sample.opacity > 0.001 {
                SettingsWeatherAmbientOverlay.drawParticle(
                    in: bandContext,
                    sample: sample,
                    index: index,
                    effect: configuration.liveWeather,
                    dark: true
                )
            }
            return
        }
        let samples = IslandSceneryMotion.particleSamples(
            in: size,
            at: time,
            count: count,
            motions: motions,
            verticalBand: band,
            reduceMotion: reduceMotion
        )

        for sample in samples {
            var pctx = context
            pctx.opacity = sample.opacity * alpha
            pctx.translateBy(x: sample.x, y: sample.y)
            pctx.rotate(by: .radians(sample.rotationRadians))

            if !particleSprites.isEmpty {
                let sprite = particleSprites[sample.variant % particleSprites.count]
                let resolved = pctx.resolve(Image(nsImage: sprite.image))
                if resolved.size.width > 0, resolved.size.height > 0 {
                    let targetMax = sample.size * IslandSceneryBackdropMetrics.particleScale(isPreview: isPreview)
                    let aspect = resolved.size.width / resolved.size.height
                    let drawWidth = aspect >= 1 ? targetMax : targetMax * aspect
                    let drawHeight = aspect >= 1 ? targetMax / aspect : targetMax
                    let rect = CGRect(x: -drawWidth / 2, y: -drawHeight / 2, width: drawWidth, height: drawHeight)
                    pctx.draw(resolved, in: rect)
                    continue
                }
            }

            if let festivalStyle {
                drawFestivalParticle(sample, style: festivalStyle, palette: palette, in: &pctx)
            } else {
                drawSeasonalParticle(sample, season: configuration.snapshot.season, palette: palette, in: &pctx)
            }
        }
    }

    private func drawSeasonalParticle(
        _ sample: IslandSceneryMotion.ParticleSample,
        season: IslandSeason,
        palette: SceneryPalette,
        in context: inout GraphicsContext
    ) {
        let s = sample.size
        let variant = sample.variant % 3
        switch season {
        case .spring:
            // Mix of blush cherry petals and tender spring-green leaves.
            let isLeaf = variant == 0
            let color = isLeaf
                ? Color(red: 0.56, green: 0.84, blue: 0.48)
                : (variant == 1
                    ? Color(red: 1.0, green: 0.78, blue: 0.86)
                    : Color(red: 1.0, green: 0.88, blue: 0.92))
            let leaf = Path { p in
                p.move(to: CGPoint(x: -s, y: 0))
                p.addQuadCurve(to: CGPoint(x: s, y: 0), control: CGPoint(x: 0, y: -s * 0.85))
                p.addQuadCurve(to: CGPoint(x: -s, y: 0), control: CGPoint(x: 0, y: s * 0.85))
                p.closeSubpath()
            }
            context.fill(leaf, with: .color(color))

        case .summer:
            if variant == 0 {
                // Softly glowing summer firefly mote.
                context.fill(
                    Path(ellipseIn: CGRect(x: -s * 1.4, y: -s * 1.4, width: s * 2.8, height: s * 2.8)),
                    with: .radialGradient(
                        Gradient(colors: [Color(red: 0.98, green: 0.96, blue: 0.52).opacity(0.85), .clear]),
                        center: .zero,
                        startRadius: 0,
                        endRadius: s * 1.4
                    )
                )
            } else {
                let leaf = Path(ellipseIn: CGRect(x: -s * 0.9, y: -s * 0.45, width: s * 1.8, height: s * 0.9))
                context.fill(leaf, with: .color(palette.foliageHighlight.opacity(0.85)))
            }

        case .autumn:
            let color: Color = switch variant {
            case 0: Color(red: 0.94, green: 0.36, blue: 0.20)
            case 1: Color(red: 0.96, green: 0.68, blue: 0.20)
            default: Color(red: 0.84, green: 0.46, blue: 0.16)
            }
            let maple = Path { p in
                p.move(to: CGPoint(x: 0, y: -s))
                p.addLine(to: CGPoint(x: s * 0.75, y: -s * 0.15))
                p.addLine(to: CGPoint(x: s * 0.35, y: s * 0.75))
                p.addLine(to: CGPoint(x: 0, y: s * 0.45))
                p.addLine(to: CGPoint(x: -s * 0.35, y: s * 0.75))
                p.addLine(to: CGPoint(x: -s * 0.75, y: -s * 0.15))
                p.closeSubpath()
            }
            context.fill(maple, with: .color(color))

        case .winter:
            context.fill(
                Path(ellipseIn: CGRect(x: -s * 0.55, y: -s * 0.55, width: s * 1.1, height: s * 1.1)),
                with: .color(Color(red: 0.92, green: 0.96, blue: 1.0).opacity(0.92))
            )
            if variant == 0 {
                for spoke in 0..<3 {
                    let angle = Double(spoke) * (.pi / 3.0)
                    var line = Path()
                    line.move(to: CGPoint(x: -CGFloat(cos(angle)) * s * 0.85, y: -CGFloat(sin(angle)) * s * 0.85))
                    line.addLine(to: CGPoint(x: CGFloat(cos(angle)) * s * 0.85, y: CGFloat(sin(angle)) * s * 0.85))
                    context.stroke(line, with: .color(.white.opacity(0.75)), lineWidth: 0.9)
                }
            }
        }
    }

    private func drawFestivalParticle(
        _ sample: IslandSceneryMotion.ParticleSample,
        style: IslandFestivalParticleStyle,
        palette: SceneryPalette,
        in context: inout GraphicsContext
    ) {
        let s = sample.size
        let variant = sample.variant % 3
        switch style {
        case .lanterns:
            context.fill(
                Path(ellipseIn: CGRect(x: -s * 1.5, y: -s * 1.5, width: s * 3.0, height: s * 3.0)),
                with: .radialGradient(
                    Gradient(colors: [Color(red: 1.0, green: 0.62, blue: 0.24).opacity(0.55), .clear]),
                    center: .zero,
                    startRadius: 0,
                    endRadius: s * 1.5
                )
            )
            context.fill(
                Path(roundedRect: CGRect(x: -s * 0.65, y: -s * 0.8, width: s * 1.3, height: s * 1.6), cornerRadius: s * 0.4),
                with: .color(variant == 0
                    ? Color(red: 0.96, green: 0.30, blue: 0.20)
                    : Color(red: 1.0, green: 0.78, blue: 0.30))
            )

        case .snowSparkles:
            let color = variant == 0 ? Color(red: 1.0, green: 0.88, blue: 0.46) : .white
            context.fill(
                Path(ellipseIn: CGRect(x: -s * 0.55, y: -s * 0.55, width: s * 1.1, height: s * 1.1)),
                with: .color(color.opacity(0.92))
            )

        case .cherryPetals:
            drawSeasonalParticle(sample, season: .spring, palette: palette, in: &context)

        case .autumnLeaves:
            drawSeasonalParticle(sample, season: .autumn, palette: palette, in: &context)

        case .confetti:
            let colors: [Color] = [
                Color(red: 0.98, green: 0.36, blue: 0.34),
                Color(red: 0.98, green: 0.80, blue: 0.26),
                Color(red: 0.34, green: 0.78, blue: 0.96),
            ]
            context.fill(
                Path(roundedRect: CGRect(x: -s * 0.8, y: -s * 0.32, width: s * 1.6, height: s * 0.64), cornerRadius: 1.2),
                with: .color(colors[variant])
            )

        case .goldenSparks:
            context.fill(
                Path(ellipseIn: CGRect(x: -s * 0.5, y: -s * 0.5, width: s, height: s)),
                with: .color(Color(red: 1.0, green: 0.88, blue: 0.46).opacity(0.92))
            )

        case .waterDroplets:
            let drop = Path { p in
                p.move(to: CGPoint(x: 0, y: -s * 0.9))
                p.addQuadCurve(to: CGPoint(x: 0, y: s * 0.8), control: CGPoint(x: s * 0.85, y: s * 0.25))
                p.addQuadCurve(to: CGPoint(x: 0, y: -s * 0.9), control: CGPoint(x: -s * 0.85, y: s * 0.25))
                p.closeSubpath()
            }
            context.fill(drop, with: .color(Color(red: 0.48, green: 0.88, blue: 0.98).opacity(0.86)))
        }
    }

    // MARK: - Palette

    private struct SceneryPalette {
        let bark: Color
        let foliagePrimary: Color
        let foliageSecondary: Color
        let foliageHighlight: Color
        let leftGlow: Color
        let rightGlow: Color
        let accent: Color

        init(season: IslandSeason, festival: IslandFestival?) {
            bark = Color(red: 0.36, green: 0.26, blue: 0.22)
            var resolvedLeftGlow: Color
            var resolvedRightGlow: Color
            var resolvedAccent: Color
            switch season {
            case .spring:
                foliagePrimary = Color(red: 0.96, green: 0.70, blue: 0.78)
                foliageSecondary = Color(red: 0.54, green: 0.80, blue: 0.52)
                foliageHighlight = Color(red: 1.0, green: 0.88, blue: 0.92)
                resolvedLeftGlow = Color(red: 0.98, green: 0.72, blue: 0.80)
                resolvedRightGlow = Color(red: 0.76, green: 0.90, blue: 0.82)
                resolvedAccent = Color(red: 0.98, green: 0.62, blue: 0.72)
            case .summer:
                foliagePrimary = Color(red: 0.22, green: 0.58, blue: 0.36)
                foliageSecondary = Color(red: 0.34, green: 0.72, blue: 0.46)
                foliageHighlight = Color(red: 0.84, green: 0.94, blue: 0.56)
                resolvedLeftGlow = Color(red: 0.42, green: 0.82, blue: 0.58)
                resolvedRightGlow = Color(red: 0.46, green: 0.78, blue: 0.96)
                resolvedAccent = Color(red: 0.98, green: 0.84, blue: 0.36)
            case .autumn:
                foliagePrimary = Color(red: 0.86, green: 0.36, blue: 0.20)
                foliageSecondary = Color(red: 0.94, green: 0.64, blue: 0.22)
                foliageHighlight = Color(red: 1.0, green: 0.82, blue: 0.44)
                resolvedLeftGlow = Color(red: 0.96, green: 0.58, blue: 0.28)
                resolvedRightGlow = Color(red: 0.94, green: 0.74, blue: 0.46)
                resolvedAccent = Color(red: 0.96, green: 0.46, blue: 0.24)
            case .winter:
                foliagePrimary = Color(red: 0.24, green: 0.42, blue: 0.44)
                foliageSecondary = Color(red: 0.46, green: 0.64, blue: 0.76)
                foliageHighlight = Color(red: 0.92, green: 0.96, blue: 1.0)
                resolvedLeftGlow = Color(red: 0.66, green: 0.82, blue: 0.98)
                resolvedRightGlow = Color(red: 0.82, green: 0.86, blue: 0.98)
                resolvedAccent = Color(red: 0.96, green: 0.82, blue: 0.42)
            }

            if let festival {
                switch festival.particleStyle {
                case .lanterns:
                    resolvedLeftGlow = Color(red: 0.98, green: 0.42, blue: 0.24)
                    resolvedRightGlow = Color(red: 1.0, green: 0.74, blue: 0.34)
                    resolvedAccent = Color(red: 0.98, green: 0.32, blue: 0.22)
                case .snowSparkles:
                    resolvedLeftGlow = Color(red: 0.54, green: 0.78, blue: 0.98)
                    resolvedRightGlow = Color(red: 1.0, green: 0.82, blue: 0.42)
                    resolvedAccent = Color(red: 1.0, green: 0.84, blue: 0.36)
                case .cherryPetals:
                    resolvedLeftGlow = Color(red: 1.0, green: 0.72, blue: 0.82)
                    resolvedRightGlow = Color(red: 0.98, green: 0.82, blue: 0.88)
                    resolvedAccent = Color(red: 1.0, green: 0.68, blue: 0.78)
                case .confetti:
                    resolvedLeftGlow = Color(red: 0.96, green: 0.52, blue: 0.40)
                    resolvedRightGlow = Color(red: 0.48, green: 0.78, blue: 0.98)
                    resolvedAccent = Color(red: 1.0, green: 0.78, blue: 0.28)
                case .goldenSparks:
                    resolvedLeftGlow = Color(red: 0.98, green: 0.78, blue: 0.36)
                    resolvedRightGlow = Color(red: 1.0, green: 0.86, blue: 0.52)
                    resolvedAccent = Color(red: 1.0, green: 0.84, blue: 0.34)
                case .waterDroplets:
                    resolvedLeftGlow = Color(red: 0.36, green: 0.82, blue: 0.96)
                    resolvedRightGlow = Color(red: 0.46, green: 0.90, blue: 0.82)
                    resolvedAccent = Color(red: 0.42, green: 0.86, blue: 0.98)
                case .autumnLeaves:
                    resolvedLeftGlow = Color(red: 0.94, green: 0.54, blue: 0.24)
                    resolvedRightGlow = Color(red: 0.96, green: 0.74, blue: 0.38)
                    resolvedAccent = Color(red: 0.96, green: 0.58, blue: 0.22)
                }
            }
            leftGlow = resolvedLeftGlow
            rightGlow = resolvedRightGlow
            accent = resolvedAccent
        }
    }
}

/// Compact live banner shown inside Settings → General → Dynamic Island Style when scenery is enabled.
struct IslandScenerySettingsPreview: View {
    let configuration: IslandSceneryConfiguration
    let regionTitle: String
    let badgeTitle: String
    var transitTransition: IslandSceneryTransitTransition? = nil
    @Environment(\.islandSurfaceTone) private var surfaceTone
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(
                stops: [
                    .init(color: Color(white: 0.06), location: 0),
                    .init(color: Color(white: surfaceTone == .day ? 0.20 : 0.12), location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            IslandSceneryBackdropView(
                configuration: IslandSceneryConfiguration(
                    snapshot: configuration.snapshot,
                    artwork: configuration.artwork,
                    presentation: .settingsPreview,
                    transitTransition: transitTransition
                ),
                isActive: true,
                surfaceTone: surfaceTone,
                reduceTransparency: reduceTransparency
            )

            HStack(spacing: 8) {
                Label {
                    Text(badgeTitle)
                        .font(.system(size: 11, weight: .semibold))
                        .fitsSingleLine()
                } icon: {
                    Image(systemName: configuration.snapshot.festival == nil ? seasonSymbol : "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.92))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.black.opacity(0.45)))

                Spacer(minLength: 8)

                Text(regionTitle)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.86))
                    .fitsSingleLine()
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.black.opacity(0.42)))
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)
        }
        .frame(height: 114)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("\(badgeTitle) · \(regionTitle)"))
    }

    private var seasonSymbol: String {
        switch configuration.snapshot.season {
        case .spring: "leaf.fill"
        case .summer: "sun.max.fill"
        case .autumn: "wind"
        case .winter: "snowflake"
        }
    }
}
