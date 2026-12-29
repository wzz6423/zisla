import SwiftUI
import ZislaCore
import ZislaKit

struct LumaSettingsView: View {
    @ObservedObject var plugin: AgentChatPlugin
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            shortcutCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(AgentChatPlugin.titleKey))
    }

    var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                AppLocalizedText("快捷键")
                    .font(.system(size: 13))
                    .frame(minHeight: HotkeyRecorder.controlHeight, alignment: .leading)
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        AppLocalizedText("新建对话")
                            .font(.caption)
                            .frame(width: 84, alignment: .leading)
                        HotkeyRecorder(hotkey: Binding(get: { plugin.options.newChatHotkey }, set: { value in
                            if let value { plugin.options.newChatHotkey = value }
                        }))
                    }
                    if let issue = plugin.hotkeyIssue {
                        Text(verbatim: issue)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    HStack(spacing: 10) {
                        AppLocalizedText("应用快照")
                            .font(.caption)
                            .frame(width: 84, alignment: .leading)
                        HStack(spacing: 4) {
                            HotkeyRecorder(hotkey: Binding(
                                get: { plugin.appshotHotkey },
                                set: { plugin.appshotHotkey = $0 }
                            ))
                            if plugin.appshotHotkey != nil {
                                Button {
                                    plugin.appshotHotkey = nil
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(AppLocalization.text("清除快捷键"))
                            }
                        }
                    }
                    Text(verbatim: Self.appshotHotkeyDetail(for: plugin.appshotHotkey))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let issue = plugin.appshotHotkeyIssue {
                        Text(verbatim: issue)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
            in: RoundedRectangle(cornerRadius: 14)
        )
    }

    static func appshotHotkeyDetail(for hotkey: VoiceInputHotkeyPreset?) -> String {
        guard let hotkey else {
            return AppLocalization.text("未配置；点击右侧录制")
        }
        if hotkey.isModifierOnly {
            return AppLocalization.text("连按 %@ 截取最前方应用窗口的截图和文字", hotkey.settingsDisplayName)
        }
        if AgentChatAppshot.isTripleTapHotkey(hotkey) {
            return AppLocalization.text("连按三下 %@ 截取最前方应用窗口的截图和文字", hotkey.settingsDisplayName)
        }
        return AppLocalization.text("按下 %@ 截取最前方应用窗口的截图和文字", hotkey.settingsDisplayName)
    }
}
