import Foundation
import Testing
import ZislaCore

struct CommandPaletteSettingsTests {
    @Test
    func oldSettingsRemainDisabledAndTheIndependentShortcutRoundTrips() throws {
        let old = try JSONDecoder().decode(
            FeatureSettings.self, from: Data(#"{"mediaEnabled":false,"clipboardAssistantEnabled":true}"#.utf8)
        )
        #expect(!old.commandPaletteEnabled)
        #expect(!old.commandPaletteAppleShortcutsEnabled)
        #expect(old.commandPaletteHotkey == FeatureSettings.default.commandPaletteHotkey)
        #expect(old.commandPaletteHotkey.displayName == "⌥⌘ K")
        #expect(!old.mediaEnabled)
        #expect(old.clipboardAssistantEnabled)

        let hotkey = VoiceInputHotkeyPreset(keyCode: 40, carbonModifiers: 0x0100, keyDisplayName: "K")
        for enabled in [true, false] {
            var updated = old
            updated.commandPaletteEnabled = enabled
            updated.commandPaletteAppleShortcutsEnabled = !enabled
            updated.commandPaletteHotkey = hotkey
            let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(updated))
            #expect(restored == updated)
            #expect(restored.commandPaletteEnabled == enabled)
            #expect(restored.commandPaletteAppleShortcutsEnabled == !enabled)
            #expect(restored.commandPaletteHotkey == hotkey)
        }
    }
}
