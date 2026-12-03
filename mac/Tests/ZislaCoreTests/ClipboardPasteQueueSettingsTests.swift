import Foundation
import Testing

@testable import ZislaCore

struct ClipboardPasteQueueSettingsTests {
    @Test
    func oldSettingsKeepQueueOffAndPreserveExistingClipboardSettings() throws {
        let legacy = Data(#"{"clipboardHistoryEnabled":false,"clipboardDetectionEnabled":true,"clipboardAssistantEnabled":false}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(!settings.clipboardPasteQueueEnabled)
        #expect(settings.clipboardPasteQueueStartHotkey == nil)
        #expect(settings.clipboardPasteQueueStopHotkey == nil)
        #expect(settings.clipboardPasteQueueHotkey == ClipboardPasteQueueShortcut.defaultHotkey)
        #expect(settings.clipboardPasteQueueClearHotkey == nil)
        #expect(!settings.clipboardHistoryEnabled)
        #expect(settings.clipboardDetectionEnabled)
        #expect(!settings.clipboardAssistantEnabled)
    }

    @Test
    func legacyPayloadWithSavedPasteNextHotkeyPreservesIt() throws {
        let saved = VoiceInputHotkeyPreset(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")
        let encodedHotkey = String(decoding: try JSONEncoder().encode(saved), as: UTF8.self)
        let legacy = Data(#"{"clipboardPasteQueueEnabled":true,"clipboardPasteQueueHotkey":\#(encodedHotkey)}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(settings.clipboardPasteQueueEnabled)
        #expect(settings.clipboardPasteQueueHotkey == saved)
        #expect(settings.clipboardPasteQueueStartHotkey == nil)
        #expect(settings.clipboardPasteQueueStopHotkey == nil)
        #expect(settings.clipboardPasteQueueClearHotkey == nil)
    }

    @Test
    func roundTripsEnabledQueueAndAllFourShortcuts() throws {
        var settings = FeatureSettings.default
        settings.clipboardPasteQueueEnabled = true
        let start = VoiceInputHotkeyPreset(keyCode: 1, carbonModifiers: 0x1300, keyDisplayName: "S")
        let stop = VoiceInputHotkeyPreset(keyCode: 3, carbonModifiers: 0x1300, keyDisplayName: "F")
        let pasteNext = VoiceInputHotkeyPreset(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")
        let clear = VoiceInputHotkeyPreset(keyCode: 7, carbonModifiers: 0x1300, keyDisplayName: "X")
        settings.setClipboardPasteQueueHotkey(start, for: .start)
        settings.setClipboardPasteQueueHotkey(stop, for: .stop)
        settings.setClipboardPasteQueueHotkey(pasteNext, for: .pasteNext)
        settings.setClipboardPasteQueueHotkey(clear, for: .clear)

        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardPasteQueueEnabled)
        #expect(restored.clipboardPasteQueueHotkey(for: .start) == start)
        #expect(restored.clipboardPasteQueueHotkey(for: .stop) == stop)
        #expect(restored.clipboardPasteQueueHotkey(for: .pasteNext) == pasteNext)
        #expect(restored.clipboardPasteQueueHotkey(for: .clear) == clear)
    }

    @Test
    func explicitlyClearedPasteNextShortcutSurvivesPersistence() throws {
        var settings = FeatureSettings.default
        settings.setClipboardPasteQueueHotkey(nil, for: .pasteNext)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardPasteQueueHotkey == nil)

        let explicitNull = Data(#"{"clipboardPasteQueueHotkey":null}"#.utf8)
        let decodedNull = try JSONDecoder().decode(FeatureSettings.self, from: explicitNull)
        #expect(decodedNull.clipboardPasteQueueHotkey == nil)
    }

    @Test
    func rejectsCommonClipboardAndSystemShortcuts() {
        #expect(ClipboardPasteQueueShortcut.allows(ClipboardPasteQueueShortcut.defaultHotkey))
        #expect(ClipboardPasteQueueShortcut.allows(.init(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 9, carbonModifiers: 0x1900, keyDisplayName: "V")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 17, carbonModifiers: 0x1300, keyDisplayName: "T")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 8, carbonModifiers: 0x1300, keyDisplayName: "C")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 9, carbonModifiers: 0x0100, keyDisplayName: "V")))
        #expect(!ClipboardPasteQueueShortcut.allows(.commandShiftV))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 9, carbonModifiers: 0x0B00, keyDisplayName: "V")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 20, carbonModifiers: 0x1300, keyDisplayName: "3")))
        #expect(!ClipboardPasteQueueShortcut.allows(.init(keyCode: 49, carbonModifiers: 0x1900, keyDisplayName: "Space")))
    }
}
