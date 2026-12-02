public enum ClipboardPasteQueueShortcut {
    public static let defaultHotkey = VoiceInputHotkeyPreset(
        keyCode: 35, carbonModifiers: 0x1300, keyDisplayName: "P"
    )

    public static func allows(_ hotkey: VoiceInputHotkeyPreset) -> Bool {
        // Leave Control-Option to VoiceOver and omit the Finder and Terminal shortcuts on T and C.
        let letters: Set<UInt32> = [0, 1, 2, 3, 4, 5, 6, 7, 9, 11, 12, 13, 14, 15, 16, 31, 32, 34, 35, 37, 38, 40, 45, 46]
        return hotkey.carbonModifiers == 0x1300 && letters.contains(hotkey.keyCode)
    }
}
