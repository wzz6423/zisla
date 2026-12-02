import Foundation
import Testing

@testable import ZislaCore

struct ClipboardPasteQueueSettingsTests {
    @Test
    func oldSettingsKeepQueueOffAndPreserveExistingClipboardSettings() throws {
        let legacy = Data(#"{"clipboardHistoryEnabled":false,"clipboardDetectionEnabled":true,"clipboardAssistantEnabled":false}"#.utf8)
        let settings = try JSONDecoder().decode(FeatureSettings.self, from: legacy)
        #expect(!settings.clipboardPasteQueueEnabled)
        #expect(settings.clipboardPasteQueueHotkey == ClipboardPasteQueueShortcut.defaultHotkey)
        #expect(!settings.clipboardHistoryEnabled)
        #expect(settings.clipboardDetectionEnabled)
        #expect(!settings.clipboardAssistantEnabled)
    }

    @Test
    func roundTripsEnabledQueueAndItsShortcut() throws {
        var settings = FeatureSettings.default
        settings.clipboardPasteQueueEnabled = true
        settings.clipboardPasteQueueHotkey = .init(keyCode: 37, carbonModifiers: 0x1300, keyDisplayName: "L")
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(restored.clipboardPasteQueueEnabled)
        #expect(restored.clipboardPasteQueueHotkey == settings.clipboardPasteQueueHotkey)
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
