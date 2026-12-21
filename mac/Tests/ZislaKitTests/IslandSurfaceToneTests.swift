import CoreGraphics
import Foundation
import Testing
import ZislaCore
@testable import ZislaKit

struct IslandSurfaceToneTests {
    @Test(arguments: [
        (AppearanceMode.system, false, IslandSurfaceTone.day),
        (.system, true, .night),
        (.light, false, .day),
        (.light, true, .day),
        (.dark, false, .night),
        (.dark, true, .night),
    ])
    func resolveMatchesAppearanceModeMatrix(
        mode: AppearanceMode,
        systemIsDark: Bool,
        expected: IslandSurfaceTone
    ) {
        #expect(IslandSurfaceTone.resolve(mode: mode, systemIsDark: systemIsDark) == expected)
    }

    @Test(arguments: IslandSurfaceTone.allCases)
    func gradientStopsAreNormalizedAndMonotonic(tone: IslandSurfaceTone) throws {
        let suites: [(String, [IslandSurfaceTone.GradientStopSpec])] = [
            ("expandedLiquidGlassMaskStops", IslandSurfaceTone.expandedLiquidGlassMaskStops),
            ("liquidGlassBodyVeilStops", tone.liquidGlassBodyVeilStops),
            ("compactLiquidGlassOverlayStops", tone.compactLiquidGlassOverlayStops),
            ("frostedBodyVeilStops", tone.frostedBodyVeilStops),
            ("opaqueFallbackStops", tone.opaqueFallbackStops),
        ]
        for (name, stops) in suites {
            #expect(!stops.isEmpty, "\(tone.rawValue).\(name) must not be empty")
            #expect(try #require(stops.first).location == 0, "\(tone.rawValue).\(name) must start at 0")
            #expect(try #require(stops.last).location == 1, "\(tone.rawValue).\(name) must end at 1")
            for stop in stops {
                #expect(stop.white.isFinite && (0...1).contains(stop.white), "\(tone.rawValue).\(name) white out of range")
                #expect(stop.opacity.isFinite && (0...1).contains(stop.opacity), "\(tone.rawValue).\(name) opacity out of range")
                #expect(stop.location.isFinite && (0...1).contains(stop.location), "\(tone.rawValue).\(name) location out of range")
            }
            for (previous, next) in zip(stops, stops.dropFirst()) {
                #expect(next.location >= previous.location, "\(tone.rawValue).\(name) locations must be non-decreasing")
            }
        }
    }

    @Test
    func dayAndNightPalettesPreserveVisualHierarchyAndContrast() throws {
        let day = IslandSurfaceTone.day
        let night = IslandSurfaceTone.night

        #expect(night.regularLiquidGlassTint.alpha > day.regularLiquidGlassTint.alpha)
        #expect(night.regularLiquidGlassTint.alpha < 0.45)
        #expect(night.regularLiquidGlassTint.white < 0.25)

        let mask = IslandSurfaceTone.expandedLiquidGlassMaskStops
        #expect(try #require(mask.first).opacity == 1)
        #expect(try #require(mask.first { $0.location == 0.72 }).opacity == 1)
        #expect(try #require(mask.last).opacity == 0)

        let dayGlassVeilPeak = try #require(day.liquidGlassBodyVeilStops.max { $0.opacity < $1.opacity })
        let nightGlassVeilPeak = try #require(night.liquidGlassBodyVeilStops.max { $0.opacity < $1.opacity })
        #expect(dayGlassVeilPeak.white == 1 && dayGlassVeilPeak.opacity > 0)
        #expect(nightGlassVeilPeak.white < 0.25 && nightGlassVeilPeak.opacity > 0)
        #expect(try #require(day.liquidGlassBodyVeilStops.last).opacity == 0)
        #expect(try #require(night.liquidGlassBodyVeilStops.last).opacity == 0)

        let dayFrostedVeilTail = try #require(day.frostedBodyVeilStops.last)
        let nightFrostedVeilTail = try #require(night.frostedBodyVeilStops.last)
        #expect(dayFrostedVeilTail.white == 1 && dayFrostedVeilTail.opacity > 0)
        #expect(nightFrostedVeilTail.white < 0.25 && nightFrostedVeilTail.opacity > 0)
        #expect(nightFrostedVeilTail.opacity < 0.30)

        let dayCompactMid = try #require(day.compactLiquidGlassOverlayStops.dropFirst().first)
        let nightCompactMid = try #require(night.compactLiquidGlassOverlayStops.dropFirst().first)
        #expect(nightCompactMid.opacity > dayCompactMid.opacity)
        #expect(try #require(day.compactLiquidGlassOverlayStops.last).opacity == 0)
        #expect(try #require(night.compactLiquidGlassOverlayStops.last).opacity == 0)

        let dayOpaqueHead = try #require(day.opaqueFallbackStops.first)
        let nightOpaqueHead = try #require(night.opaqueFallbackStops.first)
        let dayOpaqueTail = try #require(day.opaqueFallbackStops.last)
        let nightOpaqueTail = try #require(night.opaqueFallbackStops.last)
        #expect(dayOpaqueHead.white == 0 && nightOpaqueHead.white == 0)
        #expect(dayOpaqueTail.white > nightOpaqueTail.white)
        #expect(Self.contrastRatioWithWhite(sRGBWhite: dayOpaqueTail.white) >= 4.5,
                "Day opaque fallback bottom must retain WCAG AA contrast for white island text")

        #expect(day.compactSideOpaqueWhite > night.compactSideOpaqueWhite)
        #expect(day.glassCardNightScrimOpacity == 0)
        #expect(night.glassCardNightScrimOpacity > day.glassCardNightScrimOpacity)
        #expect(day.frostedCardTintOpacity(isInput: false) > night.frostedCardTintOpacity(isInput: false))
        #expect(day.frostedCardTintOpacity(isInput: true) > night.frostedCardTintOpacity(isInput: true))
    }

    @Test @MainActor
    func systemAppearanceObserverTracksInjectedChanges() {
        @MainActor final class Flag {
            var isDark = false
        }
        let simulated = Flag()
        let observer = SystemAppearanceObserver(isDarkProvider: { simulated.isDark })
        #expect(!observer.isDark)
        #expect(observer.surfaceTone(for: .system) == .day)
        #expect(observer.surfaceTone(for: .light) == .day)
        #expect(observer.surfaceTone(for: .dark) == .night)

        simulated.isDark = true
        observer.refresh()
        #expect(observer.isDark)
        #expect(observer.surfaceTone(for: .system) == .night)
        #expect(observer.surfaceTone(for: .light) == .day)
        #expect(observer.surfaceTone(for: .dark) == .night)

        simulated.isDark = false
        observer.refresh()
        #expect(!observer.isDark)
        #expect(observer.surfaceTone(for: .system) == .day)
    }

    private static func contrastRatioWithWhite(sRGBWhite: CGFloat) -> CGFloat {
        let linear: CGFloat = sRGBWhite <= 0.04045
            ? sRGBWhite / 12.92
            : pow((sRGBWhite + 0.055) / 1.055, 2.4)
        return (1.0 + 0.05) / (linear + 0.05)
    }
}
