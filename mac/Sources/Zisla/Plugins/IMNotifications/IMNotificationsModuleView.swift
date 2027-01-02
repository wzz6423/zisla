import SwiftUI
import ZislaCore
import ZislaKit

struct IMNotificationsModuleView: View {
    private enum IMPlatformFilter: Hashable {
        case all
        case platform(IMPlatform)

        var platform: IMPlatform? {
            switch self {
            case .all: nil
            case let .platform(value): value
            }
        }

        var titleKey: String {
            switch self {
            case .all: "全部"
            case let .platform(value): value.titleKey
            }
        }

        var icon: String {
            switch self {
            case .all: "tray.full"
            case .platform(.messages): "message"
            case .platform(.slack): "number.square"
            case .platform(.feishu): "paperplane"
            }
        }

        var activeIcon: String {
            switch self {
            case .all: "tray.full.fill"
            case let .platform(value): value.symbol
            }
        }
    }

    private enum ModuleField: Hashable {
        case conversationReply
        case webhook
    }

    @ObservedObject var plugin: IMNotificationsPlugin
    var onTransientInteractionChanged: (Bool) -> Void = { _ in }

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.islandSurfaceTone) private var surfaceTone
    @Environment(\.islandVisualStyle) private var visualStyle
    @Environment(\.islandHaptic) private var haptic

    @State private var selectedPlatform: IMPlatform?
    @State private var activeConversation: IMConversationSummary?
    @State private var conversationMessages: [IMNotificationMessage] = []
    @State private var isLoadingConversation = false
    @State private var conversationError: String?
    @State private var conversationLoadTask: Task<Void, Never>?
    @State private var conversationRequestGeneration = 0
    @State private var replyDraft = ""
    @State private var isSendingReply = false
    @State private var replyError: String?
    @State private var webhookDraft = ""
    @State private var isSendingWebhook = false
    @State private var webhookError: String?
    @FocusState private var focusedField: ModuleField?

    private var visiblePlatforms: [IMPlatform] {
        IMPlatform.allCases.filter { plugin.enabledPlatforms.contains($0) }
    }

    private var conversations: [IMConversationSummary] {
        plugin.conversations(for: selectedPlatform)
    }

    private var scopedUnreadCount: Int {
        conversations.reduce(0) { $0 + $1.unreadCount }
    }

    private var showsFeishuWebhookBar: Bool {
        activeConversation == nil
            && plugin.feishuEnabled
            && plugin.hasFeishuWebhook
            && (selectedPlatform == nil || selectedPlatform == .feishu)
    }

    private var isHoldingIslandOpen: Bool {
        focusedField != nil || !replyDraft.isEmpty || isSendingReply || !webhookDraft.isEmpty || isSendingWebhook
    }

    private var sortedPlatformErrors: [(IMPlatform, IMNotificationAdapterError)] {
        let targets: [IMPlatform]
        if let selectedPlatform {
            targets = [selectedPlatform]
        } else {
            targets = visiblePlatforms
        }
        return targets.compactMap { platform in
            plugin.service.platformErrors[platform].map { (platform, $0) }
        }
    }

    private var showsMessagesPermissionBanner: Bool {
        let relevant = selectedPlatform == nil || selectedPlatform == .messages
        return relevant
            && plugin.messagesEnabled
            && plugin.fullDiskAccessStatus != .granted
            && plugin.fullDiskAccessStatus != .unknown
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let conversation = activeConversation {
                conversationHeaderBar(conversation)
                conversationTimeline(conversation)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                conversationReplyBar(conversation)
            } else {
                headerBar
                    .zIndex(1)
                if showsFeishuWebhookBar {
                    feishuWebhookQuickSendBar
                }
                contentBody
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .onKeyPress(.escape) {
            guard activeConversation != nil, !isSendingReply else { return .ignored }
            if !replyDraft.isEmpty {
                replyDraft = ""
                replyError = nil
            } else {
                closeConversation()
            }
            return .handled
        }
        .onAppear {
            if let selectedPlatform, !plugin.enabledPlatforms.contains(selectedPlatform) {
                self.selectedPlatform = nil
            }
            if plugin.isEnabled {
                plugin.refreshSecretPresence()
            }
            if plugin.messagesEnabled {
                plugin.refreshPermissionStatus()
            }
            onTransientInteractionChanged(isHoldingIslandOpen)
        }
        .onChange(of: plugin.enabledPlatforms) { _, platforms in
            if let selectedPlatform, !platforms.contains(selectedPlatform) {
                self.selectedPlatform = nil
            }
            if let activeConversation, !platforms.contains(activeConversation.platform) {
                closeConversation()
            }
        }
        .onChange(of: isHoldingIslandOpen) { _, holding in
            onTransientInteractionChanged(holding)
        }
        .onChange(of: replyDraft) { _, _ in
            if replyError != nil {
                replyError = nil
            }
        }
        .onChange(of: webhookDraft) { _, _ in
            if webhookError != nil {
                webhookError = nil
            }
        }
        .onDisappear {
            conversationLoadTask?.cancel()
            conversationLoadTask = nil
            onTransientInteractionChanged(false)
        }
    }

    private var platformFilterOptions: [IMPlatformFilter] {
        [.all] + visiblePlatforms.map(IMPlatformFilter.platform)
    }

    private var platformFilterBinding: Binding<IMPlatformFilter> {
        Binding(
            get: { selectedPlatform.map(IMPlatformFilter.platform) ?? .all },
            set: { selectedPlatform = $0.platform }
        )
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            DraggableGlassSelector(
                selection: platformFilterBinding,
                options: platformFilterOptions,
                selectionID: "im-platform-filter-selection",
                usesLiquidGlass: visualStyle == .transparent,
                accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
                optionIsEnabled: { _ in !isSendingReply },
                onDragSelectionChange: { haptic(.alignment) }
            ) { option, isActive in
                HStack(spacing: 4) {
                    let icon = isActive ? option.activeIcon : option.icon
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                        .skeuomorphicSymbolMotion(icon)
                    Text(AppLocalization.string(option.titleKey, locale: locale))
                        .fitsSingleLine()
                }
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isActive ? .primary : .secondary)
                .padding(.horizontal, 11)
                .frame(minHeight: 20)
                .skeuomorphicHoverGroup()
            }
            Spacer(minLength: 4)
            if scopedUnreadCount > 0 {
                Text(AppLocalization.format("未读 %ld", locale: locale, [scopedUnreadCount]))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            IconButton(
                symbol: plugin.isMuted ? "bell.slash.fill" : "bell.fill",
                help: AppLocalization.string(plugin.isMuted ? "取消静音" : "静音", locale: locale),
                isActive: plugin.isMuted,
                size: .compact
            ) {
                plugin.isMuted.toggle()
            }
            .accessibilityLabel(AppLocalization.string(plugin.isMuted ? "取消静音" : "静音", locale: locale))

            IconButton(
                symbol: "checkmark.circle",
                help: AppLocalization.string("全部已读", locale: locale),
                size: .compact
            ) {
                plugin.markAllAsRead(platform: selectedPlatform)
            }
            .disabled(scopedUnreadCount == 0)
            .accessibilityLabel(AppLocalization.string("全部已读", locale: locale))

            if plugin.service.isRefreshing {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            } else {
                IconButton(
                    symbol: "arrow.clockwise",
                    help: AppLocalization.string("刷新", locale: locale),
                    size: .compact
                ) {
                    Task { await plugin.refreshNow() }
                }
                .disabled(plugin.enabledPlatforms.isEmpty)
                .accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            }
        }
    }

    @ViewBuilder
    private var contentBody: some View {
        if plugin.enabledPlatforms.isEmpty {
            emptyStateCard(
                symbol: "message.badge.fill",
                titleKey: "尚未启用任何消息平台",
                detailKey: "请在「设置 → 插件 → Echo」中开启信息、Slack 或飞书。"
            )
        } else {
            VStack(spacing: 8) {
                if showsMessagesPermissionBanner {
                    permissionBanner
                }
                if !conversations.isEmpty, !sortedPlatformErrors.isEmpty {
                    inlineErrorStrip
                }
                if conversations.isEmpty {
                    if let first = sortedPlatformErrors.first {
                        emptyStateCard(
                            symbol: "exclamationmark.triangle.fill",
                            title: formattedPlatformError(platform: first.0, error: first.1),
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
                    conversationList
                }
            }
        }
    }

    private var inlineErrorStrip: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(sortedPlatformErrors, id: \.0) { platform, error in
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.zislaWarning)
                    Text(verbatim: formattedPlatformError(platform: platform, error: error))
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            Color.zislaWarning.opacity(reduceTransparency ? 0.22 : 0.12),
            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
        )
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
            .buttonStyle(SettingsTintedButtonStyle(selected: true))
            .controlSize(.small)
            .keepsIntrinsicWidth()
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

    private var conversationList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(conversations) { conversation in
                    conversationRow(conversation)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
        }
        .scrollIndicators(.visible)
        .thinScrollChrome()
        .frame(maxWidth: .infinity)
    }

    private func conversationRow(_ conversation: IMConversationSummary) -> some View {
        let latest = conversation.latestMessage
        let displayTitle = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AppLocalization.string("未知发件人", locale: locale)
            : conversation.title
        let baseOpacity = surfaceTone == .night ? 0.05 : 0.08
        let hasUnread = conversation.unreadCount > 0
        let cardFill = Color.white.opacity(reduceTransparency ? 0.12 : (hasUnread ? baseOpacity : baseOpacity * 0.55))
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                openConversation(conversation)
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .center, spacing: 7) {
                        if hasUnread {
                            Circle()
                                .fill(Color.accentColor)
                                .frame(width: 6, height: 6)
                        }
                        Image(systemName: conversation.platform.symbol)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text(AppLocalization.string(conversation.platform.titleKey, locale: locale))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                        Text(verbatim: displayTitle)
                            .font(.system(size: 12, weight: .semibold))
                            .lineLimit(1)
                        if conversation.unreadCount > 1 {
                            Text(verbatim: "\(conversation.unreadCount)")
                                .font(.islandMicro(weight: .bold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Color.accentColor.opacity(0.85), in: Capsule())
                        }
                        Spacer(minLength: 6)
                        Text(verbatim: Self.relativeTimestamp(for: latest.timestamp, now: plugin.currentTime, locale: locale))
                            .font(.system(size: 10))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                    Text(verbatim: latest.previewText)
                        .font(.system(size: 12))
                        .foregroundStyle(.primary.opacity(hasUnread ? 0.94 : 0.72))
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if hasUnread {
                HStack(spacing: 10) {
                    Button(AppLocalization.string("标为已读", locale: locale)) {
                        plugin.markConversationAsRead(conversation)
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .disabled(isSendingReply)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func conversationHeaderBar(_ conversation: IMConversationSummary) -> some View {
        let displayTitle = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? AppLocalization.string("未知发件人", locale: locale)
            : conversation.title
        return HStack(spacing: 8) {
            IconButton(
                symbol: "chevron.left",
                help: AppLocalization.string("返回", locale: locale),
                size: .compact
            ) {
                closeConversation()
            }
            .disabled(isSendingReply)
            .accessibilityLabel(AppLocalization.string("返回", locale: locale))

            Image(systemName: conversation.platform.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: displayTitle)
                    .font(.system(size: 12.5, weight: .semibold))
                    .lineLimit(1)
                Text(AppLocalization.string(conversation.platform.titleKey, locale: locale))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 6)
            if isLoadingConversation {
                ProgressView()
                    .controlSize(.small)
                    .frame(width: 24, height: 24)
                    .accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            } else {
                IconButton(
                    symbol: "arrow.clockwise",
                    help: AppLocalization.string("刷新", locale: locale),
                    size: .compact
                ) {
                    reloadConversationHistory(conversation)
                }
                .accessibilityLabel(AppLocalization.string("刷新", locale: locale))
            }
        }
    }

    private func conversationTimeline(_ conversation: IMConversationSummary) -> some View {
        VStack(spacing: 8) {
            if let conversationError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Color.zislaWarning)
                    Text(verbatim: conversationError)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Color.zislaWarning.opacity(reduceTransparency ? 0.22 : 0.12),
                    in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                )
            }

            if isLoadingConversation, conversationMessages.isEmpty {
                ProgressView()
                    .controlSize(.small)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if conversationMessages.isEmpty {
                emptyStateCard(
                    symbol: "tray",
                    titleKey: "暂无消息",
                    detailKey: nil
                )
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        LazyVStack(spacing: 8) {
                            ForEach(Array(conversationMessages.enumerated()), id: \.element.id) { index, message in
                                let previous = index > 0 ? conversationMessages[index - 1] : nil
                                let showSender = !message.isFromMe
                                    && !message.sender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    && (previous == nil || previous?.isFromMe == true || previous?.sender != message.sender)
                                messageBubble(message, showSender: showSender)
                                    .id(message.id)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                    }
                    .scrollIndicators(.visible)
                    .thinScrollChrome()
                    .onAppear {
                        scrollToLatestMessage(proxy)
                    }
                    .onChange(of: conversationMessages.last?.id) { _, _ in
                        scrollToLatestMessage(proxy)
                    }
                    .onChange(of: conversationMessages.count) { _, _ in
                        scrollToLatestMessage(proxy)
                    }
                }
            }
        }
    }

    private func scrollToLatestMessage(_ proxy: ScrollViewProxy) {
        guard let lastID = conversationMessages.last?.id else { return }
        proxy.scrollTo(lastID, anchor: .bottom)
    }

    private func messageBubble(_ message: IMNotificationMessage, showSender: Bool) -> some View {
        let baseOpacity = surfaceTone == .night ? 0.08 : 0.11
        let bubbleFill = message.isFromMe
            ? Color.accentColor.opacity(reduceTransparency ? 0.85 : 0.34)
            : Color.white.opacity(reduceTransparency ? 0.16 : baseOpacity)
        let timestamp = Self.relativeTimestamp(for: message.timestamp, now: plugin.currentTime, locale: locale)
        return HStack(spacing: 0) {
            if message.isFromMe {
                Spacer(minLength: 48)
            }
            VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 3) {
                if showSender {
                    Text(verbatim: message.sender)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Text(verbatim: message.previewText)
                    .font(.system(size: 12))
                    .foregroundStyle(.primary.opacity(0.95))
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                Text(verbatim: message.isFromMe
                    ? "\(AppLocalization.string("im.conversation.me", locale: locale)) · \(timestamp)"
                    : timestamp)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(bubbleFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            if !message.isFromMe {
                Spacer(minLength: 48)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromMe ? .trailing : .leading)
    }

    private func conversationReplyTarget(for conversation: IMConversationSummary) -> IMNotificationMessage? {
        if let latestIncoming = conversationMessages.reversed().first(where: { $0.canReply && !$0.isFromMe }) {
            return latestIncoming
        }
        if let latestAny = conversationMessages.reversed().first(where: \.canReply) {
            return latestAny
        }
        return conversation.replyTargetMessage
    }

    @ViewBuilder
    private func conversationReplyBar(_ conversation: IMConversationSummary) -> some View {
        if let replyTarget = conversationReplyTarget(for: conversation) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    TextField(AppLocalization.string("输入回复内容…", locale: locale), text: $replyDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(inputSurfaceFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .strokeBorder(Color.strokeCard, lineWidth: 1)
                        }
                        .focused($focusedField, equals: .conversationReply)
                        .disabled(isSendingReply)
                        .onSubmit {
                            submitConversationReply(to: replyTarget, in: conversation)
                        }
                    Button {
                        submitConversationReply(to: replyTarget, in: conversation)
                    } label: {
                        if isSendingReply {
                            ProgressView()
                                .controlSize(.small)
                        } else {
                            Text(AppLocalization.string("发送", locale: locale))
                        }
                    }
                    .buttonStyle(SettingsTintedButtonStyle(selected: true))
                    .controlSize(.small)
                    .keepsIntrinsicWidth()
                    .disabled(isSendingReply || replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                if let replyError {
                    Text(verbatim: replyError)
                        .font(.system(size: 10))
                        .foregroundStyle(.red)
                        .lineLimit(2)
                }
            }
        }
    }

    private func openConversation(_ conversation: IMConversationSummary) {
        conversationLoadTask?.cancel()
        conversationRequestGeneration &+= 1
        activeConversation = conversation
        replyDraft = ""
        replyError = nil
        conversationError = nil
        conversationMessages = plugin.service.cachedConversationMessages(
            platform: conversation.platform,
            channelID: conversation.channelID
        )
        plugin.markConversationAsRead(conversation)
        reloadConversationHistory(conversation)
    }

    private func closeConversation() {
        conversationLoadTask?.cancel()
        conversationLoadTask = nil
        conversationRequestGeneration &+= 1
        activeConversation = nil
        conversationMessages = []
        isLoadingConversation = false
        conversationError = nil
        replyDraft = ""
        replyError = nil
        focusedField = nil
    }

    private func reloadConversationHistory(_ conversation: IMConversationSummary) {
        conversationLoadTask?.cancel()
        conversationRequestGeneration &+= 1
        let generation = conversationRequestGeneration
        isLoadingConversation = true
        conversationError = nil
        conversationLoadTask = Task { @MainActor in
            defer {
                if conversationRequestGeneration == generation {
                    isLoadingConversation = false
                }
            }
            do {
                let history = try await plugin.fetchConversationHistory(for: conversation, limit: 50)
                guard !Task.isCancelled,
                      conversationRequestGeneration == generation,
                      activeConversation?.id == conversation.id
                else { return }
                conversationMessages = history
                conversationError = nil
                plugin.markConversationAsRead(conversation)
            } catch is CancellationError {
                return
            } catch let error as IMNotificationAdapterError {
                guard conversationRequestGeneration == generation,
                      activeConversation?.id == conversation.id
                else { return }
                conversationError = IMNotificationsPlugin.localizedError(error, locale: locale)
            } catch {
                guard conversationRequestGeneration == generation,
                      activeConversation?.id == conversation.id
                else { return }
                conversationError = AppLocalization.string("数据格式异常", locale: locale)
            }
        }
    }

    private func submitConversationReply(to message: IMNotificationMessage, in conversation: IMConversationSummary) {
        let draft = replyDraft
        guard activeConversation?.id == conversation.id,
              !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !isSendingReply
        else { return }
        isSendingReply = true
        replyError = nil
        Task { @MainActor in
            defer { isSendingReply = false }
            do {
                try await plugin.service.sendReply(to: message, text: draft)
                guard activeConversation?.id == conversation.id else { return }
                replyDraft = ""
                reloadConversationHistory(conversation)
                await plugin.refreshNow()
            } catch let error as IMNotificationAdapterError {
                if activeConversation?.id == conversation.id {
                    replyError = IMNotificationsPlugin.localizedError(error, locale: locale)
                }
            } catch {
                if activeConversation?.id == conversation.id {
                    replyError = AppLocalization.string("发送失败", locale: locale)
                }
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
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(inputSurfaceFill, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .strokeBorder(Color.strokeCard, lineWidth: 1)
                    }
                    .focused($focusedField, equals: .webhook)
                    .disabled(isSendingWebhook)
                    .accessibilityLabel(AppLocalization.string("飞书 Webhook 快捷发送", locale: locale))
                    .onSubmit {
                        submitFeishuWebhook()
                    }
                    .onKeyPress(.escape) {
                        guard !isSendingWebhook else { return .ignored }
                        webhookDraft = ""
                        webhookError = nil
                        focusedField = nil
                        return .handled
                    }
                Button {
                    submitFeishuWebhook()
                } label: {
                    if isSendingWebhook {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text(AppLocalization.string("发送", locale: locale))
                    }
                }
                .buttonStyle(SettingsTintedButtonStyle(selected: true))
                .controlSize(.small)
                .keepsIntrinsicWidth()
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

    private var inputSurfaceFill: Color {
        Color.white.opacity(reduceTransparency ? 0.16 : surfaceTone.frostedCardTintOpacity(isInput: true) + 0.05)
    }

    private func formattedPlatformError(platform: IMPlatform, error: IMNotificationAdapterError) -> String {
        let label = AppLocalization.string(platform.titleKey, locale: locale)
        return "\(label): \(IMNotificationsPlugin.localizedError(error, locale: locale))"
    }

    static func relativeTimestamp(for date: Date, now: Date, locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
