import Foundation
import Testing
import ZislaCore

struct CommandPaletteSettingsTests {
    @Test
    func missingSettingsEnableThePaletteAndUseCommandShiftS() throws {
        let old = try JSONDecoder().decode(
            FeatureSettings.self, from: Data(#"{"mediaEnabled":false,"clipboardAssistantEnabled":true}"#.utf8)
        )
        #expect(FeatureSettings.default.commandPaletteEnabled)
        #expect(old.commandPaletteEnabled)
        #expect(!old.commandPaletteAppleShortcutsEnabled)
        #expect(old.commandPaletteHotkey == FeatureSettings.default.commandPaletteHotkey)
        #expect(old.commandPaletteHotkey == VoiceInputHotkeyPreset(
            keyCode: 1, carbonModifiers: 0x0100 | 0x0200, keyDisplayName: "S"
        ))
        #expect(old.commandPaletteHotkey.displayName == "⌘⇧ S")
        #expect(!old.mediaEnabled)
        #expect(old.clipboardAssistantEnabled)
    }

    @Test(arguments: [false, true], [0x0100, 0x0100 | 0x0800])
    func explicitChoicesAndPreviousShortcutsSurviveUpgradeAndRoundTrip(enabled: Bool, modifiers: Int) throws {
        let hotkey = VoiceInputHotkeyPreset(keyCode: 40, carbonModifiers: UInt32(modifiers), keyDisplayName: "K")
        let encodedHotkey = try JSONSerialization.jsonObject(with: JSONEncoder().encode(hotkey))
        let data = try JSONSerialization.data(withJSONObject: [
            "commandPaletteEnabled": enabled,
            "commandPaletteAppleShortcutsEnabled": !enabled,
            "commandPaletteHotkey": encodedHotkey,
            "mediaEnabled": false,
        ])
        let old = try JSONDecoder().decode(FeatureSettings.self, from: data)
        #expect(old.commandPaletteEnabled == enabled)
        #expect(old.commandPaletteHotkey == hotkey)
        #expect(old.commandPaletteAppleShortcutsEnabled == !enabled)
        #expect(!old.mediaEnabled)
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
