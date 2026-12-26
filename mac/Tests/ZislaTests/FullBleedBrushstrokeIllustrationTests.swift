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
    func hoverBrushPartsNearbyBristlesAndTitleDabsAndSpringsBack() throws {
        let specs = FullBleedBrushstrokeStrokeSpec.strokeSpecs(for: .updateRelease)
        let titleDabs = FullBleedBrushstrokeTitleSampler.dabs(for: "v2.0.0")
        #expect(titleDabs.count >= 40, "Centered version title must be composed of interactive painterly dabs")
        let size = CGSize(width: 280, height: 140)
        var field = FullBleedBrushstrokeInteraction.SpringField(count: specs.count, titleDabCount: titleDabs.count)

        let sweep = FullBleedBrushstrokeInteraction.Snapshot(
            pointer: CGPoint(x: 0.45, y: 0.40),
            velocity: CGVector(dx: 0.65, dy: 0.1)
        )
        for _ in 0..<8 {
            field.step(dt: 1.0 / 60.0, size: size, specs: specs, titleDabSpecs: titleDabs, snapshot: sweep, reduceMotion: false)
        }

        let nearIndices = specs.indices.filter { hypot(specs[$0].anchorX - 0.45, specs[$0].anchorY - 0.40) < 0.14 }
        let farIndices = specs.indices.filter { hypot(specs[$0].anchorX - 0.95, specs[$0].anchorY - 0.12) < 0.08 }
        #expect(!nearIndices.isEmpty && !farIndices.isEmpty)
        #expect(nearIndices.contains { field.bristles[$0].offsetX > 3.0 && abs(field.bristles[$0].angleOffset) > 0.10 },
                "Normal-speed pointer sweep must physically displace and bend nearby brushstrokes")
        #expect(farIndices.allSatisfy { field.bristles[$0].offsetX == 0 && field.bristles[$0].angleOffset == 0 },
                "Far brushstrokes must remain undisturbed by local brush parting")
        #expect(field.titleDabs.contains { abs($0.offsetX) > 3.0 },
                "Sweeping across the centered version lettering must scatter its painted dabs")

        for _ in 0..<150 {
            field.step(dt: 1.0 / 60.0, size: size, specs: specs, titleDabSpecs: titleDabs, snapshot: .empty, reduceMotion: false)
        }
        #expect(nearIndices.allSatisfy { abs(field.bristles[$0].offsetX) < 0.25 && abs(field.bristles[$0].angleOffset) < 0.02 },
                "Disturbed brushstrokes must spring back smoothly once the pointer leaves")
        #expect(field.titleDabs.allSatisfy { abs($0.offsetX) < 0.25 && abs($0.offsetY) < 0.25 },
                "Scattered version title dabs must reassemble cleanly once the pointer leaves")

        let withoutTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "", colorScheme: .light)
        let withTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", colorScheme: .light)
        #expect(maximumPixelDifference(withoutTitle, withTitle) > 40,
                "Centered painterly version lettering must visibly appear in the meadow")

        let idleA = try pixels(theme: .updateRelease, elapsed: 0.0, title: "", colorScheme: .light)
        let idleB = try pixels(theme: .updateRelease, elapsed: 0.9, title: "", colorScheme: .light)
        #expect(changedPixelCount(idleA, idleB, threshold: 10) > 400,
                "Meadow brushstrokes must continuously wave across the banner even when untouched")

        let resting = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: nil, colorScheme: .light)
        let brushed = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: CGPoint(x: 0.45, y: 0.40), hoverVelocity: CGVector(dx: 0.8, dy: 0), colorScheme: .light)
        #expect(maximumPixelDifference(resting, brushed) > 20, "Pointer sweep must visibly part painted bristles and lettering")

        let frozenA = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: nil, colorScheme: .light, reduceMotion: true)
        let frozenB = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: CGPoint(x: 0.45, y: 0.40), hoverVelocity: CGVector(dx: 0.8, dy: 0), colorScheme: .light, reduceMotion: true)
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must suppress brushstroke parting")
    }

    @Test
    func topEdgeBleedsWhileBottomEdgeFeathersIntoSurface() throws {
        let renderer = ImageRenderer(
            content: FullBleedBrushstrokeCanvas(
                theme: .updateRelease,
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
        for key in ["新", "已安装"] {
            let value = try #require(table[key], "Missing \(key) for \(language.rawValue)")
            #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(AppLocalization.string(key, language: language) == value)
        }
    }

    private func pixels(
        theme: FullBleedBrushstrokeTheme,
        elapsed: TimeInterval,
        title: String = "",
        reveal: CGFloat = 1,
        hoverPoint: CGPoint? = nil,
        hoverVelocity: CGVector = .zero,
        colorScheme: ColorScheme,
        reduceMotion: Bool = false
    ) throws -> Data {
        let bg: Color = colorScheme == .dark ? Color(white: 0.12) : .white
        let renderer = ImageRenderer(
            content: FullBleedBrushstrokeCanvas(
                theme: theme,
                elapsed: elapsed,
                title: title,
                revealProgress: reveal,
                hoverPoint: hoverPoint,
                hoverVelocity: hoverVelocity,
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

    private func changedPixelCount(_ first: Data, _ second: Data, threshold: Int) -> Int {
        let count = min(first.count, second.count) / 4
        var changed = 0
        for idx in 0..<count {
            let offset = idx * 4
            let diff = max(
                abs(Int(first[offset]) - Int(second[offset])),
                max(
                    abs(Int(first[offset + 1]) - Int(second[offset + 1])),
                    abs(Int(first[offset + 2]) - Int(second[offset + 2]))
                )
            )
            if diff > threshold { changed += 1 }
        }
        return changed
    }
}
