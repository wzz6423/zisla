import AppKit
import SwiftUI
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

@MainActor
struct IslandMaterialSelectionTests {
    enum Surface: CaseIterable {
        case island, fileShelf, commandPalette
    }

    @Test(arguments: AppLanguage.allCases)
    func materialOptionsKeepHorizontalRoomForEveryLocalizedLabel(language: AppLanguage) throws {
        let expanded = NSHostingView(rootView: IslandVisualStylePicker(selection: .constant(.frosted))
            .environment(\.locale, language.locale))
        let collapsed = NSHostingView(rootView: IslandNotchBackgroundPicker(selection: .constant(.liquidGlass))
            .environment(\.locale, language.locale))

        let collapsedLabelSum = IslandNotchBackground.allCases.reduce(CGFloat(0)) { total, option in
            total + (AppLocalization.string(option.title, language: language) as NSString).size(withAttributes: [
                .font: NSFont.systemFont(ofSize: 9, weight: .semibold)
            ]).width
        }
        let expandedLabelSum = IslandVisualStyle.allCases.reduce(CGFloat(0)) { total, option in
            total + (AppLocalization.string(option.title, language: language) as NSString).size(withAttributes: [
                .font: NSFont.systemFont(ofSize: 9, weight: .semibold)
            ]).width
        }

        // Variable-width options must keep at least 10pt padding per side without adding bloated whitespace.
        let collapsedPaddingPerOption = (collapsed.fittingSize.width - 6 - 4 - collapsedLabelSum) / 3
        let expandedPaddingPerOption = (expanded.fittingSize.width - 6 - 2 - expandedLabelSum) / 2
        #expect(collapsedPaddingPerOption >= 19,
                "Collapsed material labels must keep comfortable horizontal padding in \(language.rawValue)")
        #expect(collapsedPaddingPerOption <= 34,
                "Collapsed material labels must not carry excessive blank whitespace in \(language.rawValue)")
        #expect(expandedPaddingPerOption >= 19,
                "Expanded material labels must keep comfortable horizontal padding in \(language.rawValue)")
        #expect(expandedPaddingPerOption <= 34,
                "Expanded material labels must not carry excessive blank whitespace in \(language.rawValue)")
    }

    @Test(.timeLimit(.minutes(1)), arguments: Surface.allCases, [false, true])
    func selectedMaterialReplacesThePreviousNativeSurface(surface: Surface, reduceTransparency: Bool) async throws {
        let name = "zisla-material-selection-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        let settings = FeatureSettingsStore(defaults: defaults)
        defer {
            settings.flushPendingChanges()
            defaults.removePersistentDomain(forName: name)
        }
        let host = NSHostingView(rootView: materialFixture(settings: settings, surface: surface)
            .environment(\._accessibilityReduceTransparency, reduceTransparency))
        host.sizingOptions = []
        let panel = FileShelfShakeController.makeWindow(
            contentView: host,
            frame: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: FileShelfShakeLayout.size)
        )
        defer { panel.close() }
        for style in [IslandVisualStyle.transparent, .frosted, .transparent, .frosted] {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withAnimation(ZislaMotion.selection, completionCriteria: .removed) {
                    settings.settings.islandVisualStyle = style
                } completion: {
                    continuation.resume()
                }
            }
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            let views = descendants(of: host)
            let effects = views.compactMap { $0 as? NSVisualEffectView }
            if #available(macOS 26.0, *) {
                let glass = views.compactMap { $0 as? NSGlassEffectView }
                #expect(glass.isEmpty == (style == .frosted || reduceTransparency))
            } else if surface == .commandPalette, !reduceTransparency {
                #expect(effects.contains { $0.material == .hudWindow })
            }
            if reduceTransparency {
                #expect(effects.isEmpty)
            } else if style == .frosted {
                #expect(effects.contains { $0.material == .hudWindow })
            }
        }
    }

    private func descendants(of view: NSView) -> [NSView] {
        view.subviews.flatMap { [$0] + descendants(of: $0) }
    }

    @ViewBuilder
    private func materialFixture(settings: FeatureSettingsStore, surface: Surface) -> some View {
        switch surface {
        case .fileShelf:
            FileShelfShakeView(settingsStore: settings, onItems: { _ in }, onShare: { _, _ in })
        case .commandPalette:
            CommandPaletteView(
                session: CommandPaletteSession(locale: AppLanguage.english.locale), settingsStore: settings,
                choose: { _ in }, submit: {}, back: {}
            )
        case .island:
            IslandMaterialFixture(settings: settings)
        }
    }

    private struct IslandMaterialFixture: View {
        @ObservedObject var settings: FeatureSettingsStore

        var body: some View {
            IslandSurface(visualStyle: settings.settings.islandVisualStyle) {
                Color.clear.islandGlassSurface(.card, cornerRadius: 18)
            }
            .environment(\.islandVisualStyle, settings.settings.islandVisualStyle)
            .environment(\.colorScheme, .dark)
        }
    }
}
