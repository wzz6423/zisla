import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct FullBleedBrushstrokeIllustrationTests {
    @Test
    func compiledBrushstrokeMetalShaderIsAvailable() {
        #expect(FullBleedBrushstrokeShader.isAvailable,
                "Compiled FullBleedBrushstroke.metallib must be present in ZislaKit bundle")
    }

    @Test(arguments: FullBleedBrushstrokeTheme.allCases)
    func themesRenderDenseOilPastelWithIdleMotionContrastScrimAndStaticReduceMotion(theme: FullBleedBrushstrokeTheme) throws {
        for scheme in [ColorScheme.light, .dark] {
            let first = try pixels(theme: theme, elapsed: 0.0, title: "v2.0.0", colorScheme: scheme)
            let later = try pixels(theme: theme, elapsed: 1.4, title: "v2.0.0", colorScheme: scheme)
            #expect(changedPixelCount(first, later, threshold: 6) > 500,
                    "\(theme) in \(scheme) must continuously wave its oil-pastel meadow when untouched")

            let standard = try pixels(theme: theme, elapsed: 0.0, title: "", colorScheme: scheme, increasedContrast: false)
            let highContrast = try pixels(theme: theme, elapsed: 0.0, title: "", colorScheme: scheme, increasedContrast: true)
            #expect(averageLuma(highContrast) < averageLuma(standard) - 4.0,
                    "\(theme) in \(scheme) must darken its shader canopy scrim when Increased Contrast is enabled")

            let frozenA = try pixels(theme: theme, elapsed: 0.0, title: "v2.0.0", colorScheme: scheme, reduceMotion: true)
            let frozenB = try pixels(theme: theme, elapsed: 1.4, title: "v2.0.0", colorScheme: scheme, reduceMotion: true)
            #expect(maximumPixelDifference(frozenA, frozenB) <= 1,
                    "Reduce Motion must freeze \(theme) in \(scheme)")
        }
    }

    @Test
    func missingShaderLibraryDegradesToReadableFallbackBanner() throws {
        let withoutTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "", colorScheme: .light, shaderLibrary: nil)
        let withTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", colorScheme: .light, shaderLibrary: nil)
        #expect(changedPixelCount(withoutTitle, withTitle, threshold: 40) > 200,
                "Fallback banner must still render readable version lettering if the Metal shader fails to load")
    }

    @Test
    func wakeFieldTracksLocalBrushTrailAndDecaysCleanly() throws {
        var field = FullBleedBrushstrokeInteraction.WakeField()
        for step in 0..<24 {
            let x = 0.20 + Double(step) * 0.025
            field.emit(normalizedPoint: CGPoint(x: x, y: 0.42), velocity: CGVector(dx: 0.9, dy: -0.15), reduceMotion: false)
        }
        #expect(field.impulses.count == FullBleedBrushstrokeInteraction.maxImpulses,
                "Wake trail must stay bounded to the shader impulse budget")
        let uniforms = field.packedUniforms(for: CGSize(width: 400, height: 132))
        #expect(uniforms.count == FullBleedBrushstrokeInteraction.maxImpulses * FullBleedBrushstrokeInteraction.floatsPerImpulse)

        // Advance past recovery duration — every impulse must decay and prune back to zero.
        for _ in 0..<180 {
            field.step(dt: 1.0 / 60.0, reduceMotion: false)
        }
        #expect(field.impulses.isEmpty, "Brush wake impulses must decay cleanly once the cursor leaves")
        #expect(field.packedUniforms(for: CGSize(width: 400, height: 132)) == [0, 0, 0, 0, 0])

        // Reduce Motion must suppress impulse emission and clear active trails immediately.
        field.emit(normalizedPoint: CGPoint(x: 0.5, y: 0.42), velocity: CGVector(dx: 1, dy: 0), reduceMotion: true)
        #expect(field.impulses.isEmpty)
        field.emit(
            normalizedPoint: CGPoint(x: CGFloat.nan, y: CGFloat.infinity),
            velocity: CGVector(dx: CGFloat.nan, dy: 0),
            reduceMotion: false
        )
        #expect(field.impulses.isEmpty)
    }

    @Test
    func centeredVersionLetteringIsCrispAndLocallyDispersesUnderCursor() throws {
        let withoutTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "", colorScheme: .light)
        let withTitle = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", colorScheme: .light)
        #expect(changedPixelCount(withoutTitle, withTitle, threshold: 50) > 1200,
                "Centered cream-white painted version lettering must cover a solid, readable glyph core")

        let resting = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: nil, colorScheme: .light)
        let brushed = try pixels(
            theme: .updateRelease,
            elapsed: 0,
            title: "v2.0.0",
            hoverPoint: CGPoint(x: 0.46, y: 0.42),
            hoverVelocity: CGVector(dx: 0.9, dy: -0.2),
            colorScheme: .light
        )
        #expect(changedPixelCount(resting, brushed, threshold: 16) > 120,
                "Pointer sweep across the version lettering must visibly disperse painted chalk and bristles")

        let frozenA = try pixels(theme: .updateRelease, elapsed: 0, title: "v2.0.0", hoverPoint: nil, colorScheme: .light, reduceMotion: true)
        let frozenB = try pixels(
            theme: .updateRelease,
            elapsed: 0,
            title: "v2.0.0",
            hoverPoint: CGPoint(x: 0.46, y: 0.42),
            hoverVelocity: CGVector(dx: 0.9, dy: -0.2),
            colorScheme: .light,
            reduceMotion: true
        )
        #expect(maximumPixelDifference(frozenA, frozenB) <= 1, "Reduce Motion must suppress interactive brush parting")
    }

    @Test
    func topEdgeBleedsSolidlyWhileBottomEdgeFeathersIntoSurface() throws {
        let renderer = ImageRenderer(
            content: FullBleedBrushstrokeCanvas(
                theme: .updateRelease,
                elapsed: 0,
                title: "v2.0.0",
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
        let topCenter = try #require(bitmap.colorAt(x: 140, y: 6)?.usingColorSpace(.deviceRGB))
        let topRight = try #require(bitmap.colorAt(x: 277, y: 2)?.usingColorSpace(.deviceRGB))
        let bottomEdge = try #require(bitmap.colorAt(x: 260, y: 138)?.usingColorSpace(.deviceRGB))
        #expect(topLeft.greenComponent > topLeft.redComponent && topLeft.redComponent < 0.75,
                "Full-bleed oil-pastel meadow must paint solidly up to the top-left corner")
        #expect(topCenter.greenComponent > topCenter.redComponent && topCenter.redComponent < 0.50,
                "Upper-center canopy must stay rich dark emerald behind the version text")
        #expect(topRight.greenComponent > topRight.redComponent && topRight.redComponent < 0.75,
                "Full-bleed oil-pastel meadow must paint solidly up to the top-right corner")
        #expect(bottomEdge.redComponent > 0.92 && bottomEdge.greenComponent > 0.92 && bottomEdge.blueComponent > 0.92,
                "Lower brushstroke edge must feather cleanly into the white card surface")

        // Verify the lower feathered contour stays level across left, center, and right without a protruding center spike.
        func averagePaintedBottomY(xRange: ClosedRange<Int>) -> Double {
            var sum = 0.0
            var count = 0.0
            for x in xRange {
                var lastPainted = 0
                for y in 0..<140 {
                    if let c = bitmap.colorAt(x: x, y: y)?.usingColorSpace(.deviceRGB),
                       c.redComponent < 0.94 || c.greenComponent < 0.94 || c.blueComponent < 0.94 {
                        lastPainted = y
                    }
                }
                sum += Double(lastPainted)
                count += 1
            }
            return sum / max(count, 1)
        }
        let leftBottom = averagePaintedBottomY(xRange: 25...65)
        let centerBottom = averagePaintedBottomY(xRange: 118...162)
        let rightBottom = averagePaintedBottomY(xRange: 215...255)
        let sidesAvg = (leftBottom + rightBottom) * 0.5
        #expect(abs(centerBottom - sidesAvg) < 10.0,
                "Lower feathered edge must stay level across the card (left=\(leftBottom), center=\(centerBottom), right=\(rightBottom))")
    }

    @Test
    func revealProgressEasesMonotonicallyAndLocksToFullUnderReduceMotion() {
        #expect(FullBleedBrushstrokeHeader.revealProgress(elapsed: 0, revealsOnAppear: false, reduceMotion: false) == 1)
        #expect(FullBleedBrushstrokeHeader.revealProgress(elapsed: 0, revealsOnAppear: true, reduceMotion: true) == 1)
        let start = FullBleedBrushstrokeHeader.revealProgress(elapsed: 0, revealsOnAppear: true, reduceMotion: false)
        let mid = FullBleedBrushstrokeHeader.revealProgress(elapsed: 0.36, revealsOnAppear: true, reduceMotion: false)
        let end = FullBleedBrushstrokeHeader.revealProgress(elapsed: 1.0, revealsOnAppear: true, reduceMotion: false)
        #expect(start == 0 && mid > 0.7 && mid < 1 && end == 1)
        #expect(FullBleedBrushstrokeHeader.revealProgress(elapsed: .nan, revealsOnAppear: true, reduceMotion: false) == 0)
    }

    @Test
    func nonFiniteInputsAndZeroSizeRenderSafely() throws {
        for elapsed in [Double.nan, .infinity, -.infinity] {
            for reveal in [CGFloat.nan, .infinity, -2, 3] {
                let data = try pixels(theme: .updateRelease, elapsed: elapsed, title: "v0.0.0-debug", reveal: reveal, colorScheme: .dark)
                #expect(!data.isEmpty)
            }
        }
        let host = NSHostingView(rootView: FullBleedBrushstrokeCanvas(
            theme: .updateInstalled,
            elapsed: 0,
            title: "v2.0.0",
            colorScheme: .light
        ))
        host.frame = .zero
        host.layoutSubtreeIfNeeded()
    }

    @Test(arguments: [true, false])
    func featuredReleaseCardRendersPaintedHeaderWithoutStatusPill(isNew: Bool) throws {
        let release = UpdateHistoryRelease(
            version: "2.0.0",
            date: "",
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
        // Verify no green status pill sits centered directly below the 132pt painted header.
        let belowHeaderCenter = try #require(bitmap.colorAt(x: 210, y: 138)?.usingColorSpace(.deviceRGB))
        #expect(belowHeaderCenter.redComponent > 0.88 && belowHeaderCenter.greenComponent > 0.88 && belowHeaderCenter.blueComponent > 0.88,
                "Featured release card must not render a green status badge pill below the header")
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
        reduceMotion: Bool = false,
        increasedContrast: Bool = false,
        shaderLibrary: ShaderLibrary? = FullBleedBrushstrokeShader.library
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
                reduceMotion: reduceMotion,
                increasedContrast: increasedContrast,
                shaderLibrary: shaderLibrary
            )
            .frame(width: 280, height: 140)
            .background(bg)
            .environment(\.colorScheme, colorScheme)
        )
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(image.dataProvider?.data) as Data
    }

    private func averageLuma(_ data: Data) -> Double {
        let count = data.count / 4
        guard count > 0 else { return 0 }
        var total = 0.0
        for idx in 0..<count {
            let offset = idx * 4
            total += 0.2126 * Double(data[offset]) + 0.7152 * Double(data[offset + 1]) + 0.0722 * Double(data[offset + 2])
        }
        return total / Double(count)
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
