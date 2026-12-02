import Carbon.HIToolbox
import ZislaCore

enum CommandPaletteHotkey: Equatable {
    case disabled
    case available(VoiceInputHotkeyPreset)
    case invalid
    case conflict(String)

    @MainActor
    init(settings: FeatureSettings, candidate: VoiceInputHotkeyPreset? = nil) {
        guard settings.commandPaletteEnabled || candidate != nil else {
            self = .disabled
            return
        }
        let hotkey = candidate ?? settings.commandPaletteHotkey
        let modifiers = UInt32(cmdKey | controlKey | optionKey)
        guard hotkey.carbonModifiers & modifiers != 0,
              VoiceInputModifier(keyCode: hotkey.keyCode) == nil
        else {
            self = .invalid
            return
        }

        // Keep saved shortcuts free when an existing feature is switched back on.
        var reserved = settings
        reserved.screenRecordingEnabled = true
        reserved.screenshotEnabled = true
        reserved.voiceInputEnabled = true
        reserved.clipboardAssistantEnabled = true
        if let name = reserved.recordingShortcutConflict(for: hotkey) {
            self = .conflict(name)
        } else if let action = SettingsView.conflictingScreenshotAction(forGlobalHotkey: hotkey, in: reserved) {
            self = .conflict(action.name)
        } else if hotkey.conflicts(with: settings.contextNoteHoldHotkey) {
            self = .conflict("位置便签")
        } else if ClipboardAssistantController.numberedActionHotkeys.contains(where: { hotkey.conflicts(with: $0) }) {
            self = .conflict("快捷操作")
        } else {
            self = .available(hotkey)
        }
    }
}
