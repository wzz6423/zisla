import Foundation
import Testing
@testable import ZislaCore

struct AIMonitoringSettingsTests {
    @Test
    func olderSettingsKeepSupportedMonitoringEnabled() throws {
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(settings.aiMonitoredProviders == Set(AIProvider.allCases))
    }

    @Test
    func disabledMonitoringSurvivesRoundTrip() throws {
        var settings = FeatureSettings.default
        settings.aiMonitoredProviders = []
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.aiMonitoredProviders.isEmpty)
    }

    @Test
    func providerSelectionIgnoresUnknownFutureIdentifiers() throws {
        let settings = try JSONDecoder().decode(FeatureSettings.self,
                                                from: Data(#"{"aiMonitoredProviders":["codex","future-provider"]}"#.utf8))
        #expect(settings.aiMonitoredProviders == [.codex])
    }
}
