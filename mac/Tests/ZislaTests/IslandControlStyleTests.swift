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
                var pixelsMatch = true
                for y in 0..<flat.pixelsHigh {
                    for x in 0..<flat.pixelsWide {
                        if try color(flat, (x, y)) != color(reference, (x, y)) {
                            pixelsMatch = false
                            break
                        }
                    }
                    if !pixelsMatch {
                        break
                    }
                }
                #expect(pixelsMatch, "Flat controls must preserve every existing pixel")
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
        #expect(upper > lower + 0.02, "The top-lit curved face must remain distinct from its lower edge")
        #expect(upper < 0.55 && upper - lower < 0.20,
                "The surface highlight must stay soft and must not become metallic glare")
        #expect(upper > (try brightness(flat, (40, 4))))
        #expect(lower < (try brightness(flat, (40, 26))))
        #expect(try brightness(pressed, (40, 4)) < brightness(pressed, (40, 26)),
                "Pressed controls must look recessed rather than raised")
        #expect(try brightness(raised, (40, 0)) > brightness(raised, (40, 29)) + 0.02,
                "The top glass rim must stay crisp without adding a dark outer plastic border")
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
        #expect(try brightness(disabled, (40, 15)) > 0.05,
                "Disabled controls must keep their visible body shape while muting the highlight")
    }

    @Test
    func selectionButtonsUseTheSameRestrainedSurface() throws {
        let flat = try render(SelectionGlassBackground().environment(\.islandControlStyle, .flat))
        let raised = try render(SelectionGlassBackground().environment(\.islandControlStyle, .skeuomorphic))
        #expect(abs(try brightness(flat, (40, 4)) - brightness(raised, (40, 4))) > 0.01)
        #expect(try brightness(raised, (40, 4)) < 0.55)
    }

    @Test
    func activeTintRemainsVisibleThroughTheMechanicalSurface() throws {
        let red = try render(IslandButtonSurface(shape: Capsule(), fill: Color.red.opacity(0.22))
            .environment(\.islandControlStyle, .skeuomorphic))
        let center = try #require(red.colorAt(x: 40, y: 15))
        #expect(center.redComponent > center.greenComponent + 0.08,
                "Mechanical shading must preserve the semantic active tint")
    }

    @Test
    func exportsRaisedAndPressedButtonsForVisualReview() throws {
        guard let output = ProcessInfo.processInfo.environment["ZISLA_VISUAL_OUTPUT"] else { return }
        let comparison = HStack(spacing: 18) {
            comparisonButton(pressed: false)
            comparisonButton(pressed: true)
        }
        .padding(12)
        .background(.black)
        let bitmap = try render(comparison, size: CGSize(width: 360, height: 104))
        let data = try #require(bitmap.representation(using: .png, properties: [:]))
        let directory = URL(fileURLWithPath: output, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: directory.appendingPathComponent("mechanical-button-comparison.png"))
        #expect(data.count > 0, "The comparison image must be available for visual review")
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

    private func comparisonButton(pressed: Bool) -> some View {
        VStack(spacing: 6) {
            IslandButtonSurface(shape: Capsule(), fill: Color.white.opacity(0.14))
                .environment(\.islandControlPressed, pressed)
                .frame(width: 156, height: 54)
            Text(pressed ? "PRESSED" : "RAISED")
                .font(.system(size: 9, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.7))
        }
        .environment(\.islandControlStyle, .skeuomorphic)
    }

    private func render(_ content: some View, size: CGSize = CGSize(width: 80, height: 30)) throws -> NSBitmapImageRep {
        let renderer = ImageRenderer(content: content.frame(width: size.width, height: size.height).background(.black)
            .environment(\.colorScheme, .dark))
        renderer.scale = 1
        let image = try #require(renderer.cgImage)
        return try #require(NSBitmapImageRep(cgImage: image).converting(to: .sRGB, renderingIntent: .default))
    }

    private func color(_ bitmap: NSBitmapImageRep, _ point: (Int, Int)) throws -> [CGFloat] {
        let color = try #require(bitmap.colorAt(x: point.0, y: point.1))
        return [color.redComponent, color.greenComponent, color.blueComponent, color.alphaComponent]
    }

    private func brightness(_ bitmap: NSBitmapImageRep, _ point: (Int, Int)) throws -> CGFloat {
        let color = try #require(bitmap.colorAt(x: point.0, y: point.1))
        return (color.redComponent + color.greenComponent + color.blueComponent) / 3
    }
}
