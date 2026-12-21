import AppKit
import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct IslandSurfaceToneRenderingTests {
    @Test
    func expandedOpaqueGradientFollowsSurfaceToneAndKeepsBlackCrown() throws {
        let size = CGSize(width: 240, height: 220)
        let dayBitmap = try renderBitmap(
            IslandSurface(expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\.islandSurfaceTone, .day)
                .environment(\._accessibilityReduceTransparency, true),
            size: size
        )
        let nightBitmap = try renderBitmap(
            IslandSurface(expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, true),
            size: size
        )

        let dayTop = try red(dayBitmap, x: 120, y: 20, size: size)
        let nightTop = try red(nightBitmap, x: 120, y: 20, size: size)
        let dayBottom = try red(dayBitmap, x: 120, y: size.height - 16, size: size)
        let nightBottom = try red(nightBitmap, x: 120, y: size.height - 16, size: size)

        #expect(dayTop < 0.02 && nightTop < 0.02, "Top crown must remain solid black in both modes")
        #expect(nightBottom > 0.08, "Night bottom must remain a smoked gray above pure black")
        #expect(dayBottom - nightBottom > 0.12, "Day bottom must render noticeably brighter than night")
    }

    @Test
    func compactSideOpaqueSurfaceFollowsSurfaceTone() throws {
        let size = CGSize(width: 140, height: 120)
        let dayBitmap = try renderBitmap(
            IslandSurface(
                collapsedSize: CGSize(width: 30, height: 120),
                expandedSize: size,
                visualStyle: .frosted,
                usesCompactGlassSurface: true,
                layoutStyle: .pill,
                edge: .left
            ) { Color.clear }
                .environment(\.islandSurfaceTone, .day)
                .environment(\._accessibilityReduceTransparency, true),
            size: size
        )
        let nightBitmap = try renderBitmap(
            IslandSurface(
                collapsedSize: CGSize(width: 30, height: 120),
                expandedSize: size,
                visualStyle: .frosted,
                usesCompactGlassSurface: true,
                layoutStyle: .pill,
                edge: .left
            ) { Color.clear }
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, true),
            size: size
        )

        let dayEdge = try red(dayBitmap, x: size.width - 12, y: size.height / 2, size: size)
        let nightEdge = try red(nightBitmap, x: size.width - 12, y: size.height / 2, size: size)
        #expect(dayEdge - nightEdge > 0.10, "Compact vertical side fallback must follow surface tone")
    }

    @Test
    func frostedBodyVeilSeparatesDayAndNightUnderNonReducedTransparency() throws {
        let size = CGSize(width: 240, height: 220)
        let dayBitmap = try renderBitmap(
            IslandSurface(expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\.islandSurfaceTone, .day)
                .environment(\._accessibilityReduceTransparency, false),
            size: size
        )
        let nightBitmap = try renderBitmap(
            IslandSurface(expandedSize: size, visualStyle: .frosted) { Color.clear }
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, false),
            size: size
        )

        let dayBottom = try red(dayBitmap, x: 120, y: size.height - 16, size: size)
        let nightBottom = try red(nightBitmap, x: 120, y: size.height - 16, size: size)
        #expect(dayBottom > nightBottom, "Day frosted veil must render brighter than night frosted veil")
    }

    @Test
    func frostedGlassCardsTintBrighterInDayThanNight() throws {
        let size = CGSize(width: 120, height: 80)
        let dayCard = try renderBitmap(
            Color.clear
                .frame(width: size.width, height: size.height)
                .islandGlassSurface(.card, cornerRadius: 12)
                .background(.black)
                .environment(\.islandVisualStyle, .frosted)
                .environment(\.islandSurfaceTone, .day)
                .environment(\._accessibilityReduceTransparency, false),
            size: size
        )
        let nightCard = try renderBitmap(
            Color.clear
                .frame(width: size.width, height: size.height)
                .islandGlassSurface(.card, cornerRadius: 12)
                .background(.black)
                .environment(\.islandVisualStyle, .frosted)
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, false),
            size: size
        )

        let dayCenter = try red(dayCard, x: size.width / 2, y: size.height / 2, size: size)
        let nightCenter = try red(nightCard, x: size.width / 2, y: size.height / 2, size: size)
        #expect(dayCenter > nightCenter, "Day frosted card lift must be brighter than night card lift")
    }

    @Test
    func nativeLiquidGlassShellTracksSurfaceToneAndPinsDarkAppearance() async throws {
        guard #available(macOS 26.0, *) else { return }
        let size = CGSize(width: 240, height: 220)
        let (window, host) = makeOffscreenHost(
            IslandSurface(expandedSize: size, visualStyle: .transparent) { Color.clear }
                .environment(\.islandSurfaceTone, .day)
                .environment(\._accessibilityReduceTransparency, false),
            size: size,
            appearance: .aqua
        )
        defer { window.close() }
        await drain(host)
        #expect(!window.isVisible)

        let dayGlass = descendants(of: host).compactMap { $0 as? NSGlassEffectView }
        #expect(dayGlass.count == 2)
        #expect(dayGlass.allSatisfy { $0.appearance?.name == .darkAqua })
        let dayRegular = try #require(dayGlass.first { $0.style == .regular })
        let dayClear = try #require(dayGlass.first { $0.style == .clear })
        #expect(dayClear.tintColor == nil)
        #expect(abs(try #require(dayRegular.tintColor).alphaComponent - 0.23) < 0.02)

        host.rootView = IslandSurface(expandedSize: size, visualStyle: .transparent) { Color.clear }
            .environment(\.islandSurfaceTone, .night)
            .environment(\._accessibilityReduceTransparency, false)
        await drain(host)

        let nightGlass = descendants(of: host).compactMap { $0 as? NSGlassEffectView }
        #expect(nightGlass.allSatisfy { $0.appearance?.name == .darkAqua })
        let nightRegular = try #require(nightGlass.first { $0.style == .regular })
        let nightClear = try #require(nightGlass.first { $0.style == .clear })
        #expect(nightClear.tintColor == nil)
        #expect(abs(try #require(nightRegular.tintColor).alphaComponent - 0.52) < 0.02)
    }

    @Test
    func islandGlassSurfacePinsDarkAppearanceWhileWindowPreviewStaysAdaptive() async throws {
        guard #available(macOS 26.0, *) else { return }
        let size = CGSize(width: 120, height: 80)

        let (cardWindow, cardHost) = makeOffscreenHost(
            Color.clear
                .frame(width: size.width, height: size.height)
                .islandGlassSurface(.card, cornerRadius: 12)
                .environment(\.islandVisualStyle, .transparent)
                .environment(\.islandSurfaceTone, .night)
                .environment(\._accessibilityReduceTransparency, false),
            size: size,
            appearance: .aqua
        )
        defer { cardWindow.close() }
        await drain(cardHost)
        let cardGlass = try #require(descendants(of: cardHost).compactMap { $0 as? NSGlassEffectView }.first)
        #expect(cardGlass.appearance?.name == .darkAqua)

        let (previewWindow, previewHost) = makeOffscreenHost(
            LiquidGlassPaneBackground(cornerRadius: 12)
                .frame(width: size.width, height: size.height),
            size: size,
            appearance: .aqua
        )
        defer { previewWindow.close() }
        await drain(previewHost)
        let previewGlass = try #require(descendants(of: previewHost).compactMap { $0 as? NSGlassEffectView }.first)
        #expect(previewGlass.appearance == nil, "Window preview glass must inherit system appearance")
    }

    @Test
    func commandPaletteAndClipboardAssistantFollowAppearanceMode() async throws {
        let suite = "zisla-surface-tone-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        let settings = FeatureSettingsStore(defaults: defaults)
        defer {
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: suite)
        }

        let paletteSize = CGSize(width: 320, height: 220)
        settings.settings.appearanceMode = .light
        settings.settings.islandVisualStyle = .frosted
        let lightPalette = try renderBitmap(
            CommandPaletteView(
                session: CommandPaletteSession(locale: AppLanguage.english.locale),
                settingsStore: settings,
                choose: { _ in }, submit: {}, back: {}
            )
            .environment(\._accessibilityReduceTransparency, true),
            size: paletteSize
        )
        settings.settings.appearanceMode = .dark
        let darkPalette = try renderBitmap(
            CommandPaletteView(
                session: CommandPaletteSession(locale: AppLanguage.english.locale),
                settingsStore: settings,
                choose: { _ in }, submit: {}, back: {}
            )
            .environment(\._accessibilityReduceTransparency, true),
            size: paletteSize
        )
        let lightPaletteBottom = try red(lightPalette, x: paletteSize.width / 2, y: paletteSize.height - 16, size: paletteSize)
        let darkPaletteBottom = try red(darkPalette, x: paletteSize.width / 2, y: paletteSize.height - 16, size: paletteSize)
        #expect(lightPaletteBottom - darkPaletteBottom > 0.12)

        if #available(macOS 26.0, *) {
            settings.settings.islandVisualStyle = .transparent
            settings.settings.appearanceMode = .light
            let (paletteWindow, paletteHost) = makeOffscreenHost(
                CommandPaletteView(
                    session: CommandPaletteSession(locale: AppLanguage.english.locale),
                    settingsStore: settings,
                    choose: { _ in }, submit: {}, back: {}
                )
                .environment(\._accessibilityReduceTransparency, false),
                size: paletteSize,
                appearance: .aqua
            )
            defer { paletteWindow.close() }
            await drain(paletteHost)
            let lightRegular = try #require(descendants(of: paletteHost)
                .compactMap { $0 as? NSGlassEffectView }.first { $0.style == .regular })
            #expect(lightRegular.appearance?.name == .darkAqua)
            #expect(abs(try #require(lightRegular.tintColor).alphaComponent - 0.23) < 0.02)

            settings.settings.appearanceMode = .dark
            await drain(paletteHost)
            let darkRegular = try #require(descendants(of: paletteHost)
                .compactMap { $0 as? NSGlassEffectView }.first { $0.style == .regular })
            #expect(abs(try #require(darkRegular.tintColor).alphaComponent - 0.52) < 0.02)
        }

        let toastSize = CGSize(width: 320, height: 140)
        let controller = ClipboardAssistantController()
        let detection = ClipboardAssistantDetection(
            kind: .email,
            title: "sample@example.com",
            fullContent: String(repeating: "Sample expanded clipboard assistant content.\n", count: 8)
        )
        controller.presentation.detection = detection
        controller.presentation.visualStyle = .frosted
        controller.presentation.appearanceMode = .light
        controller.toggleExpansion(detection)
        #expect(controller.isExpanded)
        let lightToast = try renderBitmap(
            ClipboardAssistantToastView(presentation: controller.presentation, controller: controller)
                .environment(\._accessibilityReduceTransparency, true),
            size: toastSize
        )
        controller.presentation.appearanceMode = .dark
        let darkToast = try renderBitmap(
            ClipboardAssistantToastView(presentation: controller.presentation, controller: controller)
                .environment(\._accessibilityReduceTransparency, true),
            size: toastSize
        )
        let lightToastBottom = try red(lightToast, x: toastSize.width / 2, y: toastSize.height - 16, size: toastSize)
        let darkToastBottom = try red(darkToast, x: toastSize.width / 2, y: toastSize.height - 16, size: toastSize)
        #expect(lightToastBottom - darkToastBottom > 0.12)
    }

    private func makeOffscreenHost<V: View>(
        _ view: V,
        size: CGSize,
        appearance: NSAppearance.Name
    ) -> (NSWindow, NSHostingView<V>) {
        _ = NSApplication.shared
        let bounds = CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: size)
        let window = NSWindow(contentRect: bounds, styleMask: [.borderless], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.appearance = NSAppearance(named: appearance)
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        host.frame = CGRect(origin: .zero, size: size)
        window.contentView = host
        return (window, host)
    }

    private func drain(_ host: NSView) async {
        for _ in 0..<4 {
            host.layoutSubtreeIfNeeded()
            await Task.yield()
        }
        host.layoutSubtreeIfNeeded()
        host.displayIfNeeded()
    }

    private func renderBitmap<V: View>(_ view: V, size: CGSize) throws -> NSBitmapImageRep {
        let (window, host) = makeOffscreenHost(view.frame(width: size.width, height: size.height), size: size, appearance: .darkAqua)
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        host.cacheDisplay(in: host.bounds, to: bitmap)
        #expect(!window.isVisible)
        return bitmap
    }

    private func red(_ bitmap: NSBitmapImageRep, x: CGFloat, y: CGFloat, size: CGSize) throws -> CGFloat {
        let scaleX = CGFloat(bitmap.pixelsWide) / size.width
        let scaleY = CGFloat(bitmap.pixelsHigh) / size.height
        let px = min(bitmap.pixelsWide - 1, max(0, Int(x * scaleX)))
        let py = min(bitmap.pixelsHigh - 1, max(0, Int(y * scaleY)))
        return try #require(bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB)).redComponent
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }
}
