import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct LanguageSwitchAnimationTests {
    @Test
    func everySupportedLanguageMapsToAUniqueLandmark() {
        let landmarks = AppLanguage.allCases.map(LanguageSwitchLandmark.init(language:))
        #expect(AppLanguage.allCases.count == 17)
        #expect(Set(landmarks).count == AppLanguage.allCases.count)
    }

    @Test
    func timelineStaysBoundedAndExitsCleanlyAtEnd() {
        let duration = LanguageSwitchSceneryTimeline.totalDuration
        for elapsed in [-Double.greatestFiniteMagnitude, -1, duration, duration + 5, 100, .nan, .infinity, -.infinity] {
            let frame = LanguageSwitchSceneryTimeline.frame(at: elapsed)
            #expect(frame.opacity == 0, "Out-of-range elapsed \(elapsed) must hide scenery")
            #expect((0...1).contains(frame.backdropProgress))
            #expect((0...1).contains(frame.landmarkProgress))
            #expect((0...1).contains(frame.motionPhase))
        }

        let start = LanguageSwitchSceneryTimeline.frame(at: 0)
        #expect(start.opacity == 0)
        #expect(start.backdropProgress == 0)
        #expect(start.landmarkProgress == 0)

        let early = LanguageSwitchSceneryTimeline.frame(at: 0.08)
        #expect(early.backdropProgress > 0)
        #expect(early.landmarkProgress == 0, "Landmark must rise slightly after the backdrop")

        let hero = LanguageSwitchSceneryTimeline.frame(at: LanguageSwitchSceneryTimeline.heroElapsed)
        #expect(hero.opacity == 1)
        #expect(hero.backdropProgress == 1)
        #expect(hero.landmarkProgress == 1)

        let reduced = LanguageSwitchSceneryTimeline.frame(at: 0.05, reduceMotion: true)
        #expect(reduced.opacity == 1)
        #expect(reduced.backdropProgress == 1)
        #expect(reduced.landmarkProgress == 1)
    }

    @Test(arguments: AppLanguage.allCases)
    func everyLanguageAnimatesVisiblyInLightAndDarkModes(language: AppLanguage) throws {
        for scheme in [ColorScheme.light, .dark] {
            let early = try pixels(language: language, elapsed: 0.25, colorScheme: scheme)
            let mid = try pixels(language: language, elapsed: 1.5, colorScheme: scheme)
            #expect(maximumPixelDifference(early, mid) > 8,
                    "\(language.rawValue) in \(scheme) must animate visibly between 0.25s and 1.5s")
        }
    }

    @Test(arguments: AppLanguage.allCases)
    func reduceMotionFreezesLandmarkPixels(language: AppLanguage) throws {
        let first = try pixels(language: language, elapsed: 0.25, colorScheme: .light, reduceMotion: true)
        let second = try pixels(language: language, elapsed: 2.2, colorScheme: .light, reduceMotion: true)
        #expect(maximumPixelDifference(first, second) <= 1,
                "Reduce Motion must freeze \(language.rawValue) scenery")
    }

    @Test
    func distinctLanguagesProduceDistinctScenicArtwork() throws {
        let samples: [AppLanguage] = [.english, .japanese, .turkish, .simplifiedChinese, .arabic]
        var rendered: [(AppLanguage, Data)] = []
        for language in samples {
            rendered.append((language, try pixels(language: language, elapsed: 1.45, colorScheme: .light)))
        }
        for i in rendered.indices {
            for j in (i + 1)..<rendered.count {
                let diff = maximumPixelDifference(rendered[i].1, rendered[j].1)
                #expect(diff > 8, "\(rendered[i].0.rawValue) and \(rendered[j].0.rawValue) must differ visually")
            }
        }
    }

    @Test
    func arabicSceneryMirrorsHorizontallyForRTL() throws {
        let ltr = try pixels(language: .arabic, elapsed: 1.45, colorScheme: .light, layoutDirection: .leftToRight)
        let rtl = try pixels(language: .arabic, elapsed: 1.45, colorScheme: .light, layoutDirection: .rightToLeft)
        #expect(maximumPixelDifference(ltr, rtl) > 8, "RTL Arabic scenery must mirror horizontally relative to LTR")
    }

    @Test
    func rtlSceneryMaskRevealsPhysicalLeftLandmarkAndHidesRightLabelEdge() throws {
        let solid = NSImage(size: CGSize(width: 400, height: 100))
        solid.lockFocus()
        NSColor.systemBlue.setFill()
        NSRect(x: 0, y: 0, width: 400, height: 100).fill()
        solid.unlockFocus()

        let renderer = ImageRenderer(
            content: LanguageSwitchSceneryArtwork(
                language: .arabic,
                elapsed: LanguageSwitchSceneryTimeline.heroElapsed,
                colorScheme: .light,
                layoutDirection: .rightToLeft,
                artworkImage: solid
            )
            .frame(width: 420, height: 110)
            .background(.white)
            .environment(\.colorScheme, .light)
            .environment(\.layoutDirection, .rightToLeft)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))

        var leftNonWhitePixels = 0
        for y in 50..<100 {
            for x in 4..<48 {
                let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if c.redComponent < 0.90 || c.greenComponent < 0.90 || c.blueComponent < 0.90 {
                    leftNonWhitePixels += 1
                }
            }
        }
        #expect(leftNonWhitePixels > 500,
                "RTL mask must not double-flip and clip the landmark on the physical left edge (found \(leftNonWhitePixels) non-white pixels)")

        var rightNonWhitePixels = 0
        for y in 50..<100 {
            for x in 372..<416 {
                let c = try #require(bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB))
                if c.redComponent < 0.95 || c.greenComponent < 0.95 || c.blueComponent < 0.95 {
                    rightNonWhitePixels += 1
                }
            }
        }
        #expect(rightNonWhitePixels == 0,
                "RTL mask must keep the physical right label edge clean white (found \(rightNonWhitePixels) non-white pixels)")
    }

    @Test(arguments: AppLanguage.allCases)
    func bundledIllustratedLandmarksLoadAnimateFreezeAndMirror(language: AppLanguage) throws {
        let variants = LanguageSwitchLandmarkCatalog.variants(for: language)
        #expect(variants.count >= 6,
                "Expected a multi-landmark rotation catalog (>= 6 artworks) for \(language.rawValue), got \(variants.count)")
        for variant in variants {
            let decoded = try #require(NSImage(contentsOf: variant.url),
                                       "Failed to decode bundled landmark artwork \(language.rawValue)/\(variant.id)")
            #expect(decoded.size.width > 100 && decoded.size.height > 100,
                    "Unexpectedly small landmark artwork \(language.rawValue)/\(variant.id): \(decoded.size)")
        }

        let first = try #require(variants.first)
        let image = try #require(NSImage(contentsOf: first.url))

        let fallback = try pixels(language: language, elapsed: 1.45, colorScheme: .light, artworkImage: nil)
        let illustrated = try pixels(language: language, elapsed: 1.45, colorScheme: .light, artworkImage: image)
        #expect(maximumPixelDifference(fallback, illustrated) > 20,
                "Illustrated artwork for \(language.rawValue) must replace procedural silhouette")

        for scheme in [ColorScheme.light, .dark] {
            let rising = try pixels(language: language, elapsed: 0.25, colorScheme: scheme, artworkImage: image)
            let settled = try pixels(language: language, elapsed: 1.5, colorScheme: scheme, artworkImage: image)
            let drifting = try pixels(language: language, elapsed: 2.2, colorScheme: scheme, artworkImage: image)
            #expect(maximumPixelDifference(rising, settled) > 12,
                    "\(language.rawValue) illustrated scenery must rise visibly in \(scheme)")
            #expect(maximumPixelDifference(settled, drifting) > 6,
                    "\(language.rawValue) illustrated scenery must keep subtle ambient motion alive in \(scheme)")
        }

        let frozenA = try pixels(language: language, elapsed: 0.25, colorScheme: .light, reduceMotion: true, artworkImage: image)
        let frozenB = try pixels(language: language, elapsed: 2.2, colorScheme: .light, reduceMotion: true, artworkImage: image)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1,
                "Reduce Motion must freeze illustrated \(language.rawValue) scenery")

        let ltr = try pixels(language: language, elapsed: 1.45, colorScheme: .light, layoutDirection: .leftToRight, artworkImage: image)
        let rtl = try pixels(language: language, elapsed: 1.45, colorScheme: .light, layoutDirection: .rightToLeft, artworkImage: image)
        #expect(maximumPixelDifference(ltr, rtl) > 12,
                "Illustrated \(language.rawValue) scenery must mirror horizontally in RTL")
    }

    @Test
    func distinctArtworkImagesForTheSameLanguageRenderDistinctPixels() throws {
        let variants = LanguageSwitchLandmarkCatalog.variants(for: .japanese)
        #expect(variants.count >= 2)
        let firstImage = try #require(NSImage(contentsOf: variants[0].url))
        let secondImage = try #require(NSImage(contentsOf: variants[1].url))

        let first = try pixels(language: .japanese, elapsed: 1.45, colorScheme: .light, artworkImage: firstImage)
        let second = try pixels(language: .japanese, elapsed: 1.45, colorScheme: .light, artworkImage: secondImage)
        #expect(maximumPixelDifference(first, second) > 25,
                "Switching between multiple landmark variants for the same locale must visibly swap the rendered artwork")
    }

    @Test
    func catalogDiscoversMultipleSortedVariantsAndIgnoresNonImages() throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("zisla-landmarks-\(UUID().uuidString)", isDirectory: true)
        let emptyRoot = tempRoot.appendingPathComponent("empty", isDirectory: true)
        let populatedRoot = tempRoot.appendingPathComponent("populated", isDirectory: true)
        let jaDir = populatedRoot.appendingPathComponent("LanguageLandmarks/ja", isDirectory: true)
        try fm.createDirectory(at: emptyRoot, withIntermediateDirectories: true)
        try fm.createDirectory(at: jaDir, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: tempRoot) }

        for name in ["tokyo-tower.png", "fushimi-inari.png", "mount-fuji.JPG", "notes.txt", ".hidden.png"] {
            try Data([0x01]).write(to: jaDir.appendingPathComponent(name))
        }

        let discovered = LanguageSwitchLandmarkCatalog.variants(
            for: .japanese,
            searchRoots: [emptyRoot, populatedRoot],
            fileManager: fm
        )
        #expect(discovered.map(\.id) == ["fushimi-inari", "mount-fuji", "tokyo-tower"])

        let missing = LanguageSwitchLandmarkCatalog.variants(
            for: .german,
            searchRoots: [emptyRoot, populatedRoot],
            fileManager: fm
        )
        #expect(missing.isEmpty)
    }

    @Test
    func rotationAvoidsBackToBackRepeatsAcrossMultipleLandmarks() {
        var rotation = LanguageSwitchLandmarkRotation()
        #expect(rotation.nextVariant(for: .japanese, from: []) == nil)

        let single = [LanguageSwitchArtworkVariant(id: "only", url: URL(fileURLWithPath: "/tmp/only.png"))]
        #expect(rotation.nextVariant(for: .korean, from: single)?.id == "only")
        #expect(rotation.nextVariant(for: .korean, from: single)?.id == "only")

        let variants = [
            LanguageSwitchArtworkVariant(id: "temple-of-heaven", url: URL(fileURLWithPath: "/tmp/a.png")),
            LanguageSwitchArtworkVariant(id: "great-wall", url: URL(fileURLWithPath: "/tmp/b.png")),
            LanguageSwitchArtworkVariant(id: "west-lake", url: URL(fileURLWithPath: "/tmp/c.png")),
        ]
        var picks: [String] = []
        let scriptedIndices = [0, 0, -3, 99, 1, 0, 1, 0]
        for scripted in scriptedIndices {
            let picked = rotation.nextVariant(for: .simplifiedChinese, from: variants) { _ in scripted }
            if let id = picked?.id {
                if let previous = picks.last {
                    #expect(id != previous, "Consecutive switches to the same locale must not repeat the same landmark")
                }
                picks.append(id)
            }
        }
        #expect(Set(picks) == Set(variants.map(\.id)))
    }

    @Test
    func zeroSizeArtworkImageRendersSafelyWithoutCrashing() throws {
        let rendered = try pixels(language: .english, elapsed: 1.45, colorScheme: .light, artworkImage: NSImage(size: .zero))
        #expect(!rendered.isEmpty)
    }

    @Test
    func gravityFocusTransitionMatchesSubtleBlurAndMirrorsForRTL() {
        #expect(LanguageSwitchGravityFocus.state(intensity: 0) == .identity)
        #expect(LanguageSwitchGravityFocus.state(intensity: -1) == .identity)
        #expect(LanguageSwitchGravityFocus.state(intensity: .nan) == .identity)
        #expect(LanguageSwitchGravityFocus.state(intensity: 1, reduceMotion: true) == .identity)

        let ltr = LanguageSwitchGravityFocus.state(intensity: 1, layoutDirection: .leftToRight)
        let rtl = LanguageSwitchGravityFocus.state(intensity: 1, layoutDirection: .rightToLeft)
        #expect(ltr.blurRadius > 0 && ltr.blurRadius <= 1.2)
        #expect(ltr.opacity < 1 && ltr.opacity > 0.7)
        #expect(ltr.scale < 1 && ltr.scale > 0.99)
        #expect(ltr.offsetX > 0 && rtl.offsetX == -ltr.offsetX)
        #expect(ltr.offsetY > 0 && rtl.offsetY == ltr.offsetY)

        let clamped = LanguageSwitchGravityFocus.state(intensity: 5)
        #expect(clamped == ltr)
    }

    @Test
    func perforatedStampGeometryCarvesEdgeNotchesAndFreezesUnderReduceMotion() {
        #expect(LanguageSwitchStampGeometry.perforatedStampPath(in: CGRect(x: 0, y: 0, width: 10, height: 10)).isEmpty)
        #expect(LanguageSwitchStampGeometry.perforatedStampPath(in: CGRect(x: CGFloat.nan, y: 0, width: 120, height: 80)).isEmpty)

        let rect = CGRect(x: 0, y: 0, width: 120, height: 80)
        let stampPath = LanguageSwitchStampGeometry.perforatedStampPath(in: rect)
        #expect(!stampPath.isEmpty)
        // Edge notch centers lie slightly outside the edge and carve transparent semicircles inside the rect.
        #expect(!stampPath.contains(CGPoint(x: 2.6, y: 0.2), using: .evenOdd),
                "Perforated stamp must carve transparent notches along its border")
        #expect(stampPath.contains(CGPoint(x: rect.midX, y: rect.midY), using: .evenOdd))

        let entryTilt = LanguageSwitchStampGeometry.stampTiltRadians(at: 0)
        let settledTilt = LanguageSwitchStampGeometry.stampTiltRadians(at: 1.5)
        #expect(abs(entryTilt - LanguageSwitchStampGeometry.entryTiltRadians) < 0.001)
        #expect(abs(settledTilt - LanguageSwitchStampGeometry.restingTiltRadians) < 0.002)
        #expect(LanguageSwitchStampGeometry.stampTiltRadians(at: 0, reduceMotion: true)
            == LanguageSwitchStampGeometry.restingTiltRadians)

        #expect(LanguageSwitchStampGeometry.sheenProgress(at: 0.1) == 0)
        #expect(LanguageSwitchStampGeometry.sheenProgress(at: 1.4) > 0.4 && LanguageSwitchStampGeometry.sheenProgress(at: 1.4) < 0.6)
        #expect(LanguageSwitchStampGeometry.sheenProgress(at: 2.8) == 1)
        #expect(LanguageSwitchStampGeometry.sheenProgress(at: 0.1, reduceMotion: true) == 0.5)
        #expect(LanguageSwitchStampGeometry.sheenProgress(at: 2.8, reduceMotion: true) == 0.5)
    }

    @Test
    func catalogResolvesPackagedAppResourceLayoutWithoutBundleModule() throws {
        let roots = LanguageSwitchLandmarkCatalog.defaultSearchRoots()
        #expect(!roots.isEmpty)
        let sourceFile = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/Zisla/LanguageSwitchAnimation.swift")
        let source = try String(contentsOf: sourceFile, encoding: .utf8)
        let codeLines = source
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
        #expect(!codeLines.contains("Bundle.module"),
                "LanguageSwitchAnimation must never access Bundle.module because hand-built .app bundles trap on it")
    }

    @Test
    func transitArtworkRendersAnimatesFreezesAndMirrorsAcrossCard() throws {
        let transit = try #require(IslandSceneryAssetCatalog.resolveTransit(for: .simplifiedChinese, seed: "test-transit"))
        let base = try pixels(language: .simplifiedChinese, elapsed: 1.2, colorScheme: .dark, artworkImage: nil, transitArtwork: nil)
        let withTransit = try pixels(language: .simplifiedChinese, elapsed: 1.2, colorScheme: .dark, artworkImage: nil, transitArtwork: transit)
        #expect(maximumPixelDifference(base, withTransit) > 20, "Transit artwork must render visibly during language switch")

        let early = try pixels(language: .simplifiedChinese, elapsed: 0.45, colorScheme: .dark, artworkImage: nil, transitArtwork: transit)
        let late = try pixels(language: .simplifiedChinese, elapsed: 2.4, colorScheme: .dark, artworkImage: nil, transitArtwork: transit)
        #expect(maximumPixelDifference(early, late) > 20, "Transit vehicle must glide horizontally across the switch card")

        let frozenA = try pixels(language: .simplifiedChinese, elapsed: 0.45, colorScheme: .dark, reduceMotion: true, artworkImage: nil, transitArtwork: transit)
        let frozenB = try pixels(language: .simplifiedChinese, elapsed: 2.4, colorScheme: .dark, reduceMotion: true, artworkImage: nil, transitArtwork: transit)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must freeze the transit vehicle")

        let ltr = try pixels(language: .simplifiedChinese, elapsed: 1.1, colorScheme: .dark, layoutDirection: .leftToRight, artworkImage: nil, transitArtwork: transit)
        let rtl = try pixels(language: .simplifiedChinese, elapsed: 1.1, colorScheme: .dark, layoutDirection: .rightToLeft, artworkImage: nil, transitArtwork: transit)
        #expect(maximumPixelDifference(ltr, rtl) > 20, "RTL language switch must mirror the transit vehicle")
    }

    @Test
    func transitFittedSizeAndPerKindMotionMatchVehiclePhysics() {
        let card = CGSize(width: 420, height: 110)

        let trainSize = LanguageSwitchTransitMotion.fittedSize(
            imageSize: CGSize(width: 640, height: 87),
            in: card,
            kind: .rail
        )
        #expect(trainSize.width <= 150, "Wide bullet train must be width-capped on compact cards")
        #expect(trainSize.height > 15, "Bullet train height must remain visible after width capping")

        let balloonSize = LanguageSwitchTransitMotion.fittedSize(
            imageSize: CGSize(width: 303, height: 480),
            in: card,
            kind: .balloon
        )
        #expect(balloonSize.height >= 45, "Tall hot-air balloon must scale tall enough to read clearly")
        #expect(balloonSize.width <= 52, "Hot-air balloon width must stay bounded")

        #expect(LanguageSwitchTransitMotion.fittedSize(imageSize: .zero, in: card, kind: .road) == .zero)
        #expect(LanguageSwitchTransitMotion.fittedSize(imageSize: CGSize(width: CGFloat.nan, height: 100), in: card, kind: .sea) == .zero)

        let railEarly = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.4, kind: .rail, drawSize: trainSize)
        let railMid = LanguageSwitchTransitMotion.sample(in: card, elapsed: 1.6, kind: .rail, drawSize: trainSize)
        #expect(railEarly.center.y == railMid.center.y, "Rail vehicle must glide along a level track")
        #expect(railEarly.rotationRadians == 0 && railMid.rotationRadians == 0)
        #expect(abs((railEarly.center.y + trainSize.height / 2) - card.height) <= 1.5,
                "High-speed train must sit flush on the bottom ground edge")
        let railFrozen = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.4, kind: .rail, drawSize: trainSize, reduceMotion: true)
        #expect(abs((railFrozen.center.y + trainSize.height / 2) - card.height) <= 1.5,
                "Reduce Motion rail vehicle must remain grounded")

        let roadSize = LanguageSwitchTransitMotion.fittedSize(imageSize: CGSize(width: 300, height: 180), in: card, kind: .road)
        let roadMid = LanguageSwitchTransitMotion.sample(in: card, elapsed: 1.2, kind: .road, drawSize: roadSize)
        let roadFrozen = LanguageSwitchTransitMotion.sample(in: card, elapsed: 1.2, kind: .road, drawSize: roadSize, reduceMotion: true)
        #expect(abs((roadMid.center.y + roadSize.height / 2) - card.height) <= 1.5, "Road vehicle must stay grounded")
        #expect(abs((roadFrozen.center.y + roadSize.height / 2) - card.height) <= 1.5)

        let planeEarly = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.25, kind: .airplane)
        let planeMid = LanguageSwitchTransitMotion.sample(in: card, elapsed: 1.6, kind: .airplane)
        let planeLate = LanguageSwitchTransitMotion.sample(in: card, elapsed: 2.95, kind: .airplane)
        #expect(planeMid.center.y < planeEarly.center.y, "Airplane must arc higher at midpoint than on entry")
        #expect(planeMid.center.y < card.height * 0.5, "Airplane must remain airborne")
        #expect(planeEarly.rotationRadians < 0, "Airplane must pitch nose-up on climb")
        #expect(planeLate.rotationRadians > 0, "Airplane must pitch nose-down on descent")

        let seaSize = LanguageSwitchTransitMotion.fittedSize(imageSize: CGSize(width: 400, height: 200), in: card, kind: .sea)
        let seaA = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.5, kind: .sea, drawSize: seaSize)
        let seaB = LanguageSwitchTransitMotion.sample(in: card, elapsed: 1.1, kind: .sea, drawSize: seaSize)
        let seaFrozen = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.5, kind: .sea, drawSize: seaSize, reduceMotion: true)
        #expect(abs(seaA.rotationRadians) <= 0.06 && seaA.center.y != seaB.center.y, "Sea vessel must swell gently")
        #expect(abs((seaFrozen.center.y + seaSize.height / 2) - card.height) <= 1.5, "Sea vessel must sit at the bottom waterline")

        let balloonSample = LanguageSwitchTransitMotion.sample(in: card, elapsed: 0.8, kind: .balloon, drawSize: balloonSize)
        #expect(abs(balloonSample.rotationRadians) <= 0.06, "Hot-air balloon must remain upright")
        #expect(balloonSample.center.y < card.height * 0.5, "Hot-air balloon must remain airborne")
    }

    private func pixels(
        language: AppLanguage,
        elapsed: TimeInterval,
        colorScheme: ColorScheme,
        layoutDirection: LayoutDirection = .leftToRight,
        reduceMotion: Bool = false,
        artworkImage: NSImage? = nil,
        transitArtwork: IslandSceneryTransitArtwork? = nil
    ) throws -> Data {
        let background: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(
            content: LanguageSwitchSceneryArtwork(
                language: language,
                elapsed: elapsed,
                colorScheme: colorScheme,
                layoutDirection: layoutDirection,
                reduceMotion: reduceMotion,
                artworkImage: artworkImage,
                transitArtwork: transitArtwork
            )
            .frame(width: 420, height: 110)
            .background(background)
            .environment(\.colorScheme, colorScheme)
            .environment(\.layoutDirection, layoutDirection)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
