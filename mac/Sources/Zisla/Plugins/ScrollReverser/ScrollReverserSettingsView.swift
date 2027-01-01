import AppKit
import SwiftUI
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

struct ScrollReverserSettingsView: View {
    @ObservedObject var plugin: ScrollReverserPlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @State private var runningApps: [ScrollReverserPlugin.RunningApp] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if !plugin.permissions.accessibility || plugin.status == .failed {
                warningCard
            }
            directionsCard
            excludedAppsCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            plugin.refreshPermissions()
            runningApps = plugin.availableRunningApps()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            runningApps = plugin.availableRunningApps()
        }
        .onChange(of: plugin.excludedBundleIDs) { _, _ in
            runningApps = plugin.availableRunningApps()
        }
    }

    private var warningCard: some View {
        let missingAccessibility = !plugin.permissions.accessibility
        let messageKey = missingAccessibility
            ? "需要辅助功能权限才能反转滚动方向。"
            : "无法启动滚动事件监听，请检查辅助功能权限。"
        let actionKey = missingAccessibility ? "打开系统设置" : "重试"
        let action: () -> Void = missingAccessibility
            ? plugin.requestAccessibilityPermission
            : plugin.refreshPermissions
        return card {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(missingAccessibility ? Color.orange : Color.red)
                VStack(alignment: .leading, spacing: 2) {
                    Text(AppLocalization.string(messageKey, locale: locale))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
                        .fixedSize(horizontal: false, vertical: true)
                    if missingAccessibility, let error = plugin.openSettingsError {
                        Text(verbatim: error)
                            .font(.caption)
                            .foregroundStyle(.orange)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 12)
                Button(AppLocalization.string(actionKey, locale: locale), action: action)
                    .buttonStyle(SettingsTintedButtonStyle())
                    .controlSize(.small)
                    .keepsIntrinsicWidth()
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private var directionsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    AppLocalizedText("滚动方向")
                        .font(.system(size: 13, weight: .semibold))
                    AppLocalizedText("鼠标与触控板独立设置。开启对应选项后，滚动方向将立即反转。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)

                Divider()
                directionToggleRow(
                    titleKey: "反转鼠标垂直滚动",
                    isOn: Binding(get: { plugin.reverseMouseVertical }, set: { plugin.reverseMouseVertical = $0 })
                )
                Divider()
                directionToggleRow(
                    titleKey: "反转鼠标水平滚动",
                    isOn: Binding(get: { plugin.reverseMouseHorizontal }, set: { plugin.reverseMouseHorizontal = $0 })
                )
                Divider()
                directionToggleRow(
                    titleKey: "反转触控板垂直滚动",
                    isOn: Binding(get: { plugin.reverseTrackpadVertical }, set: { plugin.reverseTrackpadVertical = $0 })
                )
                Divider()
                directionToggleRow(
                    titleKey: "反转触控板水平滚动",
                    isOn: Binding(get: { plugin.reverseTrackpadHorizontal }, set: { plugin.reverseTrackpadHorizontal = $0 })
                )
            }
        }
    }

    private func directionToggleRow(titleKey: String, isOn: Binding<Bool>) -> some View {
        let label = AppLocalization.string(titleKey, locale: locale)
        return HStack(spacing: 12) {
            Text(label)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            Toggle(label, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .accessibilityLabel(label)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .settingsSearchAnchor(.row(label))
    }

    private var excludedAppsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        AppLocalizedText("排除的应用")
                            .font(.system(size: 13, weight: .semibold))
                        AppLocalizedText("在以下应用中保持系统原始滚动方向（按 Bundle ID 匹配，忽略大小写）。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 12)
                    HStack(spacing: 8) {
                        Menu {
                            let candidates = runningApps
                            if candidates.isEmpty {
                                Text(AppLocalization.string("没有可添加的运行中应用", locale: locale))
                            } else {
                                ForEach(candidates) { app in
                                    Button {
                                        plugin.addExcludedApp(bundleIdentifier: app.bundleIdentifier)
                                    } label: {
                                        Text(verbatim: app.name)
                                    }
                                }
                            }
                        } label: {
                            Label(AppLocalization.string("从运行中应用添加", locale: locale), systemImage: "app.dashed")
                        }
                        .settingsTintedMenuButton()
                        .controlSize(.small)
                        Button {
                            addExcludedApps()
                        } label: {
                            Label(AppLocalization.string("添加应用", locale: locale), systemImage: "plus")
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .settingsSearchAnchor(.row(AppLocalization.string("排除的应用", locale: locale)))

                if plugin.excludedBundleIDs.isEmpty {
                    Divider()
                    AppLocalizedText("暂无排除的应用")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                } else {
                    ForEach(plugin.excludedBundleIDs, id: \.self) { bundleID in
                        Divider()
                        excludedAppRow(bundleID)
                    }
                }
            }
        }
    }

    private func excludedAppRow(_ bundleID: String) -> some View {
        let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        let displayName = excludedAppDisplayName(for: bundleID, url: appURL)
        return HStack(spacing: 10) {
            if let appURL {
                Image(nsImage: NSWorkspace.shared.icon(forFile: appURL.path))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 24, height: 24)
            } else {
                Image(systemName: "app.dashed")
                    .font(.system(size: 16))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: displayName)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                Text(verbatim: bundleID)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            Button(role: .destructive) {
                plugin.removeExcludedApp(bundleIdentifier: bundleID)
            } label: {
                Image(systemName: "trash")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.borderless)
            .help(AppLocalization.string("删除", locale: locale))
            .accessibilityLabel(AppLocalization.string("删除", locale: locale) + " " + displayName)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func excludedAppDisplayName(for bundleID: String, url: URL?) -> String {
        guard let url else { return bundleID }
        if let bundle = Bundle(url: url),
           let name = bundle.localizedInfoDictionary?["CFBundleDisplayName"] as? String
           ?? bundle.infoDictionary?["CFBundleDisplayName"] as? String
           ?? bundle.localizedInfoDictionary?["CFBundleName"] as? String
           ?? bundle.infoDictionary?["CFBundleName"] as? String,
           !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return name
        }
        let name = FileManager.default.displayName(atPath: url.path)
        return name.hasSuffix(".app") ? String(name.dropLast(4)) : name
    }

    private func addExcludedApps() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = true
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        WindowPlacement.prepareModal(panel, on: WindowPlacement.screenUnderMouse())
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }
        for url in panel.urls {
            guard let bundleID = Bundle(url: url)?.bundleIdentifier else { continue }
            plugin.addExcludedApp(bundleIdentifier: bundleID)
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
}
