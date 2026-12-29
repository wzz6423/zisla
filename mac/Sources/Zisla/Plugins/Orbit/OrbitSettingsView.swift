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
                    Text(verbatim: LumaSettingsView.appshotHotkeyDetail(for: plugin.appshotHotkey))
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
}
