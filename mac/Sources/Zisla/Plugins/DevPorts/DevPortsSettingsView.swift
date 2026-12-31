import SwiftUI
import ZislaCore
import ZislaKit

struct DevPortsSettingsView: View {
    @ObservedObject var plugin: DevPortsPlugin
    @ObservedObject var settingsStore: FeatureSettingsStore
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var minPortText = ""
    @State private var maxPortText = ""
    @State private var rangeError: String?
    @State private var ignoredPortText = ""
    @State private var ignoredPortError: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            card {
                VStack(alignment: .leading, spacing: 0) {
                    portRangeRow
                    Divider()
                    showSystemPortsRow
                    Divider()
                    collapsedBadgeRow
                    Divider()
                    refreshIntervalRow
                }
            }
            card {
                ignoredPortsSection
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            syncPortRangeFields()
        }
        .onChange(of: settingsStore.settings.devPortsSettings) { _, _ in
            syncPortRangeFields()
        }
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
    }

    private var portRangeRow: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("端口范围")
                    .font(.system(size: 13))
                AppLocalizedText("仅在隐藏系统端口时按此范围筛选")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 6) {
                HStack(spacing: 6) {
                    TextField("1024", text: $minPortText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 72)
                        .multilineTextAlignment(.trailing)
                        .onSubmit(applyPortRange)
                    Text("–")
                        .foregroundStyle(.secondary)
                    TextField("65535", text: $maxPortText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 72)
                        .multilineTextAlignment(.trailing)
                        .onSubmit(applyPortRange)
                    Button(AppLocalization.text("应用"), action: applyPortRange)
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                }
                if let rangeError {
                    AppLocalizedText(rangeError)
                        .font(.caption)
                        .foregroundStyle(.orange)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("端口范围", locale: locale)))
    }

    private var showSystemPortsRow: some View {
        let binding = Binding(
            get: { settingsStore.settings.devPortsSettings.showSystemPorts },
            set: { settingsStore.settings.devPortsSettings.showSystemPorts = $0 }
        )
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("显示系统端口")
                    .font(.system(size: 13))
                AppLocalizedText("同时显示低于 1024 的端口与系统服务进程")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Toggle(AppLocalization.text("显示系统端口"), isOn: binding)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(AppLocalization.text("显示系统端口"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("显示系统端口", locale: locale)))
    }

    private var collapsedBadgeRow: some View {
        let binding = Binding(
            get: { settingsStore.settings.devPortsSettings.showCollapsedBadge },
            set: { settingsStore.settings.devPortsSettings.showCollapsedBadge = $0 }
        )
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("收起态显示端口数量")
                    .font(.system(size: 13))
                AppLocalizedText("空闲时在收起态灵动岛显示当前监听端口数")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Toggle(AppLocalization.text("收起态显示端口数量"), isOn: binding)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(AppLocalization.text("收起态显示端口数量"))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("收起态显示端口数量", locale: locale)))
    }

    private var refreshIntervalRow: some View {
        let binding = Binding(
            get: { settingsStore.settings.devPortsSettings.refreshIntervalSeconds },
            set: { settingsStore.settings.devPortsSettings.refreshIntervalSeconds = $0 }
        )
        return HStack(spacing: 12) {
            AppLocalizedText("刷新间隔")
                .font(.system(size: 13))
            Spacer(minLength: 12)
            Picker(AppLocalization.text("刷新间隔"), selection: binding) {
                ForEach(DevPortsSettings.supportedRefreshIntervals, id: \.self) { seconds in
                    Text(intervalTitle(seconds)).tag(seconds)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("刷新间隔", locale: locale)))
    }

    private var ignoredPortsSection: some View {
        let ignoredPorts = settingsStore.settings.devPortsSettings.normalized().ignoredPorts
        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    AppLocalizedText("忽略端口")
                        .font(.system(size: 13))
                    AppLocalizedText("列表中的端口不会出现在端口面板或角标计数中")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 12)
                HStack(spacing: 6) {
                    TextField("5432", text: $ignoredPortText)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 84)
                        .multilineTextAlignment(.trailing)
                        .onSubmit(addIgnoredPort)
                    Button(AppLocalization.text("添加"), action: addIgnoredPort)
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                }
            }
            if let ignoredPortError {
                AppLocalizedText(ignoredPortError)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }
            if ignoredPorts.isEmpty {
                AppLocalizedText("暂无忽略的端口")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ignoredPorts, id: \.self) { port in
                            HStack(spacing: 4) {
                                Text(":\(port)")
                                    .font(.system(size: 12, design: .monospaced))
                                    .monospacedDigit()
                                Button {
                                    plugin.unignorePort(port)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 11))
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .help(AppLocalization.string("移除", locale: locale))
                                .accessibilityLabel(AppLocalization.format("移除端口 %ld", locale: locale, [port]))
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.primary.opacity(0.08), in: Capsule())
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("忽略端口", locale: locale)))
    }

    private func intervalTitle(_ seconds: Int) -> String {
        if seconds == 0 {
            return AppLocalization.string("仅手动刷新", locale: locale)
        }
        return AppLocalization.format("每 %ld 秒", locale: locale, [seconds])
    }

    private func syncPortRangeFields() {
        let current = settingsStore.settings.devPortsSettings.normalized()
        minPortText = String(current.minPort)
        maxPortText = String(current.maxPort)
    }

    private func applyPortRange() {
        guard let low = Int(minPortText.trimmingCharacters(in: .whitespacesAndNewlines)),
              let high = Int(maxPortText.trimmingCharacters(in: .whitespacesAndNewlines)),
              (1...65535).contains(low),
              (1...65535).contains(high),
              low <= high
        else {
            rangeError = "请输入 1 到 65535 之间的有效端口范围"
            return
        }
        rangeError = nil
        plugin.updatePortRange(minPort: low, maxPort: high)
    }

    private func addIgnoredPort() {
        let trimmed = ignoredPortText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let port = Int(trimmed), (1...65535).contains(port) else {
            ignoredPortError = "请输入 1 到 65535 之间的端口号"
            return
        }
        ignoredPortError = nil
        ignoredPortText = ""
        plugin.ignorePort(port)
    }
}
