import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

enum IslandSceneryPresentationStyle: Equatable, Sendable {
    case islandBackdrop
    case settingsPreview
}

struct IslandSceneryConfiguration: Equatable {
    let snapshot: IslandScenerySnapshot
    let artwork: IslandSceneryResolvedArtwork
    let presentation: IslandSceneryPresentationStyle

    init(
        snapshot: IslandScenerySnapshot,
        artwork: IslandSceneryResolvedArtwork,
        presentation: IslandSceneryPresentationStyle = .islandBackdrop
    ) {
        self.snapshot = snapshot
        self.artwork = artwork
        self.presentation = presentation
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
        rising: Bool,
        reduceMotion: Bool
    ) -> [ParticleSample] {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              count > 0 else {
            return []
        }
        let effectiveTime = (reduceMotion || !time.isFinite) ? heroTime : time
        var samples: [ParticleSample] = []
        samples.reserveCapacity(count)

        for index in 0..<count {
            let seed = Double(index)
            let cycle = 6.5 + Double(index % 5) * 1.45
            let phaseOffset = (seed * 0.371).truncatingRemainder(dividingBy: 1.0)
            let rawProgress = (effectiveTime / cycle + phaseOffset).truncatingRemainder(dividingBy: 1.0)
            let progress = rawProgress < 0 ? rawProgress + 1.0 : rawProgress

            let originXFraction = 0.03 + ((seed * 0.193).truncatingRemainder(dividingBy: 0.44))
            let windTravel = rising ? 0.08 : 0.24
            let flutter = sin(effectiveTime * (1.1 + Double(index % 4) * 0.25) + seed * 1.7) * (rising ? 6.0 : 12.0)
            let x = size.width * CGFloat(originXFraction + progress * windTravel) + CGFloat(flutter)

            let normalizedY = rising ? (1.05 - progress * 1.12) : (-0.06 + progress * 1.14)
            let y = size.height * CGFloat(normalizedY)

            let edgeFade = min(smoothstep(progress / 0.14), smoothstep((1.0 - progress) / 0.18))
            let baseSize = CGFloat(3.4 + Double(index % 4) * 1.25)
            let rotation = effectiveTime * (rising ? 0.25 : 0.95) * (index.isMultiple(of: 2) ? 1.0 : -1.0) + seed * 0.9

            samples.append(ParticleSample(
                x: x,
                y: y,
                size: baseSize,
                rotationRadians: rotation,
                opacity: edgeFade,
                variant: index % 3
            ))
        }
        return samples
    }

    struct FireworkSample: Equatable, Sendable {
        let center: CGPoint
        let scale: CGFloat
        let opacity: Double
        let variant: Int
    }

    static func fireworkSamples(
        in size: CGSize,
        at time: TimeInterval,
        count: Int,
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
            let rawProgress = (effectiveTime / cycle + offset).truncatingRemainder(dividingBy: 1.0)
            let progress = rawProgress < 0 ? rawProgress + 1.0 : rawProgress

            let inv = 1.0 - progress
            let eased = 1.0 - inv * inv * inv
            let scale = CGFloat(0.38 + eased * 0.66)
            let fadeIn = smoothstep(progress / 0.14)
            let fadeOut = smoothstep((1.0 - progress) / 0.42)
            let opacity = min(fadeIn, fadeOut)

            let xFraction = count == 1
                ? 0.52
                : (0.22 + (Double(index) / Double(max(count - 1, 1))) * 0.58)
            let baseYFraction = 0.18 + Double(index % 2) * 0.14
            let driftY = CGFloat(progress * 0.06) * size.height

            samples.append(FireworkSample(
                center: CGPoint(x: size.width * CGFloat(xFraction), y: size.height * CGFloat(baseYFraction) + driftY),
                scale: reduceMotion ? 0.88 : scale,
                opacity: reduceMotion ? 0.82 : opacity,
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

/// Renders left-side seasonal/festival foliage with drifting particles and right-side regional/festival artwork.
struct IslandSceneryBackdropView: View {
    let configuration: IslandSceneryConfiguration
    var isActive: Bool = true
    var surfaceTone: IslandSurfaceTone = .night
    var reduceTransparency: Bool = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

    var body: some View {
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
            } else {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    IslandSceneryCanvas(
                        configuration: configuration,
                        time: context.date.timeIntervalSinceReferenceDate,
                        surfaceTone: surfaceTone,
                        reduceMotion: false,
                        reduceTransparency: reduceTransparency,
                        layoutDirection: layoutDirection
                    )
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

    var body: some View {
        let snapshot = configuration.snapshot
        let isPreview = configuration.presentation == .settingsPreview
        let palette = SceneryPalette(season: snapshot.season, festival: snapshot.festival)
        let hasTopEffects = configuration.artwork.topGarlandImage != nil || !configuration.artwork.fireworkImages.isEmpty
        let artworkAlpha: Double = isPreview
            ? 0.96
            : (reduceTransparency ? 0.44 : (surfaceTone == .day ? 0.56 : 0.48))
        let topEffectAlpha: Double = isPreview
            ? 0.94
            : (reduceTransparency ? 0.62 : 0.78)

        Canvas(opaque: false, rendersAsynchronously: false) { baseContext, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 16, size.height > 16 else { return }

            var context = baseContext
            if layoutDirection == .rightToLeft {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }

            drawAtmosphereGlow(in: &context, size: size, palette: palette, isPreview: isPreview)
            drawTopFireworks(in: &context, size: size, alpha: topEffectAlpha, isPreview: isPreview)
            drawRightSide(in: &context, size: size, palette: palette, alpha: artworkAlpha, isPreview: isPreview)
            drawLeftSide(in: &context, size: size, palette: palette, alpha: artworkAlpha, isPreview: isPreview)
            drawTopGarland(in: &context, size: size, alpha: topEffectAlpha, isPreview: isPreview)
            drawParticles(in: &context, size: size, palette: palette, alpha: isPreview ? 0.92 : 0.78)

            if !isPreview {
                // Keep center module text and cards legible over decorative side artwork.
                let centerGlow = CGRect(x: size.width * 0.24, y: 0, width: size.width * 0.52, height: size.height)
                context.fill(
                    Path(centerGlow),
                    with: .linearGradient(
                        Gradient(stops: [
                            .init(color: .clear, location: 0),
                            .init(color: .black.opacity(surfaceTone == .day ? 0.14 : 0.22), location: 0.5),
                            .init(color: .clear, location: 1),
                        ]),
                        startPoint: CGPoint(x: centerGlow.minX, y: size.height / 2),
                        endPoint: CGPoint(x: centerGlow.maxX, y: size.height / 2)
                    )
                )
            }
        }
        .mask {
            if isPreview {
                Rectangle()
            } else if hasTopEffects {
                // Keep top fireworks and hanging festival garlands clearly visible while softening the very edge.
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.34), location: 0.0),
                        .init(color: .white.opacity(0.78), location: 0.16),
                        .init(color: .white.opacity(0.96), location: 0.38),
                        .init(color: .white, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            } else {
                // Keep the top notch/header chrome clear while revealing the full side scenery below.
                LinearGradient(
                    stops: [
                        .init(color: .white.opacity(0.08), location: 0.0),
                        .init(color: .white.opacity(0.42), location: 0.22),
                        .init(color: .white.opacity(0.92), location: 0.44),
                        .init(color: .white, location: 1.0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
        }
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
        let burstCount = isPreview ? 2 : 3
        let samples = IslandSceneryMotion.fireworkSamples(
            in: size,
            at: time,
            count: burstCount,
            reduceMotion: reduceMotion
        )
        let baseDimension = min(size.height * (isPreview ? 0.56 : 0.44), isPreview ? 66 : 96)

        for sample in samples {
            let image = fireworks[sample.variant % fireworks.count]
            let resolved = context.resolve(Image(nsImage: image))
            guard resolved.size.width > 0, resolved.size.height > 0 else { continue }
            let aspect = resolved.size.width / resolved.size.height
            let drawHeight = baseDimension * sample.scale
            let drawWidth = drawHeight * aspect
            let rect = CGRect(
                x: sample.center.x - drawWidth / 2,
                y: sample.center.y - drawHeight / 2,
                width: drawWidth,
                height: drawHeight
            )
            var fctx = context
            fctx.opacity = sample.opacity * alpha
            fctx.draw(resolved, in: rect)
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
        let maxWidth = size.width * (isPreview ? 0.78 : 0.66)
        let maxHeight = size.height * (isPreview ? 0.42 : 0.30)
        let drawWidth = min(maxWidth, maxHeight * aspect)
        let drawHeight = drawWidth / aspect
        let sway = IslandSceneryMotion.swayRadians(at: time, reduceMotion: reduceMotion) * 0.45

        var gctx = context
        gctx.opacity = alpha
        gctx.translateBy(x: size.width / 2, y: -2)
        gctx.rotate(by: .radians(sway))
        let rect = CGRect(x: -drawWidth / 2, y: 0, width: drawWidth, height: drawHeight)
        gctx.draw(resolved, in: rect)
    }

    // MARK: - Atmosphere

    private func drawAtmosphereGlow(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        isPreview: Bool
    ) {
        let leftCenter = CGPoint(x: size.width * 0.12, y: size.height * 0.62)
        let leftRadius = max(size.width * 0.34, size.height * 0.95)
        context.fill(
            Path(ellipseIn: CGRect(
                x: leftCenter.x - leftRadius, y: leftCenter.y - leftRadius,
                width: leftRadius * 2, height: leftRadius * 2
            )),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: palette.leftGlow.opacity(isPreview ? 0.28 : 0.16), location: 0),
                    .init(color: palette.leftGlow.opacity(0.04), location: 0.58),
                    .init(color: .clear, location: 1),
                ]),
                center: leftCenter,
                startRadius: 0,
                endRadius: leftRadius
            )
        )

        let rightCenter = CGPoint(x: size.width * 0.84, y: size.height * 0.68)
        let rightRadius = max(size.width * 0.36, size.height * 0.95)
        context.fill(
            Path(ellipseIn: CGRect(
                x: rightCenter.x - rightRadius, y: rightCenter.y - rightRadius,
                width: rightRadius * 2, height: rightRadius * 2
            )),
            with: .radialGradient(
                Gradient(stops: [
                    .init(color: palette.rightGlow.opacity(isPreview ? 0.30 : 0.18), location: 0),
                    .init(color: palette.rightGlow.opacity(0.04), location: 0.58),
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
            let maxHeight = size.height * (isPreview ? 0.94 : 0.86)
            let maxWidth = size.width * (isPreview ? 0.44 : 0.36)
            let drawWidth = min(maxWidth, maxHeight * aspect)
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
        let treeHeight = min(size.height * (isPreview ? 0.94 : 0.84), isPreview ? 120 : 215)
        let treeWidth = min(size.width * 0.34, treeHeight * 1.48)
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
            let maxHeight = size.height * (isPreview ? 0.92 : 0.82)
            let maxWidth = size.width * (isPreview ? 0.56 : 0.48)
            let drawWidth = min(maxWidth, maxHeight * aspect)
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
        let h = min(size.height * (isPreview ? 0.86 : 0.76), isPreview ? 102 : 185)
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

    // MARK: - Ambient Drifting Particles

    private func drawParticles(
        in context: inout GraphicsContext,
        size: CGSize,
        palette: SceneryPalette,
        alpha: Double
    ) {
        let festivalStyle = configuration.snapshot.festival?.particleStyle
        let rising = festivalStyle == .lanterns || festivalStyle == .goldenSparks
            || (festivalStyle == nil && configuration.snapshot.season == .summer)
        let isPreview = configuration.presentation == .settingsPreview
        let count = isPreview ? 14 : 18
        let samples = IslandSceneryMotion.particleSamples(
            in: size,
            at: time,
            count: count,
            rising: rising,
            reduceMotion: reduceMotion
        )
        let particleImages = configuration.artwork.particleImages

        for sample in samples {
            var pctx = context
            pctx.opacity = sample.opacity * alpha
            pctx.translateBy(x: sample.x, y: sample.y)
            pctx.rotate(by: .radians(sample.rotationRadians))

            if !particleImages.isEmpty {
                let image = particleImages[sample.variant % particleImages.count]
                let resolved = pctx.resolve(Image(nsImage: image))
                if resolved.size.width > 0, resolved.size.height > 0 {
                    let targetMax = sample.size * (isPreview ? 2.6 : 3.2)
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
        switch season {
        case .spring:
            // Mix of blush cherry petals and tender spring-green leaves.
            let isLeaf = sample.variant == 0
            let color = isLeaf
                ? Color(red: 0.56, green: 0.84, blue: 0.48)
                : (sample.variant == 1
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
            if sample.variant == 0 {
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
            let color: Color = switch sample.variant {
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
            if sample.variant == 0 {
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
                with: .color(sample.variant == 0
                    ? Color(red: 0.96, green: 0.30, blue: 0.20)
                    : Color(red: 1.0, green: 0.78, blue: 0.30))
            )

        case .snowSparkles:
            let color = sample.variant == 0 ? Color(red: 1.0, green: 0.88, blue: 0.46) : .white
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
                with: .color(colors[sample.variant])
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

/// Transient vehicle animation played inside the Settings scenery preview when changing region.
struct IslandSceneryTransitTransition: Equatable, Identifiable {
    let id = UUID()
    let artwork: IslandSceneryTransitArtwork
    let startedAt: Date
    var duration: TimeInterval = 2.4
}

/// Compact live banner shown inside Settings → General → Dynamic Island Style when scenery is enabled.
struct IslandScenerySettingsPreview: View {
    let configuration: IslandSceneryConfiguration
    let regionTitle: String
    let badgeTitle: String
    var transitTransition: IslandSceneryTransitTransition? = nil
    @Environment(\.islandSurfaceTone) private var surfaceTone
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.layoutDirection) private var layoutDirection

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
                    presentation: .settingsPreview
                ),
                isActive: true,
                surfaceTone: surfaceTone,
                reduceTransparency: reduceTransparency
            )

            if let transitTransition {
                Group {
                    if reduceMotion {
                        transitOverlayCanvas(
                            transition: transitTransition,
                            elapsed: transitTransition.duration * 0.5
                        )
                    } else {
                        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                            transitOverlayCanvas(
                                transition: transitTransition,
                                elapsed: context.date.timeIntervalSince(transitTransition.startedAt)
                            )
                        }
                    }
                }
                .id(transitTransition.id)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
            }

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

    private func transitOverlayCanvas(
        transition: IslandSceneryTransitTransition,
        elapsed: TimeInterval
    ) -> some View {
        Canvas(opaque: false, rendersAsynchronously: false) { baseContext, size in
            let sample = LanguageSwitchTransitMotion.sample(
                in: size,
                elapsed: elapsed,
                duration: transition.duration,
                isAerial: transition.artwork.isAerial,
                reduceMotion: reduceMotion
            )
            guard sample.opacity > 0.001 else { return }
            var context = baseContext
            if layoutDirection == .rightToLeft {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }
            let resolved = context.resolve(Image(nsImage: transition.artwork.image))
            guard resolved.size.width > 0, resolved.size.height > 0 else { return }
            let aspect = resolved.size.width / resolved.size.height
            let drawHeight = min(size.height * (transition.artwork.isAerial ? 0.34 : 0.38), 42)
            let drawWidth = drawHeight * aspect
            context.opacity = sample.opacity * 0.94
            context.translateBy(x: sample.center.x, y: sample.center.y)
            context.rotate(by: .radians(sample.rotationRadians))
            context.draw(resolved, in: CGRect(x: -drawWidth / 2, y: -drawHeight / 2, width: drawWidth, height: drawHeight))
        }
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
