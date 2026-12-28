import SwiftUI
import ZislaCore
import ZislaKit

struct OrbitSettingsView: View {
    @ObservedObject var plugin: AgentChatPlugin
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            shortcutCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(IslandModuleOrder.orbit.title))
    }

    var shortcutCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                AppLocalizedText("快捷键")
                    .font(.system(size: 13))
                    .frame(minHeight: HotkeyRecorder.controlHeight, alignment: .leading)
                Spacer(minLength: 8)
                VStack(alignment: .leading, spacing: 8) {
                    shortcutRow(
                        labelKey: "打开 Orbit",
                        hotkey: Binding(
                            get: { plugin.orbitOpenHotkey },
                            set: { plugin.orbitOpenHotkey = $0 }
                        ),
                        issue: plugin.hotkeyIssue
                    )
                    shortcutRow(
                        labelKey: "新建 Bot",
                        hotkey: Binding(
                            get: { plugin.options.orbitNewBotHotkey },
                            set: { plugin.options.orbitNewBotHotkey = $0 }
                        ),
                        issue: plugin.newBotHotkeyIssue
                    )
                    shortcutRow(
                        labelKey: "应用快照",
                        hotkey: Binding(
                            get: { plugin.appshotHotkey },
                            set: { plugin.appshotHotkey = $0 }
                        ),
                        detail: LumaSettingsView.appshotHotkeyDetail(for: plugin.appshotHotkey),
                        issue: plugin.appshotHotkeyIssue
                    )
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

    @ViewBuilder
    private func shortcutRow(
        labelKey: String,
        hotkey: Binding<VoiceInputHotkeyPreset?>,
        detail: String? = nil,
        issue: String?
    ) -> some View {
        HStack(spacing: 10) {
            AppLocalizedText(labelKey)
                .font(.caption)
                .frame(width: 84, alignment: .leading)
            HStack(spacing: 4) {
                HotkeyRecorder(hotkey: hotkey)
                if hotkey.wrappedValue != nil {
                    Button {
                        hotkey.wrappedValue = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .help(AppLocalization.text("清除快捷键"))
                }
            }
        }
        if let detail {
            Text(verbatim: detail)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        if let issue {
            Text(verbatim: issue)
                .font(.caption)
                .foregroundStyle(.orange)
        }
    }
}
