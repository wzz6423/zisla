import SwiftUI
import ZislaCore
import ZislaKit

struct IMNotificationsModuleView: View {
    @ObservedObject var plugin: IMNotificationsPlugin
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var selectedPlatform: IMPlatform?
    @State private var replyingMessageID: String?
    @State private var replyDraft = ""
    @State private var isSendingReply = false
    @State private var replyError: String?
    @State private var webhookDraft = ""
    @State private var isSendingWebhook = false
    @State private var webhookError: String?

    private var filteredMessages: [IMNotificationMessage] {
        guard let selectedPlatform else { return plugin.service.messages }
        return plugin.service.messages.filter { $0.platform == selectedPlatform }
    }

    private var showsFeishuWebhookBar: Bool {
        plugin.feishuEnabled
            && plugin.hasFeishuWebhook
            && (selectedPlatform == nil || selectedPlatform == .feishu)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerBar
            if showsFeishuWebhookBar {
                feishuWebhookQuickSendBar
            }
            contentBody
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onAppear {
            if plugin.isEnabled {
                plugin.refreshSecretPresence()
            }
            if plugin.messagesEnabled {
                plugin.refreshPermissionStatus()
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    filterChip(platform: nil, titleKey: "全部", symbol: "tray.full.fill")
                    ForEach(IMPlatform.allCases) { platform in
                        filterChip(platform: platform, titleKey: platform.titleKey, symbol: platform.symbol)
                    }
                }
            }
            Spacer(minLength: 4)
            if plugin.service.unreadCount > 0 {
                Text(AppLocalization.format("未读 %ld", locale: locale, [plugin.service.unreadCount]))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Button {
                plugin.isMuted.toggle()
            } label: {
                Image(systemName: plugin.isMuted ? "bell.slash.fill" : "bell.fill")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .help(AppLocalization.string(plugin.isMuted ? "取消静音" : "静音", locale: locale))
            .accessibilityLabel(AppLocalization.string(plugin.isMuted ? "取消静音" : "静音", locale: locale))

            Button {
                plugin.service.markAllAsRead()
            } label: {
                Image(systemName: "checkmark.circle")
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .disabled(plugin.service.unreadCount == 0)
            .help(AppLocalization.string("全部已读", locale: locale))
            .accessibilityLabel(AppLocalization.string("全部已读", locale: locale))

            Button {
                Task { await plugin.refreshNow() }
            } label: {
                if plugin.service.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                        .frame(width: 24, height: 24)
                } else {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .medium))
                        .frame(width: 24, height: 24)
                }
            }
            .buttonStyle(.plain)
            .disabled(plugin.service.isRefreshing || plugin.enabledPlatforms.isEmpty)
            .help(AppLocalization.string("刷新", locale: locale))
            .accessibilityLabel(AppLocalization.string("刷新", locale: locale))
        }
    }

    private func filterChip(platform: IMPlatform?, titleKey: String, symbol: String) -> some View {
        let active = selectedPlatform == platform
        let fill = active
            ? Color.accentColor.opacity(reduceTransparency ? 0.85 : 0.35)
            : Color.white.opacity(reduceTransparency ? 0.16 : 0.08)
        return Button {
            if reduceMotion {
                selectedPlatform = platform
            } else {
                withAnimation(.easeInOut(duration: 0.15)) {
                    selectedPlatform = platform
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 10, weight: .semibold))
                Text(AppLocalization.string(titleKey, locale: locale))
                    .font(.system(size: 11, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(fill, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var contentBody: some View {
        if plugin.enabledPlatforms.isEmpty {
            emptyStateCard(
                symbol: "message.badge.fill",
                titleKey: "尚未启用任何消息平台",
                detailKey: "请在「设置 → 插件 → Echo」中开启信息、Slack 或飞书。"
            )
        } else if showsMessagesPermissionBanner {
            VStack(spacing: 10) {
                permissionBanner
                if !filteredMessages.isEmpty {
                    messageList
                }
            }
        } else if filteredMessages.isEmpty {
            if let error = activePlatformError {
                emptyStateCard(
                    symbol: "exclamationmark.triangle.fill",
                    title: IMNotificationsPlugin.localizedError(error, locale: locale),
                    detailKey: nil
                )
            } else {
                emptyStateCard(
                    symbol: "tray",
                    titleKey: "暂无消息",
                    detailKey: nil
                )
            }
        } else {
            messageList
        }
    }

    private var showsMessagesPermissionBanner: Bool {
        let relevant = selectedPlatform == nil || selectedPlatform == .messages
        return relevant && plugin.messagesEnabled && plugin.fullDiskAccessStatus != .granted
    }

    private var activePlatformError: IMNotificationAdapterError? {
        if let selectedPlatform {
            return plugin.service.platformErrors[selectedPlatform]
        }
        return plugin.service.platformErrors.values.first
    }

    private var permissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.shield")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.orange)
            Text(AppLocalization.string("需要完全磁盘访问权限才能读取本地信息。", locale: locale))
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 8)
            Button(AppLocalization.string("打开系统设置", locale: locale)) {
                plugin.openFullDiskAccessSettings()
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(reduceTransparency ? 0.25 : 0.14), in: RoundedRectangle(cornerRadius: 10))
    }

    private func emptyStateCard(symbol: String, titleKey: String? = nil, title: String? = nil, detailKey: String?) -> some View {
        VStack(spacing: 8) {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .medium))
                .foregroundStyle(.secondary)
            Text(title ?? AppLocalization.string(titleKey ?? "", locale: locale))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.center)
            if let detailKey {
                Text(AppLocalization.string(detailKey, locale: locale))
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
    }

    private var messageList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(filteredMessages) { message in
                    messageRow(message)
                }
            }
            .padding(.bottom, 6)
        }
        .scrollIndicators(.visible)
        .thinScrollChrome()
    }

    private func messageRow(_ message: IMNotificationMessage) -> some View {
        let senderText = message.sender.isEmpty
            ? AppLocalization.string("未知发件人", locale: locale)
            : message.sender
        let cardFill = Color.white.opacity(reduceTransparency ? 0.12 : (message.isRead ? 0.04 : 0.08))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 8) {
                if !message.isRead {
                    Circle()
                        .fill(Color.accentColor)
                        .frame(width: 6, height: 6)
                }
                Image(systemName: message.platform.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(AppLocalization.string(message.platform.titleKey, locale: locale))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(verbatim: senderText)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(message.timestamp, style: .relative)
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Text(verbatim: message.previewText)
                .font(.system(size: 12))
                .foregroundStyle(.primary.opacity(message.isRead ? 0.72 : 0.94))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)

            HStack(spacing: 10) {
                if !message.isRead {
                    Button(AppLocalization.string("标为已读", locale: locale)) {
                        plugin.service.markAsRead(id: message.id)
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                }
                if message.canReply {
                    Button(AppLocalization.string("回复", locale: locale)) {
                        if replyingMessageID == message.id {
                            replyingMessageID = nil
                            replyDraft = ""
                            replyError = nil
                        } else {
                            replyingMessageID = message.id
                            replyDraft = ""
                            replyError = nil
                        }
                    }
                    .font(.system(size: 11, weight: .medium))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.accentColor)
                }
                Spacer(minLength: 0)
            }

            if replyingMessageID == message.id {
                inlineReplyComposer(for: message)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func inlineReplyComposer(for message: IMNotificationMessage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                TextField(AppLocalization.string("输入回复内容…", locale: locale), text: $replyDraft)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .disabled(isSendingReply)
                    .onSubmit {
                        submitReply(to: message)
                    }
                Button(AppLocalization.string("发送", locale: locale)) {
                    submitReply(to: message)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isSendingReply || replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button(AppLocalization.string("取消", locale: locale)) {
                    replyingMessageID = nil
                    replyDraft = ""
                    replyError = nil
                }
                .buttonStyle(.plain)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .disabled(isSendingReply)
            }
            if let replyError {
                Text(verbatim: replyError)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
    }

    private func submitReply(to message: IMNotificationMessage) {
        let draft = replyDraft
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !isSendingReply else { return }
        isSendingReply = true
        replyError = nil
        Task {
            defer { isSendingReply = false }
            do {
                try await plugin.service.sendReply(to: message, text: draft)
                replyDraft = ""
                replyingMessageID = nil
            } catch let error as IMNotificationAdapterError {
                replyError = IMNotificationsPlugin.localizedError(error, locale: locale)
            } catch {
                replyError = AppLocalization.string("发送失败", locale: locale)
            }
        }
    }

    private var feishuWebhookQuickSendBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: IMPlatform.feishu.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                TextField(AppLocalization.string("通过飞书 Webhook 发送消息…", locale: locale), text: $webhookDraft)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .disabled(isSendingWebhook)
                    .accessibilityLabel(AppLocalization.string("飞书 Webhook 快捷发送", locale: locale))
                    .onSubmit {
                        submitFeishuWebhook()
                    }
                Button(AppLocalization.string("发送", locale: locale)) {
                    submitFeishuWebhook()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(isSendingWebhook || webhookDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let webhookError {
                Text(verbatim: webhookError)
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                    .lineLimit(2)
            }
        }
    }

    private func submitFeishuWebhook() {
        let draft = webhookDraft
        guard !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !isSendingWebhook else { return }
        isSendingWebhook = true
        webhookError = nil
        Task {
            defer { isSendingWebhook = false }
            do {
                try await plugin.sendFeishuWebhookMessage(draft)
                webhookDraft = ""
            } catch let error as IMNotificationAdapterError {
                webhookError = IMNotificationsPlugin.localizedError(error, locale: locale)
            } catch {
                webhookError = AppLocalization.string("发送失败", locale: locale)
            }
        }
    }
}
