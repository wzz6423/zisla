import Foundation
import Testing
@testable import ZislaCore

struct LockScreenFeatureSettingsTests {
    @Test
    func lockScreenOverlayTogglesHaveSensibleDefaults() {
        let defaults = FeatureSettings.default
        #expect(defaults.lockScreenShowsPomodoro)
        #expect(!defaults.lockScreenShowsAIStatus)
        #expect(defaults.lockScreenShowsBluetoothBatteries)
    }

    @Test(arguments: [
        "{}",
        #"{"lockScreenInfoEnabled":true}"#,
        #"{"lockScreenShowsPomodoro":null,"lockScreenShowsAIStatus":null,"lockScreenShowsBluetoothBatteries":null}"#,
    ])
    func legacyJSONWithoutNewLockScreenKeysUsesDefaults(json: String) throws {
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data(json.utf8))
        #expect(decoded.lockScreenShowsPomodoro)
        #expect(!decoded.lockScreenShowsAIStatus)
        #expect(decoded.lockScreenShowsBluetoothBatteries)
    }

    @Test
    func explicitLockScreenToggleChoicesRoundTrip() throws {
        for showsPomodoro in [false, true] {
            for showsAIStatus in [false, true] {
                for showsBluetooth in [false, true] {
                    let original = FeatureSettings(
                        lockScreenShowsPomodoro: showsPomodoro,
                        lockScreenShowsAIStatus: showsAIStatus,
                        lockScreenShowsBluetoothBatteries: showsBluetooth
                    )
                    let data = try JSONEncoder().encode(original)
                    let decoded = try JSONDecoder().decode(FeatureSettings.self, from: data)
                    #expect(decoded.lockScreenShowsPomodoro == showsPomodoro)
                    #expect(decoded.lockScreenShowsAIStatus == showsAIStatus)
                    #expect(decoded.lockScreenShowsBluetoothBatteries == showsBluetooth)
                }
            }
        }
    }
}
