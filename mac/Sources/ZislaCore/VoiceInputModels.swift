import Foundation

/// How voice input is triggered.
public enum VoiceInputMode: String, Codable, CaseIterable, Sendable {
    /// Press the hotkey once to start recording; press again to stop.
    case toggle
    /// Hold the hotkey to speak; release to stop.
    case pushToTalk

    public var displayName: String {
        switch self {
        case .toggle: "切换模式"
        case .pushToTalk: "按住说话"
        }
    }

    public var detail: String {
        switch self {
        case .toggle: "按下快捷键开始录音，再按一次结束"
        case .pushToTalk: "按住快捷键说话，松开结束"
        }
    }
}

/// Selects whether voice input captures microphone audio, lip motion, or both.
public enum VoiceInputRecognitionMode: String, Codable, CaseIterable, Sendable {
    case audioAndLip
    case voiceOnly
    case lipOnly

    public var displayName: String {
        switch self {
        case .audioAndLip: "音频与唇读"
        case .voiceOnly: "仅语音"
        case .lipOnly: "仅唇读"
        }
    }

    public var shortcutTitle: String {
        switch self {
        case .audioAndLip: "组合识别快捷键"
        case .voiceOnly: "单独语音快捷键"
        case .lipOnly: "单独唇读快捷键"
        }
    }
}

public struct VoiceInputBinding: Equatable, Sendable {
    public let label: String
    public let hotkey: VoiceInputHotkeyPreset
    public let mode: VoiceInputRecognitionMode
    public let translates: Bool

    public init(
        label: String,
        hotkey: VoiceInputHotkeyPreset,
        mode: VoiceInputRecognitionMode,
        translates: Bool = false
    ) {
        self.label = label
        self.hotkey = hotkey
        self.mode = mode
        self.translates = translates
    }
}

/// Target languages available for direct voice-to-translation output.
public enum VoiceTranslationTargetLanguage: String, Codable, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case simplifiedChinese = "zh-Hans"
    case traditionalChinese = "zh-Hant"
    case japanese = "ja"
    case korean = "ko"
    case french = "fr"
    case german = "de"
    case spanish = "es"
    case italian = "it"
    case brazilianPortuguese = "pt-BR"
    case russian = "ru"
    case arabic = "ar"
    case dutch = "nl"
    case thai = "th"
    case indonesian = "id"
    case vietnamese = "vi"
    case turkish = "tr"

    public var id: String { rawValue }

    /// Endonym for pickers and history badges so language names stay recognizable across UI locales.
    public var nativeDisplayName: String {
        switch self {
        case .english: "English"
        case .simplifiedChinese: "简体中文"
        case .traditionalChinese: "繁體中文"
        case .japanese: "日本語"
        case .korean: "한국어"
        case .french: "Français"
        case .german: "Deutsch"
        case .spanish: "Español"
        case .italian: "Italiano"
        case .brazilianPortuguese: "Português (Brasil)"
        case .russian: "Русский"
        case .arabic: "العربية"
        case .dutch: "Nederlands"
        case .thai: "ไทย"
        case .indonesian: "Bahasa Indonesia"
        case .vietnamese: "Tiếng Việt"
        case .turkish: "Türkçe"
        }
    }

    /// Compact language-neutral code shown inside collapsed Dynamic Island badges.
    public var shortCode: String {
        switch self {
        case .english: "EN"
        case .simplifiedChinese: "ZH"
        case .traditionalChinese: "ZH-TW"
        case .japanese: "JA"
        case .korean: "KO"
        case .french: "FR"
        case .german: "DE"
        case .spanish: "ES"
        case .italian: "IT"
        case .brazilianPortuguese: "PT"
        case .russian: "RU"
        case .arabic: "AR"
        case .dutch: "NL"
        case .thai: "TH"
        case .indonesian: "ID"
        case .vietnamese: "VI"
        case .turkish: "TR"
        }
    }

    /// Explicit English language name passed as JSON data to translation prompts.
    public var promptLanguageName: String {
        switch self {
        case .english: "English"
        case .simplifiedChinese: "Simplified Chinese"
        case .traditionalChinese: "Traditional Chinese"
        case .japanese: "Japanese"
        case .korean: "Korean"
        case .french: "French"
        case .german: "German"
        case .spanish: "Spanish"
        case .italian: "Italian"
        case .brazilianPortuguese: "Brazilian Portuguese"
        case .russian: "Russian"
        case .arabic: "Arabic"
        case .dutch: "Dutch"
        case .thai: "Thai"
        case .indonesian: "Indonesian"
        case .vietnamese: "Vietnamese"
        case .turkish: "Turkish"
        }
    }

    /// Language code accepted by `ClipboardTranslationService` and Apple's Translation framework.
    public var translationServiceCode: String {
        switch self {
        case .simplifiedChinese: "zh-CN"
        case .traditionalChinese: "zh-TW"
        default: rawValue
        }
    }
}

/// Post-processing tone and formatting preset applied to a matched frontmost app.
public enum VoiceAppStylePreset: String, Codable, CaseIterable, Identifiable, Sendable {
    case defaultFaithful
    case casualChat
    case formalEmail
    case technicalCode
    case conciseNote
    case custom

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .defaultFaithful: "默认忠实"
        case .casualChat: "轻松聊天"
        case .formalEmail: "正式邮件"
        case .technicalCode: "技术代码"
        case .conciseNote: "精简笔记"
        case .custom: "自定义"
        }
    }

    public var detailKey: String {
        switch self {
        case .defaultFaithful: "保持现有忠实清理，不额外调整语气"
        case .casualChat: "语气自然轻松，去掉多余停顿词，适合即时聊天"
        case .formalEmail: "措辞礼貌清晰、结构规整，适合邮件与正式沟通"
        case .technicalCode: "优先保留英文术语、标识符、命令、路径与数字写法"
        case .conciseNote: "精简重复口语并保持要点清晰，适合记录笔记"
        case .custom: "使用自定义偏好提示（不超过 300 字）"
        }
    }
}

/// Per-app post-processing style rule matched by frontmost bundle identifier at recording start.
public struct VoiceAppStyleRule: Codable, Equatable, Identifiable, Sendable {
    public static let maxCustomInstructionLength = 300

    public var id: UUID
    public var bundleIdentifier: String
    public var appName: String
    public var preset: VoiceAppStylePreset
    public var customInstruction: String?
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        bundleIdentifier: String,
        appName: String,
        preset: VoiceAppStylePreset = .defaultFaithful,
        customInstruction: String? = nil,
        isEnabled: Bool = true
    ) {
        self.id = id
        self.bundleIdentifier = bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines)
        self.appName = appName.trimmingCharacters(in: .whitespacesAndNewlines)
        self.preset = preset
        self.customInstruction = Self.normalizedCustomInstruction(customInstruction)
        self.isEnabled = isEnabled
    }

    public static func normalizedCustomInstruction(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxCustomInstructionLength))
    }

    private enum CodingKeys: String, CodingKey {
        case id
        case bundleIdentifier
        case appName
        case preset
        case customInstruction
        case isEnabled
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        bundleIdentifier = try container.decode(String.self, forKey: .bundleIdentifier)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        appName = try container.decode(String.self, forKey: .appName)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        preset = try container.decodeIfPresent(VoiceAppStylePreset.self, forKey: .preset) ?? .defaultFaithful
        customInstruction = Self.normalizedCustomInstruction(
            try container.decodeIfPresent(String.self, forKey: .customInstruction)
        )
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }
}

/// Physical modifier key position, used to distinguish left and right keys of the same type on the keyboard.
public enum VoiceInputModifier: String, Codable, CaseIterable, Hashable, Sendable {
    case leftControl
    case rightControl
    case leftOption
    case rightOption
    case leftCommand
    case rightCommand
    case leftShift
    case rightShift

    /// macOS virtual key code (see Events.h).
    public var keyCode: UInt32 {
        switch self {
        case .leftCommand: 55
        case .rightCommand: 54
        case .leftShift: 56
        case .rightShift: 60
        case .leftOption: 58
        case .rightOption: 61
        case .leftControl: 59
        case .rightControl: 62
        }
    }

    public var carbonModifier: UInt32 {
        switch self {
        case .leftCommand, .rightCommand: 0x0100
        case .leftShift, .rightShift: 0x0200
        case .leftOption, .rightOption: 0x0800
        case .leftControl, .rightControl: 0x1000
        }
    }

    public var displayName: String {
        switch self {
        case .leftControl: "左⌃"
        case .rightControl: "右⌃"
        case .leftOption: "左⌥"
        case .rightOption: "右⌥"
        case .leftCommand: "左⌘"
        case .rightCommand: "右⌘"
        case .leftShift: "左⇧"
        case .rightShift: "右⇧"
        }
    }

    public init?(keyCode: UInt32) {
        guard let modifier = Self.allCases.first(where: { $0.keyCode == keyCode }) else {
            return nil
        }
        self = modifier
    }
}

/// Global hotkey for voice input; the user can record any modifier-key combination.
///
/// Backward-compatible with legacy JSON that stores a single string `"optionSpace"` / `"controlSpace"` / `"commandShiftV"`;
/// new encoding stores virtual key code, Carbon modifier mask, display key name, and optional left/right modifier side in structured fields.
public struct VoiceInputHotkeyPreset: Codable, Equatable, Sendable {
    /// Carbon virtual key code (see Events.h).
    public let keyCode: UInt32
    public let additionalKeyCode: UInt32?
    /// Carbon modifier mask (see Events.h).
    public let carbonModifiers: UInt32
    /// Display name of the primary key (without modifier symbols).
    public let keyDisplayName: String
    /// When non-nil, requires each physical modifier key to match exactly; `nil` preserves legacy generic-modifier semantics.
    public let modifierSides: Set<VoiceInputModifier>?

    public init(
        keyCode: UInt32,
        carbonModifiers: UInt32,
        keyDisplayName: String,
        modifierSides: Set<VoiceInputModifier>? = nil,
        additionalKeyCode: UInt32? = nil
    ) {
        self.keyCode = keyCode
        self.additionalKeyCode = additionalKeyCode
        self.carbonModifiers = modifierSides.map(Self.carbonModifiers(for:)) ?? carbonModifiers
        self.keyDisplayName = keyDisplayName
        self.modifierSides = modifierSides
    }

    public static let rightOption = Self(
        keyCode: VoiceInputModifier.rightOption.keyCode, carbonModifiers: 0,
        keyDisplayName: "R⌥", modifierSides: [.rightOption]
    )
    public static let rightOptionL = Self(keyCode: 37, carbonModifiers: 0, keyDisplayName: "L", modifierSides: [.rightOption])
    public static let rightOptionM = Self(keyCode: 46, carbonModifiers: 0, keyDisplayName: "M", modifierSides: [.rightOption])
    public static let rightOptionLM = Self(
        keyCode: rightOptionL.keyCode, carbonModifiers: 0, keyDisplayName: "L + M",
        modifierSides: [.rightOption], additionalKeyCode: rightOptionM.keyCode
    )

    public var voiceOptionKeys: Set<UInt32>? {
        guard modifierSides == [.rightOption] else { return nil }
        if isModifierOnly { return [] }
        if let additionalKeyCode { return [keyCode, additionalKeyCode] }
        return [keyCode]
    }

    /// ⌥ Space
    public static let optionSpace = VoiceInputHotkeyPreset(
        keyCode: 49, // kVK_Space
        carbonModifiers: 0x0800, // optionKey
        keyDisplayName: "Space"
    )

    /// ⌥ T
    public static let optionT = VoiceInputHotkeyPreset(
        keyCode: 17, // kVK_ANSI_T
        carbonModifiers: 0x0800, // optionKey
        keyDisplayName: "T"
    )

    /// ⌃ Space
    public static let controlSpace = VoiceInputHotkeyPreset(
        keyCode: 49, // kVK_Space
        carbonModifiers: 0x1000, // controlKey
        keyDisplayName: "Space"
    )

    /// ⌘⇧ V
    public static let commandShiftV = VoiceInputHotkeyPreset(
        keyCode: 9, // kVK_ANSI_V
        carbonModifiers: 0x0100 | 0x0200, // cmdKey | shiftKey
        keyDisplayName: "V"
    )

    /// Default list available on the settings page (compatible with the old enum `CaseIterable` contract).
    public static var allCases: [VoiceInputHotkeyPreset] {
        [.optionSpace, .controlSpace, .commandShiftV]
    }

    /// Displays modifier keys + primary key name using standard macOS menu symbols.
    public var displayName: String {
        if isModifierOnly, let modifier = modifierSides?.first {
            return modifier.displayName
        }
        let symbols = Self.modifierSymbols(carbonModifiers: carbonModifiers)
        return symbols.isEmpty ? keyDisplayName : "\(symbols) \(keyDisplayName)"
    }

    public var requiresInputMonitoring: Bool {
        isModifierOnly || additionalKeyCode != nil
    }

    /// Carbon registers conventional shortcuts by key code and modifier mask; display text and
    /// physical modifier-side metadata do not make an otherwise identical registration distinct.
    public func conflicts(with other: VoiceInputHotkeyPreset) -> Bool {
        keyCode == other.keyCode && additionalKeyCode == other.additionalKeyCode && carbonModifiers == other.carbonModifiers
    }

    /// A standalone modifier key has no ordinary keyDown event; it must be triggered by flagsChanged.
    public var isModifierOnly: Bool {
        guard let modifierSides, modifierSides.count == 1, let modifier = modifierSides.first else {
            return false
        }
        return modifier.keyCode == keyCode
    }

    /// Checks whether the primary key and currently pressed physical modifiers exactly match the recorded value.
    public func matches(keyCode: UInt32, modifierSides: Set<VoiceInputModifier>) -> Bool {
        guard self.keyCode == keyCode, let requiredModifierSides = self.modifierSides else {
            return false
        }
        return requiredModifierSides == modifierSides
    }

    public static func carbonModifiers(for modifierSides: Set<VoiceInputModifier>) -> UInt32 {
        modifierSides.reduce(0) { $0 | $1.carbonModifier }
    }

    /// macOS-style modifier symbol string (⌃⌥⇧⌘).
    public static func modifierSymbols(carbonModifiers: UInt32) -> String {
        var symbols = ""
        if carbonModifiers & 0x1000 != 0 { symbols += "⌃" } // controlKey
        if carbonModifiers & 0x0800 != 0 { symbols += "⌥" } // optionKey
        if carbonModifiers & 0x0100 != 0 { symbols += "⌘" } // cmdKey
        if carbonModifiers & 0x0200 != 0 { symbols += "⇧" } // shiftKey
        return symbols
    }

    private enum CodingKeys: String, CodingKey {
        case keyCode
        case additionalKeyCode
        case carbonModifiers
        case keyDisplayName
        case modifierSides
    }

    private enum LegacyName: String {
        case optionSpace
        case controlSpace
        case commandShiftV
    }

    public init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(),
           let raw = try? single.decode(String.self) {
            switch LegacyName(rawValue: raw) {
            case .optionSpace:
                self = .optionSpace
            case .controlSpace:
                self = .controlSpace
            case .commandShiftV:
                self = .commandShiftV
            case .none:
                throw DecodingError.dataCorruptedError(
                    in: single,
                    debugDescription: "Unknown VoiceInputHotkeyPreset legacy value: \(raw)"
                )
            }
            return
        }

        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyCode = try container.decode(UInt32.self, forKey: .keyCode)
        additionalKeyCode = try container.decodeIfPresent(UInt32.self, forKey: .additionalKeyCode)
        carbonModifiers = try container.decode(UInt32.self, forKey: .carbonModifiers)
        keyDisplayName = try container.decode(String.self, forKey: .keyDisplayName)
        modifierSides = try container.decodeIfPresent(
            Set<VoiceInputModifier>.self,
            forKey: .modifierSides
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(keyCode, forKey: .keyCode)
        try container.encodeIfPresent(additionalKeyCode, forKey: .additionalKeyCode)
        try container.encode(carbonModifiers, forKey: .carbonModifiers)
        try container.encode(keyDisplayName, forKey: .keyDisplayName)
        try container.encodeIfPresent(modifierSides, forKey: .modifierSides)
    }
}

/// Model discovery state, used by the settings page to display connection test progress and results.
public enum VoiceModelDiscoveryState: Equatable, Sendable {
    case idle
    case testing
    case success(Int)
    case failed(String)

    public var isTesting: Bool {
        if case .testing = self { return true }
        return false
    }
}
