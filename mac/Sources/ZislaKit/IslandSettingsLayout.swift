import CoreGraphics
import ZislaCore

extension FeatureSettings {
    public func supportsPersistentAIAccountBalance(on displayIDs: [String]) -> Bool {
        func isSupported(_ display: IslandDisplaySettings) -> Bool {
            display.mode == .pill && display.placement.mode == .custom
                || (collapsedIslandBubblesEnabled && display.mode != .hidden
                    && (display.mode == .notch || display.placement.mode == .camera))
        }
        if displayIDs.count > 1 {
            return displayIDs.contains { isSupported(islandDisplaySettings(for: $0)) }
        }
        return isSupported(IslandDisplaySettings(mode: islandLayoutStyle == .notch ? .notch : .pill,
                                                 placement: islandPlacement))
    }

    public var islandScreenConfiguration: ScreenLayoutConfiguration {
        ScreenLayoutConfiguration(
            layoutStyle: islandLayoutStyle,
            placement: islandPlacement,
            pillSize: CGSize(width: islandPillWidth, height: islandPillHeight),
            edgeInset: islandEdgeInset,
            displaySettings: islandDisplaySettings
        )
    }

    public func islandSettings(for screen: ScreenSnapshot, displayCount: Int) -> FeatureSettings? {
        guard let configuration = ScreenLayoutEngine(configuration: islandScreenConfiguration)
            .configuration(for: screen, displayCount: displayCount) else { return nil }
        var settings = self
        settings.islandLayoutStyle = configuration.layoutStyle
        settings.islandPlacement = configuration.placement
        settings.islandNotchBackground = configuration.notchBackground ?? islandNotchBackground
        return settings
    }

    public func islandSettings(for layout: ScreenOverlayLayout) -> FeatureSettings {
        var settings = self
        settings.islandLayoutStyle = layout.style
        settings.islandPlacement = layout.placement
        settings.islandNotchBackground = layout.notchBackground ?? islandNotchBackground
        return settings
    }
}
