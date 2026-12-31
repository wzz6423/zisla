import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct CloudShareSettingsView: View {
    @ObservedObject var plugin: CloudSharePlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var accessKeyInput = ""
    @State private var secretKeyInput = ""
    @State private var copiedEntryID: UUID?
    @State private var pendingRemoteDeleteEntry: CloudShareHistoryEntry?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            privacyBanner

            card {
                VStack(alignment: .leading, spacing: 0) {
                    row("存储服务") {
                        DraggableGlassSelector(
                            selection: $plugin.configuration.provider,
                            options: Array(CloudShareProviderKind.allCases),
                            selectionID: "cloud-share-provider-selection",
                            usesLiquidGlass: visualStyle == .transparent && !reduceTransparency,
                            accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
                            onDragSelectionChange: { haptic(.alignment) }
                        ) { provider, isActive in
                            glassOption(provider.titleKey, isActive: isActive)
                        }
                    }
                    if plugin.configuration.provider == .s3 {
                        Divider()
                        s3ConfigurationSection
                    } else {
                        Divider()
                        iCloudConfigurationSection
                    }
                }
            }

            if plugin.configuration.provider == .s3 {
                credentialsCard
            }

            if let statusMessage = plugin.statusMessage {
                Text(verbatim: statusMessage)
                    .font(.caption)
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 4)
            }

            if !plugin.history.isEmpty {
                historyCard
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(AppLocalization.string(CloudSharePlugin.titleKey, locale: locale)))
        .onAppear { plugin.refreshCredentialStatus() }
        .confirmationDialog(
            AppLocalization.string("删除远端文件", locale: locale),
            isPresented: Binding(
                get: { pendingRemoteDeleteEntry != nil },
                set: { if !$0 { pendingRemoteDeleteEntry = nil } }
            ),
            titleVisibility: .visible,
            presenting: pendingRemoteDeleteEntry
        ) { entry in
            Button(AppLocalization.string("删除远端文件", locale: locale), role: .destructive) {
                pendingRemoteDeleteEntry = nil
                Task { await plugin.deleteHistoryEntry(entry, deleteRemote: true) }
            }
            Button(AppLocalization.string("取消", locale: locale), role: .cancel) {
                pendingRemoteDeleteEntry = nil
            }
        } message: { entry in
            Text(verbatim: AppLocalization.format("确定删除远端文件“%@”？此操作无法撤销。", locale: locale, [entry.fileName]))
        }
    }

    private var privacyBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .foregroundStyle(Color(nsColor: .systemBlue))
            AppLocalizedText("无中心服务器：文件仅上传至你自己的存储，S3 / R2 Secret Access Key 仅保存在 macOS 钥匙串中；未设置自定义 CDN 时，预签名 GET 链接会包含非机密的 Access Key ID 并保存在本机历史记录中。")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(reduceTransparency ? 0.08 : (colorScheme == .dark ? 0.045 : 0.025)),
                    in: RoundedRectangle(cornerRadius: 12))
    }

    @ViewBuilder
    private var s3ConfigurationSection: some View {
        textFieldRow("端点地址（HTTPS）", placeholder: "https://account.r2.cloudflarestorage.com",
                     text: $plugin.configuration.s3EndpointURL)
        Divider()
        textFieldRow("存储桶名称", placeholder: "my-bucket", text: $plugin.configuration.s3Bucket)
        Divider()
        textFieldRow("区域", placeholder: "auto", text: $plugin.configuration.s3Region)
        Divider()
        textFieldRow("对象前缀（可选）", placeholder: "shares/2026", text: $plugin.configuration.s3KeyPrefix)
        Divider()
        textFieldRow("自定义 CDN 地址（可选）", placeholder: "https://files.example.com",
                     text: $plugin.configuration.s3PublicCDNURL)
        Divider()
        row("寻址样式") {
            Picker(AppLocalization.string("寻址样式", locale: locale), selection: $plugin.configuration.s3AddressingStyle) {
                ForEach(S3AddressingStyle.allCases) { style in
                    AppLocalizedText(style.titleKey).tag(style)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
        }
        Divider()
        row("默认有效期") {
            Picker(AppLocalization.string("默认有效期", locale: locale), selection: $plugin.configuration.defaultExpiry) {
                ForEach(CloudShareExpiry.allCases) { expiry in
                    AppLocalizedText(expiry.titleKey).tag(expiry)
                }
            }
            .labelsHidden()
            .settingsGlassMenuPicker()
        }
        Divider()
        HStack(spacing: 12) {
            Button(AppLocalization.string("测试连接", locale: locale)) {
                plugin.testConnection()
            }
            .keepsIntrinsicWidth()
            .disabled(plugin.connectionTestState == .testing)
            connectionStatusView
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    @ViewBuilder
    private var connectionStatusView: some View {
        switch plugin.connectionTestState {
        case .idle:
            EmptyView()
        case .testing:
            ProgressView().controlSize(.small)
        case .succeeded:
            Label(AppLocalization.string("连接成功", locale: locale), systemImage: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(.green)
        case let .failed(message):
            Text(verbatim: message)
                .font(.caption)
                .foregroundStyle(.red)
                .lineLimit(2)
        }
    }

    private var credentialsCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    AppLocalizedText("访问凭据（钥匙串）")
                        .font(.system(size: 13, weight: .semibold))
                    Spacer()
                    AppLocalizedText(plugin.hasStoredCredentials ? "已保存" : "未保存")
                        .font(.caption)
                        .foregroundStyle(plugin.hasStoredCredentials ? Color.green : Color.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .settingsSearchAnchor(.row(AppLocalization.string("访问凭据（钥匙串）", locale: locale)))
                Divider()
                textFieldRow("Access Key ID", placeholder: "AKIA...", text: $accessKeyInput)
                Divider()
                HStack(spacing: 12) {
                    AppLocalizedText("Secret Access Key")
                        .font(.system(size: 13))
                        .frame(width: 170, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    SecureField(AppLocalization.string("输入新的密钥", locale: locale), text: $secretKeyInput)
                        .environment(\.layoutDirection, .leftToRight)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                Divider()
                HStack(spacing: 10) {
                    Button(AppLocalization.string("保存凭据", locale: locale)) {
                        if plugin.saveCredentials(accessKeyID: accessKeyInput, secretAccessKey: secretKeyInput) {
                            accessKeyInput = ""
                            secretKeyInput = ""
                        }
                    }
                    .keepsIntrinsicWidth()
                    .disabled(accessKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        || secretKeyInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if plugin.hasStoredCredentials {
                        Button(AppLocalization.string("清除凭据", locale: locale), role: .destructive) {
                            plugin.clearCredentials()
                        }
                        .keepsIntrinsicWidth()
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
        }
    }

    private var iCloudConfigurationSection: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText("iCloud Drive 目标文件夹")
                    .font(.system(size: 13))
                Text(verbatim: plugin.configuration.iCloudFolderDisplayPath
                    ?? AppLocalization.string("尚未选择文件夹", locale: locale))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 12)
            if plugin.configuration.iCloudFolderBookmarkData != nil {
                Button(AppLocalization.string("清除", locale: locale)) {
                    plugin.clearICloudFolder()
                }
                .keepsIntrinsicWidth()
            }
            Button(AppLocalization.string("选择文件夹", locale: locale)) {
                plugin.chooseICloudFolder()
            }
            .keepsIntrinsicWidth()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string("iCloud Drive 目标文件夹", locale: locale)))
    }

    private var historyCard: some View {
        card {
            VStack(alignment: .leading, spacing: 0) {
                AppLocalizedText("分享历史")
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .settingsSearchAnchor(.row(AppLocalization.string("分享历史", locale: locale)))
                ForEach(plugin.history) { entry in
                    Divider()
                    historyRow(entry)
                }
            }
        }
    }

    private func historyRow(_ entry: CloudShareHistoryEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: entry.fileName)
                    .font(.system(size: 12.5, weight: .medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(verbatim: historySubtitle(for: entry))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Button(AppLocalization.string(copiedEntryID == entry.id ? "已复制" : "复制链接", locale: locale)) {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                if pasteboard.setString(entry.shareURL.absoluteString, forType: .string) {
                    copiedEntryID = entry.id
                }
            }
            .controlSize(.small)
            .keepsIntrinsicWidth()
            let isDeleting = plugin.deletingEntryIDs.contains(entry.id)
            if entry.provider == .s3, entry.objectKey != nil {
                Button(AppLocalization.string("删除远端文件", locale: locale), role: .destructive) {
                    pendingRemoteDeleteEntry = entry
                }
                .controlSize(.small)
                .keepsIntrinsicWidth()
                .disabled(isDeleting)
            }
            Button(role: .destructive) {
                Task { await plugin.deleteHistoryEntry(entry, deleteRemote: false) }
            } label: {
                Image(systemName: "trash")
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.borderless)
            .disabled(isDeleting)
            .help(AppLocalization.string("从历史移除", locale: locale))
            .accessibilityLabel(AppLocalization.string("从历史移除", locale: locale))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    private func historySubtitle(for entry: CloudShareHistoryEntry) -> String {
        let provider = AppLocalization.string(entry.provider.titleKey, locale: locale)
        if let expiresAt = entry.expiresAt {
            let formatted = expiresAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: locale))
            return "\(provider) · \(AppLocalization.format("到期时间：%@", locale: locale, [formatted]))"
        }
        return "\(provider) · \(AppLocalization.string("永久公开链接", locale: locale))"
    }

    private func textFieldRow(_ titleKey: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 12) {
            AppLocalizedText(titleKey)
                .font(.system(size: 13))
                .frame(width: 170, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
            TextField(placeholder, text: text)
                .environment(\.layoutDirection, .leftToRight)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .settingsSearchAnchor(.row(AppLocalization.string(titleKey, locale: locale)))
    }

    private func card<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(reduceTransparency ? 0.08 : (colorScheme == .dark ? 0.045 : 0.025)),
                in: RoundedRectangle(cornerRadius: 14)
            )
    }

    private func glassOption(_ key: String, isActive: Bool) -> some View {
        Text(AppLocalization.string(key, locale: locale))
            .fitsSingleLine()
            .font(.system(size: 11, weight: isActive ? .semibold : .medium))
            .foregroundStyle(isActive ? Color.primary : Color.secondary)
            .padding(.horizontal, 12)
            .frame(minHeight: 24)
            .skeuomorphicHoverGroup()
    }

    private func row<Control: View>(_ titleKey: String, @ViewBuilder control: () -> Control) -> some View {
        HStack(spacing: 12) {
            AppLocalizedText(titleKey)
                .font(.system(size: 13))
            Spacer(minLength: 12)
            control()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .settingsSearchAnchor(.row(AppLocalization.string(titleKey, locale: locale)))
    }
}
