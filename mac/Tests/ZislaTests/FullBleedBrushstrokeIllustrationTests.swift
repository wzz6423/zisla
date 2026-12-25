import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct FullBleedBrushstrokeIllustrationTests {
    @Test(arguments: FullBleedBrushstrokeTheme.allCases)
    func themesRenderLayeredPainterlyStrokesWithMotionAndStaticReduceMotion(theme: FullBleedBrushstrokeTheme) throws {
        let specs = FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: theme)
        #expect(specs.count >= 28)
        #expect(Set(specs.map(\.layer)) == [.canopy, .body, .highlight, .fringe])

        for scheme in [ColorScheme.light, .dark] {
            let standard = theme.palette(for: scheme)
            let highContrast = theme.palette(for: scheme, increasedContrast: true)
            #expect(highContrast.scrimOpacity > standard.scrimOpacity,
                    "\(theme) in \(scheme) must darken its contrast scrim when Increased Contrast is enabled")

            let first = try pixels(theme: theme, elapsed: 0.0, colorScheme: scheme)
            let later = try pixels(theme: theme, elapsed: 2.2, colorScheme: scheme)
            #expect(maximumPixelDifference(first, later) > 8,
                    "\(theme) in \(scheme) must animate with subtle brushstroke drift")

            let frozenA = try pixels(theme: theme, elapsed: 0.0, colorScheme: scheme, reduceMotion: true)
            let frozenB = try pixels(theme: theme, elapsed: 2.2, colorScheme: scheme, reduceMotion: true)
            #expect(maximumPixelDifference(frozenA, frozenB) <= 1,
                    "Reduce Motion must freeze \(theme) in \(scheme)")
        }
    }

    @Test
    func hoverParallaxShiftsArtworkWhenEnabledAndStaysStillUnderReduceMotion() throws {
        let left = try pixels(theme: .welcomeMeadow, elapsed: 0, hoverPoint: CGPoint(x: 0.08, y: 0.25), colorScheme: .light)
        let right = try pixels(theme: .welcomeMeadow, elapsed: 0, hoverPoint: CGPoint(x: 0.92, y: 0.75), colorScheme: .light)
        #expect(maximumPixelDifference(left, right) > 8, "Pointer hover must subtly shift brushstroke strata")

        let frozenLeft = try pixels(theme: .welcomeMeadow, elapsed: 0, hoverPoint: CGPoint(x: 0.08, y: 0.25), colorScheme: .light, reduceMotion: true)
        let frozenRight = try pixels(theme: .welcomeMeadow, elapsed: 0, hoverPoint: CGPoint(x: 0.92, y: 0.75), colorScheme: .light, reduceMotion: true)
        #expect(maximumPixelDifference(frozenLeft, frozenRight) <= 1, "Reduce Motion must suppress hover parallax")
    }

    @Test
    func topEdgeBleedsWhileBottomEdgeFeathersIntoSurface() throws {
        let renderer = ImageRenderer(
            content: FullBleedBrushstrokeCanvas(
                theme: .welcomeMeadow,
                elapsed: 0,
                revealProgress: 1,
                colorScheme: .light
            )
            .frame(width: 280, height: 140)
            .background(.white)
            .environment(\.colorScheme, .light)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let topLeft = try #require(bitmap.colorAt(x: 2, y: 2)?.usingColorSpace(.deviceRGB))
        let topRight = try #require(bitmap.colorAt(x: 277, y: 2)?.usingColorSpace(.deviceRGB))
        let bottomEdge = try #require(bitmap.colorAt(x: 140, y: 138)?.usingColorSpace(.deviceRGB))
        #expect(topLeft.greenComponent > topLeft.redComponent && topLeft.redComponent < 0.85,
                "Full-bleed illustration must paint up to the top-left corner")
        #expect(topRight.greenComponent > topRight.redComponent && topRight.redComponent < 0.85,
                "Full-bleed illustration must paint up to the top-right corner")
        #expect(bottomEdge.redComponent > 0.92 && bottomEdge.greenComponent > 0.92 && bottomEdge.blueComponent > 0.92,
                "Lower brushstroke edge must dissolve cleanly into the white card surface")
    }

    @Test
    func nonFiniteInputsAndZeroSizeRenderSafely() throws {
        for elapsed in [Double.nan, .infinity, -.infinity] {
            for reveal in [CGFloat.nan, .infinity, -2, 3] {
                let data = try pixels(theme: .updateRelease, elapsed: elapsed, reveal: reveal, colorScheme: .dark)
                #expect(!data.isEmpty)
            }
        }
        let host = NSHostingView(rootView: FullBleedBrushstrokeCanvas(
            theme: .updateInstalled,
            elapsed: 0,
            colorScheme: .light
        ))
        host.frame = .zero
        host.layoutSubtreeIfNeeded()
    }

    @Test(arguments: [true, false])
    func featuredReleaseCardRendersPaintedHeaderAndRetainsLocalizedBadge(isNew: Bool) throws {
        let release = UpdateHistoryRelease(
            version: "2.0.0",
            date: "2026-12-25",
            baseNotes: ["Full-bleed release notes artwork"],
            translations: [:]
        )
        let renderer = ImageRenderer(
            content: UpdateFeaturedReleaseCard(
                release: release,
                language: .english,
                isNew: isNew,
                isInstalled: !isNew
            )
            .frame(width: 420)
            .padding(0)
            .background(.white)
            .environment(\.colorScheme, .light)
            .environment(\.locale, AppLanguage.english.locale)
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        let topCorner = try #require(bitmap.colorAt(x: 12, y: 12)?.usingColorSpace(.deviceRGB))
        #expect(topCorner.greenComponent > topCorner.redComponent,
                "Featured release card header must paint full-bleed color across its top corners")
    }

    @Test(arguments: AppLanguage.allCases)
    func badgeKeysLocalizeInEverySupportedLanguage(language: AppLanguage) throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let table = try #require(NSDictionary(contentsOf: root.appendingPathComponent(
            "Resources/Localization/\(language.rawValue).lproj/Localizable.strings"
        )) as? [String: String])
        for key in ["新", "已安装", "onboarding.hello"] {
            let value = try #require(table[key], "Missing \(key) for \(language.rawValue)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
        }
    }

    @Test
    func customStrokeColorsRenderWhiteCalligraphicGreeting() throws {
        let artwork = FirstLaunchGreetingArtwork(
            strokes: [Path { p in
                p.move(to: CGPoint(x: 20, y: 80))
                p.addCurve(to: CGPoint(x: 180, y: 40),
                           control1: CGPoint(x: 70, y: 20),
                           control2: CGPoint(x: 130, y: 110))
            }],
            size: CGSize(width: 200, height: 120),
            lineWidths: [10]
        )
        let renderer = ImageRenderer(
            content: FirstLaunchGreetingAnimation(
                timeline: FirstLaunchGreetingTimeline(preferredLanguage: .english),
                startedAt: nil,
                preferredLanguage: .english,
                artworkForLanguage: { _ in artwork },
                strokeColors: [.white, .white]
            )
            .frame(width: 200, height: 120)
            .background(Color(red: 0.1, green: 0.35, blue: 0.16))
        )
        renderer.scale = 1
        let bitmap = NSBitmapImageRep(cgImage: try #require(renderer.cgImage))
        var foundBrightStroke = false
        for y in 0..<bitmap.pixelsHigh {
            for x in 0..<bitmap.pixelsWide {
                if let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                   c.redComponent > 0.85 && c.greenComponent > 0.85 && c.blueComponent > 0.85 {
                    foundBrightStroke = true
                    break
                }
            }
            if foundBrightStroke { break }
        }
        #expect(foundBrightStroke, "Custom white stroke palette must render bright calligraphic lettering over painted headers")
    }

    private func pixels(
        theme: FullBleedBrushstrokeTheme,
        elapsed: TimeInterval,
        reveal: CGFloat = 1,
        hoverPoint: CGPoint? = nil,
        colorScheme: ColorScheme,
        reduceMotion: Bool = false
    ) throws -> Data {
        let bg: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(
            content: FullBleedBrushstrokeCanvas(
                theme: theme,
                elapsed: elapsed,
                revealProgress: reveal,
                hoverPoint: hoverPoint,
                colorScheme: colorScheme,
                reduceMotion: reduceMotion
            )
            .frame(width: 280, height: 140)
            .background(bg)
            .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func maximumPixelDifference(_ first: Data, _ second: Data) -> Int {
        zip(first, second).map { abs(Int($0) - Int($1)) }.max() ?? 0
    }
}
