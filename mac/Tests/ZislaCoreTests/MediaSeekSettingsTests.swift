import Foundation
import Testing

@testable import ZislaCore

struct MediaSeekSettingsTests {
    @Test
    func defaultsToFifteenSecondsAndHandlesMissingOrNullKeys() throws {
        #expect(FeatureSettings.default.mediaSeekStep == .fifteenSeconds)
        #expect(FeatureSettings.default.mediaSeekStep.seconds == 15)

        for json in ["{}", #"{"mediaSeekStep":null}"#] {
            let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
            #expect(decoded.mediaSeekStep == .fifteenSeconds)
        }
    }

    @Test(arguments: MediaSeekStep.allCases)
    func mediaSeekStepRoundTripsThroughJSON(step: MediaSeekStep) throws {
        let original = FeatureSettings(mediaSeekStep: step)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(original))
        #expect(restored.mediaSeekStep == step)
    }

    @Test(arguments: [#""fortyFiveSeconds""#, "15", "true", "[]", "{}"])
    func invalidSavedStepFallsBackWithoutLosingSiblingSettings(invalidValue: String) throws {
        let json = #"{"mediaShowLyricsAndInfo":false,"mediaSeekStep":\#(invalidValue)}"#
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        #expect(decoded.mediaSeekStep == .fifteenSeconds)
        #expect(!decoded.mediaShowLyricsAndInfo)
    }

    @Test
    func offHasNoSymbolsAndActiveStepsMatchSFSymbolNames() {
        #expect(MediaSeekStep.off.seconds == nil)
        #expect(MediaSeekStep.off.backwardSymbol == nil)
        #expect(MediaSeekStep.off.forwardSymbol == nil)
        #expect(!MediaSeekStep.off.title.isEmpty)

        for step in MediaSeekStep.allCases where step != .off {
            let seconds = step.seconds
            #expect(seconds != nil && (seconds ?? 0) > 0)
            if let seconds {
                #expect(step.backwardSymbol == "gobackward.\(seconds)")
                #expect(step.forwardSymbol == "goforward.\(seconds)")
            }
            #expect(!step.title.isEmpty)
        }
    }
}
