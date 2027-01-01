import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

struct IMNotificationsSettingsView: View {
    private enum IDField: Hashable {
        case slack
        case feishu
    }

    @ObservedObject var plugin: IMNotificationsPlugin
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.locale) private var locale

    @State private var slackTokenInput = ""
    @State private var feishuWebhookInput = ""
    @State private var feishuAppIDInput = ""
    @State private var feishuAppSecretInput = ""
    @State private var slackChannelIDsDraft = ""
    @State private var feishuChatIDsDraft = ""
    @State private var slackSaveTask: Task<Void, Never>?
    @State private var feishuSaveTask: Task<Void, Never>?
    @State private var slackStatusMessage: String?
    @State private var slackStatusIsError = false
    @State private var feishuWebhookStatusMessage: String?
    @State private var feishuWebhookStatusIsError = false
    @State private var feishuAppStatusMessage: String?
    @State private var feishuAppStatusIsError = false
    @FocusState private var focusedIDField: IDField?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            generalCard
            messagesCard
            slackCard
            feishuCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .settingsSearchAnchor(.row(AppLocalization.string(IMNotificationsPlugin.titleKey, locale: locale)))
        .onAppear {
            slackChannelIDsDraft = plugin.slackChannelIDsText
            feishuChatIDsDraft = plugin.feishuChatIDsText
            plugin.refreshSecretPresence()
        }
        .onDisappear {
            slackSaveTask?.cancel()
            feishuSaveTask?.cancel()
            commitIdentifierDrafts()
        }
        .onChange(of: focusedIDField) { previous, current in
            if previous == .slack, current != .slack {
                slackSaveTask?.cancel()
                commitSlackChannelIDs(syncDraft: true)
            }
            if previous == .feishu, current != .feishu {
                feishuSaveTask?.cancel()
                commitFeishuChatIDs(syncDraft: true)
            }
        }
        .onChange(of: slackChannelIDsDraft) { _, newValue in
            guard newValue != plugin.slackChannelIDsText else { return }
            scheduleSlackIDsSave()
        }
        .onChange(of: feishuChatIDsDraft) { _, newValue in
            guard newValue != plugin.feishuChatIDsText else { return }
            scheduleFeishuIDsSave()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in
            slackSaveTask?.cancel()
            feishuSaveTask?.cancel()
            commitIdentifierDrafts()
        }
    }

    private var generalCard: some View {
        settingsCard {
            toggleRow(
                titleKey: "隐私模式",
                detailKey: "收起态仅显示发件人与平台，隐藏消息正文。",
                isOn: Binding(get: { plugin.privacyMode }, set: { plugin.privacyMode = $0 })
            )
            Divider()
            toggleRow(
                titleKey: "静音提醒",
                detailKey: "静音时仍保留列表摘要，但不在收起态弹出预览。",
                isOn: Binding(get: { plugin.isMuted }, set: { plugin.isMuted = $0 })
            )
        }
    }

    private var messagesCard: some View {
        settingsCard {
            toggleRow(
                titleKey: "启用信息（iMessage）",
                detailKey: "仅在开关开启且已授权时只读访问本地 chat.db；快捷回复会打开系统「信息」撰写界面。",
                isOn: Binding(get: { plugin.messagesEnabled }, set: { plugin.messagesEnabled = $0 })
            )
            platformErrorRow(for: .messages)
        }
    }

    private var slackCard: some View {
        let slackIDCount = IMNotificationsPlugin.rawIdentifierCount(slackChannelIDsDraft)
        return settingsCard {
            toggleRow(
                titleKey: "启用 Slack",
                detailKey: "im.slack.description",
                isOn: Binding(get: { plugin.slackEnabled }, set: { plugin.slackEnabled = $0 })
            )
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AppLocalizedText("Slack Token（钥匙串）")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasSlackToken)
                    if !plugin.hasSlackToken {
                        autoImportButton(for: .slack)
                    }
                }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("输入 Bot 或 User Token", locale: locale), text: $slackTokenInput)
                        .textFieldStyle(SettingsGlassTextFieldStyle())
                        .onSubmit {
                            saveSlackToken()
                        }
                    Button(AppLocalization.string("保存", locale: locale)) {
                        saveSlackToken()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .controlSize(.small)
                    .keepsIntrinsicWidth()
                    .disabled(slackTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if plugin.hasSlackToken {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearSecret(for: .slackBotToken)
                            slackStatusMessage = nil
                            slackStatusIsError = false
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                        .keepsIntrinsicWidth()
                    }
                }
                if let slackStatusMessage {
                    Text(verbatim: slackStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(slackStatusIsError ? Color.red : Color.secondary)
                }
            }
            .padding(.vertical, 10)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("频道 ID")
                    .font(.system(size: 12, weight: .medium))
                TextField(
                    AppLocalization.string("多个 ID 用逗号或空格分隔", locale: locale),
                    text: $slackChannelIDsDraft
                )
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .focused($focusedIDField, equals: .slack)
                .onSubmit {
                    slackSaveTask?.cancel()
                    commitSlackChannelIDs(syncDraft: true)
                }
                if slackIDCount > 20 {
                    Text(AppLocalization.format("im.ids.limit_hint", locale: locale, [20]))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.zislaWarning)
                } else if plugin.slackEnabled, plugin.hasSlackToken, slackIDCount == 0 {
                    AppLocalizedText("im.slack.missing_channels_hint")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.zislaWarning)
                }
            }
            .padding(.vertical, 10)
            platformErrorRow(for: .slack)
        }
    }

    private var feishuCard: some View {
        let feishuIDCount = IMNotificationsPlugin.rawIdentifierCount(feishuChatIDsDraft)
        return settingsCard {
            toggleRow(
                titleKey: "启用飞书",
                detailKey: "仅配置 Webhook 时只支持快捷回复；配置 App ID 与 Secret 后可拉取群消息。",
                isOn: Binding(get: { plugin.feishuEnabled }, set: { plugin.feishuEnabled = $0 })
            )
            Divider()
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    AppLocalizedText("im.feishu.region.label")
                        .font(.system(size: 12, weight: .medium))
                    AppLocalizedText("im.feishu.region.detail")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Picker(AppLocalization.string("im.feishu.region.label", locale: locale), selection: Binding(
                    get: { plugin.feishuRegion },
                    set: { plugin.feishuRegion = $0 }
                )) {
                    ForEach(IMFeishuRegion.allCases) { region in
                        Text(AppLocalization.string(region.titleKey, locale: locale)).tag(region)
                    }
                }
                .labelsHidden()
                .settingsGlassMenuPicker()
                .keepsIntrinsicWidth()
            }
            .padding(.vertical, 10)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AppLocalizedText("Webhook 地址（钥匙串）")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasFeishuWebhook)
                    if !plugin.hasFeishuWebhook {
                        autoImportButton(for: .feishu)
                    }
                }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("飞书或 Lark Webhook（HTTPS）", locale: locale), text: $feishuWebhookInput)
                        .textFieldStyle(SettingsGlassTextFieldStyle())
                        .onSubmit {
                            saveFeishuWebhook()
                        }
                    Button(AppLocalization.string("保存", locale: locale)) {
                        saveFeishuWebhook()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .controlSize(.small)
                    .keepsIntrinsicWidth()
                    .disabled(feishuWebhookInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if plugin.hasFeishuWebhook {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearSecret(for: .feishuWebhookURL)
                            feishuWebhookStatusMessage = nil
                            feishuWebhookStatusIsError = false
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                        .keepsIntrinsicWidth()
                    }
                }
                if let feishuWebhookStatusMessage {
                    Text(verbatim: feishuWebhookStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(feishuWebhookStatusIsError ? Color.red : Color.secondary)
                }
            }
            .padding(.vertical, 10)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    AppLocalizedText("im.feishu.app_credentials_label")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasFeishuAppCredentials)
                    if !plugin.hasFeishuAppCredentials {
                        autoImportButton(for: .feishu)
                    }
                }
                TextField(AppLocalization.string("App ID（钥匙串）", locale: locale), text: $feishuAppIDInput)
                    .textFieldStyle(SettingsGlassTextFieldStyle())
                    .onSubmit {
                        saveFeishuAppCredentials()
                    }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("App Secret（钥匙串）", locale: locale), text: $feishuAppSecretInput)
                        .textFieldStyle(SettingsGlassTextFieldStyle())
                        .onSubmit {
                            saveFeishuAppCredentials()
                        }
                    Button(AppLocalization.string("保存", locale: locale)) {
                        saveFeishuAppCredentials()
                    }
                    .buttonStyle(SettingsTintedButtonStyle())
                    .controlSize(.small)
                    .keepsIntrinsicWidth()
                    .disabled(
                        feishuAppIDInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || feishuAppSecretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    if plugin.hasFeishuAppCredentials {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearFeishuAppCredentials()
                            feishuAppStatusMessage = nil
                            feishuAppStatusIsError = false
                        }
                        .buttonStyle(SettingsTintedButtonStyle())
                        .controlSize(.small)
                        .keepsIntrinsicWidth()
                    }
                }
                if let feishuAppStatusMessage {
                    Text(verbatim: feishuAppStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(feishuAppStatusIsError ? Color.red : Color.secondary)
                }
            }
            .padding(.vertical, 10)
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                AppLocalizedText("群聊 ID（可选）")
                    .font(.system(size: 12, weight: .medium))
                TextField(
                    AppLocalization.string("多个 ID 用逗号或空格分隔", locale: locale),
                    text: $feishuChatIDsDraft
                )
                .textFieldStyle(SettingsGlassTextFieldStyle())
                .focused($focusedIDField, equals: .feishu)
                .onSubmit {
                    feishuSaveTask?.cancel()
                    commitFeishuChatIDs(syncDraft: true)
                }
                if feishuIDCount > 20 {
                    Text(AppLocalization.format("im.ids.limit_hint", locale: locale, [20]))
                        .font(.system(size: 11))
                        .foregroundStyle(Color.zislaWarning)
                } else if plugin.feishuEnabled, plugin.hasFeishuAppCredentials, feishuIDCount == 0 {
                    AppLocalizedText("im.feishu.missing_chats_hint")
                        .font(.system(size: 11))
                        .foregroundStyle(Color.zislaWarning)
                }
            }
            .padding(.vertical, 10)
            platformErrorRow(for: .feishu)
        }
    }

    private func autoImportButton(for platform: IMPlatform) -> some View {
        Button(AppLocalization.string("im.credentials.auto_import", locale: locale)) {
            performAutoImport(for: platform)
        }
        .buttonStyle(SettingsTintedButtonStyle())
        .controlSize(.small)
        .keepsIntrinsicWidth()
        .help(AppLocalization.string("im.credentials.auto_import_help", locale: locale))
    }

    private func performAutoImport(for platform: IMPlatform) {
        let outcome = plugin.autoImportCredentials(for: platform)
        let message: String?
        let isError: Bool
        switch outcome {
        case .imported(.clipboard):
            message = AppLocalization.string("im.credentials.imported_clipboard", locale: locale)
            isError = false
        case .imported(.environment):
            message = AppLocalization.string("im.credentials.imported_environment", locale: locale)
            isError = false
        case .imported(.file):
            message = AppLocalization.string("im.credentials.imported_file", locale: locale)
            isError = false
        case .cancelled:
            return
        case .notFound:
            message = AppLocalization.string("im.credentials.import_not_found", locale: locale)
            isError = true
        case .saveFailed:
            message = AppLocalization.string("无法写入 macOS 钥匙串", locale: locale)
            isError = true
        }
        switch platform {
        case .slack:
            slackChannelIDsDraft = plugin.slackChannelIDsText
            slackStatusMessage = message
            slackStatusIsError = isError
        case .feishu:
            feishuChatIDsDraft = plugin.feishuChatIDsText
            feishuAppStatusMessage = message
            feishuAppStatusIsError = isError
        case .messages:
            break
        }
    }

    @ViewBuilder
    private func platformErrorRow(for platform: IMPlatform) -> some View {
        if let error = plugin.service.platformErrors[platform] {
            Divider()
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color.zislaWarning)
                Text(verbatim: IMNotificationsPlugin.localizedError(error, locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(Color.zislaWarning)
                    .fixedSize(horizontal: false, vertical: true)
                if error == .missingCredentials, platform == .slack || platform == .feishu {
                    Spacer(minLength: 8)
                    autoImportButton(for: platform)
                }
            }
            .padding(.vertical, 8)
        }
    }

    private func saveSlackToken() {
        let trimmed = slackTokenInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let saved = plugin.saveSecret(slackTokenInput, for: .slackBotToken)
        slackStatusIsError = !saved
        if saved {
            slackTokenInput = ""
            slackStatusMessage = AppLocalization.string("凭据已保存至 macOS 钥匙串", locale: locale)
        } else {
            slackStatusMessage = AppLocalization.string("无法写入 macOS 钥匙串", locale: locale)
        }
    }

    private func saveFeishuWebhook() {
        let trimmed = feishuWebhookInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let saved = plugin.saveSecret(feishuWebhookInput, for: .feishuWebhookURL)
        feishuWebhookStatusIsError = !saved
        if saved {
            feishuWebhookInput = ""
            feishuWebhookStatusMessage = AppLocalization.string("凭据已保存至 macOS 钥匙串", locale: locale)
        } else {
            feishuWebhookStatusMessage = AppLocalization.string(
                "Webhook 地址必须是有效的飞书或 Lark HTTPS 链接，且不含账号信息。",
                locale: locale
            )
        }
    }

    private func saveFeishuAppCredentials() {
        let trimmedID = feishuAppIDInput.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = feishuAppSecretInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty, !trimmedSecret.isEmpty else { return }
        let ok = plugin.saveFeishuAppCredentials(appID: trimmedID, appSecret: trimmedSecret)
        feishuAppStatusIsError = !ok
        if ok {
            feishuAppIDInput = ""
            feishuAppSecretInput = ""
            feishuAppStatusMessage = AppLocalization.string("凭据已保存至 macOS 钥匙串", locale: locale)
        } else {
            feishuAppStatusMessage = AppLocalization.string("无法写入 macOS 钥匙串", locale: locale)
        }
    }

    private func scheduleSlackIDsSave() {
        slackSaveTask?.cancel()
        slackSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            commitSlackChannelIDs(syncDraft: false)
        }
    }

    private func scheduleFeishuIDsSave() {
        feishuSaveTask?.cancel()
        feishuSaveTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            commitFeishuChatIDs(syncDraft: false)
        }
    }

    private func commitSlackChannelIDs(syncDraft: Bool) {
        plugin.slackChannelIDsText = slackChannelIDsDraft
        if syncDraft {
            let normalized = plugin.slackChannelIDsText
            if slackChannelIDsDraft != normalized {
                slackChannelIDsDraft = normalized
            }
        }
    }

    private func commitFeishuChatIDs(syncDraft: Bool) {
        plugin.feishuChatIDsText = feishuChatIDsDraft
        if syncDraft {
            let normalized = plugin.feishuChatIDsText
            if feishuChatIDsDraft != normalized {
                feishuChatIDsDraft = normalized
            }
        }
    }

    private func commitIdentifierDrafts() {
        commitSlackChannelIDs(syncDraft: true)
        commitFeishuChatIDs(syncDraft: true)
    }

    private func settingsCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Color.primary.opacity(colorScheme == .dark ? 0.045 : 0.025),
                in: RoundedRectangle(cornerRadius: 14)
            )
    }

    private func toggleRow(titleKey: String, detailKey: String, isOn: Binding<Bool>) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                AppLocalizedText(titleKey)
                    .font(.system(size: 13, weight: .medium))
                AppLocalizedText(detailKey)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Toggle(AppLocalization.string(titleKey, locale: locale), isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
        }
        .padding(.vertical, 10)
        .settingsSearchAnchor(.row(AppLocalization.string(titleKey, locale: locale)))
    }

    private func statusBadge(configured: Bool) -> some View {
        Text(AppLocalization.string(configured ? "已保存至钥匙串" : "未配置", locale: locale))
            .font(.system(size: 11))
            .foregroundStyle(configured ? .green : .secondary)
    }
}
