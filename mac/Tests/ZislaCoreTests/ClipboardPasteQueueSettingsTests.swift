import Foundation
import Testing

@testable import ZislaCore

struct ClipboardPasteQueueSettingsTests {
    @Test
    func oldSettingsKeepQueueOffAndPreserveExistingClipboardSettings() throws {
        let legacy = Data(#"{"clipboardHistoryEnabled":false,"clipboardDetectionEnabled":true,"clipboardAssistantEnabled":false}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(!settings.clipboardPasteQueueEnabled)
        #expect(settings.clipboardPasteQueueHotkey(for: .toggleCollection) == .init(keyCode: 2, carbonModifiers: 0x1300, keyDisplayName: "D"))
        #expect(settings.clipboardPasteQueueHotkey(for: .pasteNext) == .init(keyCode: 35, carbonModifiers: 0x1300, keyDisplayName: "P"))
        #expect(settings.clipboardPasteQueueHotkey(for: .clear) == .init(keyCode: 15, carbonModifiers: 0x1300, keyDisplayName: "R"))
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
        #expect(settings.clipboardPasteQueueToggleHotkey == ClipboardPasteQueueShortcut.defaultToggleHotkey)
        #expect(settings.clipboardPasteQueueClearHotkey == ClipboardPasteQueueShortcut.defaultClearHotkey)
    }

    @Test(arguments: [true, false])
    func legacyCollectionPrefersStartThenFallsBackToStop(hasStart: Bool) throws {
        let start = VoiceInputHotkeyPreset(keyCode: 1, carbonModifiers: 0x1300, keyDisplayName: "S")
        let stop = VoiceInputHotkeyPreset(keyCode: 3, carbonModifiers: 0x1300, keyDisplayName: "F")
        let clear = VoiceInputHotkeyPreset(keyCode: 7, carbonModifiers: 0x1300, keyDisplayName: "X")
        var legacy = ["clipboardPasteQueueStopHotkey": stop, "clipboardPasteQueueClearHotkey": clear]
        if hasStart { legacy["clipboardPasteQueueStartHotkey"] = start }

        let settings = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(legacy))

        #expect(settings.clipboardPasteQueueHotkey(for: .toggleCollection) == (hasStart ? start : stop))
        #expect(settings.clipboardPasteQueueHotkey(for: .clear) == clear)
    }

    @Test(arguments: [ClipboardPasteQueueShortcutAction.toggleCollection, .clear])
    func migratedDefaultsDoNotDisplaceAnExistingShortcut(action: ClipboardPasteQueueShortcutAction) throws {
        let saved = try #require(FeatureSettings.default.clipboardPasteQueueHotkey(for: action))
        let legacy = ["clipboardPasteQueueHotkey": saved]

        let settings = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(legacy))

        #expect(settings.clipboardPasteQueueHotkey(for: action) == nil)
        #expect(settings.clipboardPasteQueueHotkey(for: .pasteNext) == saved)
    }

    @Test
    func roundTripsEnabledQueueAndAllThreeShortcuts() throws {
        var settings = FeatureSettings.default
        settings.clipboardPasteQueueEnabled = true
        let toggle = VoiceInputHotkeyPreset(keyCode: 1, carbonModifiers: 0x1300, keyDisplayName: "S")
        let pasteNext = VoiceInputHotkeyPreset(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")
        let clear = VoiceInputHotkeyPreset(keyCode: 7, carbonModifiers: 0x1300, keyDisplayName: "X")
        settings.setClipboardPasteQueueHotkey(toggle, for: .toggleCollection)
        settings.setClipboardPasteQueueHotkey(pasteNext, for: .pasteNext)
        settings.setClipboardPasteQueueHotkey(clear, for: .clear)

        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardPasteQueueEnabled)
        #expect(restored.clipboardPasteQueueHotkey(for: .toggleCollection) == toggle)
        #expect(restored.clipboardPasteQueueHotkey(for: .pasteNext) == pasteNext)
        #expect(restored.clipboardPasteQueueHotkey(for: .clear) == clear)
    }

    @Test(arguments: ClipboardPasteQueueShortcutAction.allCases)
    func explicitlyClearedShortcutsSurvivePersistence(action: ClipboardPasteQueueShortcutAction) throws {
        var settings = FeatureSettings.default
        #expect(settings.clipboardPasteQueueHotkey(for: action) != nil)
        settings.setClipboardPasteQueueHotkey(nil, for: action)
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardPasteQueueHotkey(for: action) == nil)
    }

    @Test
    func preservesExplicitNullInLegacyQueueSettings() throws {
        let legacy = Data(#"{"clipboardPasteQueueHotkey":null,"clipboardPasteQueueClearHotkey":null}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(settings.clipboardPasteQueueHotkey(for: .pasteNext) == nil)
        #expect(settings.clipboardPasteQueueHotkey(for: .clear) == nil)
    }

    @Test
    func rejectsCommonClipboardAndSystemShortcuts() {
        for action in ClipboardPasteQueueShortcutAction.allCases {
            let hotkey = FeatureSettings.default.clipboardPasteQueueHotkey(for: action)
            #expect(hotkey.map(ClipboardPasteQueueShortcut.allows) == true)
        }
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
