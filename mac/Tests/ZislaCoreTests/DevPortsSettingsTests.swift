import Foundation
import Testing

@testable import ZislaCore

struct DevPortsSettingsTests {
    @Test
    func legacySettingsDecodeDevPortsDisabledByDefault() throws {
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!decoded.devPortsEnabled)
        #expect(decoded.devPortsSettings == .default)
        #expect(decoded.devPortsSettings.minPort == 1024)
        #expect(decoded.devPortsSettings.maxPort == 65535)
        #expect(decoded.devPortsSettings.ignoredPorts.isEmpty)
        #expect(!decoded.devPortsSettings.showSystemPorts)
        #expect(!decoded.devPortsSettings.showCollapsedBadge)
        #expect(decoded.devPortsSettings.refreshIntervalSeconds == 15)
    }

    @Test
    func malformedDevPortsSettingsDoNotResetOtherPreferences() throws {
        let json = #"{"mailEnabled":false,"devPortsEnabled":true,"devPortsSettings":"invalid"}"#
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        #expect(!decoded.mailEnabled)
        #expect(decoded.devPortsEnabled)
        #expect(decoded.devPortsSettings == .default)
    }

    @Test
    func normalizationClampsRangesDeduplicatesIgnoredPortsAndNormalizesInterval() {
        let raw = DevPortsSettings(
            minPort: 90000,
            maxPort: 3000,
            ignoredPorts: [5432, -1, 0, 5432, 8080, 70000],
            showSystemPorts: true,
            showCollapsedBadge: true,
            refreshIntervalSeconds: 2
        )
        let normalized = raw.normalized()
        #expect(normalized.minPort == 3000)
        #expect(normalized.maxPort == 65535)
        #expect(normalized.ignoredPorts == [5432, 8080])
        #expect(normalized.showSystemPorts)
        #expect(normalized.showCollapsedBadge)
        #expect(normalized.refreshIntervalSeconds == 5)

        let manual = DevPortsSettings(refreshIntervalSeconds: -10).normalized()
        #expect(manual.refreshIntervalSeconds == 0)

        let capped = DevPortsSettings(refreshIntervalSeconds: 999).normalized()
        #expect(capped.refreshIntervalSeconds == 300)
    }

    @Test
    func roundTripPreservesDevPortsSettingsAndKeepsModuleOutOfBuiltInDefaults() throws {
        let original = FeatureSettings(
            devPortsEnabled: true,
            devPortsSettings: DevPortsSettings(
                minPort: 3000,
                maxPort: 9000,
                ignoredPorts: [6379, 5432, 6379],
                showSystemPorts: true,
                showCollapsedBadge: true,
                refreshIntervalSeconds: 30
            )
        )
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(original))
        #expect(decoded.devPortsEnabled)
        #expect(decoded.devPortsSettings == original.devPortsSettings)
        #expect(decoded.devPortsSettings.ignoredPorts == [5432, 6379])
        #expect(IslandModuleOrder.devPorts.rawValue == "plugin:dev.zisla.dev-ports")
        #expect(!IslandModuleOrder.defaultOrder.contains(.devPorts))
    }
}
