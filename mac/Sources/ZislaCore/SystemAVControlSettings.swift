import Foundation

public enum SystemAVHUDStyle: String, CaseIterable, Codable, Sendable {
    case collapsed
    case compactExpanded

    public var titleKey: String {
        switch self {
        case .collapsed: "收起态"
        case .compactExpanded: "小展开"
        }
    }
}

public struct SystemAVControlSettings: Codable, Equatable, Sendable {
    public var outputVolumeEnabled: Bool
    public var displayBrightnessEnabled: Bool
    public var microphoneMuteEnabled: Bool
    public var microphoneNoticeEnabled: Bool
    public var cameraNoticeEnabled: Bool
    public var replacesSystemHUD: Bool
    public var keyboardBacklightHUDEnabled: Bool
    public var capsLockHUDEnabled: Bool
    public var externalDisplayControlsEnabled: Bool
    public var hudStyle: SystemAVHUDStyle = .collapsed
    public var microphoneMuteShortcut = Self.defaultMicrophoneMuteShortcut

    public static let defaultMicrophoneMuteShortcut = VoiceInputHotkeyPreset(
        keyCode: 46, carbonModifiers: 0x0100 | 0x0800 | 0x1000, keyDisplayName: "M"
    )

    public init(enabled: Bool = true) {
        outputVolumeEnabled = enabled
        displayBrightnessEnabled = enabled
        microphoneMuteEnabled = enabled
        microphoneNoticeEnabled = enabled
        cameraNoticeEnabled = enabled
        replacesSystemHUD = enabled
        keyboardBacklightHUDEnabled = enabled
        capsLockHUDEnabled = enabled
        externalDisplayControlsEnabled = enabled
    }

    private enum CodingKeys: String, CodingKey {
        case outputVolumeEnabled, displayBrightnessEnabled, microphoneMuteEnabled, microphoneNoticeEnabled, cameraNoticeEnabled
        case replacesSystemHUD, keyboardBacklightHUDEnabled, capsLockHUDEnabled, externalDisplayControlsEnabled
        case hudStyle, microphoneMuteShortcut
    }

    public init(from decoder: Decoder) throws {
        self.init()
        let values = try decoder.container(keyedBy: CodingKeys.self)
        outputVolumeEnabled = try values.decodeIfPresent(Bool.self, forKey: .outputVolumeEnabled) ?? outputVolumeEnabled
        displayBrightnessEnabled = try values.decodeIfPresent(Bool.self, forKey: .displayBrightnessEnabled) ?? displayBrightnessEnabled
        microphoneMuteEnabled = try values.decodeIfPresent(Bool.self, forKey: .microphoneMuteEnabled) ?? microphoneMuteEnabled
        microphoneNoticeEnabled = try values.decodeIfPresent(Bool.self, forKey: .microphoneNoticeEnabled) ?? microphoneNoticeEnabled
        cameraNoticeEnabled = try values.decodeIfPresent(Bool.self, forKey: .cameraNoticeEnabled) ?? cameraNoticeEnabled
        replacesSystemHUD = try values.decodeIfPresent(Bool.self, forKey: .replacesSystemHUD) ?? replacesSystemHUD
        keyboardBacklightHUDEnabled = try values.decodeIfPresent(Bool.self, forKey: .keyboardBacklightHUDEnabled) ?? keyboardBacklightHUDEnabled
        capsLockHUDEnabled = try values.decodeIfPresent(Bool.self, forKey: .capsLockHUDEnabled) ?? capsLockHUDEnabled
        externalDisplayControlsEnabled = try values.decodeIfPresent(Bool.self, forKey: .externalDisplayControlsEnabled) ?? externalDisplayControlsEnabled
        hudStyle = try values.decodeIfPresent(SystemAVHUDStyle.self, forKey: .hudStyle) ?? hudStyle
        microphoneMuteShortcut = try values.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .microphoneMuteShortcut) ?? microphoneMuteShortcut
    }
}
