import Foundation
import Testing
@testable import ZislaCore

struct CloudShareSettingsCompatibilityTests {
    @Test func cloudShareDefaultsOffAndPreservesExplicitChoices() throws {
        #expect(!FeatureSettings.default.cloudShareEnabled)
        let decoder = JSONDecoder()
        for json in ["{}", #"{"fileShelfEnabled":true}"#, #"{"cloudShareEnabled":null}"#] {
            let legacy = try decoder.decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(!legacy.cloudShareEnabled)
        }
        for enabled in [false, true] {
            let explicit = FeatureSettings(cloudShareEnabled: enabled)
            let encoded = try JSONEncoder().encode(explicit)
            let restored = try decoder.decode(FeatureSettings.self, from: encoded)
            #expect(restored.cloudShareEnabled == enabled)
        }
    }
}
