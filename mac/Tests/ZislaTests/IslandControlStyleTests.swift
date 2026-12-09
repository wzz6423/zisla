import AppKit
import SwiftUI
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct IslandControlStyleTests {
    @Test
    func flatSurfaceMatchesTheExistingFillEvenWhenPressedOrDisabled() throws {
        let reference = try render(Capsule().fill(.white.opacity(0.16)))
        for pressed in [false, true] {
            for enabled in [false, true] {
                let flat = try surface(.flat, pressed: pressed, enabled: enabled)
                #expect(flat.pixelsWide == reference.pixelsWide && flat.pixelsHigh == reference.pixelsHigh)
                for point in [(0, 0), (40, 4), (40, 15), (40, 26)] {
                    #expect(abs(try brightness(flat, point) - brightness(reference, point)) < 0.005,
                            "Flat controls must preserve the previous fill and silhouette")
                }
            }
        }
        #expect(EnvironmentValues().islandControlStyle == .flat,
                "Controls outside the island must retain their existing appearance")
    }

    @Test
    func skeuomorphicHighlightStaysSubtleAndPressingReversesTheDepth() throws {
        let flat = try surface(.flat)
        let raised = try surface(.skeuomorphic)
        let pressed = try surface(.skeuomorphic, pressed: true)
        let upper = try brightness(raised, (40, 4))
        let lower = try brightness(raised, (40, 26))
        #expect(upper > lower + 0.01)
        #expect(upper < 0.25 && upper - lower < 0.10,
                "The requested restrained highlight must not become a bright rim or metallic glare")
        #expect(upper > (try brightness(flat, (40, 4))))
        #expect(lower < (try brightness(flat, (40, 26))))
        #expect(try brightness(pressed, (40, 4)) < brightness(pressed, (40, 26)),
                "Pressed controls must look recessed rather than raised")
        #expect(raised.pixelsWide == flat.pixelsWide && raised.pixelsHigh == flat.pixelsHigh)
        #expect(try brightness(raised, (0, 0)) < 0.01, "Rounded corners must remain outside the surface")
    }

    @Test
    func disabledControlsMuteTheHighlight() throws {
        let flat = try surface(.flat)
        let enabled = try surface(.skeuomorphic)
        let disabled = try surface(.skeuomorphic, enabled: false)
        let baseline = try brightness(flat, (40, 4))
        #expect(abs(try brightness(disabled, (40, 4)) - baseline)
            < abs(try brightness(enabled, (40, 4)) - baseline))
    }

    @Test
    func selectionButtonsUseTheSameRestrainedSurface() throws {
        let flat = try render(SelectionGlassBackground().environment(\.islandControlStyle, .flat))
        let raised = try render(SelectionGlassBackground().environment(\.islandControlStyle, .skeuomorphic))
        #expect(abs(try brightness(flat, (40, 4)) - brightness(raised, (40, 4))) > 0.01)
        #expect(try brightness(raised, (40, 4)) < 0.25)
    }

    @Test
    func sharedIconsUseTheStyleWithoutAddingSurfacesToUnfilledNavigationGlyphs() throws {
        func icon(_ style: IslandControlStyle, filled: Bool) throws -> NSBitmapImageRep {
            try render(IconButtonLabel(symbol: "play.fill", showsInactiveBackground: filled)
                .environment(\.islandControlStyle, style))
        }
        let flat = try icon(.flat, filled: true)
        let raised = try icon(.skeuomorphic, filled: true)
        #expect(abs(try brightness(flat, (40, 4)) - brightness(raised, (40, 4))) > 0.01,
                "The shared icon label must consume the island style")
        #expect(abs(try brightness(icon(.flat, filled: false), (40, 4))
                    - brightness(icon(.skeuomorphic, filled: false), (40, 4))) < 0.005,
        "Unfilled navigation glyphs must not acquire an extra button surface")
    }

    @Test(arguments: AppLanguage.allCases, [1, 2])
    func styleAndOptionSearchLocateTheSameSettingsRow(language: AppLanguage, displayCount: Int) {
        for key in ["灵动岛风格", "拟物", "扁平"] {
            let query = AppLocalization.string(key, language: language)
            let matches = SettingsSearchIndex.results(for: query, settings: .default, locale: language.locale,
                                                      displayCount: displayCount)
            #expect(matches.contains { $0.section == .general && $0.anchor == .row("灵动岛风格") },
                    "Both single-display and multi-display settings must expose the style entry")
        }
    }

    private func surface(_ style: IslandControlStyle, pressed: Bool = false,
                         enabled: Bool = true) throws -> NSBitmapImageRep {
        try render(IslandButtonSurface(shape: Capsule(), fill: .white.opacity(0.16))
            .environment(\.islandControlStyle, style)
            .environment(\.islandControlPressed, pressed)
            .environment(\.isEnabled, enabled))
    }

    private func render(_ content: some View) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: content.frame(width: 80, height: 30).background(.black)
            .environment(\.colorScheme, .dark))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(NSBitmapImageRep(cgImage: image).converting(to: .sRGB, renderingIntent: .default))
    }

    private func brightness(_ bitmap: NSBitmapImageRep, _ point: (Int, Int)) throws -> CGFloat {
        let color = try #require(bitmap.colorAt(x: point.0, y: point.1))
        return (color.redComponent + color.greenComponent + color.blueComponent) / 3
    }
}
