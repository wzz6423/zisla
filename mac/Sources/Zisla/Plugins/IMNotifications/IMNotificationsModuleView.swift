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

    struct IMTimelineEntry: Identifiable, Equatable {
        enum Kind: Equatable {
            case timestamp(String)
            case message(
                IMNotificationMessage,
                isRunStart: Bool,
                isRunEnd: Bool,
                showSender: Bool,
                showAvatar: Bool
            )
        }

        let id: String
        let kind: Kind
    }

    private static let bottomAnchorID = "im-conversation-bottom-anchor"
    private static let timestampClusterInterval: TimeInterval = 300
    private static let iMessageBlue = Color(red: 0.04, green: 0.52, blue: 1.0)
    private static let avatarSize: CGFloat = 24
    private static let avatarSpacing: CGFloat = 6
    private static let avatarPalette: [Color] = [
        Color(red: 0.49, green: 0.57, blue: 0.85),
        Color(red: 0.35, green: 0.67, blue: 0.72),
        Color(red: 0.62, green: 0.52, blue: 0.82),
        Color(red: 0.83, green: 0.49, blue: 0.46),
        Color(red: 0.45, green: 0.69, blue: 0.52),
        Color(red: 0.82, green: 0.61, blue: 0.36),
    ]

    @State private var selectedPlatform: IMPlatform?
    @State private var activeConversation: IMConversationSummary?
    @State private var conversationMessages: [IMNotificationMessage] = []
    @State private var isLoadingConversation = false
    @State private var conversationError: String?
    @State private var conversationLoadTask: Task<Void, Never>?
    @State private var postSendReloadTask: Task<Void, Never>?
    @State private var conversationRequestGeneration = 0
    @State private var replyDraft = ""
    @State private var isSendingReply = false
    @State private var replyError: String?
    @State private var replyErrorNeedsAutomationSettings = false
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
                if plugin.isEnabled {
                    Task { @MainActor in
                        _ = await plugin.requestContactsAccessIfNeeded()
                    }
                }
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
                replyErrorNeedsAutomationSettings = false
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
            postSendReloadTask?.cancel()
            postSendReloadTask = nil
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
                    let preview = if conversation.isGroup,
                                     !latest.isFromMe,
                                     !latest.sender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        "\(latest.sender): \(latest.previewText)"
                    } else {
                        latest.previewText
                    }
                    Text(verbatim: preview)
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
        let isNight = surfaceTone == .night
        let timelineFill = isNight
            ? Color.black.opacity(reduceTransparency ? 0.90 : 0.34)
            : Color(white: 0.97).opacity(reduceTransparency ? 0.96 : 0.62)
        let entries = Self.timelineEntries(
            for: conversationMessages,
            isGroup: conversation.isGroup,
            now: plugin.currentTime,
            locale: locale
        )
        let scrollKey = "\(conversation.id)|\(conversationMessages.count)|\(conversationMessages.last?.id ?? "")|\(isLoadingConversation)"
        return VStack(spacing: 8) {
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
                    Color.zislaWarning.opacity(reduceTransparency ? 0.22 : 0.14),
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
                        // Use an eager VStack (history is capped at 50 messages) so row heights are exact
                        // on the first layout pass and scrolling to the bottom never lands mid-thread.
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(entries) { entry in
                                switch entry.kind {
                                case let .timestamp(label):
                                    timestampDivider(label, isNight: isNight)
                                case let .message(message, isRunStart, isRunEnd, showSender, showAvatar):
                                    messageBubble(
                                        message,
                                        isGroup: conversation.isGroup,
                                        isRunStart: isRunStart,
                                        isRunEnd: isRunEnd,
                                        showSender: showSender,
                                        showAvatar: showAvatar,
                                        isNight: isNight
                                    )
                                    .id(message.id)
                                }
                            }
                            Color.clear
                                .frame(height: 1)
                                .id(Self.bottomAnchorID)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                    }
                    .id(conversation.id)
                    .defaultScrollAnchor(.bottom)
                    .scrollIndicators(.visible)
                    .thinScrollChrome()
                    .task(id: scrollKey) {
                        guard !conversationMessages.isEmpty else { return }
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                        await Task.yield()
                        guard !Task.isCancelled else { return }
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                        try? await Task.sleep(for: .milliseconds(60))
                        guard !Task.isCancelled else { return }
                        proxy.scrollTo(Self.bottomAnchorID, anchor: .bottom)
                    }
                }
            }
        }
        .background(timelineFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private func timestampDivider(_ label: String, isNight: Bool) -> some View {
        Text(verbatim: label)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(isNight ? Color.white.opacity(0.68) : Color.black.opacity(0.56))
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.top, 10)
            .padding(.bottom, 4)
    }

    private func messageBubble(
        _ message: IMNotificationMessage,
        isGroup: Bool,
        isRunStart: Bool,
        isRunEnd: Bool,
        showSender: Bool,
        showAvatar: Bool,
        isNight: Bool
    ) -> some View {
        let bubbleShape = UnevenRoundedRectangle(
            topLeadingRadius: 15,
            bottomLeadingRadius: (!message.isFromMe && isRunEnd) ? 5 : 15,
            bottomTrailingRadius: (message.isFromMe && isRunEnd) ? 5 : 15,
            topTrailingRadius: 15,
            style: .continuous
        )
        let bubbleFill = message.isFromMe
            ? Self.iMessageBlue
            : (isNight
                ? Color(white: 0.24).opacity(reduceTransparency ? 1.0 : 0.94)
                : Color(white: 0.91).opacity(reduceTransparency ? 1.0 : 0.95))
        let bubbleTextColor: Color = message.isFromMe
            ? .white
            : (isNight ? Color.white.opacity(0.95) : Color.black.opacity(0.90))
        let senderTextColor = isNight ? Color.white.opacity(0.74) : Color.black.opacity(0.62)
        let avatarColumnWidth = (isGroup && !message.isFromMe) ? Self.avatarSize + Self.avatarSpacing : 0

        let isEmojiOnly = Self.isLargeEmojiOnly(message.previewText)
        let exactTimestamp = Self.conversationTimestampLabel(
            for: message.timestamp,
            now: plugin.currentTime,
            locale: locale
        )

        return VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 2) {
            if showSender {
                Text(verbatim: message.sender)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(senderTextColor)
                    .lineLimit(1)
                    .padding(.leading, avatarColumnWidth + 8)
            }
            HStack(alignment: .bottom, spacing: Self.avatarSpacing) {
                if message.isFromMe {
                    Spacer(minLength: 56)
                } else if isGroup {
                    if showAvatar {
                        senderAvatar(for: message)
                    } else {
                        Color.clear
                            .frame(width: Self.avatarSize, height: 1)
                    }
                }
                if isEmojiOnly {
                    Text(verbatim: message.previewText)
                        .font(.system(size: 28))
                        .textSelection(.enabled)
                        .padding(.horizontal, 2)
                        .padding(.vertical, 1)
                        .help(exactTimestamp)
                } else {
                    Text(verbatim: message.previewText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(bubbleTextColor)
                        .multilineTextAlignment(.leading)
                        .textSelection(.enabled)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 6)
                        .background(bubbleFill, in: bubbleShape)
                        .help(exactTimestamp)
                }
                if !message.isFromMe {
                    Spacer(minLength: 56)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromMe ? .trailing : .leading)
        .padding(.top, isRunStart ? 8 : 2)
    }

    @ViewBuilder
    private func senderAvatar(for message: IMNotificationMessage) -> some View {
        if let data = plugin.contactAvatarData(for: message),
           let image = NSImage(data: data) {
            Image(nsImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: Self.avatarSize, height: Self.avatarSize)
                .clipShape(Circle())
        } else {
            let label = Self.avatarInitial(for: message.sender)
            let tint = Self.avatarColor(for: message.senderID ?? message.sender)
            Circle()
                .fill(tint.gradient)
                .frame(width: Self.avatarSize, height: Self.avatarSize)
                .overlay {
                    Text(verbatim: label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white)
                }
        }
    }

    private func conversationReplyTarget(for conversation: IMConversationSummary) -> IMNotificationMessage? {
        if let latestWithGUID = conversationMessages.reversed().first(where: { $0.canReply && $0.chatGUID != nil }) {
            return latestWithGUID
        }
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
            let isEmpty = replyDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let isNight = surfaceTone == .night
            let capsuleFill = isNight
                ? Color.white.opacity(reduceTransparency ? 0.16 : 0.10)
                : Color.white.opacity(reduceTransparency ? 0.96 : 0.78)
            let borderStroke = isNight
                ? Color.white.opacity(0.18)
                : Color.black.opacity(0.12)
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    TextField(AppLocalization.string("输入回复内容…", locale: locale), text: $replyDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(isNight ? Color.white : Color.black.opacity(0.90))
                        .padding(.leading, 12)
                        .padding(.trailing, 4)
                        .padding(.vertical, 6)
                        .focused($focusedField, equals: .conversationReply)
                        .disabled(isSendingReply)
                        .onSubmit {
                            submitConversationReply(to: replyTarget, in: conversation)
                        }
                    Button {
                        submitConversationReply(to: replyTarget, in: conversation)
                    } label: {
                        Group {
                            if isSendingReply {
                                ProgressView()
                                    .controlSize(.mini)
                                    .tint(.white)
                            } else {
                                Image(systemName: "arrow.up")
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: 24, height: 24)
                        .background(
                            (isEmpty || isSendingReply)
                                ? Color.gray.opacity(0.45)
                                : Self.iMessageBlue,
                            in: Circle()
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 4)
                    .disabled(isSendingReply || isEmpty)
                    .accessibilityLabel(AppLocalization.string("发送", locale: locale))
                }
                .background(capsuleFill, in: Capsule())
                .overlay {
                    Capsule()
                        .strokeBorder(borderStroke, lineWidth: 1)
                }
                if let replyError {
                    HStack(spacing: 8) {
                        Text(verbatim: replyError)
                            .font(.system(size: 10))
                            .foregroundStyle(.red)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if replyErrorNeedsAutomationSettings {
                            Button(AppLocalization.string("打开系统设置", locale: locale)) {
                                plugin.openAutomationSettings()
                            }
                            .buttonStyle(SettingsTintedButtonStyle(selected: true))
                            .controlSize(.mini)
                            .keepsIntrinsicWidth()
                        }
                    }
                    .padding(.horizontal, 6)
                }
            }
        }
    }

    private func openConversation(_ conversation: IMConversationSummary) {
        conversationLoadTask?.cancel()
        postSendReloadTask?.cancel()
        postSendReloadTask = nil
        conversationRequestGeneration &+= 1
        activeConversation = conversation
        replyDraft = ""
        replyError = nil
        replyErrorNeedsAutomationSettings = false
        conversationError = nil
        conversationMessages = plugin.service.cachedConversationMessages(
            platform: conversation.platform,
            channelID: conversation.channelID
        )
        plugin.markConversationAsRead(conversation)
        reloadConversationHistory(conversation)
        if conversation.platform == .messages {
            let targetID = conversation.id
            Task { @MainActor in
                let granted = await plugin.requestContactsAccessIfNeeded()
                guard granted, activeConversation?.id == targetID else { return }
                reloadConversationHistory(conversation)
            }
        }
    }

    private func closeConversation() {
        conversationLoadTask?.cancel()
        conversationLoadTask = nil
        postSendReloadTask?.cancel()
        postSendReloadTask = nil
        conversationRequestGeneration &+= 1
        activeConversation = nil
        conversationMessages = []
        isLoadingConversation = false
        conversationError = nil
        replyDraft = ""
        replyError = nil
        replyErrorNeedsAutomationSettings = false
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
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard activeConversation?.id == conversation.id,
              !trimmedDraft.isEmpty,
              !isSendingReply
        else { return }
        isSendingReply = true
        replyError = nil
        replyErrorNeedsAutomationSettings = false
        Task { @MainActor in
            defer { isSendingReply = false }
            do {
                try await plugin.service.sendReply(to: message, text: draft)
                guard activeConversation?.id == conversation.id else { return }
                replyDraft = ""
                let optimistic = IMNotificationMessage(
                    platform: conversation.platform,
                    messageID: "local-\(UUID().uuidString)",
                    sender: "",
                    channelID: conversation.channelID,
                    threadID: message.threadID,
                    previewText: trimmedDraft,
                    timestamp: plugin.currentTime,
                    isRead: true,
                    canReply: message.canReply,
                    replyTarget: message.replyTarget,
                    chatGUID: message.chatGUID,
                    isGroup: conversation.isGroup,
                    isFromMe: true,
                    conversationTitle: conversation.title
                )
                conversationMessages.append(optimistic)
                postSendReloadTask?.cancel()
                let targetID = conversation.id
                if conversation.platform == .messages {
                    // Wait for Messages.app to flush the sent row to chat.db so the optimistic bubble isn't replaced early.
                    postSendReloadTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(700))
                        guard !Task.isCancelled, activeConversation?.id == targetID else { return }
                        reloadConversationHistory(conversation)
                        await plugin.refreshNow()
                    }
                } else {
                    reloadConversationHistory(conversation)
                    await plugin.refreshNow()
                    postSendReloadTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(700))
                        guard !Task.isCancelled, activeConversation?.id == targetID else { return }
                        reloadConversationHistory(conversation)
                    }
                }
            } catch let error as IMNotificationAdapterError {
                if activeConversation?.id == conversation.id {
                    replyError = IMNotificationsPlugin.localizedError(error, locale: locale)
                    replyErrorNeedsAutomationSettings = (error == .permissionRequired(.automation))
                }
            } catch {
                if activeConversation?.id == conversation.id {
                    replyError = AppLocalization.string("发送失败", locale: locale)
                    replyErrorNeedsAutomationSettings = false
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

    static func timelineEntries(
        for messages: [IMNotificationMessage],
        isGroup: Bool,
        now: Date,
        locale: Locale
    ) -> [IMTimelineEntry] {
        var entries: [IMTimelineEntry] = []
        entries.reserveCapacity(messages.count * 2)
        for index in messages.indices {
            let message = messages[index]
            let previous = index > 0 ? messages[index - 1] : nil
            let next = index + 1 < messages.count ? messages[index + 1] : nil

            let startsTimeCluster = previous.map {
                message.timestamp.timeIntervalSince($0.timestamp) >= timestampClusterInterval
            } ?? true
            if startsTimeCluster {
                entries.append(IMTimelineEntry(
                    id: "ts:\(message.id)",
                    kind: .timestamp(conversationTimestampLabel(for: message.timestamp, now: now, locale: locale))
                ))
            }

            let nextStartsTimeCluster = next.map {
                $0.timestamp.timeIntervalSince(message.timestamp) >= timestampClusterInterval
            } ?? true
            let senderKey = senderGroupingKey(for: message)
            let matchesPrevious = !startsTimeCluster
                && previous?.isFromMe == message.isFromMe
                && (message.isFromMe || senderGroupingKey(for: previous!) == senderKey)
            let matchesNext = !nextStartsTimeCluster
                && next?.isFromMe == message.isFromMe
                && (message.isFromMe || senderGroupingKey(for: next!) == senderKey)

            let isRunStart = !matchesPrevious
            let isRunEnd = !matchesNext
            let trimmedSender = message.sender.trimmingCharacters(in: .whitespacesAndNewlines)
            let showSender = isGroup && !message.isFromMe && isRunStart && !trimmedSender.isEmpty
            let showAvatar = isGroup && !message.isFromMe && isRunEnd

            entries.append(IMTimelineEntry(
                id: message.id,
                kind: .message(
                    message,
                    isRunStart: isRunStart,
                    isRunEnd: isRunEnd,
                    showSender: showSender,
                    showAvatar: showAvatar
                )
            ))
        }
        return entries
    }

    private static func senderGroupingKey(for message: IMNotificationMessage) -> String {
        let raw = (message.senderID ?? message.sender).trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.lowercased()
    }

    static func avatarInitial(for name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }

    static func isLargeEmojiOnly(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 3 else { return false }
        return trimmed.allSatisfy { character in
            let scalars = character.unicodeScalars
            guard !scalars.isEmpty else { return false }
            let hasASCII = scalars.allSatisfy { $0.isASCII }
            guard !hasASCII else { return false }
            return scalars.contains {
                $0.properties.isEmojiPresentation || ($0.properties.isEmoji && $0.value >= 0x2300)
            }
        }
    }

    private static func avatarColor(for key: String) -> Color {
        let hash = key.unicodeScalars.reduce(5381) { (($0 &<< 5) &+ $0) &+ Int($1.value) }
        return avatarPalette[abs(hash) % avatarPalette.count]
    }

    static func conversationTimestampLabel(for date: Date, now: Date, locale: Locale) -> String {
        var calendar = Calendar.autoupdatingCurrent
        calendar.locale = locale
        let formatter = DateFormatter()
        formatter.locale = locale
        if calendar.isDate(date, inSameDayAs: now) {
            formatter.dateStyle = .none
            formatter.timeStyle = .short
        } else {
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            formatter.doesRelativeDateFormatting = true
        }
        return formatter.string(from: date)
    }

    static func relativeTimestamp(for date: Date, now: Date, locale: Locale) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        return formatter.localizedString(for: date, relativeTo: now)
    }
}
