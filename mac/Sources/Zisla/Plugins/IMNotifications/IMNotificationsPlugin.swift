import AppKit
import Combine
import Foundation
import UniformTypeIdentifiers
import ZislaCore
import ZislaKit

enum IMCredentialAutoImportOutcome: Equatable {
    case imported(IMCredentialImportSource)
    case cancelled
    case notFound
    case saveFailed
}

@MainActor
final class IMNotificationsPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.im-notifications"
    nonisolated static let titleKey = IslandModuleOrder.imNotifications.title
    nonisolated static let subtitleKey = "汇总信息、Slack 与飞书通知，支持隐私预览与快捷回复。"
    nonisolated static let symbol = "message.badge.fill"

    private let settingsStore: FeatureSettingsStore
    let service: IMNotificationService
    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let permissionReader: @Sendable () async -> OnboardingPermissionStatus
    private let contactResolver: any IMContactResolving
    private let customOpenSystemSettings: (() -> Void)?
    private let clipboardTextProvider: @MainActor () -> String?
    private let environmentProvider: () -> [String: String]
    private let credentialFilePicker: @MainActor () -> URL?
    private lazy var permissionCoordinator = OnboardingPermissionCoordinator()
    private let now: @Sendable () -> Date
    private let adapterState = AdapterState()
    private var lastAppliedSnapshot: SettingsSnapshot?
    private var cancellables: Set<AnyCancellable> = []

    @Published private(set) var fullDiskAccessStatus: OnboardingPermissionStatus = .unknown
    @Published private(set) var hasSlackToken = false
    @Published private(set) var hasFeishuWebhook = false
    @Published private(set) var hasFeishuAppCredentials = false

    init(
        settingsStore: FeatureSettingsStore,
        noticeQueue: SideNoticeQueue? = nil,
        secretStore: any IMSecretStoring = KeychainIMSecretStore(),
        transport: any IMHTTPTransport = IMURLSessionTransport(),
        messageDatabaseURL: URL = IMessageAdapter.defaultDatabaseURL(),
        composer: any IMessageComposing = NativeIMessageComposer(),
        contactResolver: any IMContactResolving = SystemIMContactResolver.shared,
        readStateDefaults: UserDefaults? = .standard,
        permissionReader: @escaping @Sendable () async -> OnboardingPermissionStatus = { await FullDiskAccess.status() },
        openSystemSettings: (() -> Void)? = nil,
        clipboardTextProvider: @escaping @MainActor () -> String? = { NSPasteboard.general.string(forType: .string) },
        environmentProvider: @escaping () -> [String: String] = { ProcessInfo.processInfo.environment },
        credentialFilePicker: @escaping @MainActor () -> URL? = { IMNotificationsPlugin.presentCredentialFilePicker() },
        now: @escaping @Sendable () -> Date = { Date() },
        sleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.settingsStore = settingsStore
        self.secretStore = secretStore
        self.transport = transport
        self.permissionReader = permissionReader
        self.contactResolver = contactResolver
        customOpenSystemSettings = openSystemSettings
        self.clipboardTextProvider = clipboardTextProvider
        self.environmentProvider = environmentProvider
        self.credentialFilePicker = credentialFilePicker
        self.now = now

        let state = adapterState
        state.update(settingsStore.settings)

        let messagesAdapter = IMessageAdapter(
            databaseURL: messageDatabaseURL,
            isEnabled: { state.isEnabled(.messages) },
            composer: composer,
            contactResolver: contactResolver
        )
        let slackAdapter = SlackIMAdapter(
            secretStore: secretStore,
            transport: transport,
            channelIDs: { state.slackChannelIDs },
            isEnabled: { state.isEnabled(.slack) },
            now: now
        )
        let feishuAdapter = FeishuIMAdapter(
            secretStore: secretStore,
            transport: transport,
            chatIDs: { state.feishuChatIDs },
            region: { state.feishuRegion },
            isEnabled: { state.isEnabled(.feishu) },
            now: now
        )

        service = IMNotificationService(
            adapters: [
                .messages: messagesAdapter,
                .slack: slackAdapter,
                .feishu: feishuAdapter,
            ],
            noticeQueue: noticeQueue,
            privacyMode: settingsStore.settings.imNotificationsPrivacyMode,
            isMuted: settingsStore.settings.imNotificationsMuted,
            pollIntervalSeconds: IMNotificationService.fixedPollIntervalSeconds,
            readStateDefaults: readStateDefaults,
            now: now,
            sleeper: sleeper
        )

        service.objectWillChange
            .sink { [weak self] _ in self?.objectWillChange.send() }
            .store(in: &cancellables)

        settingsStore.$settings
            .map(SettingsSnapshot.init)
            .removeDuplicates()
            .sink { [weak self] snapshot in
                self?.applySettings(snapshot)
            }
            .store(in: &cancellables)
    }

    var currentTime: Date {
        now()
    }

    var isEnabled: Bool {
        get { settingsStore.settings.imNotificationsEnabled }
        set { settingsStore.settings.imNotificationsEnabled = newValue }
    }

    var messagesEnabled: Bool {
        get { settingsStore.settings.imNotificationsMessagesEnabled }
        set { settingsStore.settings.imNotificationsMessagesEnabled = newValue }
    }

    var slackEnabled: Bool {
        get { settingsStore.settings.imNotificationsSlackEnabled }
        set { settingsStore.settings.imNotificationsSlackEnabled = newValue }
    }

    var feishuEnabled: Bool {
        get { settingsStore.settings.imNotificationsFeishuEnabled }
        set { settingsStore.settings.imNotificationsFeishuEnabled = newValue }
    }

    var feishuRegion: IMFeishuRegion {
        get { settingsStore.settings.imNotificationsFeishuRegion }
        set { settingsStore.settings.imNotificationsFeishuRegion = newValue }
    }

    var privacyMode: Bool {
        get { settingsStore.settings.imNotificationsPrivacyMode }
        set { settingsStore.settings.imNotificationsPrivacyMode = newValue }
    }

    var isMuted: Bool {
        get { settingsStore.settings.imNotificationsMuted }
        set { settingsStore.settings.imNotificationsMuted = newValue }
    }

    var slackChannelIDsText: String {
        get { settingsStore.settings.imNotificationsSlackChannelIDs.joined(separator: ", ") }
        set { settingsStore.settings.imNotificationsSlackChannelIDs = Self.parseIdentifierList(newValue) }
    }

    var feishuChatIDsText: String {
        get { settingsStore.settings.imNotificationsFeishuChatIDs.joined(separator: ", ") }
        set { settingsStore.settings.imNotificationsFeishuChatIDs = Self.parseIdentifierList(newValue) }
    }

    var enabledPlatforms: Set<IMPlatform> {
        let settings = settingsStore.settings
        guard settings.imNotificationsEnabled else { return [] }
        var result: Set<IMPlatform> = []
        if settings.imNotificationsMessagesEnabled { result.insert(.messages) }
        if settings.imNotificationsSlackEnabled { result.insert(.slack) }
        if settings.imNotificationsFeishuEnabled { result.insert(.feishu) }
        return result
    }

    func setNetworkProxy(url: String, enabled: Bool) {
        if let urlSessionTransport = transport as? IMURLSessionTransport {
            urlSessionTransport.setNetworkProxy(url: url, enabled: enabled)
        }
    }

    func refreshPermissionStatus() {
        let reader = permissionReader
        Task { [weak self] in
            let status = await reader()
            guard let self else { return }
            let previous = self.fullDiskAccessStatus
            self.fullDiskAccessStatus = status
            if previous != .granted, status == .granted, self.isEnabled, self.messagesEnabled {
                await self.service.refreshNow(force: true)
            }
        }
    }

    func openFullDiskAccessSettings() {
        if let customOpenSystemSettings {
            customOpenSystemSettings()
        } else {
            permissionCoordinator.openSettings(for: .fullDiskAccess)
        }
    }

    func openAutomationSettings() {
        if let customOpenSystemSettings {
            customOpenSystemSettings()
        } else {
            permissionCoordinator.openSettings(for: .automation)
        }
    }

    func refreshSecretPresence() {
        hasSlackToken = secretStore.hasSecret(for: .slackBotToken)
        hasFeishuWebhook = secretStore.hasSecret(for: .feishuWebhookURL)
        hasFeishuAppCredentials = secretStore.hasSecret(for: .feishuAppID) && secretStore.hasSecret(for: .feishuAppSecret)
    }

    func sendFeishuWebhookMessage(_ text: String) async throws {
        // An empty messageID routes FeishuIMAdapter.sendReply straight to the configured Webhook URL.
        let target = IMNotificationMessage(
            platform: .feishu,
            messageID: "",
            sender: "Webhook",
            channelID: "webhook",
            previewText: "",
            timestamp: now(),
            canReply: true,
            replyTarget: "webhook"
        )
        try await service.sendReply(to: target, text: text)
    }

    @discardableResult
    func saveSecret(_ value: String, for key: IMSecretKey) -> Bool {
        if key == .feishuWebhookURL, FeishuIMAdapter.validateWebhookURL(value) == nil {
            return false
        }
        do {
            try secretStore.setSecret(value, for: key)
            if key == .feishuWebhookURL, let detected = FeishuIMAdapter.detectedRegion(forWebhookURL: value) {
                feishuRegion = detected
            }
            refreshSecretPresence()
            triggerImmediateRefreshIfEnabled(for: key)
            return true
        } catch {
            return false
        }
    }

    func clearSecret(for key: IMSecretKey) {
        try? secretStore.removeSecret(for: key)
        refreshSecretPresence()
        switch key {
        case .slackBotToken:
            service.clearPlatformState(.slack)
        case .feishuWebhookURL:
            if !hasFeishuAppCredentials {
                service.clearPlatformState(.feishu)
            }
        case .feishuAppID, .feishuAppSecret:
            if !hasFeishuAppCredentials {
                service.clearPlatformState(.feishu)
            }
        }
    }

    func saveFeishuAppCredentials(appID: String, appSecret: String) -> Bool {
        let trimmedID = appID.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedSecret = appSecret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedID.isEmpty, !trimmedSecret.isEmpty else { return false }
        do {
            // Avoid reading the existing Keychain item here so saving never triggers an ACL prompt.
            try secretStore.setSecret(trimmedID, for: .feishuAppID)
            do {
                try secretStore.setSecret(trimmedSecret, for: .feishuAppSecret)
            } catch {
                try? secretStore.removeSecret(for: .feishuAppID)
                refreshSecretPresence()
                return false
            }
            refreshSecretPresence()
            if isEnabled, feishuEnabled {
                Task { [weak self] in await self?.service.refreshNow(force: true) }
            }
            return true
        } catch {
            refreshSecretPresence()
            return false
        }
    }

    func clearFeishuAppCredentials() {
        try? secretStore.removeSecret(for: .feishuAppID)
        try? secretStore.removeSecret(for: .feishuAppSecret)
        refreshSecretPresence()
        service.clearPlatformState(.feishu)
    }

    @discardableResult
    func autoImportCredentials(for platform: IMPlatform) -> IMCredentialAutoImportOutcome {
        guard platform == .slack || platform == .feishu else { return .notFound }

        let imported: IMImportedCredentials?
        if let clipboard = clipboardTextProvider(),
           let parsed = IMCredentialAutoImporter.parseText(clipboard, for: platform, source: .clipboard),
           !parsed.isEmpty {
            imported = parsed
        } else if let parsed = IMCredentialAutoImporter.parseEnvironment(environmentProvider(), for: platform),
                  !parsed.isEmpty {
            imported = parsed
        } else {
            guard let fileURL = credentialFilePicker() else {
                return .cancelled
            }
            imported = IMCredentialAutoImporter.parseFile(at: fileURL, for: platform)
        }

        guard let imported, !imported.isEmpty else { return .notFound }
        return applyImportedCredentials(imported, for: platform)
    }

    private func applyImportedCredentials(
        _ imported: IMImportedCredentials,
        for platform: IMPlatform
    ) -> IMCredentialAutoImportOutcome {
        switch platform {
        case .messages:
            return .notFound
        case .slack:
            guard let token = imported.slackToken else { return .notFound }
            guard saveSecret(token, for: .slackBotToken) else { return .saveFailed }
            if !imported.slackChannelIDs.isEmpty {
                let merged = settingsStore.settings.imNotificationsSlackChannelIDs + imported.slackChannelIDs
                settingsStore.settings.imNotificationsSlackChannelIDs = FeatureSettings.normalizedIMIdentifiers(merged)
            }
            return .imported(imported.source)
        case .feishu:
            var savedAny = false
            if let webhook = imported.feishuWebhookURL {
                guard saveSecret(webhook, for: .feishuWebhookURL) else { return .saveFailed }
                savedAny = true
            }
            if let appID = imported.feishuAppID, let appSecret = imported.feishuAppSecret {
                guard saveFeishuAppCredentials(appID: appID, appSecret: appSecret) else { return .saveFailed }
                savedAny = true
            }
            guard savedAny else { return .notFound }
            if let region = imported.feishuRegion {
                feishuRegion = region
            }
            if !imported.feishuChatIDs.isEmpty {
                let merged = settingsStore.settings.imNotificationsFeishuChatIDs + imported.feishuChatIDs
                settingsStore.settings.imNotificationsFeishuChatIDs = FeatureSettings.normalizedIMIdentifiers(merged)
            }
            return .imported(imported.source)
        }
    }

    private static func presentCredentialFilePicker() -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.showsHiddenFiles = true
        panel.allowedContentTypes = [.plainText, .json, .data]
        panel.message = AppLocalization.string(
            "im.credentials.import_file_prompt",
            locale: AppLocalization.currentLanguage.locale
        )
        return panel.runModal() == .OK ? panel.url : nil
    }

    func markAllAsRead(platform: IMPlatform? = nil) {
        service.markAllAsRead(platform: platform)
    }

    func conversations(
        for platform: IMPlatform?,
        category: IMConversationCategory = .all
    ) -> [IMConversationSummary] {
        let filtered = if let platform {
            service.messages.filter { $0.platform == platform }
        } else {
            service.messages
        }
        let grouped = IMNotificationService.groupConversations(from: filtered)
        return IMNotificationService.filterConversations(grouped, category: category)
    }

    func deletedConversations(for platform: IMPlatform?) -> [IMDeletedConversationRecord] {
        guard let platform else { return service.deletedConversations }
        return service.deletedConversations.filter { $0.platform == platform }
    }

    func deleteConversation(_ conversation: IMConversationSummary) {
        service.deleteConversation(conversation)
    }

    func restoreDeletedConversation(_ record: IMDeletedConversationRecord) {
        service.restoreDeletedConversation(key: record.conversationKey)
        Task { [weak self] in await self?.service.refreshNow(force: true) }
    }

    func permanentlyDeleteConversation(_ record: IMDeletedConversationRecord) {
        service.permanentlyDeleteConversation(key: record.conversationKey)
    }

    func fetchConversationHistory(
        for conversation: IMConversationSummary,
        limit: Int = 50
    ) async throws -> [IMNotificationMessage] {
        try await service.fetchConversationHistory(
            platform: conversation.platform,
            channelID: conversation.channelID,
            limit: limit
        )
    }

    func markConversationAsRead(_ conversation: IMConversationSummary) {
        service.markConversationAsRead(platform: conversation.platform, channelID: conversation.channelID)
    }

    func requestContactsAccessIfNeeded() async -> Bool {
        guard isEnabled, messagesEnabled else { return false }
        let status = contactResolver.authorizationStatus()
        guard status == .notDetermined else { return false }
        let granted = await contactResolver.requestAccessIfNeeded()
        if granted {
            contactResolver.invalidateCache()
            await service.refreshNow(force: true)
        }
        return granted
    }

    func contactAvatarData(for message: IMNotificationMessage) -> Data? {
        guard isEnabled, messagesEnabled, message.platform == .messages, !message.isFromMe else {
            return nil
        }
        let key = message.senderID ?? message.sender
        guard !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return contactResolver.cachedResolve(handle: key)?.avatarData
    }

    func refreshNow() async {
        await service.refreshNow(force: true)
    }

    func shutdown() {
        contactResolver.invalidateCache()
        service.disable()
    }

    static func parseIdentifierList(_ raw: String) -> [String] {
        let parts = raw.split { $0 == "," || $0.isWhitespace || $0 == ";" || $0 == "\n" }.map(String.init)
        return FeatureSettings.normalizedIMIdentifiers(parts)
    }

    static func rawIdentifierCount(_ raw: String) -> Int {
        var seen: Set<String> = []
        for part in raw.split(whereSeparator: { $0 == "," || $0.isWhitespace || $0 == ";" || $0 == "\n" }) {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty,
               trimmed.count <= 128,
               !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) {
                seen.insert(trimmed)
            }
        }
        return seen.count
    }

    static func localizedError(_ error: IMNotificationAdapterError, locale: Locale) -> String {
        switch error {
        case .disabled:
            AppLocalization.string("尚未启用任何消息平台", locale: locale)
        case let .permissionRequired(permission):
            switch permission {
            case .automation:
                AppLocalization.string("im.error.automation_permission_required", locale: locale)
            default:
                AppLocalization.string("需要完全磁盘访问权限才能读取本地信息。", locale: locale)
            }
        case .missingCredentials:
            AppLocalization.string("需要凭据", locale: locale)
        case .missingTargets:
            AppLocalization.string("im.error.missing_targets", locale: locale)
        case .keychainUnavailable:
            AppLocalization.string("im.error.keychain_unavailable", locale: locale)
        case .invalidEndpoint:
            AppLocalization.string("无效的 HTTPS 地址", locale: locale)
        case .redirectBlocked:
            AppLocalization.string("已阻止重定向", locale: locale)
        case .responseTooLarge:
            AppLocalization.string("响应超出大小上限", locale: locale)
        case .networkUnavailable:
            AppLocalization.string("im.error.network_unavailable", locale: locale)
        case .timeout:
            AppLocalization.string("im.error.timeout", locale: locale)
        case let .rateLimited(seconds):
            AppLocalization.format("触发限流，将于 %ld 秒后重试", locale: locale, [Int(ceil(seconds))])
        case let .httpStatus(code):
            AppLocalization.format("请求失败（HTTP %ld）", locale: locale, [code])
        case let .apiError(code):
            AppLocalization.format("请求失败（%@）", locale: locale, [code])
        case .databaseUnavailable:
            AppLocalization.string("无法读取本地信息数据库", locale: locale)
        case .replyUnsupported:
            AppLocalization.string("此消息暂不支持快捷回复", locale: locale)
        case .emptyReply:
            AppLocalization.string("im.error.empty_reply", locale: locale)
        case .replyComposeFailed:
            AppLocalization.string("im.error.compose_failed", locale: locale)
        case .webhookRejected:
            AppLocalization.string("im.error.webhook_rejected", locale: locale)
        case let .replyFailed(detail):
            detail.isEmpty
                ? AppLocalization.string("发送失败", locale: locale)
                : AppLocalization.string("发送失败", locale: locale) + ": " + detail
        case .malformedResponse:
            AppLocalization.string("数据格式异常", locale: locale)
        }
    }

    private func triggerImmediateRefreshIfEnabled(for key: IMSecretKey) {
        guard isEnabled else { return }
        switch key {
        case .slackBotToken where slackEnabled:
            Task { [weak self] in await self?.service.refreshNow(force: true) }
        case .feishuWebhookURL, .feishuAppID, .feishuAppSecret:
            if feishuEnabled {
                Task { [weak self] in await self?.service.refreshNow(force: true) }
            }
        default:
            break
        }
    }

    private func applySettings(_ snapshot: SettingsSnapshot) {
        let previous = lastAppliedSnapshot
        lastAppliedSnapshot = snapshot
        objectWillChange.send()
        adapterState.update(snapshot)
        service.privacyMode = snapshot.privacyMode
        service.isMuted = snapshot.isMuted

        guard snapshot.enabled else {
            service.disable()
            return
        }

        if previous?.enabled != true {
            refreshSecretPresence()
        }

        var platforms: Set<IMPlatform> = []
        if snapshot.messagesEnabled { platforms.insert(.messages) }
        if snapshot.slackEnabled { platforms.insert(.slack) }
        if snapshot.feishuEnabled { platforms.insert(.feishu) }
        service.setEnabledPlatforms(platforms)
        if snapshot.messagesEnabled, previous?.enabled != true || previous?.messagesEnabled != true {
            refreshPermissionStatus()
        }
        guard !platforms.isEmpty else { return }
        let pollingConfigChanged = previous.map { $0.pollingConfigurationDiffers(from: snapshot) } ?? true
        if pollingConfigChanged {
            service.restartPolling()
        } else {
            service.startPolling()
        }
    }

    private struct SettingsSnapshot: Equatable {
        let enabled: Bool
        let messagesEnabled: Bool
        let slackEnabled: Bool
        let feishuEnabled: Bool
        let feishuRegion: IMFeishuRegion
        let privacyMode: Bool
        let isMuted: Bool
        let slackChannelIDs: [String]
        let feishuChatIDs: [String]

        init(_ settings: FeatureSettings) {
            enabled = settings.imNotificationsEnabled
            messagesEnabled = settings.imNotificationsMessagesEnabled
            slackEnabled = settings.imNotificationsSlackEnabled
            feishuEnabled = settings.imNotificationsFeishuEnabled
            feishuRegion = settings.imNotificationsFeishuRegion
            privacyMode = settings.imNotificationsPrivacyMode
            isMuted = settings.imNotificationsMuted
            slackChannelIDs = settings.imNotificationsSlackChannelIDs
            feishuChatIDs = settings.imNotificationsFeishuChatIDs
        }

        func pollingConfigurationDiffers(from other: SettingsSnapshot) -> Bool {
            enabled != other.enabled
                || messagesEnabled != other.messagesEnabled
                || slackEnabled != other.slackEnabled
                || feishuEnabled != other.feishuEnabled
                || feishuRegion != other.feishuRegion
                || slackChannelIDs != other.slackChannelIDs
                || feishuChatIDs != other.feishuChatIDs
        }
    }

    private final class AdapterState: @unchecked Sendable {
        private let lock = NSLock()
        private var enabledPlatforms: Set<IMPlatform> = []
        private var storedSlackChannelIDs: [String] = []
        private var storedFeishuChatIDs: [String] = []
        private var storedFeishuRegion: IMFeishuRegion = .feishu

        func update(_ settings: FeatureSettings) {
            update(SettingsSnapshot(settings))
        }

        func update(_ snapshot: SettingsSnapshot) {
            var platforms: Set<IMPlatform> = []
            if snapshot.enabled {
                if snapshot.messagesEnabled { platforms.insert(.messages) }
                if snapshot.slackEnabled { platforms.insert(.slack) }
                if snapshot.feishuEnabled { platforms.insert(.feishu) }
            }
            lock.withLock {
                enabledPlatforms = platforms
                storedSlackChannelIDs = snapshot.slackChannelIDs
                storedFeishuChatIDs = snapshot.feishuChatIDs
                storedFeishuRegion = snapshot.feishuRegion
            }
        }

        func isEnabled(_ platform: IMPlatform) -> Bool {
            lock.withLock { enabledPlatforms.contains(platform) }
        }

        var slackChannelIDs: [String] {
            lock.withLock { storedSlackChannelIDs }
        }

        var feishuChatIDs: [String] {
            lock.withLock { storedFeishuChatIDs }
        }

        var feishuRegion: IMFeishuRegion {
            lock.withLock { storedFeishuRegion }
        }
    }
}
