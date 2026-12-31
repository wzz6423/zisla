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
    @State private var slackStatusMessage: String?
    @State private var feishuStatusMessage: String?
    @State private var feishuStatusIsError = false
    @FocusState private var focusedIDField: IDField?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            generalCard
            messagesCard
            slackCard
            feishuCard
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onAppear {
            slackChannelIDsDraft = plugin.slackChannelIDsText
            feishuChatIDsDraft = plugin.feishuChatIDsText
            plugin.refreshPermissionStatus()
            plugin.refreshSecretPresence()
        }
        .onDisappear {
            commitIdentifierDrafts()
        }
        .onChange(of: focusedIDField) { previous, current in
            if previous == .slack, current != .slack {
                plugin.slackChannelIDsText = slackChannelIDsDraft
            }
            if previous == .feishu, current != .feishu {
                plugin.feishuChatIDsText = feishuChatIDsDraft
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            plugin.refreshPermissionStatus()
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
            Divider()
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    AppLocalizedText("轮询间隔")
                        .font(.system(size: 13, weight: .medium))
                    Text(AppLocalization.format("每隔 %ld 秒检查一次新消息。", locale: locale, [plugin.pollIntervalSeconds]))
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Picker(AppLocalization.string("轮询间隔", locale: locale), selection: Binding(
                    get: { plugin.pollIntervalSeconds },
                    set: { plugin.pollIntervalSeconds = $0 }
                )) {
                    ForEach(IMNotificationsPlugin.pollIntervalChoices, id: \.self) { seconds in
                        Text(AppLocalization.format("%ld 秒", locale: locale, [seconds])).tag(seconds)
                    }
                }
                .labelsHidden()
                .frame(width: 110)
            }
            .padding(.vertical, 10)
            .settingsSearchAnchor(.row(AppLocalization.string("轮询间隔", locale: locale)))
        }
    }

    private var messagesCard: some View {
        settingsCard {
            toggleRow(
                titleKey: "启用信息（iMessage）",
                detailKey: "仅在开关开启且已授权时只读访问本地 chat.db；快捷回复会打开系统「信息」撰写界面。",
                isOn: Binding(get: { plugin.messagesEnabled }, set: { plugin.messagesEnabled = $0 })
            )
            Divider()
            HStack(spacing: 10) {
                Image(systemName: plugin.fullDiskAccessStatus == .granted ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .foregroundStyle(plugin.fullDiskAccessStatus == .granted ? .green : .orange)
                Text(AppLocalization.string(
                    plugin.fullDiskAccessStatus == .granted ? "已授权完全磁盘访问" : "需要完全磁盘访问权限",
                    locale: locale
                ))
                .font(.system(size: 12))
                Spacer(minLength: 8)
                Button(AppLocalization.string("刷新权限", locale: locale)) {
                    plugin.refreshPermissionStatus()
                }
                .controlSize(.small)
                if plugin.fullDiskAccessStatus != .granted {
                    Button(AppLocalization.string("打开系统设置", locale: locale)) {
                        plugin.openFullDiskAccessSettings()
                    }
                    .controlSize(.small)
                }
            }
            .padding(.vertical, 10)
        }
    }

    private var slackCard: some View {
        settingsCard {
            toggleRow(
                titleKey: "启用 Slack",
                detailKey: "Echo 默认关闭。开启后，各平台仍需单独启用。",
                isOn: Binding(get: { plugin.slackEnabled }, set: { plugin.slackEnabled = $0 })
            )
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    AppLocalizedText("Slack Token（钥匙串）")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasSlackToken)
                }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("输入 Bot 或 User Token", locale: locale), text: $slackTokenInput)
                        .textFieldStyle(.roundedBorder)
                    Button(AppLocalization.string("保存", locale: locale)) {
                        let saved = plugin.saveSecret(slackTokenInput, for: .slackBotToken)
                        slackTokenInput = ""
                        slackStatusMessage = AppLocalization.string(
                            saved ? "凭据已保存至 macOS 钥匙串" : "无法写入 macOS 钥匙串",
                            locale: locale
                        )
                    }
                    .disabled(slackTokenInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if plugin.hasSlackToken {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearSecret(for: .slackBotToken)
                            slackStatusMessage = nil
                        }
                    }
                }
                if let slackStatusMessage {
                    Text(verbatim: slackStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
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
                .textFieldStyle(.roundedBorder)
                .focused($focusedIDField, equals: .slack)
                .onSubmit {
                    plugin.slackChannelIDsText = slackChannelIDsDraft
                }
            }
            .padding(.vertical, 10)
        }
    }

    private var feishuCard: some View {
        settingsCard {
            toggleRow(
                titleKey: "启用飞书",
                detailKey: "仅配置 Webhook 时只支持快捷回复；配置 App ID 与 Secret 后可拉取群消息。",
                isOn: Binding(get: { plugin.feishuEnabled }, set: { plugin.feishuEnabled = $0 })
            )
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    AppLocalizedText("Webhook 地址（钥匙串）")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasFeishuWebhook)
                }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("飞书或 Lark Webhook（HTTPS）", locale: locale), text: $feishuWebhookInput)
                        .textFieldStyle(.roundedBorder)
                    Button(AppLocalization.string("保存", locale: locale)) {
                        let saved = plugin.saveSecret(feishuWebhookInput, for: .feishuWebhookURL)
                        feishuStatusIsError = !saved
                        if saved {
                            feishuWebhookInput = ""
                            feishuStatusMessage = AppLocalization.string("凭据已保存至 macOS 钥匙串", locale: locale)
                        } else {
                            feishuStatusMessage = AppLocalization.string(
                                "Webhook 地址必须是有效的飞书或 Lark HTTPS 链接，且不含账号信息。",
                                locale: locale
                            )
                        }
                    }
                    .disabled(feishuWebhookInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if plugin.hasFeishuWebhook {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearSecret(for: .feishuWebhookURL)
                            feishuStatusMessage = nil
                        }
                    }
                }
            }
            .padding(.vertical, 10)
            Divider()
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(verbatim: "App ID / App Secret")
                        .font(.system(size: 12, weight: .medium))
                    Spacer(minLength: 8)
                    statusBadge(configured: plugin.hasFeishuAppCredentials)
                }
                HStack(spacing: 8) {
                    SecureField(AppLocalization.string("App ID（钥匙串）", locale: locale), text: $feishuAppIDInput)
                        .textFieldStyle(.roundedBorder)
                    SecureField(AppLocalization.string("App Secret（钥匙串）", locale: locale), text: $feishuAppSecretInput)
                        .textFieldStyle(.roundedBorder)
                    Button(AppLocalization.string("保存", locale: locale)) {
                        let ok = plugin.saveFeishuAppCredentials(appID: feishuAppIDInput, appSecret: feishuAppSecretInput)
                        feishuStatusIsError = !ok
                        if ok {
                            feishuAppIDInput = ""
                            feishuAppSecretInput = ""
                            feishuStatusMessage = AppLocalization.string("凭据已保存至 macOS 钥匙串", locale: locale)
                        } else {
                            feishuStatusMessage = AppLocalization.string("无法写入 macOS 钥匙串", locale: locale)
                        }
                    }
                    .disabled(
                        feishuAppIDInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                            || feishuAppSecretInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    )
                    if plugin.hasFeishuAppCredentials {
                        Button(AppLocalization.string("清除", locale: locale)) {
                            plugin.clearFeishuAppCredentials()
                            feishuStatusMessage = nil
                        }
                    }
                }
                if let feishuStatusMessage {
                    Text(verbatim: feishuStatusMessage)
                        .font(.system(size: 11))
                        .foregroundStyle(feishuStatusIsError ? Color.red : Color.secondary)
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
                .textFieldStyle(.roundedBorder)
                .focused($focusedIDField, equals: .feishu)
                .onSubmit {
                    plugin.feishuChatIDsText = feishuChatIDsDraft
                }
            }
            .padding(.vertical, 10)
        }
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

    private func commitIdentifierDrafts() {
        plugin.slackChannelIDsText = slackChannelIDsDraft
        plugin.feishuChatIDsText = feishuChatIDsDraft
    }

    private func statusBadge(configured: Bool) -> some View {
        Text(AppLocalization.string(configured ? "已保存至钥匙串" : "未配置", locale: locale))
            .font(.system(size: 11))
            .foregroundStyle(configured ? .green : .secondary)
    }
}
