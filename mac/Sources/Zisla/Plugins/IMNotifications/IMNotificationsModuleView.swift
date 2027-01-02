import ImageIO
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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

    private struct ActiveScreenEffect: Equatable {
        let effect: IMMessageEffect
        let text: String
        let isFromMe: Bool
        let token: UUID
    }

    private struct BubblePhysicsState: Equatable {
        let messageID: String
        var scaleX: CGFloat = 1
        var scaleY: CGFloat = 1
        var offsetX: CGFloat = 0
        var offsetY: CGFloat = 0
        var rotation: Double = 0
        var opacity: Double = 1
        let token: UUID
    }

    @State private var selectedPlatform: IMPlatform?
    @State private var selectedCategory: IMConversationCategory = .all
    @State private var activeConversation: IMConversationSummary?
    @State private var conversationMessages: [IMNotificationMessage] = []
    @State private var isLoadingConversation = false
    @State private var conversationError: String?
    @State private var conversationLoadTask: Task<Void, Never>?
    @State private var postSendReloadTask: Task<Void, Never>?
    @State private var screenEffectDismissTask: Task<Void, Never>?
    @State private var bubbleEffectResetTask: Task<Void, Never>?
    @State private var invisibleInkRecloakTasks: [String: Task<Void, Never>] = [:]
    @State private var conversationRequestGeneration = 0
    @State private var replyDraft = ""
    @State private var isSendingReply = false
    @State private var replyError: String?
    @State private var replyErrorNeedsAutomationSettings = false
    @State private var webhookDraft = ""
    @State private var isSendingWebhook = false
    @State private var webhookError: String?
    @State private var activeScreenEffect: ActiveScreenEffect?
    @State private var bubblePhysics: BubblePhysicsState?
    @State private var timelineShakeOffset: CGSize = .zero
    @State private var revealedInvisibleInkIDs: Set<String> = []
    @State private var autoPlayedEffectConversations: Set<String> = []
    @FocusState private var focusedField: ModuleField?

    private var visiblePlatforms: [IMPlatform] {
        IMPlatform.allCases.filter { plugin.enabledPlatforms.contains($0) }
    }

    private var allPlatformConversations: [IMConversationSummary] {
        plugin.conversations(for: selectedPlatform, category: .all)
    }

    private var deletedConversations: [IMDeletedConversationRecord] {
        plugin.deletedConversations(for: selectedPlatform)
    }

    private var categoryFilterOptions: [IMConversationCategory] {
        let showsSenderCategories = plugin.messagesEnabled && (selectedPlatform == nil || selectedPlatform == .messages)
        var options: [IMConversationCategory] = showsSenderCategories
            ? [.all, .knownSenders, .unknownSenders, .unread]
            : [.all, .unread]
        if !deletedConversations.isEmpty || selectedCategory == .recentlyDeleted {
            options.append(.recentlyDeleted)
        }
        return options
    }

    private var conversations: [IMConversationSummary] {
        IMNotificationService.filterConversations(allPlatformConversations, category: selectedCategory)
    }

    private var scopedUnreadCount: Int {
        allPlatformConversations.reduce(0) { $0 + $1.unreadCount }
    }

    private var showsFeishuWebhookBar: Bool {
        activeConversation == nil
            && plugin.feishuEnabled
            && plugin.hasFeishuWebhook
            && (selectedPlatform == nil || selectedPlatform == .feishu)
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
        ZStack {
            VStack(alignment: .leading, spacing: 8) {
                if let conversation = activeConversation {
                    VStack(alignment: .leading, spacing: 10) {
                        conversationHeaderBar(conversation)
                        conversationTimeline(conversation)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        conversationReplyBar(conversation)
                    }
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .asymmetric(
                                insertion: .move(edge: .trailing).combined(with: .opacity),
                                removal: .move(edge: .trailing).combined(with: .opacity)
                            )
                    )
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        headerBar
                            .zIndex(1)
                        if !plugin.enabledPlatforms.isEmpty {
                            categoryBar
                                .zIndex(0.5)
                        }
                        if showsFeishuWebhookBar {
                            feishuWebhookQuickSendBar
                        }
                        contentBody
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            if let activeScreenEffect, activeConversation != nil {
                IMMessageEffectOverlayView(
                    effect: activeScreenEffect.effect,
                    text: activeScreenEffect.text,
                    isFromMe: activeScreenEffect.isFromMe,
                    token: activeScreenEffect.token
                )
                .id(activeScreenEffect.token)
            }
        }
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
        }
        .onChange(of: plugin.enabledPlatforms) { _, platforms in
            if let selectedPlatform, !platforms.contains(selectedPlatform) {
                self.selectedPlatform = nil
            }
            if let activeConversation, !platforms.contains(activeConversation.platform) {
                closeConversation()
            }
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
        .onChange(of: selectedPlatform) { _, _ in
            if !categoryFilterOptions.contains(selectedCategory) {
                selectedCategory = .all
            }
        }
        .onChange(of: plugin.service.deletedConversations) { _, records in
            if selectedCategory == .recentlyDeleted, records.isEmpty {
                selectedCategory = .all
            }
        }
        .onDisappear {
            conversationLoadTask?.cancel()
            conversationLoadTask = nil
            postSendReloadTask?.cancel()
            postSendReloadTask = nil
            screenEffectDismissTask?.cancel()
            screenEffectDismissTask = nil
            bubbleEffectResetTask?.cancel()
            bubbleEffectResetTask = nil
            cancelInvisibleInkRecloakTasks()
            activeScreenEffect = nil
            bubblePhysics = nil
            timelineShakeOffset = .zero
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

    private var categoryBar: some View {
        DraggableGlassSelector(
            selection: $selectedCategory,
            options: categoryFilterOptions,
            selectionID: "im-category-filter-selection",
            usesLiquidGlass: visualStyle == .transparent,
            accessibilityLabel: { AppLocalization.string($0.titleKey, locale: locale) },
            optionIsEnabled: { _ in !isSendingReply },
            onDragSelectionChange: { haptic(.alignment) }
        ) { option, isActive in
            HStack(spacing: 3.5) {
                Image(systemName: option.symbol)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(AppLocalization.string(option.titleKey, locale: locale))
                    .fitsSingleLine()
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(isActive ? .primary : .secondary)
            .padding(.horizontal, 9)
            .frame(minHeight: 19)
            .skeuomorphicHoverGroup()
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
        } else if selectedCategory == .recentlyDeleted {
            if deletedConversations.isEmpty {
                emptyStateCard(
                    symbol: "trash",
                    titleKey: "暂无消息",
                    detailKey: nil
                )
            } else {
                deletedConversationList
            }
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

    private var deletedConversationList: some View {
        ScrollView(.vertical) {
            LazyVStack(spacing: 8) {
                ForEach(deletedConversations) { record in
                    deletedConversationRow(record)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, 6)
        }
        .scrollIndicators(.visible)
        .thinScrollChrome()
        .frame(maxWidth: .infinity)
    }

    private func deletedConversationRow(_ record: IMDeletedConversationRecord) -> some View {
        let baseOpacity = surfaceTone == .night ? 0.05 : 0.08
        let cardFill = Color.white.opacity(reduceTransparency ? 0.12 : baseOpacity * 0.72)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                Image(systemName: record.platform.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(AppLocalization.string(record.platform.titleKey, locale: locale))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(verbatim: record.title)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(verbatim: Self.relativeTimestamp(for: record.deletedAt, now: plugin.currentTime, locale: locale))
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            Text(verbatim: record.previewText)
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .lineLimit(2)
            HStack(spacing: 12) {
                Button(AppLocalization.string("im.conversation.restore", locale: locale)) {
                    plugin.restoreDeletedConversation(record)
                }
                .font(.system(size: 11, weight: .medium))
                .buttonStyle(.plain)
                .foregroundStyle(Self.iMessageBlue)
                Button(AppLocalization.string("im.conversation.delete_permanently", locale: locale)) {
                    plugin.permanentlyDeleteConversation(record)
                }
                .font(.system(size: 11))
                .buttonStyle(.plain)
                .foregroundStyle(.red)
                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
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

            HStack(spacing: 12) {
                if hasUnread {
                    Button(AppLocalization.string("标为已读", locale: locale)) {
                        plugin.markConversationAsRead(conversation)
                    }
                    .font(.system(size: 11))
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .disabled(isSendingReply)
                }
                Spacer(minLength: 0)
                Button {
                    confirmDeleteConversation(conversation)
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help(AppLocalization.string("im.conversation.delete", locale: locale))
                .accessibilityLabel(AppLocalization.string("im.conversation.delete", locale: locale))
                .disabled(isSendingReply)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(cardFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu {
            if hasUnread {
                Button(AppLocalization.string("标为已读", locale: locale)) {
                    plugin.markConversationAsRead(conversation)
                }
            }
            Button(role: .destructive) {
                confirmDeleteConversation(conversation)
            } label: {
                Label(AppLocalization.string("im.conversation.delete", locale: locale), systemImage: "trash")
            }
        }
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
            IconButton(
                symbol: "trash",
                help: AppLocalization.string("im.conversation.delete", locale: locale),
                size: .compact
            ) {
                confirmDeleteConversation(conversation)
            }
            .disabled(isSendingReply)
            .accessibilityLabel(AppLocalization.string("im.conversation.delete", locale: locale))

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
                                    timestampDivider(label)
                                case let .message(message, isRunStart, isRunEnd, showSender, showAvatar):
                                    messageBubble(
                                        message,
                                        isGroup: conversation.isGroup,
                                        isRunStart: isRunStart,
                                        isRunEnd: isRunEnd,
                                        showSender: showSender,
                                        showAvatar: showAvatar
                                    )
                                    .id(message.id)
                                    .zIndex(bubblePhysics?.messageID == message.id ? 20 : 0)
                                    .transition(
                                        reduceMotion
                                            ? .opacity
                                            : .asymmetric(
                                                insertion: .scale(
                                                    scale: 0.90,
                                                    anchor: message.isFromMe ? .bottomTrailing : .bottomLeading
                                                )
                                                .combined(with: .move(edge: .bottom))
                                                .combined(with: .opacity),
                                                removal: .opacity
                                            )
                                    )
                                }
                            }
                            Color.clear
                                .frame(height: 1)
                                .id(Self.bottomAnchorID)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 6)
                        .offset(timelineShakeOffset)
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
    }

    private func timestampDivider(_ label: String) -> some View {
        Text(verbatim: label)
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(.secondary)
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
        showAvatar: Bool
    ) -> some View {
        let bubbleShape = IMessageBubbleShape(
            isFromMe: message.isFromMe,
            hasTail: isRunEnd
        )
        let incomingFill = Color.white.opacity(
            reduceTransparency ? 0.24 : (visualStyle == .transparent ? 0.16 : 0.13)
        )
        let bubbleFill = message.isFromMe ? Self.iMessageBlue : incomingFill
        let bubbleTextColor: Color = message.isFromMe ? .white : .primary
        let avatarColumnWidth = (isGroup && !message.isFromMe) ? Self.avatarSize + Self.avatarSpacing : 0
        let displayBodyText: String? = message.attachments.isEmpty ? message.previewText : message.captionText
        let isEmojiOnly = displayBodyText.map(Self.isLargeEmojiOnly) ?? false
        let exactTimestamp = Self.conversationTimestampLabel(
            for: message.timestamp,
            now: plugin.currentTime,
            locale: locale
        )
        let isInvisibleInkHidden = message.expressiveEffect == .invisibleInk
            && !revealedInvisibleInkIDs.contains(message.id)
        let physics: BubblePhysicsState? = bubblePhysics?.messageID == message.id ? bubblePhysics : nil
        let bubbleScaleX = physics?.scaleX ?? 1.0
        let bubbleScaleY = physics?.scaleY ?? 1.0
        let bubbleOpacity = physics?.opacity ?? 1.0
        let bubbleOffsetX = physics?.offsetX ?? 0
        let bubbleOffsetY = physics?.offsetY ?? 0
        let bubbleRotation = physics?.rotation ?? 0
        let scaleAnchor: UnitPoint = message.isFromMe ? .bottomTrailing : .bottomLeading

        return VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 2) {
            if showSender {
                Text(verbatim: message.sender)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .padding(.leading, avatarColumnWidth + 12)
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
                VStack(alignment: message.isFromMe ? .trailing : .leading, spacing: 4) {
                    if !message.attachments.isEmpty {
                        ForEach(message.attachments) { attachment in
                            IMAttachmentCardView(
                                attachment: attachment,
                                isFromMe: message.isFromMe,
                                visualStyle: visualStyle,
                                reduceTransparency: reduceTransparency,
                                locale: locale
                            )
                        }
                        .padding(message.isFromMe ? .trailing : .leading, isRunEnd ? 4.5 : 4.5)
                        .blur(radius: (displayBodyText == nil && isInvisibleInkHidden) ? 6.5 : 0)
                        .overlay {
                            if displayBodyText == nil, message.expressiveEffect == .invisibleInk {
                                IMInvisibleInkOverlayView(isHidden: !isInvisibleInkHidden)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                        }
                    }
                    if let bodyText = displayBodyText {
                        if isEmojiOnly {
                            Text(verbatim: bodyText)
                                .font(.system(size: 28))
                                .textSelection(.enabled)
                                .padding(.horizontal, 2)
                                .padding(.vertical, 1)
                                .blur(radius: isInvisibleInkHidden ? 6.5 : 0)
                                .overlay {
                                    if message.expressiveEffect == .invisibleInk {
                                        IMInvisibleInkOverlayView(isHidden: !isInvisibleInkHidden)
                                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                    }
                                }
                        } else {
                            let leadingPadding: CGFloat = isRunEnd ? (message.isFromMe ? 12 : 16.5) : 12
                            let trailingPadding: CGFloat = isRunEnd ? (message.isFromMe ? 16.5 : 12) : 12
                            let topPadding: CGFloat = 6.5
                            let bottomPadding: CGFloat = isRunEnd ? 9.0 : 6.5
                            Text(verbatim: bodyText)
                                .font(.system(size: 12.5))
                                .foregroundStyle(bubbleTextColor)
                                .multilineTextAlignment(.leading)
                                .textSelection(.enabled)
                                .blur(radius: isInvisibleInkHidden ? 6.5 : 0)
                                .padding(.leading, leadingPadding)
                                .padding(.trailing, trailingPadding)
                                .padding(.top, topPadding)
                                .padding(.bottom, bottomPadding)
                                .background(bubbleFill, in: bubbleShape)
                                .overlay {
                                    if message.expressiveEffect == .invisibleInk {
                                        IMInvisibleInkOverlayView(isHidden: !isInvisibleInkHidden)
                                            .clipShape(bubbleShape)
                                    }
                                }
                                .overlay {
                                    if !message.isFromMe {
                                        bubbleShape.strokeBorder(
                                            Color.white.opacity(visualStyle == .transparent ? 0.14 : 0.08),
                                            lineWidth: 0.5
                                        )
                                    }
                                }
                                // Offset non-tail bubbles inward by tailWidth so outer edges line up vertically.
                                .padding(message.isFromMe ? .trailing : .leading, isRunEnd ? 0 : 4.5)
                        }
                    }
                }
                .contentShape(Rectangle())
                .scaleEffect(x: bubbleScaleX, y: bubbleScaleY, anchor: scaleAnchor)
                .offset(x: bubbleOffsetX, y: bubbleOffsetY)
                .rotationEffect(.degrees(bubbleRotation))
                .opacity(bubbleOpacity)
                .onHover { hovering in
                    if hovering, message.expressiveEffect == .invisibleInk {
                        revealInvisibleInk(for: message.id)
                    }
                }
                .onTapGesture {
                    if isInvisibleInkHidden {
                        revealInvisibleInk(for: message.id)
                    }
                }
                .accessibilityHint(
                    isInvisibleInkHidden
                        ? AppLocalization.string("im.effect.invisible_ink_hint", locale: locale)
                        : ""
                )
                .help(exactTimestamp)
                if !message.isFromMe {
                    Spacer(minLength: 56)
                }
            }
            if let effect = message.expressiveEffect {
                Button {
                    triggerEffect(effect, for: message)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.counterclockwise")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(AppLocalization.string("im.effect.replay", locale: locale))
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(Self.iMessageBlue)
                }
                .buttonStyle(.plain)
                .padding(.leading, message.isFromMe ? 0 : avatarColumnWidth + 6)
                .padding(.trailing, message.isFromMe ? 4 : 0)
                .padding(.top, 1)
            }
        }
        .frame(maxWidth: .infinity, alignment: message.isFromMe ? .trailing : .leading)
        .padding(.top, isRunStart ? 8 : 2)
    }

    @ViewBuilder
    private func senderAvatar(for message: IMNotificationMessage) -> some View {
        let avatarKey = message.senderID ?? message.sender
        if let data = plugin.contactAvatarData(for: message),
           let image = IMViewRenderCache.avatarImage(for: avatarKey, data: data) {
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
            let capsuleFill = visualStyle == .transparent
                ? Color.black.opacity(reduceTransparency ? 0.45 : 0.24)
                : inputSurfaceFill
            let borderStroke = Color.strokeCard
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    TextField(AppLocalization.string("输入回复内容…", locale: locale), text: $replyDraft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5))
                        .foregroundStyle(.primary)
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

    /// Builds a standalone native alert for deleting an Echo conversation without an island scrim.
    static func makeDeleteConversationAlert(locale: Locale) -> NSAlert {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = AppLocalization.string("im.conversation.delete", locale: locale)
        alert.informativeText = AppLocalization.string("im.conversation.delete_confirm_message", locale: locale)
        let deleteButton = alert.addButton(withTitle: AppLocalization.string("im.conversation.delete", locale: locale))
        deleteButton.hasDestructiveAction = true
        let cancelButton = alert.addButton(withTitle: AppLocalization.string("取消", locale: locale))
        cancelButton.keyEquivalent = "\u{1b}"
        return alert
    }

    private func confirmDeleteConversation(_ conversation: IMConversationSummary) {
        let alert = Self.makeDeleteConversationAlert(locale: locale)
        WindowPlacement.prepareModal(alert.window, on: WindowPlacement.screenUnderMouse())
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        performDelete(conversation)
    }

    private func performDelete(_ conversation: IMConversationSummary) {
        plugin.deleteConversation(conversation)
        if activeConversation?.id == conversation.id {
            closeConversation()
        }
    }

    private func revealInvisibleInk(for messageID: String) {
        invisibleInkRecloakTasks[messageID]?.cancel()
        _ = withAnimation(reduceMotion ? nil : .easeOut(duration: 0.42)) {
            revealedInvisibleInkIDs.insert(messageID)
        }
        guard !reduceMotion else { return }
        invisibleInkRecloakTasks[messageID] = Task { @MainActor in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            _ = withAnimation(.easeInOut(duration: 0.45)) {
                revealedInvisibleInkIDs.remove(messageID)
            }
            invisibleInkRecloakTasks.removeValue(forKey: messageID)
        }
    }

    private func cancelInvisibleInkRecloakTasks() {
        for task in invisibleInkRecloakTasks.values {
            task.cancel()
        }
        invisibleInkRecloakTasks.removeAll()
    }

    private func triggerEffect(_ effect: IMMessageEffect, for message: IMNotificationMessage) {
        guard !reduceMotion else {
            if effect == .invisibleInk {
                revealedInvisibleInkIDs.insert(message.id)
            }
            return
        }
        if effect == .invisibleInk {
            if revealedInvisibleInkIDs.contains(message.id) {
                invisibleInkRecloakTasks[message.id]?.cancel()
                invisibleInkRecloakTasks.removeValue(forKey: message.id)
                _ = withAnimation(.easeInOut(duration: 0.35)) {
                    revealedInvisibleInkIDs.remove(message.id)
                }
            } else {
                revealInvisibleInk(for: message.id)
            }
            return
        }
        if effect.isScreenEffect {
            screenEffectDismissTask?.cancel()
            let token = UUID()
            activeScreenEffect = ActiveScreenEffect(
                effect: effect,
                text: message.previewText,
                isFromMe: message.isFromMe,
                token: token
            )
            screenEffectDismissTask = Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(Int(IMMessageEffectOverlayView.duration * 1_000)))
                guard !Task.isCancelled, activeScreenEffect?.token == token else { return }
                activeScreenEffect = nil
            }
            return
        }

        bubbleEffectResetTask?.cancel()
        timelineShakeOffset = .zero
        let token = UUID()
        let id = message.id
        let isFromMe = message.isFromMe
        bubbleEffectResetTask = Task { @MainActor in
            switch effect {
            case .slam:
                withAnimation(.easeOut(duration: 0.18)) {
                    bubblePhysics = BubblePhysicsState(
                        messageID: id,
                        scaleX: 1.92,
                        scaleY: 1.92,
                        offsetX: isFromMe ? -16 : 16,
                        offsetY: -24,
                        rotation: isFromMe ? -5.5 : 5.5,
                        token: token
                    )
                }
                try? await Task.sleep(for: .milliseconds(210))
                guard !Task.isCancelled, bubblePhysics?.token == token else { return }
                withAnimation(.easeIn(duration: 0.10)) {
                    bubblePhysics = BubblePhysicsState(
                        messageID: id,
                        scaleX: 1.15,
                        scaleY: 0.84,
                        offsetX: 0,
                        offsetY: 2,
                        rotation: 0,
                        token: token
                    )
                }
                try? await Task.sleep(for: .milliseconds(100))
                guard !Task.isCancelled, bubblePhysics?.token == token else { return }
                haptic(.alignment)
                withAnimation(.spring(response: 0.28, dampingFraction: 0.56)) {
                    bubblePhysics = nil
                }
                let shakes: [CGSize] = [
                    CGSize(width: 0, height: 6.5),
                    CGSize(width: -3.5, height: -4.5),
                    CGSize(width: 2.5, height: 3.0),
                    CGSize(width: -1.5, height: -1.5),
                    .zero,
                ]
                for offset in shakes {
                    withAnimation(.spring(response: 0.08, dampingFraction: 0.6)) {
                        timelineShakeOffset = offset
                    }
                    try? await Task.sleep(for: .milliseconds(45))
                    guard !Task.isCancelled else {
                        timelineShakeOffset = .zero
                        return
                    }
                }
                timelineShakeOffset = .zero
            case .loud:
                let inward: CGFloat = isFromMe ? -10 : 10
                let steps: [(scale: CGFloat, dx: CGFloat, dy: CGFloat, rot: Double)] = [
                    (1.48, inward - 3, -4, -3.5),
                    (1.78, inward + 4, -9, 4.0),
                    (1.66, inward - 4, -7, -3.8),
                    (1.76, inward + 3, -10, 3.6),
                    (1.60, inward - 3, -6, -2.8),
                    (1.46, inward + 2, -5, 2.2),
                    (1.30, inward * 0.5, -3, -1.4),
                    (1.14, 0, -1, 0.8),
                ]
                for step in steps {
                    withAnimation(.spring(response: 0.12, dampingFraction: 0.52)) {
                        bubblePhysics = BubblePhysicsState(
                            messageID: id,
                            scaleX: step.scale,
                            scaleY: step.scale,
                            offsetX: step.dx,
                            offsetY: step.dy,
                            rotation: step.rot,
                            token: token
                        )
                    }
                    try? await Task.sleep(for: .milliseconds(48))
                    guard !Task.isCancelled, bubblePhysics?.token == token else { return }
                }
                withAnimation(.spring(response: 0.32, dampingFraction: 0.68)) {
                    bubblePhysics = nil
                }
            case .gentle:
                bubblePhysics = BubblePhysicsState(
                    messageID: id,
                    scaleX: 0.56,
                    scaleY: 0.56,
                    opacity: 0.55,
                    token: token
                )
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled, bubblePhysics?.token == token else { return }
                withAnimation(.easeInOut(duration: 0.82)) {
                    bubblePhysics = nil
                }
            default:
                bubblePhysics = nil
            }
        }
    }

    private func openConversation(_ conversation: IMConversationSummary) {
        conversationLoadTask?.cancel()
        postSendReloadTask?.cancel()
        postSendReloadTask = nil
        screenEffectDismissTask?.cancel()
        bubbleEffectResetTask?.cancel()
        cancelInvisibleInkRecloakTasks()
        activeScreenEffect = nil
        bubblePhysics = nil
        timelineShakeOffset = .zero
        conversationRequestGeneration &+= 1
        withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.88)) {
            activeConversation = conversation
        }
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
        screenEffectDismissTask?.cancel()
        screenEffectDismissTask = nil
        bubbleEffectResetTask?.cancel()
        bubbleEffectResetTask = nil
        cancelInvisibleInkRecloakTasks()
        activeScreenEffect = nil
        bubblePhysics = nil
        timelineShakeOffset = .zero
        conversationRequestGeneration &+= 1
        withAnimation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.9)) {
            activeConversation = nil
        }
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
                if !reduceMotion,
                   autoPlayedEffectConversations.insert(conversation.id).inserted,
                   let latest = history.last,
                   let effect = latest.expressiveEffect,
                   effect != .invisibleInk {
                    triggerEffect(effect, for: latest)
                }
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
                withAnimation(reduceMotion ? nil : .spring(response: 0.28, dampingFraction: 0.80)) {
                    conversationMessages.append(optimistic)
                }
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
        let formatter = IMViewRenderCache.timestampFormatter(
            sameDay: calendar.isDate(date, inSameDayAs: now),
            locale: locale
        )
        return formatter.string(from: date)
    }

    static func relativeTimestamp(for date: Date, now: Date, locale: Locale) -> String {
        IMViewRenderCache.relativeFormatter(locale: locale)
            .localizedString(for: date, relativeTo: now)
    }
}

@MainActor
private enum IMViewRenderCache {
    private static let avatarImages: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 64
        return cache
    }()

    static let attachmentThumbnails: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 96
        return cache
    }()

    private static var sameDayFormatters: [String: DateFormatter] = [:]
    private static var otherDayFormatters: [String: DateFormatter] = [:]
    private static var relativeFormatters: [String: RelativeDateTimeFormatter] = [:]

    static func avatarImage(for key: String, data: Data) -> NSImage? {
        let cacheKey = "\(key)#\(data.count)" as NSString
        if let cached = avatarImages.object(forKey: cacheKey) {
            return cached
        }
        guard let image = NSImage(data: data) else { return nil }
        avatarImages.setObject(image, forKey: cacheKey)
        return image
    }

    static func timestampFormatter(sameDay: Bool, locale: Locale) -> DateFormatter {
        let id = locale.identifier
        if sameDay {
            if let cached = sameDayFormatters[id] { return cached }
            let formatter = DateFormatter()
            formatter.locale = locale
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            sameDayFormatters[id] = formatter
            return formatter
        }
        if let cached = otherDayFormatters[id] { return cached }
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        otherDayFormatters[id] = formatter
        return formatter
    }

    static func relativeFormatter(locale: Locale) -> RelativeDateTimeFormatter {
        let id = locale.identifier
        if let cached = relativeFormatters[id] { return cached }
        let formatter = RelativeDateTimeFormatter()
        formatter.locale = locale
        formatter.unitsStyle = .short
        relativeFormatters[id] = formatter
        return formatter
    }
}

struct IMAttachmentCardView: View {
    private nonisolated static let maxThumbnailFileBytes: Int64 = 50_000_000
    private nonisolated static let maxThumbnailPixelSize = 440

    let attachment: IMAttachment
    let isFromMe: Bool
    let visualStyle: IslandVisualStyle
    let reduceTransparency: Bool
    let locale: Locale

    @State private var thumbnail: NSImage?
    @State private var didAttemptThumbnail = false

    var body: some View {
        Group {
            if attachment.isImage, let thumbnail {
                Image(nsImage: thumbnail)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 210, maxHeight: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    }
            } else {
                fileCard
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .onTapGesture {
            if let url = attachment.localFileURL {
                NSWorkspace.shared.open(url)
            }
        }
        .task(id: attachment.localFileURL?.path ?? attachment.id) {
            guard attachment.isImage, let url = attachment.localFileURL else { return }
            let cacheKey = url.path as NSString
            if let cached = IMViewRenderCache.attachmentThumbnails.object(forKey: cacheKey) {
                thumbnail = cached
                didAttemptThumbnail = true
                return
            }
            guard !didAttemptThumbnail else { return }
            let loaded = await Task.detached(priority: .userInitiated) {
                Self.loadThumbnail(from: url)
            }.value
            guard !Task.isCancelled else { return }
            didAttemptThumbnail = true
            if let loaded {
                IMViewRenderCache.attachmentThumbnails.setObject(loaded, forKey: cacheKey)
                thumbnail = loaded
            }
        }
    }

    private var fileCard: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let cardFill = Color.white.opacity(
            reduceTransparency ? 0.22 : (visualStyle == .transparent ? 0.14 : 0.11)
        )
        return HStack(spacing: 8) {
            attachmentIcon
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(verbatim: displayFilename)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if let sizeLabel = formattedByteCount {
                    Text(verbatim: sizeLabel)
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: 220, alignment: .leading)
        .background(cardFill, in: shape)
        .overlay {
            shape.strokeBorder(
                Color.white.opacity(visualStyle == .transparent ? 0.14 : 0.08),
                lineWidth: 0.5
            )
        }
    }

    @ViewBuilder
    private var attachmentIcon: some View {
        if let url = attachment.localFileURL {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable()
                .scaledToFit()
        } else {
            Image(systemName: fallbackSymbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isFromMe ? Color(red: 0.04, green: 0.52, blue: 1.0) : .secondary)
        }
    }

    private var fallbackSymbol: String {
        if attachment.isImage { return "photo" }
        if attachment.isVideo { return "film" }
        if attachment.isAudio { return "waveform" }
        return "doc"
    }

    private var displayFilename: String {
        let trimmed = attachment.filename.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        if attachment.isImage { return AppLocalization.string("im.preview.image", locale: locale) }
        if attachment.isVideo { return AppLocalization.string("im.preview.media", locale: locale) }
        if attachment.isAudio { return AppLocalization.string("im.preview.audio", locale: locale) }
        return AppLocalization.string("im.preview.file", locale: locale)
    }

    private var formattedByteCount: String? {
        guard let bytes = attachment.totalBytes, bytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
    }

    nonisolated private static func loadThumbnail(from url: URL) -> NSImage? {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let fileSize = (attrs[.size] as? NSNumber)?.int64Value,
              fileSize > 0,
              fileSize <= maxThumbnailFileBytes
        else { return nil }
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary) else {
            return nil
        }
        let thumbOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxThumbnailPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbOptions as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cgImage, size: NSSize(width: cgImage.width, height: cgImage.height))
    }
}
