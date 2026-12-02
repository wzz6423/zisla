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
    public var outputVolumeEnabled = false
    public var displayBrightnessEnabled = false
    public var microphoneMuteEnabled = false
    public var microphoneNoticeEnabled = false
    public var cameraNoticeEnabled = false
    public var replacesSystemHUD = false
    public var keyboardBacklightHUDEnabled = false
    public var capsLockHUDEnabled = false
    public var externalDisplayControlsEnabled = false
    public var hudStyle: SystemAVHUDStyle = .collapsed
    public var microphoneMuteShortcut = Self.defaultMicrophoneMuteShortcut

    public static let defaultMicrophoneMuteShortcut = VoiceInputHotkeyPreset(
        keyCode: 46, carbonModifiers: 0x0100 | 0x0800 | 0x1000, keyDisplayName: "M"
    )

    public init() {}
}
