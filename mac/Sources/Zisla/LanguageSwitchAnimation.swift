import AppKit
import SwiftUI
import ZislaCore

struct LanguageSwitchArtworkVariant: Equatable, Hashable, Sendable {
    let id: String
    let url: URL
}

enum LanguageSwitchLandmarkCatalog {
    private static let supportedExtensions: Set<String> = ["png", "webp", "jpg", "jpeg"]

    static func defaultSearchRoots() -> [URL] {
        let sourceRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        var roots: [URL] = []
        if let appResources = Bundle.main.resourceURL {
            roots.append(appResources)
        }
        // Never access Bundle.module here: it traps in the hand-built .app bundle where resources live in Bundle.main.
        roots.append(Bundle.main.bundleURL.appendingPathComponent("zisla_Zisla.bundle", isDirectory: true))
        roots.append(sourceRoot.appendingPathComponent("Resources", isDirectory: true))
        return roots
    }

    static func variants(
        for language: AppLanguage,
        searchRoots: [URL] = defaultSearchRoots(),
        fileManager: FileManager = .default
    ) -> [LanguageSwitchArtworkVariant] {
        for root in searchRoots {
            let directory = root
                .appendingPathComponent("LanguageLandmarks", isDirectory: true)
                .appendingPathComponent(language.rawValue, isDirectory: true)
            guard let contents = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ) else { continue }
            let matched = contents
                .filter { supportedExtensions.contains($0.pathExtension.lowercased()) }
                .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
                .map { LanguageSwitchArtworkVariant(id: $0.deletingPathExtension().lastPathComponent, url: $0) }
            if !matched.isEmpty {
                return matched
            }
        }
        return []
    }
}

struct LanguageSwitchLandmarkRotation: Equatable, Sendable {
    private var lastVariantIDByLanguage: [AppLanguage: String] = [:]

    mutating func nextVariant(
        for language: AppLanguage,
        from variants: [LanguageSwitchArtworkVariant],
        randomIndex: (Int) -> Int = { Int.random(in: 0..<$0) }
    ) -> LanguageSwitchArtworkVariant? {
        guard !variants.isEmpty else { return nil }
        let candidates = variants.filter { $0.id != lastVariantIDByLanguage[language] }
        let pool = candidates.isEmpty ? variants : candidates
        let index = min(max(randomIndex(pool.count), 0), pool.count - 1)
        let chosen = pool[index]
        lastVariantIDByLanguage[language] = chosen.id
        return chosen
    }
}

enum LanguageSwitchLandmark: Equatable, Sendable {
    case templeOfHeaven
    case taipei101
    case newYorkSkyline
    case mountFuji
    case nSeoulTower
    case eiffelTower
    case brandenburgGate
    case sagradaFamilia
    case sugarloaf
    case colosseum
    case windmills
    case saintBasils
    case desertMinaret
    case watArun
    case borobudur
    case haLongBay
    case blueMosque

    init(language: AppLanguage) {
        switch language {
        case .simplifiedChinese: self = .templeOfHeaven
        case .traditionalChinese: self = .taipei101
        case .english: self = .newYorkSkyline
        case .japanese: self = .mountFuji
        case .korean: self = .nSeoulTower
        case .french: self = .eiffelTower
        case .german: self = .brandenburgGate
        case .spanish: self = .sagradaFamilia
        case .brazilianPortuguese: self = .sugarloaf
        case .italian: self = .colosseum
        case .dutch: self = .windmills
        case .russian: self = .saintBasils
        case .arabic: self = .desertMinaret
        case .thai: self = .watArun
        case .indonesian: self = .borobudur
        case .vietnamese: self = .haLongBay
        case .turkish: self = .blueMosque
        }
    }
}

struct LanguageSwitchSceneryTimeline: Equatable, Sendable {
    static let totalDuration: TimeInterval = 3.2
    static let reducedMotionDuration: TimeInterval = 1.4
    static let heroElapsed: TimeInterval = 1.45

    struct Frame: Equatable, Sendable {
        let backdropProgress: Double
        let landmarkProgress: Double
        let motionPhase: Double
        let opacity: Double
    }

    static func frame(at elapsed: TimeInterval, reduceMotion: Bool = false) -> Frame {
        if reduceMotion {
            return Frame(backdropProgress: 1, landmarkProgress: 1, motionPhase: 0.5, opacity: 1)
        }
        guard elapsed.isFinite, elapsed >= 0, elapsed < totalDuration else {
            return Frame(backdropProgress: 0, landmarkProgress: 0, motionPhase: 0, opacity: 0)
        }
        let backdrop = easeOutCubic(elapsed / 0.45)
        let landmark = easeOutCubic((elapsed - 0.10) / 0.48)
        let motion = min(max(elapsed / totalDuration, 0), 1)
        let fadeIn = smoothstep(elapsed / 0.26)
        let fadeOut = smoothstep((totalDuration - elapsed) / 0.72)
        return Frame(
            backdropProgress: backdrop,
            landmarkProgress: landmark,
            motionPhase: motion,
            opacity: min(fadeIn, fadeOut)
        )
    }

    private static func easeOutCubic(_ raw: Double) -> Double {
        let t = min(max(raw, 0), 1)
        let inverse = 1 - t
        return 1 - inverse * inverse * inverse
    }

    private static func smoothstep(_ raw: Double) -> Double {
        let t = min(max(raw, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

struct LanguageSwitchPresentation: Equatable, Identifiable {
    let id = UUID()
    let language: AppLanguage
    let startedAt: Date
    var artworkVariant: LanguageSwitchArtworkVariant? = nil
    var artworkImage: NSImage? = nil
    var transitArtwork: IslandSceneryTransitArtwork? = nil
}

/// Pure, deterministic motion curve for regional transit vehicles crossing the banner during region/language switches.
enum LanguageSwitchTransitMotion {
    static let heroElapsed: TimeInterval = 1.2

    struct Sample: Equatable, Sendable {
        let center: CGPoint
        let rotationRadians: Double
        let opacity: Double
    }

    static func fittedSize(
        imageSize: CGSize,
        in containerSize: CGSize,
        kind: IslandSceneryTransitKind
    ) -> CGSize {
        guard imageSize.width.isFinite, imageSize.height.isFinite,
              containerSize.width.isFinite, containerSize.height.isFinite,
              imageSize.width > 0, imageSize.height > 0,
              containerSize.width > 0, containerSize.height > 0 else {
            return .zero
        }
        let aspect = imageSize.width / imageSize.height
        let (maxWidth, maxHeight): (CGFloat, CGFloat) = switch kind {
        case .airplane:
            (min(containerSize.width * 0.30, 136), min(containerSize.height * 0.34, 42))
        case .balloon:
            (min(containerSize.width * 0.16, 52), min(containerSize.height * 0.54, 62))
        case .rail:
            (min(containerSize.width * 0.34, 168), min(containerSize.height * 0.36, 44))
        case .road:
            (min(containerSize.width * 0.24, 96), min(containerSize.height * 0.38, 44))
        case .sea:
            (min(containerSize.width * 0.30, 136), min(containerSize.height * 0.40, 46))
        }
        let drawWidth = min(maxWidth, maxHeight * aspect)
        let drawHeight = drawWidth / aspect
        return CGSize(width: drawWidth, height: drawHeight)
    }

    static func sample(
        in size: CGSize,
        elapsed: TimeInterval,
        duration: TimeInterval = LanguageSwitchSceneryTimeline.totalDuration,
        kind: IslandSceneryTransitKind,
        drawSize: CGSize = .zero,
        reduceMotion: Bool = false
    ) -> Sample {
        guard size.width.isFinite, size.height.isFinite,
              size.width > 12, size.height > 12,
              duration.isFinite, duration > 0 else {
            return Sample(center: .zero, rotationRadians: 0, opacity: 0)
        }
        let groundY: CGFloat = (drawSize.height.isFinite && drawSize.height > 0)
            ? (size.height - drawSize.height / 2)
            : (size.height * 0.80)
        if reduceMotion {
            let y: CGFloat = switch kind {
            case .airplane: size.height * 0.28
            case .balloon: size.height * 0.36
            case .rail, .road, .sea: groundY
            }
            return Sample(
                center: CGPoint(x: size.width * 0.44, y: y),
                rotationRadians: 0,
                opacity: 0.92
            )
        }
        guard elapsed.isFinite, elapsed >= 0, elapsed < duration else {
            return Sample(center: .zero, rotationRadians: 0, opacity: 0)
        }
        let raw = min(max(elapsed / duration, 0), 1)
        let eased = raw * raw * (3 - 2 * raw)
        let (x, baseY, offsetY, tilt): (CGFloat, CGFloat, CGFloat, Double) = switch kind {
        case .airplane:
            (
                size.width * CGFloat(0.08 + eased * 0.84),
                size.height * 0.30,
                -CGFloat(sin(raw * .pi)) * min(size.height * 0.16, 22),
                -cos(raw * .pi) * 0.10
            )
        case .balloon:
            (
                size.width * CGFloat(0.22 + eased * 0.58),
                size.height * 0.36,
                -CGFloat(sin(raw * .pi * 2.0)) * min(size.height * 0.08, 9),
                sin(raw * .pi * 2.0) * 0.045
            )
        case .rail:
            (
                size.width * CGFloat(0.08 + eased * 0.84),
                groundY,
                0,
                0
            )
        case .road:
            (
                size.width * CGFloat(0.08 + eased * 0.84),
                groundY,
                -abs(CGFloat(sin(raw * .pi * 6.0))) * 0.8,
                sin(raw * .pi * 6.0) * 0.012
            )
        case .sea:
            (
                size.width * CGFloat(0.08 + eased * 0.84),
                groundY + (drawSize.height > 0 ? 1.0 : 0),
                CGFloat(sin(raw * .pi * 3.0)) * 1.4,
                cos(raw * .pi * 3.0) * 0.032
            )
        }
        let fadeIn = smoothstep(raw / 0.14)
        let fadeOut = smoothstep((1.0 - raw) / 0.20)
        return Sample(
            center: CGPoint(x: x, y: baseY + offsetY),
            rotationRadians: tilt,
            opacity: min(fadeIn, fadeOut)
        )
    }

    private static func smoothstep(_ raw: Double) -> Double {
        let t = min(max(raw, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

struct LanguageSwitchSceneryOverlay: View {
    let presentation: LanguageSwitchPresentation?
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let presentation {
            Group {
                if reduceMotion {
                    LanguageSwitchSceneryArtwork(
                        language: presentation.language,
                        elapsed: LanguageSwitchSceneryTimeline.heroElapsed,
                        colorScheme: colorScheme,
                        layoutDirection: layoutDirection,
                        reduceMotion: true,
                        artworkImage: presentation.artworkImage,
                        transitArtwork: presentation.transitArtwork
                    )
                } else {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                        LanguageSwitchSceneryArtwork(
                            language: presentation.language,
                            elapsed: context.date.timeIntervalSince(presentation.startedAt),
                            colorScheme: colorScheme,
                            layoutDirection: layoutDirection,
                            reduceMotion: false,
                            artworkImage: presentation.artworkImage,
                            transitArtwork: presentation.transitArtwork
                        )
                    }
                }
            }
            .id(presentation.id)
            .transition(.opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Models LeiBox's `gravity-focus` language-switch text transition: subtle 1px focus blur,
/// soft opacity dip, tiny directional travel mirrored for RTL, and instant identity under Reduce Motion.
struct LanguageSwitchGravityFocus: Equatable, Sendable {
    let blurRadius: CGFloat
    let opacity: Double
    let offsetX: CGFloat
    let offsetY: CGFloat
    let scale: CGFloat

    static let identity = LanguageSwitchGravityFocus(
        blurRadius: 0,
        opacity: 1,
        offsetX: 0,
        offsetY: 0,
        scale: 1
    )

    static func state(
        intensity rawIntensity: CGFloat,
        layoutDirection: LayoutDirection = .leftToRight,
        reduceMotion: Bool = false
    ) -> LanguageSwitchGravityFocus {
        guard !reduceMotion, rawIntensity.isFinite else { return .identity }
        let t = min(max(rawIntensity, 0), 1)
        guard t > 0 else { return .identity }
        let directionSign: CGFloat = layoutDirection == .rightToLeft ? -1 : 1
        return LanguageSwitchGravityFocus(
            blurRadius: 1.1 * t,
            opacity: 1 - Double(t) * 0.24,
            offsetX: directionSign * 4.5 * t,
            offsetY: 3.0 * t,
            scale: 1 - t * 0.005
        )
    }
}

/// Geometry and animation curves for the archival perforated postage-stamp backing card
/// inspired by LeiBox's `perforated-stamp-cards`.
enum LanguageSwitchStampGeometry {
    static let restingTiltRadians: Double = -0.024
    static let entryTiltRadians: Double = -0.075

    /// Builds an even-odd perforated stamp path with transparent circular edge notches along all four edges.
    static func perforatedStampPath(
        in rect: CGRect,
        holeRadius: CGFloat = 2.6,
        pitch: CGFloat = 9.5
    ) -> CGPath {
        let path = CGMutablePath()
        let box = rect.standardized
        guard box.origin.x.isFinite, box.origin.y.isFinite,
              box.width.isFinite, box.height.isFinite,
              holeRadius.isFinite, pitch.isFinite,
              box.width >= 24, box.height >= 24,
              holeRadius > 0, pitch > holeRadius * 2 else {
            return path
        }

        path.addRect(box)
        let outwardOffset = holeRadius * 0.25
        let horizontalCount = max(2, Int((box.width / pitch).rounded(.down)))
        let verticalCount = max(2, Int((box.height / pitch).rounded(.down)))
        let xStep = (box.width - holeRadius * 2) / CGFloat(horizontalCount)
        let yStep = (box.height - holeRadius * 2) / CGFloat(verticalCount)

        func addNotch(cx: CGFloat, cy: CGFloat) {
            path.addEllipse(in: CGRect(
                x: cx - holeRadius,
                y: cy - holeRadius,
                width: holeRadius * 2,
                height: holeRadius * 2
            ))
        }

        for index in 0...horizontalCount {
            let cx = box.minX + holeRadius + CGFloat(index) * xStep
            addNotch(cx: cx, cy: box.minY - outwardOffset)
            addNotch(cx: cx, cy: box.maxY + outwardOffset)
        }
        for index in 1..<verticalCount {
            let cy = box.minY + holeRadius + CGFloat(index) * yStep
            addNotch(cx: box.minX - outwardOffset, cy: cy)
            addNotch(cx: box.maxX + outwardOffset, cy: cy)
        }
        return path
    }

    /// Damped settle tilt from an angled entry toward a subtle resting postcard slant.
    static func stampTiltRadians(at elapsed: TimeInterval, reduceMotion: Bool = false) -> Double {
        if reduceMotion { return restingTiltRadians }
        guard elapsed.isFinite else { return restingTiltRadians }
        let t = min(max(elapsed / 0.72, 0), 1)
        let decay = exp(-5.0 * t) * cos(6.2 * t)
        return restingTiltRadians + (entryTiltRadians - restingTiltRadians) * decay
    }

    /// Diagonal paper-sheen sweep position (`0...1`) across the archival stamp card.
    static func sheenProgress(at elapsed: TimeInterval, reduceMotion: Bool = false) -> Double {
        if reduceMotion { return 0.5 }
        guard elapsed.isFinite else { return 0 }
        let raw = (elapsed - 0.30) / 2.20
        let t = min(max(raw, 0), 1)
        return t * t * (3 - 2 * t)
    }
}

struct LanguageSwitchTextMorph: ViewModifier, Animatable {
    var intensity: CGFloat
    @Environment(\.layoutDirection) private var layoutDirection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    nonisolated var animatableData: CGFloat {
        get { intensity }
        set { intensity = newValue }
    }

    func body(content: Content) -> some View {
        let state = LanguageSwitchGravityFocus.state(
            intensity: intensity,
            layoutDirection: layoutDirection,
            reduceMotion: reduceMotion
        )
        content
            .blur(radius: state.blurRadius, opaque: false)
            .opacity(state.opacity)
            .offset(x: state.offsetX, y: state.offsetY)
            .scaleEffect(state.scale)
    }
}

struct LanguageSwitchSceneryArtwork: View {
    let language: AppLanguage
    let elapsed: TimeInterval
    let colorScheme: ColorScheme
    var layoutDirection: LayoutDirection = .leftToRight
    var reduceMotion = false
    var artworkImage: NSImage? = nil
    var transitArtwork: IslandSceneryTransitArtwork? = nil

    var body: some View {
        let landmark = LanguageSwitchLandmark(language: language)
        let frame = LanguageSwitchSceneryTimeline.frame(at: elapsed, reduceMotion: reduceMotion)
        let dark = colorScheme == .dark

        Canvas(opaque: false, rendersAsynchronously: false) { baseContext, size in
            guard size.width.isFinite, size.height.isFinite, size.width > 0, size.height > 0 else { return }
            guard frame.opacity > 0.001 else { return }

            var context = baseContext
            context.opacity = frame.opacity
            if layoutDirection == .rightToLeft {
                context.translateBy(x: size.width, y: 0)
                context.scaleBy(x: -1, y: 1)
            }

            let horizonY = artworkImage == nil ? size.height * 0.90 : size.height - 0.5
            let palette = SceneryPalette(landmark: landmark, dark: dark)

            // Atmospheric sky glow concentrates on the visual trailing side away from left labels.
            let glowCenter = CGPoint(x: size.width * 0.72, y: size.height * 0.45)
            let glowRadius = max(size.width * 0.45, size.height * 1.1)
            context.fill(
                Path(ellipseIn: CGRect(x: glowCenter.x - glowRadius, y: glowCenter.y - glowRadius,
                                       width: glowRadius * 2, height: glowRadius * 2)),
                with: .radialGradient(
                    Gradient(stops: [
                        .init(color: palette.skyGlow.opacity(dark ? (artworkImage == nil ? 0.24 : 0.16) : (artworkImage == nil ? 0.34 : 0.24)), location: 0),
                        .init(color: palette.skyGlow.opacity(0.05), location: 0.55),
                        .init(color: .clear, location: 1),
                    ]),
                    center: glowCenter,
                    startRadius: 0,
                    endRadius: glowRadius
                )
            )

            // Crisp hairline horizon rule anchors the skyline to the row edge like the reference.
            var horizonLine = Path()
            horizonLine.move(to: CGPoint(x: size.width * 0.22, y: horizonY))
            horizonLine.addLine(to: CGPoint(x: size.width, y: horizonY))
            context.stroke(
                horizonLine,
                with: .linearGradient(
                    Gradient(colors: [.clear, palette.horizon.opacity(dark ? 0.35 : 0.25), palette.horizon.opacity(0.08)]),
                    startPoint: CGPoint(x: size.width * 0.22, y: horizonY),
                    endPoint: CGPoint(x: size.width, y: horizonY)
                ),
                lineWidth: 0.8
            )

            // Perforated archival stamp card frames the trailing scenery with paper grain, postmark, and sheen.
            drawPerforatedStampCard(
                in: &context,
                size: size,
                elapsed: elapsed,
                frame: frame,
                palette: palette,
                dark: dark
            )

            if let artworkImage {
                drawIllustratedArtwork(
                    artworkImage,
                    landmark: landmark,
                    in: &context,
                    size: size,
                    frame: frame,
                    palette: palette,
                    dark: dark
                )
            } else {
                drawLandmark(
                    landmark,
                    in: &context,
                    size: size,
                    horizonY: horizonY,
                    frame: frame,
                    palette: palette
                )
            }

            if let transitArtwork {
                drawTransitVehicle(
                    transitArtwork,
                    in: &context,
                    size: size,
                    elapsed: elapsed,
                    dark: dark
                )
            }
        }
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: .clear, location: 0.14),
                    .init(color: .white.opacity(0.45), location: 0.34),
                    .init(color: .white, location: 0.56),
                    .init(color: .white, location: 0.90),
                    .init(color: .white.opacity(artworkImage == nil ? 0.55 : 0.94), location: 1.0),
                ],
                startPoint: layoutDirection == .rightToLeft ? .trailing : .leading,
                endPoint: layoutDirection == .rightToLeft ? .leading : .trailing
            )
            // Keep physical gradient endpoints because startPoint/endPoint are already swapped for RTL.
            .environment(\.layoutDirection, .leftToRight)
        }
        .drawingGroup()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func drawPerforatedStampCard(
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: TimeInterval,
        frame: LanguageSwitchSceneryTimeline.Frame,
        palette: SceneryPalette,
        dark: Bool
    ) {
        let cardHeight = min(size.height * 0.84, 96)
        let cardWidth = min(max(cardHeight * 1.48, 92), size.width * 0.34)
        guard cardWidth >= 24, cardHeight >= 24 else { return }

        let rise = (1 - frame.backdropProgress) * 14
        let tilt = LanguageSwitchStampGeometry.stampTiltRadians(at: elapsed, reduceMotion: reduceMotion)
        let sheen = LanguageSwitchStampGeometry.sheenProgress(at: elapsed, reduceMotion: reduceMotion)
        let center = CGPoint(
            x: size.width - cardWidth * 0.62 - 8,
            y: size.height - cardHeight * 0.50 - 6 + rise
        )
        let localRect = CGRect(
            x: -cardWidth / 2,
            y: -cardHeight / 2,
            width: cardWidth,
            height: cardHeight
        )
        let stampPath = Path(LanguageSwitchStampGeometry.perforatedStampPath(in: localRect))
        guard !stampPath.isEmpty else { return }

        var cardContext = context
        cardContext.opacity = frame.opacity * (dark ? 0.58 : 0.72)
        cardContext.translateBy(x: center.x, y: center.y)
        cardContext.rotate(by: .radians(tilt))

        let paperFill = dark
            ? Color(red: 0.14, green: 0.15, blue: 0.18)
            : Color(red: 0.96, green: 0.95, blue: 0.91)
        let borderInk = dark ? Color.white.opacity(0.18) : Color.black.opacity(0.14)
        let postmarkInk = palette.accent.opacity(dark ? 0.34 : 0.30)

        cardContext.fill(stampPath, with: .color(paperFill), style: FillStyle(eoFill: true))
        cardContext.stroke(stampPath, with: .color(borderInk), lineWidth: 0.7)

        var clipped = cardContext
        clipped.clip(to: stampPath, style: FillStyle(eoFill: true))

        let innerInset: CGFloat = 5.5
        let innerRect = localRect.insetBy(dx: innerInset, dy: innerInset)
        clipped.stroke(
            Path(innerRect),
            with: .color(palette.primary.opacity(dark ? 0.28 : 0.24)),
            lineWidth: 0.8
        )

        // Geometric circular postmark and wavy cancellation lines (no text so RTL mirroring stays clean).
        let sealRadius = min(cardHeight * 0.17, 13)
        let sealCenter = CGPoint(x: innerRect.minX + sealRadius + 6, y: innerRect.minY + sealRadius + 5)
        clipped.stroke(
            Path(ellipseIn: CGRect(
                x: sealCenter.x - sealRadius,
                y: sealCenter.y - sealRadius,
                width: sealRadius * 2,
                height: sealRadius * 2
            )),
            with: .color(postmarkInk),
            lineWidth: 0.9
        )
        clipped.stroke(
            Path(ellipseIn: CGRect(
                x: sealCenter.x - sealRadius * 0.62,
                y: sealCenter.y - sealRadius * 0.62,
                width: sealRadius * 1.24,
                height: sealRadius * 1.24
            )),
            with: .color(postmarkInk.opacity(0.75)),
            lineWidth: 0.6
        )
        for wave in 0..<3 {
            let y = sealCenter.y + CGFloat(wave - 1) * 4.2
            let startX = sealCenter.x + sealRadius + 2
            let wavePath = Path { path in
                path.move(to: CGPoint(x: startX, y: y))
                path.addCurve(
                    to: CGPoint(x: startX + 26, y: y),
                    control1: CGPoint(x: startX + 8.5, y: y - 2.6),
                    control2: CGPoint(x: startX + 17.5, y: y + 2.6)
                )
            }
            clipped.stroke(wavePath, with: .color(postmarkInk.opacity(0.78)), lineWidth: 0.75)
        }

        // Subtle diagonal sheen drifts across the paper surface as the transition plays.
        let sheenX = localRect.minX - localRect.width * 0.35 + localRect.width * 1.7 * sheen
        clipped.fill(
            Path(localRect),
            with: .linearGradient(
                Gradient(stops: [
                    .init(color: .clear, location: 0.0),
                    .init(color: Color.white.opacity(dark ? 0.14 : 0.42), location: 0.5),
                    .init(color: .clear, location: 1.0),
                ]),
                startPoint: CGPoint(x: sheenX - 28, y: localRect.minY),
                endPoint: CGPoint(x: sheenX + 28, y: localRect.maxY)
            )
        )
    }

    private func drawIllustratedArtwork(
        _ image: NSImage,
        landmark: LanguageSwitchLandmark,
        in context: inout GraphicsContext,
        size: CGSize,
        frame: LanguageSwitchSceneryTimeline.Frame,
        palette: SceneryPalette,
        dark: Bool
    ) {
        let resolved = context.resolve(Image(nsImage: image))
        guard resolved.size.width > 0, resolved.size.height > 0 else { return }

        let aspect = resolved.size.width / resolved.size.height
        let maxHeight = size.height * 0.96
        let maxWidth = size.width * 0.72
        let drawWidth = min(maxWidth, maxHeight * aspect)
        let drawHeight = drawWidth / aspect
        let scale = 0.965 + frame.landmarkProgress * 0.035
        let scaledWidth = drawWidth * scale
        let scaledHeight = drawHeight * scale
        let rise = (1 - frame.landmarkProgress) * min(size.height * 0.28, 28)
        let drift = (frame.motionPhase - 0.5) * 6.0

        let rect = CGRect(
            x: size.width - scaledWidth + drift,
            y: size.height - scaledHeight + rise,
            width: scaledWidth,
            height: scaledHeight
        )
        var artworkContext = context
        artworkContext.opacity = frame.opacity * (dark ? 0.90 : 0.96)
        artworkContext.draw(resolved, in: rect)

        drawAmbientOverlay(
            for: landmark,
            in: &context,
            size: size,
            frame: frame,
            palette: palette
        )
    }

    private func drawTransitVehicle(
        _ transit: IslandSceneryTransitArtwork,
        in context: inout GraphicsContext,
        size: CGSize,
        elapsed: TimeInterval,
        dark: Bool
    ) {
        let resolved = context.resolve(Image(nsImage: transit.image))
        let drawSize = LanguageSwitchTransitMotion.fittedSize(
            imageSize: resolved.size,
            in: size,
            kind: transit.kind
        )
        guard drawSize.width > 0, drawSize.height > 0 else { return }
        let sample = LanguageSwitchTransitMotion.sample(
            in: size,
            elapsed: elapsed,
            duration: LanguageSwitchSceneryTimeline.totalDuration,
            kind: transit.kind,
            drawSize: drawSize,
            reduceMotion: reduceMotion
        )
        guard sample.opacity > 0.001 else { return }

        var vctx = context
        vctx.opacity = sample.opacity * (dark ? 0.90 : 0.96)
        vctx.translateBy(x: sample.center.x, y: sample.center.y)
        vctx.rotate(by: .radians(sample.rotationRadians))
        vctx.draw(resolved, in: CGRect(x: -drawSize.width / 2, y: -drawSize.height / 2, width: drawSize.width, height: drawSize.height))
    }

    private func drawAmbientOverlay(
        for landmark: LanguageSwitchLandmark,
        in context: inout GraphicsContext,
        size: CGSize,
        frame: LanguageSwitchSceneryTimeline.Frame,
        palette: SceneryPalette
    ) {
        let baseX = size.width * 0.62
        let h = min(size.height * 0.80, 96)
        let horizonY = size.height * 0.92
        let travel = frame.motionPhase

        switch landmark {
        case .mountFuji, .nSeoulTower:
            drawDriftingParticles(
                in: &context,
                count: 6,
                originX: baseX - h * 0.45,
                spanX: h * 1.9,
                horizonY: horizonY,
                height: h,
                phase: travel,
                color: palette.skyGlow.opacity(0.82),
                radius: 2.1
            )
        case .templeOfHeaven, .taipei101, .watArun, .haLongBay:
            drawRisingLanterns(
                in: &context,
                x: baseX - h * 0.55,
                spanX: h * 1.6,
                horizonY: horizonY,
                height: h,
                phase: travel,
                color: palette.accent
            )
        case .newYorkSkyline, .sagradaFamilia:
            drawBirds(
                in: &context,
                x: baseX - h * 0.45 + travel * h * 0.9,
                y: horizonY - h * 0.80,
                color: palette.primary.opacity(0.58)
            )
        case .eiffelTower, .desertMinaret, .borobudur:
            drawSparkles(
                in: &context,
                centerX: size.width * 0.82,
                horizonY: horizonY,
                height: h,
                phase: travel,
                color: palette.accent
            )
        case .saintBasils:
            drawDriftingParticles(
                in: &context,
                count: 8,
                originX: baseX - h * 0.5,
                spanX: h * 1.9,
                horizonY: horizonY,
                height: h,
                phase: travel,
                color: palette.highlight.opacity(0.85),
                radius: 1.9
            )
        case .blueMosque, .brandenburgGate, .sugarloaf, .colosseum, .windmills:
            drawSparkles(
                in: &context,
                centerX: size.width * 0.78,
                horizonY: horizonY,
                height: h,
                phase: travel,
                color: palette.skyGlow
            )
        }
    }

    private struct SceneryPalette {
        let primary: Color
        let secondary: Color
        let accent: Color
        let skyGlow: Color
        let horizon: Color
        let highlight: Color

        init(landmark: LanguageSwitchLandmark, dark: Bool) {
            horizon = dark ? .white : .black
            highlight = dark ? Color(white: 0.92) : .white
            switch landmark {
            case .mountFuji:
                primary = dark ? Color(red: 0.45, green: 0.56, blue: 0.69) : Color(red: 0.36, green: 0.48, blue: 0.62)
                secondary = dark ? Color(red: 0.30, green: 0.34, blue: 0.40) : Color(red: 0.24, green: 0.27, blue: 0.33)
                accent = Color(red: 0.84, green: 0.32, blue: 0.28)
                skyGlow = Color(red: 0.96, green: 0.72, blue: 0.76)
            case .blueMosque:
                primary = dark ? Color(red: 0.48, green: 0.60, blue: 0.72) : Color(red: 0.33, green: 0.45, blue: 0.58)
                secondary = dark ? Color(red: 0.36, green: 0.44, blue: 0.52) : Color(red: 0.48, green: 0.56, blue: 0.64)
                accent = Color(red: 0.88, green: 0.43, blue: 0.28)
                skyGlow = Color(red: 0.95, green: 0.76, blue: 0.56)
            case .newYorkSkyline:
                primary = dark ? Color(red: 0.52, green: 0.56, blue: 0.64) : Color(red: 0.34, green: 0.38, blue: 0.45)
                secondary = dark ? Color(red: 0.38, green: 0.42, blue: 0.49) : Color(red: 0.50, green: 0.54, blue: 0.60)
                accent = Color(red: 0.95, green: 0.76, blue: 0.18)
                skyGlow = Color(red: 0.72, green: 0.82, blue: 0.96)
            case .templeOfHeaven:
                primary = dark ? Color(red: 0.42, green: 0.55, blue: 0.78) : Color(red: 0.24, green: 0.38, blue: 0.62)
                secondary = dark ? Color(red: 0.62, green: 0.30, blue: 0.28) : Color(red: 0.54, green: 0.24, blue: 0.22)
                accent = Color(red: 0.90, green: 0.34, blue: 0.24)
                skyGlow = Color(red: 0.96, green: 0.74, blue: 0.52)
            case .taipei101:
                primary = dark ? Color(red: 0.36, green: 0.64, blue: 0.60) : Color(red: 0.22, green: 0.48, blue: 0.46)
                secondary = dark ? Color(red: 0.32, green: 0.42, blue: 0.46) : Color(red: 0.42, green: 0.52, blue: 0.56)
                accent = Color(red: 0.95, green: 0.68, blue: 0.24)
                skyGlow = Color(red: 0.96, green: 0.80, blue: 0.58)
            case .eiffelTower:
                primary = dark ? Color(red: 0.58, green: 0.52, blue: 0.62) : Color(red: 0.39, green: 0.35, blue: 0.44)
                secondary = dark ? Color(red: 0.42, green: 0.40, blue: 0.48) : Color(red: 0.54, green: 0.52, blue: 0.60)
                accent = Color(red: 0.94, green: 0.78, blue: 0.42)
                skyGlow = Color(red: 0.88, green: 0.74, blue: 0.84)
            case .nSeoulTower:
                primary = dark ? Color(red: 0.46, green: 0.56, blue: 0.70) : Color(red: 0.31, green: 0.42, blue: 0.56)
                secondary = dark ? Color(red: 0.48, green: 0.38, blue: 0.46) : Color(red: 0.46, green: 0.36, blue: 0.42)
                accent = Color(red: 0.92, green: 0.56, blue: 0.64)
                skyGlow = Color(red: 0.94, green: 0.78, blue: 0.82)
            case .brandenburgGate:
                primary = dark ? Color(red: 0.62, green: 0.56, blue: 0.46) : Color(red: 0.44, green: 0.39, blue: 0.32)
                secondary = dark ? Color(red: 0.42, green: 0.44, blue: 0.48) : Color(red: 0.50, green: 0.52, blue: 0.58)
                accent = Color(red: 0.88, green: 0.66, blue: 0.24)
                skyGlow = Color(red: 0.92, green: 0.82, blue: 0.64)
            case .sagradaFamilia:
                primary = dark ? Color(red: 0.72, green: 0.54, blue: 0.40) : Color(red: 0.58, green: 0.40, blue: 0.28)
                secondary = dark ? Color(red: 0.52, green: 0.38, blue: 0.32) : Color(red: 0.68, green: 0.52, blue: 0.42)
                accent = Color(red: 0.90, green: 0.44, blue: 0.26)
                skyGlow = Color(red: 0.98, green: 0.80, blue: 0.62)
            case .sugarloaf:
                primary = dark ? Color(red: 0.34, green: 0.58, blue: 0.48) : Color(red: 0.24, green: 0.46, blue: 0.38)
                secondary = dark ? Color(red: 0.32, green: 0.50, blue: 0.66) : Color(red: 0.28, green: 0.52, blue: 0.70)
                accent = Color(red: 0.94, green: 0.74, blue: 0.28)
                skyGlow = Color(red: 0.72, green: 0.90, blue: 0.86)
            case .colosseum:
                primary = dark ? Color(red: 0.70, green: 0.58, blue: 0.44) : Color(red: 0.58, green: 0.46, blue: 0.34)
                secondary = dark ? Color(red: 0.46, green: 0.38, blue: 0.32) : Color(red: 0.66, green: 0.56, blue: 0.46)
                accent = Color(red: 0.80, green: 0.36, blue: 0.28)
                skyGlow = Color(red: 0.96, green: 0.84, blue: 0.66)
            case .windmills:
                primary = dark ? Color(red: 0.44, green: 0.56, blue: 0.64) : Color(red: 0.32, green: 0.44, blue: 0.52)
                secondary = dark ? Color(red: 0.58, green: 0.42, blue: 0.34) : Color(red: 0.52, green: 0.34, blue: 0.26)
                accent = Color(red: 0.90, green: 0.46, blue: 0.22)
                skyGlow = Color(red: 0.78, green: 0.88, blue: 0.96)
            case .saintBasils:
                primary = dark ? Color(red: 0.66, green: 0.38, blue: 0.36) : Color(red: 0.58, green: 0.28, blue: 0.26)
                secondary = dark ? Color(red: 0.38, green: 0.54, blue: 0.62) : Color(red: 0.26, green: 0.44, blue: 0.54)
                accent = Color(red: 0.92, green: 0.72, blue: 0.28)
                skyGlow = Color(red: 0.82, green: 0.88, blue: 0.98)
            case .desertMinaret:
                primary = dark ? Color(red: 0.72, green: 0.58, blue: 0.40) : Color(red: 0.56, green: 0.42, blue: 0.26)
                secondary = dark ? Color(red: 0.54, green: 0.44, blue: 0.32) : Color(red: 0.72, green: 0.58, blue: 0.42)
                accent = Color(red: 0.96, green: 0.82, blue: 0.44)
                skyGlow = Color(red: 0.96, green: 0.82, blue: 0.58)
            case .watArun:
                primary = dark ? Color(red: 0.76, green: 0.62, blue: 0.38) : Color(red: 0.62, green: 0.48, blue: 0.24)
                secondary = dark ? Color(red: 0.54, green: 0.44, blue: 0.30) : Color(red: 0.72, green: 0.60, blue: 0.42)
                accent = Color(red: 0.96, green: 0.72, blue: 0.24)
                skyGlow = Color(red: 0.98, green: 0.84, blue: 0.56)
            case .borobudur:
                primary = dark ? Color(red: 0.46, green: 0.48, blue: 0.46) : Color(red: 0.34, green: 0.36, blue: 0.34)
                secondary = dark ? Color(red: 0.36, green: 0.48, blue: 0.38) : Color(red: 0.40, green: 0.52, blue: 0.40)
                accent = Color(red: 0.88, green: 0.62, blue: 0.30)
                skyGlow = Color(red: 0.90, green: 0.84, blue: 0.68)
            case .haLongBay:
                primary = dark ? Color(red: 0.34, green: 0.56, blue: 0.52) : Color(red: 0.24, green: 0.46, blue: 0.42)
                secondary = dark ? Color(red: 0.42, green: 0.64, blue: 0.62) : Color(red: 0.38, green: 0.58, blue: 0.56)
                accent = Color(red: 0.88, green: 0.46, blue: 0.28)
                skyGlow = Color(red: 0.78, green: 0.92, blue: 0.88)
            }
        }
    }

    private func drawLandmark(
        _ landmark: LanguageSwitchLandmark,
        in context: inout GraphicsContext,
        size: CGSize,
        horizonY: Double,
        frame: LanguageSwitchSceneryTimeline.Frame,
        palette: SceneryPalette
    ) {
        let baseX = size.width * 0.68
        let h = min(size.height * 0.76, 98)
        let backRise = (1 - frame.backdropProgress) * (h * 0.42)
        let frontRise = (1 - frame.landmarkProgress) * (h * 0.58)
        let travel = frame.motionPhase

        switch landmark {
        case .mountFuji:
            var fuji = context
            fuji.translateBy(x: 0, y: backRise)
            let peak = CGPoint(x: baseX + h * 0.45, y: horizonY - h * 0.92)
            let mountain = Path { p in
                p.move(to: CGPoint(x: baseX - h * 0.95, y: horizonY))
                p.addQuadCurve(to: CGPoint(x: peak.x - h * 0.14, y: peak.y + h * 0.04),
                               control: CGPoint(x: baseX - h * 0.18, y: horizonY - h * 0.22))
                p.addLine(to: CGPoint(x: peak.x + h * 0.14, y: peak.y + h * 0.04))
                p.addQuadCurve(to: CGPoint(x: baseX + h * 1.65, y: horizonY),
                               control: CGPoint(x: baseX + h * 0.95, y: horizonY - h * 0.22))
                p.closeSubpath()
            }
            fuji.fill(mountain, with: .color(palette.primary.opacity(0.68)))
            let cap = Path { p in
                p.move(to: CGPoint(x: peak.x - h * 0.14, y: peak.y + h * 0.04))
                p.addLine(to: CGPoint(x: peak.x + h * 0.14, y: peak.y + h * 0.04))
                p.addLine(to: CGPoint(x: peak.x + h * 0.30, y: peak.y + h * 0.30))
                p.addLine(to: CGPoint(x: peak.x + h * 0.12, y: peak.y + h * 0.24))
                p.addLine(to: CGPoint(x: peak.x, y: peak.y + h * 0.32))
                p.addLine(to: CGPoint(x: peak.x - h * 0.14, y: peak.y + h * 0.24))
                p.addLine(to: CGPoint(x: peak.x - h * 0.30, y: peak.y + h * 0.30))
                p.closeSubpath()
            }
            fuji.fill(cap, with: .color(palette.highlight.opacity(0.88)))

            var foreground = context
            foreground.translateBy(x: 0, y: frontRise)
            drawPagoda(in: &foreground, x: baseX + h * 0.98, horizonY: horizonY, height: h * 0.80, palette: palette)
            drawTorii(in: &foreground, x: baseX + h * 0.35, horizonY: horizonY, size: h * 0.38, accent: palette.accent)
            // Gliding Shinkansen along the horizon track.
            let trainX = size.width * (0.28 + travel * 0.62)
            let trainRect = CGRect(x: trainX, y: horizonY - 8, width: 42, height: 6)
            foreground.fill(Path(roundedRect: trainRect, cornerRadius: 3), with: .color(palette.highlight.opacity(0.92)))
            foreground.fill(Path(CGRect(x: trainX + 4, y: horizonY - 5, width: 32, height: 1.6)), with: .color(palette.primary))
            drawDriftingParticles(in: &context, count: 6, originX: baseX - h * 0.4, spanX: h * 2.0,
                                  horizonY: horizonY, height: h, phase: travel, color: palette.skyGlow.opacity(0.85), radius: 2.3)

        case .blueMosque:
            var balloons = context
            balloons.translateBy(x: 0, y: backRise * 0.6)
            let specs: [(dx: Double, dy: Double, r: Double, c: Color)] = [
                (-0.55, 0.72, 7.5, palette.accent),
                (-0.22, 0.52, 5.5, Color(red: 0.95, green: 0.76, blue: 0.28)),
                (0.05, 0.84, 6.2, palette.secondary),
            ]
            for (index, b) in specs.enumerated() {
                let floatY = sin(travel * .pi * 2 + Double(index) * 1.4) * 5 - travel * 10
                let cx = baseX + h * b.dx
                let cy = horizonY - h * b.dy + floatY
                balloons.fill(Path(ellipseIn: CGRect(x: cx - b.r, y: cy - b.r, width: b.r * 2, height: b.r * 2.2)),
                              with: .color(b.c.opacity(0.82)))
                balloons.fill(Path(CGRect(x: cx - 1.5, y: cy + b.r * 1.3, width: 3, height: 2.2)),
                              with: .color(palette.primary.opacity(0.7)))
            }

            var mosque = context
            mosque.translateBy(x: 0, y: frontRise)
            drawDomeBuilding(in: &mosque, centerX: baseX + h * 0.55, horizonY: horizonY, height: h * 0.82, palette: palette)
            // Bosphorus ferry gliding across the horizon line.
            let boatX = size.width * (0.88 - travel * 0.48)
            drawBoat(in: &mosque, x: boatX, horizonY: horizonY, width: 34, color: palette.primary.opacity(0.82), cabin: palette.highlight)

        case .newYorkSkyline:
            var sky = context
            sky.translateBy(x: 0, y: frontRise)
            let towers: [(dx: Double, w: Double, hh: Double, spire: Bool)] = [
                (-0.55, 0.22, 0.48, false),
                (-0.28, 0.20, 0.68, false),
                (-0.02, 0.24, 0.96, true),
                (0.28, 0.20, 0.58, false),
                (0.54, 0.26, 0.86, true),
                (0.86, 0.20, 0.52, false),
                (1.10, 0.22, 0.64, false),
            ]
            for (index, t) in towers.enumerated() {
                let tw = h * t.w
                let th = h * t.hh
                let tx = baseX + h * t.dx
                let color = index.isMultiple(of: 2) ? palette.primary : palette.secondary
                sky.fill(Path(CGRect(x: tx, y: horizonY - th, width: tw, height: th)), with: .color(color.opacity(0.76)))
                if t.spire {
                    sky.fill(Path(CGRect(x: tx + tw * 0.44, y: horizonY - th - h * 0.20, width: max(1.6, tw * 0.12), height: h * 0.20)),
                             with: .color(color.opacity(0.82)))
                }
            }
            // Iconic yellow cab gliding past the skyline.
            let cabX = size.width * (0.34 + travel * 0.54)
            sky.fill(Path(roundedRect: CGRect(x: cabX, y: horizonY - 6.5, width: 18, height: 6), cornerRadius: 2),
                     with: .color(palette.accent.opacity(0.92)))
            sky.fill(Path(roundedRect: CGRect(x: cabX + 4, y: horizonY - 10, width: 9, height: 4.5), cornerRadius: 1.5),
                     with: .color(palette.accent.opacity(0.92)))
            drawBirds(in: &context, x: baseX - h * 0.3 + travel * h * 0.8, y: horizonY - h * 0.82, color: palette.primary.opacity(0.55))

        case .templeOfHeaven:
            var hall = context
            hall.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.35
            hall.fill(Path(CGRect(x: cx - h * 0.52, y: horizonY - h * 0.12, width: h * 1.04, height: h * 0.12)),
                      with: .color(palette.highlight.opacity(0.70)))
            hall.fill(Path(CGRect(x: cx - h * 0.34, y: horizonY - h * 0.32, width: h * 0.68, height: h * 0.20)),
                      with: .color(palette.secondary.opacity(0.82)))
            for tier in 0..<3 {
                let w = h * (0.98 - Double(tier) * 0.22)
                let y = horizonY - h * (0.32 + Double(tier) * 0.19)
                let roof = Path { p in
                    p.move(to: CGPoint(x: cx - w * 0.55, y: y))
                    p.addQuadCurve(to: CGPoint(x: cx, y: y - h * 0.17), control: CGPoint(x: cx - w * 0.20, y: y - h * 0.05))
                    p.addQuadCurve(to: CGPoint(x: cx + w * 0.55, y: y), control: CGPoint(x: cx + w * 0.20, y: y - h * 0.05))
                    p.closeSubpath()
                }
                hall.fill(roof, with: .color(palette.primary.opacity(0.85)))
            }
            hall.fill(Path(ellipseIn: CGRect(x: cx - 3.5, y: horizonY - h * 0.94, width: 7, height: 10)),
                      with: .color(palette.accent.opacity(0.85)))
            drawRisingLanterns(in: &context, x: baseX - h * 0.45, spanX: h * 1.6, horizonY: horizonY,
                               height: h, phase: travel, color: palette.accent)

        case .taipei101:
            var tower = context
            tower.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.45
            for seg in 0..<6 {
                let y = horizonY - h * (0.14 + Double(seg) * 0.115)
                let topW = h * 0.26
                let botW = h * 0.19
                let block = Path { p in
                    p.move(to: CGPoint(x: cx - botW / 2, y: y))
                    p.addLine(to: CGPoint(x: cx - topW / 2, y: y - h * 0.105))
                    p.addLine(to: CGPoint(x: cx + topW / 2, y: y - h * 0.105))
                    p.addLine(to: CGPoint(x: cx + botW / 2, y: y))
                    p.closeSubpath()
                }
                tower.fill(block, with: .color(palette.primary.opacity(0.82)))
            }
            tower.fill(Path(CGRect(x: cx - h * 0.15, y: horizonY - h * 0.14, width: h * 0.30, height: h * 0.14)),
                       with: .color(palette.secondary.opacity(0.80)))
            tower.fill(Path(CGRect(x: cx - 1.5, y: horizonY - h * 0.98, width: 3, height: h * 0.18)),
                       with: .color(palette.primary.opacity(0.90)))
            drawRisingLanterns(in: &context, x: baseX - h * 0.45, spanX: h * 1.8, horizonY: horizonY,
                               height: h, phase: travel, color: palette.accent)

        case .eiffelTower:
            var tower = context
            tower.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.42
            let eiffel = Path { p in
                p.move(to: CGPoint(x: cx - h * 0.34, y: horizonY))
                p.addQuadCurve(to: CGPoint(x: cx - h * 0.04, y: horizonY - h * 0.88),
                               control: CGPoint(x: cx - h * 0.12, y: horizonY - h * 0.34))
                p.addLine(to: CGPoint(x: cx, y: horizonY - h * 1.0))
                p.addLine(to: CGPoint(x: cx + h * 0.04, y: horizonY - h * 0.88))
                p.addQuadCurve(to: CGPoint(x: cx + h * 0.34, y: horizonY),
                               control: CGPoint(x: cx + h * 0.12, y: horizonY - h * 0.34))
                p.addLine(to: CGPoint(x: cx + h * 0.14, y: horizonY))
                p.addQuadCurve(to: CGPoint(x: cx - h * 0.14, y: horizonY),
                               control: CGPoint(x: cx, y: horizonY - h * 0.24))
                p.closeSubpath()
            }
            tower.fill(eiffel, with: .color(palette.primary.opacity(0.84)))
            for deck in [0.28, 0.56] {
                let w = h * (deck == 0.28 ? 0.42 : 0.22)
                tower.fill(Path(CGRect(x: cx - w / 2, y: horizonY - h * deck, width: w, height: 3.5)),
                           with: .color(palette.secondary.opacity(0.92)))
            }
            drawSparkles(in: &context, centerX: cx, horizonY: horizonY, height: h, phase: travel, color: palette.accent)

        case .nSeoulTower:
            var scene = context
            scene.translateBy(x: 0, y: backRise)
            let hill = Path { p in
                p.move(to: CGPoint(x: baseX - h * 0.85, y: horizonY))
                p.addQuadCurve(to: CGPoint(x: baseX + h * 1.55, y: horizonY),
                               control: CGPoint(x: baseX + h * 0.35, y: horizonY - h * 0.56))
                p.closeSubpath()
            }
            scene.fill(hill, with: .color(palette.secondary.opacity(0.45)))
            var fg = context
            fg.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.35
            fg.fill(Path(CGRect(x: cx - 3, y: horizonY - h * 0.82, width: 6, height: h * 0.58)),
                    with: .color(palette.primary.opacity(0.85)))
            fg.fill(Path(roundedRect: CGRect(x: cx - 12, y: horizonY - h * 0.84, width: 24, height: 10), cornerRadius: 3),
                    with: .color(palette.primary.opacity(0.92)))
            fg.fill(Path(CGRect(x: cx - 1, y: horizonY - h * 1.0, width: 2, height: h * 0.16)),
                    with: .color(palette.accent.opacity(0.90)))
            drawDriftingParticles(in: &context, count: 6, originX: baseX - h * 0.5, spanX: h * 1.8,
                                  horizonY: horizonY, height: h, phase: travel, color: palette.accent.opacity(0.75), radius: 2.2)

        case .brandenburgGate:
            var gate = context
            gate.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.32
            let w = h * 1.05
            gate.fill(Path(CGRect(x: cx - w / 2, y: horizonY - h * 0.50, width: w, height: h * 0.10)),
                      with: .color(palette.primary.opacity(0.86)))
            for col in 0..<6 {
                let x = cx - w * 0.44 + Double(col) * (w * 0.88 / 5)
                gate.fill(Path(CGRect(x: x - 3, y: horizonY - h * 0.40, width: 6, height: h * 0.40)),
                          with: .color(palette.primary.opacity(0.80)))
            }
            gate.fill(Path(CGRect(x: cx - h * 0.14, y: horizonY - h * 0.60, width: h * 0.28, height: h * 0.10)),
                      with: .color(palette.accent.opacity(0.82)))
            // Berlin TV Tower silhouette rising beside the gate.
            let tvX = baseX + h * 1.15
            gate.fill(Path(CGRect(x: tvX - 2, y: horizonY - h * 0.98, width: 4, height: h * 0.98)),
                      with: .color(palette.secondary.opacity(0.78)))
            gate.fill(Path(ellipseIn: CGRect(x: tvX - 9, y: horizonY - h * 0.78, width: 18, height: 18)),
                      with: .color(palette.secondary.opacity(0.88)))
            let trainX = size.width * (0.28 + travel * 0.60)
            gate.fill(Path(roundedRect: CGRect(x: trainX, y: horizonY - 6, width: 32, height: 5), cornerRadius: 2),
                      with: .color(palette.accent.opacity(0.85)))

        case .sagradaFamilia:
            var basilica = context
            basilica.translateBy(x: 0, y: frontRise)
            let spires: [(dx: Double, hh: Double, w: Double)] = [
                (-0.12, 0.72, 0.12), (0.10, 0.88, 0.14), (0.34, 0.98, 0.16),
                (0.58, 0.86, 0.14), (0.80, 0.68, 0.12),
            ]
            basilica.fill(Path(CGRect(x: baseX - h * 0.20, y: horizonY - h * 0.34, width: h * 1.18, height: h * 0.34)),
                          with: .color(palette.secondary.opacity(0.76)))
            for s in spires {
                let cx = baseX + h * s.dx
                let spire = Path { p in
                    p.move(to: CGPoint(x: cx - h * s.w / 2, y: horizonY - h * 0.32))
                    p.addQuadCurve(to: CGPoint(x: cx, y: horizonY - h * s.hh),
                                   control: CGPoint(x: cx - h * s.w * 0.35, y: horizonY - h * s.hh * 0.78))
                    p.addQuadCurve(to: CGPoint(x: cx + h * s.w / 2, y: horizonY - h * 0.32),
                                   control: CGPoint(x: cx + h * s.w * 0.35, y: horizonY - h * s.hh * 0.78))
                    p.closeSubpath()
                }
                basilica.fill(spire, with: .color(palette.primary.opacity(0.84)))
                basilica.fill(Path(ellipseIn: CGRect(x: cx - 3, y: horizonY - h * s.hh - 3, width: 6, height: 6)),
                              with: .color(palette.accent.opacity(0.90)))
            }
            drawBirds(in: &context, x: baseX - h * 0.3 + travel * h * 0.85, y: horizonY - h * 0.84, color: palette.primary.opacity(0.58))

        case .sugarloaf:
            var bay = context
            bay.translateBy(x: 0, y: backRise)
            let peak = Path { p in
                p.move(to: CGPoint(x: baseX - h * 0.45, y: horizonY))
                p.addCurve(to: CGPoint(x: baseX + h * 0.55, y: horizonY),
                           control1: CGPoint(x: baseX - h * 0.12, y: horizonY - h * 0.96),
                           control2: CGPoint(x: baseX + h * 0.25, y: horizonY - h * 0.84))
                p.closeSubpath()
            }
            bay.fill(peak, with: .color(palette.primary.opacity(0.76)))
            var cable = Path()
            let p1 = CGPoint(x: baseX + h * 0.20, y: horizonY - h * 0.64)
            let p2 = CGPoint(x: baseX + h * 1.15, y: horizonY - h * 0.26)
            cable.move(to: p1)
            cable.addLine(to: p2)
            bay.stroke(cable, with: .color(palette.horizon.opacity(0.35)), lineWidth: 0.9)
            let carT = 0.15 + travel * 0.70
            let carX = p1.x + (p2.x - p1.x) * carT
            let carY = p1.y + (p2.y - p1.y) * carT
            bay.fill(Path(roundedRect: CGRect(x: carX - 5, y: carY + 2, width: 10, height: 6), cornerRadius: 2),
                     with: .color(palette.accent.opacity(0.92)))
            drawBoat(in: &bay, x: size.width * (0.42 + travel * 0.42), horizonY: horizonY, width: 28,
                     color: palette.secondary.opacity(0.84), cabin: palette.highlight)

        case .colosseum:
            var arena = context
            arena.translateBy(x: 0, y: frontRise)
            let x0 = baseX - h * 0.28
            let w = h * 1.24
            let body = Path { p in
                p.move(to: CGPoint(x: x0, y: horizonY))
                p.addLine(to: CGPoint(x: x0, y: horizonY - h * 0.70))
                p.addLine(to: CGPoint(x: x0 + w * 0.56, y: horizonY - h * 0.68))
                p.addLine(to: CGPoint(x: x0 + w * 0.80, y: horizonY - h * 0.46))
                p.addLine(to: CGPoint(x: x0 + w, y: horizonY - h * 0.36))
                p.addLine(to: CGPoint(x: x0 + w, y: horizonY))
                p.closeSubpath()
            }
            arena.fill(body, with: .color(palette.primary.opacity(0.80)))
            for row in 0..<2 {
                for col in 0..<6 {
                    let ax = x0 + 8 + Double(col) * (w * 0.13)
                    let ay = horizonY - h * (0.18 + Double(row) * 0.22)
                    arena.fill(Path(roundedRect: CGRect(x: ax, y: ay, width: 7, height: 11), cornerRadius: 3.5),
                               with: .color(palette.highlight.opacity(0.55)))
                }
            }
            drawBoat(in: &arena, x: size.width * (0.86 - travel * 0.50), horizonY: horizonY, width: 28,
                     color: palette.accent.opacity(0.85), cabin: palette.secondary)

        case .windmills:
            var mill = context
            mill.translateBy(x: 0, y: frontRise)
            for (dx, scale, dir) in [(0.15, 1.0, 1.0), (0.86, 0.74, -1.0)] {
                let cx = baseX + h * dx
                let mh = h * 0.62 * scale
                let body = Path { p in
                    p.move(to: CGPoint(x: cx - 10 * scale, y: horizonY))
                    p.addLine(to: CGPoint(x: cx - 5 * scale, y: horizonY - mh))
                    p.addLine(to: CGPoint(x: cx + 5 * scale, y: horizonY - mh))
                    p.addLine(to: CGPoint(x: cx + 10 * scale, y: horizonY))
                    p.closeSubpath()
                }
                mill.fill(body, with: .color(palette.secondary.opacity(0.82)))
                let hub = CGPoint(x: cx, y: horizonY - mh + 3)
                var blades = mill
                blades.translateBy(x: hub.x, y: hub.y)
                blades.rotate(by: .radians(travel * .pi * 2 * dir))
                for arm in 0..<4 {
                    var sail = blades
                    sail.rotate(by: .degrees(Double(arm) * 90))
                    sail.fill(Path(CGRect(x: -1.6 * scale, y: -32 * scale, width: 3.2 * scale, height: 32 * scale)),
                              with: .color(palette.primary.opacity(0.90)))
                    sail.fill(Path(CGRect(x: 1.6 * scale, y: -29 * scale, width: 5 * scale, height: 22 * scale)),
                              with: .color(palette.accent.opacity(0.56)))
                }
            }
            drawBoat(in: &mill, x: size.width * (0.38 + travel * 0.48), horizonY: horizonY, width: 26,
                     color: palette.primary.opacity(0.80), cabin: palette.highlight)

        case .saintBasils:
            var cathedral = context
            cathedral.translateBy(x: 0, y: frontRise)
            let domes: [(dx: Double, hh: Double, r: Double, c: Color)] = [
                (-0.18, 0.56, 0.12, palette.secondary),
                (0.08, 0.72, 0.14, palette.accent),
                (0.36, 0.90, 0.15, palette.primary),
                (0.64, 0.70, 0.13, palette.secondary),
                (0.90, 0.54, 0.11, palette.accent),
            ]
            cathedral.fill(Path(CGRect(x: baseX - h * 0.34, y: horizonY - h * 0.30, width: h * 1.40, height: h * 0.30)),
                           with: .color(palette.primary.opacity(0.72)))
            for d in domes {
                let cx = baseX + h * d.dx
                let r = h * d.r
                let cy = horizonY - h * d.hh
                cathedral.fill(Path(CGRect(x: cx - r * 0.55, y: cy + r * 0.4, width: r * 1.1, height: horizonY - cy - h * 0.25)),
                               with: .color(palette.highlight.opacity(0.55)))
                let onion = Path { p in
                    p.move(to: CGPoint(x: cx, y: cy - r * 1.15))
                    p.addCurve(to: CGPoint(x: cx + r, y: cy + r * 0.35),
                               control1: CGPoint(x: cx + r * 0.1, y: cy - r * 0.35),
                               control2: CGPoint(x: cx + r * 1.25, y: cy - r * 0.15))
                    p.addLine(to: CGPoint(x: cx - r, y: cy + r * 0.35))
                    p.addCurve(to: CGPoint(x: cx, y: cy - r * 1.15),
                               control1: CGPoint(x: cx - r * 1.25, y: cy - r * 0.15),
                               control2: CGPoint(x: cx - r * 0.1, y: cy - r * 0.35))
                    p.closeSubpath()
                }
                cathedral.fill(onion, with: .color(d.c.opacity(0.86)))
            }
            drawDriftingParticles(in: &context, count: 8, originX: baseX - h * 0.5, spanX: h * 1.9,
                                  horizonY: horizonY, height: h, phase: travel, color: palette.highlight.opacity(0.85), radius: 2.0)

        case .desertMinaret:
            var dunes = context
            dunes.translateBy(x: 0, y: backRise)
            let dune = Path { p in
                p.move(to: CGPoint(x: baseX - h * 0.85, y: horizonY))
                p.addQuadCurve(to: CGPoint(x: baseX + h * 1.55, y: horizonY),
                               control: CGPoint(x: baseX + h * 0.28, y: horizonY - h * 0.38))
                p.closeSubpath()
            }
            dunes.fill(dune, with: .color(palette.secondary.opacity(0.55)))
            var fg = context
            fg.translateBy(x: 0, y: frontRise)
            drawDomeBuilding(in: &fg, centerX: baseX + h * 0.45, horizonY: horizonY, height: h * 0.78, palette: palette)
            // Crescent moon glowing softly above the minaret.
            let moonCenter = CGPoint(x: baseX - h * 0.12, y: horizonY - h * 0.76)
            fg.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 10, y: moonCenter.y - 10, width: 20, height: 20)),
                    with: .color(palette.accent.opacity(0.86)))
            fg.fill(Path(ellipseIn: CGRect(x: moonCenter.x - 5, y: moonCenter.y - 12, width: 18, height: 18)),
                    with: .color(palette.skyGlow.opacity(0.45)))
            drawSparkles(in: &context, centerX: baseX + h * 0.2, horizonY: horizonY, height: h, phase: travel, color: palette.accent)

        case .watArun:
            var temple = context
            temple.translateBy(x: 0, y: frontRise)
            for (dx, hh, w) in [(-0.08, 0.56, 0.20), (0.36, 0.96, 0.30), (0.80, 0.54, 0.20)] {
                let cx = baseX + h * dx
                let spire = Path { p in
                    p.move(to: CGPoint(x: cx - h * w / 2, y: horizonY))
                    p.addQuadCurve(to: CGPoint(x: cx, y: horizonY - h * hh),
                                   control: CGPoint(x: cx - h * w * 0.22, y: horizonY - h * hh * 0.6))
                    p.addQuadCurve(to: CGPoint(x: cx + h * w / 2, y: horizonY),
                                   control: CGPoint(x: cx + h * w * 0.22, y: horizonY - h * hh * 0.6))
                    p.closeSubpath()
                }
                temple.fill(spire, with: .color(palette.primary.opacity(0.86)))
            }
            drawRisingLanterns(in: &context, x: baseX - h * 0.35, spanX: h * 1.6, horizonY: horizonY,
                               height: h, phase: travel, color: palette.accent)

        case .borobudur:
            var monument = context
            monument.translateBy(x: 0, y: frontRise)
            let cx = baseX + h * 0.40
            for step in 0..<4 {
                let w = h * (1.20 - Double(step) * 0.22)
                let y = horizonY - h * (0.12 + Double(step) * 0.11)
                monument.fill(Path(CGRect(x: cx - w / 2, y: y, width: w, height: h * 0.12)),
                              with: .color(palette.primary.opacity(0.76 + Double(step) * 0.04)))
            }
            for sx in [-0.24, 0.0, 0.24] {
                let bell = Path { p in
                    p.move(to: CGPoint(x: cx + h * sx - 9, y: horizonY - h * 0.56))
                    p.addQuadCurve(to: CGPoint(x: cx + h * sx, y: horizonY - h * (sx == 0 ? 0.88 : 0.74)),
                                   control: CGPoint(x: cx + h * sx - 7, y: horizonY - h * 0.70))
                    p.addQuadCurve(to: CGPoint(x: cx + h * sx + 9, y: horizonY - h * 0.56),
                                   control: CGPoint(x: cx + h * sx + 7, y: horizonY - h * 0.70))
                    p.closeSubpath()
                }
                monument.fill(bell, with: .color(palette.primary.opacity(0.88)))
            }
            drawSparkles(in: &context, centerX: cx, horizonY: horizonY, height: h, phase: travel, color: palette.accent)

        case .haLongBay:
            var karsts = context
            karsts.translateBy(x: 0, y: backRise)
            let peaks: [(dx: Double, w: Double, hh: Double)] = [
                (-0.42, 0.44, 0.54), (0.04, 0.52, 0.78), (0.58, 0.48, 0.64), (1.02, 0.40, 0.46),
            ]
            for pk in peaks {
                let cx = baseX + h * pk.dx
                let shape = Path { p in
                    p.move(to: CGPoint(x: cx - h * pk.w / 2, y: horizonY))
                    p.addQuadCurve(to: CGPoint(x: cx + h * pk.w / 2, y: horizonY),
                                   control: CGPoint(x: cx, y: horizonY - h * pk.hh * 1.45))
                    p.closeSubpath()
                }
                karsts.fill(shape, with: .color(palette.primary.opacity(0.70)))
            }
            let boatX = size.width * (0.42 + travel * 0.46)
            var junk = context
            junk.translateBy(x: 0, y: frontRise)
            drawBoat(in: &junk, x: boatX, horizonY: horizonY, width: 28, color: palette.accent.opacity(0.86), cabin: palette.secondary)
            drawRisingLanterns(in: &context, x: baseX - h * 0.30, spanX: h * 1.5, horizonY: horizonY,
                               height: h, phase: travel, color: palette.accent)
        }
    }

    private func drawPagoda(in context: inout GraphicsContext, x: Double, horizonY: Double, height: Double, palette: SceneryPalette) {
        let floors = 5
        for floor in 0..<floors {
            let ratio = 1 - Double(floor) * 0.14
            let w = height * 0.34 * ratio
            let y = horizonY - height * (0.08 + Double(floor) * 0.16)
            context.fill(Path(CGRect(x: x - w * 0.35, y: y - height * 0.08, width: w * 0.70, height: height * 0.09)),
                         with: .color(palette.secondary.opacity(0.88)))
            let eave = Path { p in
                p.move(to: CGPoint(x: x - w * 0.65, y: y - height * 0.06))
                p.addLine(to: CGPoint(x: x + w * 0.65, y: y - height * 0.06))
                p.addLine(to: CGPoint(x: x + w * 0.42, y: y - height * 0.13))
                p.addLine(to: CGPoint(x: x - w * 0.42, y: y - height * 0.13))
                p.closeSubpath()
            }
            context.fill(eave, with: .color(palette.secondary.opacity(0.95)))
        }
        context.fill(Path(CGRect(x: x - 1, y: horizonY - height, width: 2, height: height * 0.18)),
                     with: .color(palette.secondary))
    }

    private func drawTorii(in context: inout GraphicsContext, x: Double, horizonY: Double, size: Double, accent: Color) {
        context.fill(Path(CGRect(x: x - size * 0.48, y: horizonY - size * 0.88, width: size * 0.96, height: size * 0.11)), with: .color(accent))
        context.fill(Path(CGRect(x: x - size * 0.38, y: horizonY - size * 0.68, width: size * 0.76, height: size * 0.08)), with: .color(accent))
        context.fill(Path(CGRect(x: x - size * 0.28, y: horizonY - size * 0.80, width: size * 0.10, height: size * 0.80)), with: .color(accent))
        context.fill(Path(CGRect(x: x + size * 0.18, y: horizonY - size * 0.80, width: size * 0.10, height: size * 0.80)), with: .color(accent))
    }

    private func drawDomeBuilding(in context: inout GraphicsContext, centerX: Double, horizonY: Double, height: Double, palette: SceneryPalette) {
        context.fill(Path(CGRect(x: centerX - height * 0.56, y: horizonY - height * 0.34, width: height * 1.12, height: height * 0.34)),
                     with: .color(palette.secondary.opacity(0.76)))
        let domeRect = CGRect(x: centerX - height * 0.32, y: horizonY - height * 0.66, width: height * 0.64, height: height * 0.54)
        context.fill(Path(ellipseIn: domeRect), with: .color(palette.primary.opacity(0.86)))
        for side in [-1.0, 1.0] {
            let mx = centerX + side * height * 0.58
            context.fill(Path(CGRect(x: mx - 3, y: horizonY - height * 0.92, width: 6, height: height * 0.92)),
                         with: .color(palette.primary.opacity(0.82)))
            let tip = Path { p in
                p.move(to: CGPoint(x: mx - 4, y: horizonY - height * 0.90))
                p.addLine(to: CGPoint(x: mx, y: horizonY - height * 1.06))
                p.addLine(to: CGPoint(x: mx + 4, y: horizonY - height * 0.90))
                p.closeSubpath()
            }
            context.fill(tip, with: .color(palette.primary.opacity(0.92)))
        }
    }

    private func drawBoat(in context: inout GraphicsContext, x: Double, horizonY: Double, width: Double, color: Color, cabin: Color) {
        let hull = Path { p in
            p.move(to: CGPoint(x: x - width / 2, y: horizonY - 4))
            p.addLine(to: CGPoint(x: x + width / 2, y: horizonY - 4))
            p.addLine(to: CGPoint(x: x + width * 0.36, y: horizonY))
            p.addLine(to: CGPoint(x: x - width * 0.36, y: horizonY))
            p.closeSubpath()
        }
        context.fill(hull, with: .color(color))
        context.fill(Path(roundedRect: CGRect(x: x - width * 0.24, y: horizonY - 8, width: width * 0.48, height: 4.5), cornerRadius: 1.5),
                     with: .color(cabin.opacity(0.88)))
    }

    private func drawBirds(in context: inout GraphicsContext, x: Double, y: Double, color: Color) {
        for index in 0..<3 {
            let bx = x + Double(index) * 14
            let by = y + Double(index % 2) * 5
            let bird = Path { p in
                p.move(to: CGPoint(x: bx - 4, y: by))
                p.addQuadCurve(to: CGPoint(x: bx, y: by - 3), control: CGPoint(x: bx - 2, y: by - 4))
                p.addQuadCurve(to: CGPoint(x: bx + 4, y: by), control: CGPoint(x: bx + 2, y: by - 4))
            }
            context.stroke(bird, with: .color(color), lineWidth: 1.2)
        }
    }

    private func drawRisingLanterns(in context: inout GraphicsContext, x: Double, spanX: Double, horizonY: Double, height: Double, phase: Double, color: Color) {
        for index in 0..<4 {
            let lx = x + spanX * (Double(index) + 0.5) / 4 + sin(phase * .pi * 2 + Double(index)) * 6
            let ly = horizonY - height * (0.24 + fmod(phase * 0.65 + Double(index) * 0.27, 0.72))
            context.fill(Path(ellipseIn: CGRect(x: lx - 3, y: ly - 4, width: 6, height: 8)),
                         with: .color(color.opacity(0.84)))
            context.fill(Path(ellipseIn: CGRect(x: lx - 7, y: ly - 8, width: 14, height: 16)),
                         with: .color(color.opacity(0.18)))
        }
    }

    private func drawDriftingParticles(in context: inout GraphicsContext, count: Int, originX: Double, spanX: Double, horizonY: Double, height: Double, phase: Double, color: Color, radius: Double) {
        for index in 0..<count {
            let seed = Double(index)
            let px = originX + spanX * fmod(seed * 0.23 + phase * 0.32, 1.0)
            let py = horizonY - height * (0.18 + fmod(0.9 - phase * 0.45 + seed * 0.19, 0.78))
            context.fill(Path(ellipseIn: CGRect(x: px - radius, y: py - radius, width: radius * 2, height: radius * 2)),
                         with: .color(color))
        }
    }

    private func drawSparkles(in context: inout GraphicsContext, centerX: Double, horizonY: Double, height: Double, phase: Double, color: Color) {
        for index in 0..<5 {
            let sx = centerX + sin(Double(index) * 1.8) * height * 0.55
            let sy = horizonY - height * (0.35 + Double(index % 3) * 0.22)
            let pulse = 0.35 + 0.65 * abs(sin(phase * .pi * 3 + Double(index) * 1.2))
            let r = 2.0 + pulse * 1.5
            context.fill(Path(ellipseIn: CGRect(x: sx - r, y: sy - r, width: r * 2, height: r * 2)),
                         with: .color(color.opacity(0.75 * pulse)))
        }
    }
}
