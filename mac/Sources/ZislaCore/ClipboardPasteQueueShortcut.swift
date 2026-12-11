public enum ClipboardPasteQueueShortcutAction: String, CaseIterable, Identifiable, Sendable {
    case toggleCollection
    case pasteNext
    case clear

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .toggleCollection: "开始或停止收集"
        case .pasteNext: "粘贴下一项"
        case .clear: "清空队列"
        }
    }

    public var symbol: String {
        switch self {
        case .toggleCollection: "tray.and.arrow.down"
        case .pasteNext: "doc.on.clipboard"
        case .clear: "trash"
        }
    }

    public var keyPath: WritableKeyPath<FeatureSettings, VoiceInputHotkeyPreset?> {
        switch self {
        case .toggleCollection: \.clipboardPasteQueueToggleHotkey
        case .pasteNext: \.clipboardPasteQueueHotkey
        case .clear: \.clipboardPasteQueueClearHotkey
        }
    }
}

public enum ClipboardPasteQueueShortcut {
    public static let defaultToggleHotkey = VoiceInputHotkeyPreset(
        keyCode: 2, carbonModifiers: 0x1300, keyDisplayName: "D"
    )
    public static let defaultHotkey = VoiceInputHotkeyPreset(
        keyCode: 35, carbonModifiers: 0x1300, keyDisplayName: "P"
    )

    public static let defaultClearHotkey = VoiceInputHotkeyPreset(
        keyCode: 15, carbonModifiers: 0x1300, keyDisplayName: "R"
    )

    public static func allows(_ hotkey: VoiceInputHotkeyPreset) -> Bool {
        // Leave Control-Option to VoiceOver and omit the Finder and Terminal shortcuts on T and C.
        let letters: Set<UInt32> = [0, 1, 2, 3, 4, 5, 6, 7, 9, 11, 12, 13, 14, 15, 16, 31, 32, 34, 35, 37, 38, 40, 45, 46]
        return hotkey.carbonModifiers == 0x1300 && letters.contains(hotkey.keyCode)
    }
}

public extension FeatureSettings {
    func clipboardPasteQueueHotkey(for action: ClipboardPasteQueueShortcutAction) -> VoiceInputHotkeyPreset? {
        self[keyPath: action.keyPath]
    }

    mutating func setClipboardPasteQueueHotkey(
        _ hotkey: VoiceInputHotkeyPreset?,
        for action: ClipboardPasteQueueShortcutAction
    ) {
        self[keyPath: action.keyPath] = hotkey
    }
}
