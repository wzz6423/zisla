import Foundation
import Testing
@testable import ZislaCore

struct ScrollReverserFeatureSettingsTests {
    @Test
    func defaultsKeepScrollReverserDisabledWithOnlyMouseVerticalEnabled() {
        let settings = FeatureSettings.default
        #expect(!settings.scrollReverserEnabled)
        #expect(settings.scrollReverserReverseMouseVertical)
        #expect(!settings.scrollReverserReverseMouseHorizontal)
        #expect(!settings.scrollReverserReverseTrackpadVertical)
        #expect(!settings.scrollReverserReverseTrackpadHorizontal)
        #expect(settings.scrollReverserExcludedBundleIDs.isEmpty)
    }

    @Test
    func legacyJSONWithoutScrollReverserKeysDecodesToDefaults() throws {
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!decoded.scrollReverserEnabled)
        #expect(decoded.scrollReverserReverseMouseVertical)
        #expect(!decoded.scrollReverserReverseMouseHorizontal)
        #expect(!decoded.scrollReverserReverseTrackpadVertical)
        #expect(!decoded.scrollReverserReverseTrackpadHorizontal)
        #expect(decoded.scrollReverserExcludedBundleIDs.isEmpty)
    }

    @Test
    func roundTripPreservesScrollReverserSettingsAndNormalizesExcludedBundleIDs() throws {
        var settings = FeatureSettings.default
        settings.scrollReverserEnabled = true
        settings.scrollReverserReverseMouseVertical = false
        settings.scrollReverserReverseMouseHorizontal = true
        settings.scrollReverserReverseTrackpadVertical = true
        settings.scrollReverserReverseTrackpadHorizontal = true
        settings.scrollReverserExcludedBundleIDs = [
            "  com.Example.App  ",
            "COM.example.app",
            "",
            "   ",
            "org.BlenderFoundation.Blender",
        ]

        let data = try JSONEncoder().encode(settings)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(decoded.scrollReverserEnabled)
        #expect(!decoded.scrollReverserReverseMouseVertical)
        #expect(decoded.scrollReverserReverseMouseHorizontal)
        #expect(decoded.scrollReverserReverseTrackpadVertical)
        #expect(decoded.scrollReverserReverseTrackpadHorizontal)
        #expect(decoded.scrollReverserExcludedBundleIDs == ["com.example.app", "org.blenderfoundation.blender"])
    }
}
