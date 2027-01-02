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
        #expect(DevPortsSettings.fixedRefreshIntervalSeconds == 15)
    }

    @Test
    func legacyRefreshIntervalKeyIsIgnoredWithoutResettingOtherFields() throws {
        let json = #"{"mailEnabled":false,"devPortsEnabled":true,"devPortsSettings":{"minPort":3000,"maxPort":9000,"ignoredPorts":[5432],"showSystemPorts":true,"showCollapsedBadge":true,"refreshIntervalSeconds":30}}"#
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        #expect(!decoded.mailEnabled)
        #expect(decoded.devPortsEnabled)
        #expect(decoded.devPortsSettings == DevPortsSettings(
            minPort: 3000,
            maxPort: 9000,
            ignoredPorts: [5432],
            showSystemPorts: true,
            showCollapsedBadge: true
        ))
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
    func normalizationClampsRangesAndDeduplicatesIgnoredPorts() {
        let raw = DevPortsSettings(
            minPort: 90000,
            maxPort: 3000,
            ignoredPorts: [5432, -1, 0, 5432, 8080, 70000],
            showSystemPorts: true,
            showCollapsedBadge: true
        )
        let normalized = raw.normalized()
        #expect(normalized.minPort == 3000)
        #expect(normalized.maxPort == 65535)
        #expect(normalized.ignoredPorts == [5432, 8080])
        #expect(normalized.showSystemPorts)
        #expect(normalized.showCollapsedBadge)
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
                showCollapsedBadge: true
            )
        )
        let encoded = try JSONEncoder().encode(original)
        let encodedString = try #require(String(data: encoded, encoding: .utf8))
        #expect(!encodedString.contains("refreshIntervalSeconds"))
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: encoded)
        #expect(decoded.devPortsEnabled)
        #expect(decoded.devPortsSettings == original.devPortsSettings)
        #expect(decoded.devPortsSettings.ignoredPorts == [5432, 6379])
        #expect(IslandModuleOrder.devPorts.rawValue == "plugin:dev.zisla.dev-ports")
        #expect(!IslandModuleOrder.defaultOrder.contains(.devPorts))
    }
}
