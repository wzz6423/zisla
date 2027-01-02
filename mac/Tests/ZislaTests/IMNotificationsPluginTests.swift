import AppKit
import Foundation
import QuartzCore
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

private final class InMemoryIMSecretStore: IMSecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var _storage: [IMSecretKey: String] = [:]
    private var _failKey: IMSecretKey?
    private var _secretReadCount = 0
    private var _hasSecretCallCount = 0

    var storage: [IMSecretKey: String] {
        get { lock.withLock { _storage } }
        set { lock.withLock { _storage = newValue } }
    }

    var failKey: IMSecretKey? {
        get { lock.withLock { _failKey } }
        set { lock.withLock { _failKey = newValue } }
    }

    var secretReadCount: Int { lock.withLock { _secretReadCount } }
    var hasSecretCallCount: Int { lock.withLock { _hasSecretCallCount } }

    func secret(for key: IMSecretKey) throws -> String? {
        lock.withLock {
            _secretReadCount += 1
            return _storage[key]
        }
    }

    func hasSecret(for key: IMSecretKey) -> Bool {
        lock.withLock {
            _hasSecretCallCount += 1
            return _storage[key]?.isEmpty == false
        }
    }

    func setSecret(_ secret: String, for key: IMSecretKey) throws {
        try lock.withLock {
            if key == _failKey { throw IMSecretStoreError.keychainStatus(-25299) }
            _storage[key] = secret
        }
    }

    func removeSecret(for key: IMSecretKey) throws {
        lock.withLock { _ = _storage.removeValue(forKey: key) }
    }
}

private final class RecordingWebhookTransport: IMHTTPTransport, @unchecked Sendable {
    private(set) var requests: [URLRequest] = []

    func send(_ request: URLRequest, maxBytes: Int) async throws -> IMHTTPResponse {
        requests.append(request)
        return IMHTTPResponse(statusCode: 200, data: Data(#"{"code":0}"#.utf8))
    }
}

private struct EmptyTestContactResolver: IMContactResolving {
    func resolve(handle: String) -> IMResolvedContact? { nil }
}

struct IMNotificationsPluginTests {
    @Test @MainActor
    func officialRegistrationGatesSettingsIslandModuleAndLocalOverride() async throws {
        #expect(BuiltInOfficialPlugin.all.contains { $0.id == IMNotificationsPlugin.id && $0.section == .imNotifications })
        #expect(!SettingsSection.imNotifications.isVisible(settings: .default))
        #expect(SettingsSection.imNotifications.isVisible(settings: .default, enabledPlugins: [.imNotifications]))
        #expect(!IslandModule.imNotifications.isEnabled(in: .default))
        #expect(IslandModule.imNotifications.isEnabled(in: .default, enabledPlugins: [.imNotifications]))
        #expect(IslandModule.imNotifications.layout == .system)
        #expect(IslandModule.imNotifications.allowsIslandKeyboardFocus)
        #expect(!IslandModuleOrder.includingPlugins(IslandModuleOrder.defaultOrder, enabledPlugins: []).contains(.imNotifications))
        #expect(IslandModuleOrder.includingPlugins(IslandModuleOrder.defaultOrder, enabledPlugins: [.imNotifications]).last == .imNotifications)

        #expect(IMNotificationsPlugin.titleKey == "Echo")
        #expect(IslandModule.imNotifications.title == "Echo")
        #expect(SettingsSection.imNotifications.title == "Echo")

        let disabledSearch = SettingsSearchIndex.items(settings: .default, displayCount: 1)
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == "Echo" })
        #expect(!disabledSearch.contains { $0.section == .imNotifications })

        let expectedKeywords = ["Echo", "IM", "IM 通知", "IM Notifications", "iMessage", "Slack", "Feishu", "飞书", "通知"]
        let directoryEntry = try #require(BuiltInOfficialPlugin.all.first { $0.id == IMNotificationsPlugin.id })
        for keyword in expectedKeywords {
            #expect(directoryEntry.keywords.contains(keyword), "PluginDirectory missing keyword '\(keyword)'")
            let results = PluginDirectoryResults(
                catalog: nil,
                installed: [],
                builtInOfficial: [directoryEntry],
                filter: .official,
                query: keyword,
                locale: Locale(identifier: "en")
            )
            #expect(results.builtInOfficial.contains(directoryEntry), "PluginDirectory search failed for '\(keyword)'")
        }

        let paletteCommands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: Locale(identifier: "en"),
            enabledPlugins: [.imNotifications]
        )
        let moduleCommand = try #require(paletteCommands.first { $0.action == .module(.imNotifications) })
        for keyword in expectedKeywords {
            #expect(moduleCommand.aliases.contains(keyword), "CommandPalette missing alias '\(keyword)'")
        }

        let enabledSearch = SettingsSearchIndex.items(settings: .default, displayCount: 1, enabledPlugins: [.imNotifications])
        #expect(enabledSearch.contains { $0.section == .imNotifications && $0.title == "隐私模式" })
        #expect(!enabledSearch.contains { $0.section == .imNotifications && $0.title == "轮询间隔" })

        let removedZhSearch = SettingsSearchIndex.results(
            for: "轮询间隔",
            settings: .default,
            locale: Locale(identifier: "zh-Hans"),
            displayCount: 1,
            enabledPlugins: [.imNotifications]
        )
        #expect(!removedZhSearch.contains { $0.section == .imNotifications })
        let removedEnSearch = SettingsSearchIndex.results(
            for: "Poll interval",
            settings: .default,
            locale: Locale(identifier: "en"),
            displayCount: 1,
            enabledPlugins: [.imNotifications]
        )
        #expect(!removedEnSearch.contains { $0.section == .imNotifications })

        // Verify local plugin manifests cannot claim dev.zisla.im-notifications.
        let tempRoot = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-plugin-\(UUID().uuidString)")
        let packageDir = tempRoot.appendingPathComponent("pkg")
        try FileManager.default.createDirectory(at: packageDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }
        let manifest = """
        {"schemaVersion":1,"id":"dev.zisla.im-notifications","version":"1.0.0","title":"Spoof","message":"No"}
        """
        try Data(manifest.utf8).write(to: packageDir.appendingPathComponent("plugin.json"))
        let library = PluginLibrary(directory: tempRoot.appendingPathComponent("registry"))
        await #expect(throws: LocalPluginError.duplicate) {
            try await library.install(from: packageDir)
        }
    }

    @Test @MainActor
    func feishuAppCredentialSaveRollsBackWithoutPromptingReadAndAutoDetectsLarkRegion() {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let secrets = InMemoryIMSecretStore()
        secrets.failKey = .feishuAppSecret
        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: secrets,
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .denied }
        )

        #expect(!plugin.saveFeishuAppCredentials(appID: "cli_123", appSecret: "sec_456"))
        #expect(secrets.secretReadCount == 0)
        #expect(secrets.storage[.feishuAppID] == nil)
        #expect(secrets.storage[.feishuAppSecret] == nil)
        #expect(!plugin.hasFeishuAppCredentials)

        secrets.failKey = nil
        #expect(plugin.saveFeishuAppCredentials(appID: "cli_123", appSecret: "sec_456"))
        #expect(plugin.hasFeishuAppCredentials)
        #expect(!plugin.saveSecret("http://open.feishu.cn/open-apis/bot/v2/hook/abc", for: .feishuWebhookURL))
        #expect(!plugin.hasFeishuWebhook)
        #expect(plugin.saveSecret("https://open.larkoffice.com/open-apis/bot/v2/hook/abc", for: .feishuWebhookURL))
        #expect(plugin.hasFeishuWebhook)
        #expect(plugin.feishuRegion == .lark)
        #expect(plugin.saveSecret("https://open.feishu.cn/open-apis/bot/v2/hook/abc", for: .feishuWebhookURL))
        #expect(plugin.feishuRegion == .feishu)
    }

    @Test @MainActor
    func disabledPluginPerformsZeroKeychainReadsOnInitAndUsesNoPromptPresenceChecks() async throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let secrets = InMemoryIMSecretStore()
        secrets.storage[.slackBotToken] = "xoxb-test"
        secrets.storage[.feishuWebhookURL] = "https://open.feishu.cn/open-apis/bot/v2/hook/test"
        let transport = RecordingWebhookTransport()

        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: secrets,
            transport: transport,
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .denied }
        )
        #expect(secrets.secretReadCount == 0)
        #expect(secrets.hasSecretCallCount == 0)

        plugin.refreshSecretPresence()
        #expect(secrets.secretReadCount == 0)
        #expect(secrets.hasSecretCallCount == 3)
        #expect(plugin.hasSlackToken)
        #expect(plugin.hasFeishuWebhook)

        settingsStore.settings.imNotificationsEnabled = true
        settingsStore.settings.imNotificationsFeishuEnabled = true
        try await plugin.sendFeishuWebhookMessage("Hello webhook")
        #expect(transport.requests.count == 1)
        #expect(transport.requests[0].url?.absoluteString == "https://open.feishu.cn/open-apis/bot/v2/hook/test")
        plugin.clearSecret(for: .slackBotToken)
        #expect(!plugin.hasSlackToken)
        plugin.shutdown()
    }

    @Test @MainActor
    func identifierListDraftParsingHandlesTrailingCommasAndLocalizedErrors() {
        #expect(IMNotificationsPlugin.parseIdentifierList("C123, ") == ["C123"])
        #expect(IMNotificationsPlugin.parseIdentifierList("C123, C456") == ["C123", "C456"])
        #expect(IMNotificationsPlugin.parseIdentifierList("  C123; C456\nC123 , bad\u{07}id ") == ["C123", "C456"])
        #expect(IMNotificationsPlugin.parseIdentifierList("") == [])
        let overCap = (1...25).map { "C\($0)" }.joined(separator: ", ")
        #expect(IMNotificationsPlugin.rawIdentifierCount(overCap) == 25)
        #expect(IMNotificationsPlugin.parseIdentifierList(overCap).count == 20)

        let en = Locale(identifier: "en")
        #expect(IMNotificationsPlugin.localizedError(.apiError("not_in_channel"), locale: en) == "Request failed (not_in_channel)")
        #expect(IMNotificationsPlugin.localizedError(.timeout, locale: en) == "Request timed out; try again later")
        #expect(IMNotificationsPlugin.localizedError(.networkUnavailable, locale: en) == "Network unavailable; check connection or proxy settings")
        #expect(IMNotificationsPlugin.localizedError(.keychainUnavailable, locale: en) == "Cannot access credentials in macOS Keychain (save them again)")
        #expect(IMNotificationsPlugin.localizedError(.emptyReply, locale: en) == "Reply cannot be empty")
        #expect(IMNotificationsPlugin.localizedError(.missingTargets, locale: en) == "Configure channel or chat IDs first")
        #expect(IMNotificationsPlugin.localizedError(.permissionRequired(.automation), locale: en).contains("Automation"))
        #expect(IMNotificationsPlugin.localizedError(.permissionRequired(.automation), locale: Locale(identifier: "zh-Hans")).contains("自动化"))
        #expect(IMNotificationsPlugin.localizedError(.apiError("invalid_auth"), locale: Locale(identifier: "zh-Hans")) == "请求失败（invalid_auth）")

        let relative = IMNotificationsModuleView.relativeTimestamp(
            for: Date(timeIntervalSince1970: 1_000),
            now: Date(timeIntervalSince1970: 1_120),
            locale: en
        )
        #expect(relative.contains("2"))
    }

    @Test @MainActor
    func moduleViewRendersGroupedConversationsInLiquidGlassMode() async throws {
        _ = NSApplication.shared
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.islandVisualStyle = .transparent
        settingsStore.settings.imNotificationsEnabled = true
        settingsStore.settings.imNotificationsMessagesEnabled = true

        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: InMemoryIMSecretStore(),
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .granted }
        )
        defer { plugin.shutdown() }

        let host = NSHostingView(
            rootView: IMNotificationsModuleView(plugin: plugin)
                .environment(\.islandVisualStyle, .transparent)
                .frame(width: 520, height: 340)
        )
        host.layoutSubtreeIfNeeded()
        #expect(host.fittingSize.width <= 521)
        #expect(host.fittingSize.height >= 100)
    }

    @Test @MainActor
    func autoImportCredentialsFollowsPriorityOrderMergesIDsAndHandlesFailures() throws {
        let suite = UUID().uuidString
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let secrets = InMemoryIMSecretStore()

        var clipboardText: String? = "SLACK_BOT_TOKEN=xoxb-from-clipboard-123\nSLACK_CHANNEL_IDS=C_CLIP"
        var environment: [String: String] = ["SLACK_BOT_TOKEN": "xoxb-from-env-456"]
        var pickerCalls = 0
        var pickedURL: URL?

        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: secrets,
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .denied },
            clipboardTextProvider: { clipboardText },
            environmentProvider: { environment },
            credentialFilePicker: {
                pickerCalls += 1
                return pickedURL
            }
        )
        #expect(plugin.service.pollIntervalSeconds == IMNotificationService.fixedPollIntervalSeconds)

        // 1. Clipboard takes precedence over environment and skips file picker.
        settingsStore.settings.imNotificationsSlackChannelIDs = ["C_EXISTING"]
        #expect(plugin.autoImportCredentials(for: .slack) == .imported(.clipboard))
        #expect(secrets.storage[.slackBotToken] == "xoxb-from-clipboard-123")
        #expect(settingsStore.settings.imNotificationsSlackChannelIDs == ["C_EXISTING", "C_CLIP"])
        #expect(pickerCalls == 0)

        // 2. Non-credential clipboard falls back to environment without invoking file picker.
        clipboardText = "ordinary clipboard text"
        #expect(plugin.autoImportCredentials(for: .slack) == .imported(.environment))
        #expect(secrets.storage[.slackBotToken] == "xoxb-from-env-456")
        #expect(pickerCalls == 0)

        // 3. Empty clipboard and environment open file picker; nil returns .cancelled.
        environment = [:]
        pickedURL = nil
        #expect(plugin.autoImportCredentials(for: .feishu) == .cancelled)
        #expect(pickerCalls == 1)

        // 4. Valid file imports Feishu credentials, auto-sets Lark region, and merges chat IDs.
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-plugin-import-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let fileURL = tempDir.appendingPathComponent("feishu.env")
        try """
        LARK_WEBHOOK_URL=https://open.larksuite.com/open-apis/bot/v2/hook/abc123
        LARK_APP_ID=cli_imported123456
        LARK_APP_SECRET=sec_imported_1234567890
        LARK_CHAT_IDS=oc_imported
        """.write(to: fileURL, atomically: true, encoding: .utf8)
        pickedURL = fileURL
        #expect(plugin.autoImportCredentials(for: .feishu) == .imported(.file))
        #expect(plugin.hasFeishuWebhook)
        #expect(plugin.hasFeishuAppCredentials)
        #expect(plugin.feishuRegion == .lark)
        #expect(settingsStore.settings.imNotificationsFeishuChatIDs == ["oc_imported"])

        // 5. File without valid credentials returns .notFound.
        let invalidFile = tempDir.appendingPathComponent("empty.env")
        try "FOO=bar\n".write(to: invalidFile, atomically: true, encoding: .utf8)
        pickedURL = invalidFile
        #expect(plugin.autoImportCredentials(for: .feishu) == .notFound)

        // 6. Keychain write failure returns .saveFailed.
        secrets.failKey = .slackBotToken
        clipboardText = "xoxb-keychain-fail-12345"
        #expect(plugin.autoImportCredentials(for: .slack) == .saveFailed)
    }

    @Test @MainActor
    func timelineEntriesGroupBurstsTimeDividersAndHideMeLabel() {
        let base = Date(timeIntervalSince1970: 1_767_225_600)
        let m1 = IMNotificationMessage(
            platform: .messages,
            messageID: "m1",
            sender: "杜易宸",
            senderID: "+8617386971400",
            channelID: "chat-grp",
            previewText: "新年快乐",
            timestamp: base,
            isGroup: true,
            isFromMe: false
        )
        let m2 = IMNotificationMessage(
            platform: .messages,
            messageID: "m2",
            sender: "杜易宸",
            senderID: "+8617386971400",
            channelID: "chat-grp",
            previewText: "才醒",
            timestamp: base.addingTimeInterval(30),
            isGroup: true,
            isFromMe: false
        )
        let m3 = IMNotificationMessage(
            platform: .messages,
            messageID: "m3",
            sender: "",
            channelID: "chat-grp",
            previewText: "新年快乐",
            timestamp: base.addingTimeInterval(60),
            isGroup: true,
            isFromMe: true
        )
        let m4 = IMNotificationMessage(
            platform: .messages,
            messageID: "m4",
            sender: "张天睿",
            senderID: "+8618209242544",
            channelID: "chat-grp",
            previewText: "nb",
            timestamp: base.addingTimeInterval(3_600),
            isGroup: true,
            isFromMe: false
        )

        let entries = IMNotificationsModuleView.timelineEntries(
            for: [m1, m2, m3, m4],
            isGroup: true,
            now: base.addingTimeInterval(7_200),
            locale: Locale(identifier: "zh-Hans")
        )
        // Two time clusters: [m1, m2, m3] and [m4] after 1 hour gap.
        let timestampEntries = entries.filter {
            if case .timestamp = $0.kind { return true }
            return false
        }
        #expect(timestampEntries.count == 2)

        var byID: [String: (isRunStart: Bool, isRunEnd: Bool, showSender: Bool, showAvatar: Bool)] = [:]
        for entry in entries {
            if case let .message(msg, start, end, sender, avatar) = entry.kind {
                byID[msg.messageID] = (start, end, sender, avatar)
            }
        }
        #expect(byID["m1"]?.isRunStart == true)
        #expect(byID["m1"]?.isRunEnd == false)
        #expect(byID["m1"]?.showSender == true)
        #expect(byID["m1"]?.showAvatar == false)

        #expect(byID["m2"]?.isRunStart == false)
        #expect(byID["m2"]?.isRunEnd == true)
        #expect(byID["m2"]?.showSender == false)
        #expect(byID["m2"]?.showAvatar == true)

        #expect(byID["m3"]?.isRunStart == true)
        #expect(byID["m3"]?.isRunEnd == true)
        #expect(byID["m3"]?.showSender == false)
        #expect(byID["m3"]?.showAvatar == false)

        #expect(byID["m4"]?.isRunStart == true)
        #expect(byID["m4"]?.isRunEnd == true)
        #expect(byID["m4"]?.showSender == true)
        #expect(byID["m4"]?.showAvatar == true)

        #expect(IMNotificationsModuleView.avatarInitial(for: "杜易宸") == "杜")
        #expect(IMNotificationsModuleView.avatarInitial(for: "alice") == "A")
        #expect(IMNotificationsModuleView.isLargeEmojiOnly("🦌🦌🦌"))
        #expect(IMNotificationsModuleView.isLargeEmojiOnly("🎆"))
        #expect(!IMNotificationsModuleView.isLargeEmojiOnly("123"))
        #expect(!IMNotificationsModuleView.isLargeEmojiOnly("nb"))
        #expect(!IMNotificationsModuleView.isLargeEmojiOnly("新年快乐"))
        #expect(!IMNotificationsModuleView.isLargeEmojiOnly("😀😀😀😀"))
        #expect(!IMNotificationsModuleView.isLargeEmojiOnly(""))
    }

    @Test
    func contactsUsageDescriptionExistsAndMatchesInfoPlistInEveryLanguage() throws {
        let key = "NSContactsUsageDescription"
        let infoURL = Self.packageRootURL.appendingPathComponent("Resources/Info.plist")
        let info = try #require(NSDictionary(contentsOf: infoURL) as? [String: Any])
        let plistValue = try #require(info[key] as? String)
        #expect(!plistValue.isEmpty)

        var values: [AppLanguage: String] = [:]
        for language in AppLanguage.allCases {
            let url = Self.packageRootURL
                .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/InfoPlist.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            let localized = try #require(table[key], "\(language.rawValue) missing NSContactsUsageDescription")
            #expect(!localized.isEmpty)
            #expect(localized.contains("Echo"))
            values[language] = localized
        }
        #expect(values.count == 17)
        #expect(Set(values.values).count == 17)
        #expect(values[.simplifiedChinese] == plistValue)
    }

    @Test
    func everyLanguageTranslatesIMNotificationKeysAndAvoidsInfoCollision() throws {
        let keys = try Self.imNotificationLocalizationKeys()
        #expect(keys.count >= 75, "Expected >=75 scanned IM notification keys, found \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        let echoScopedKeys = [
            "请在「设置 → 插件 → Echo」中开启信息、Slack 或飞书。",
        ]
        let forbiddenMessagesLabels: Set<String> = [
            "Info", "Infos", "情報", "Información", "정보", "Информация", "ข้อมูล", "Bilgi", "Thông tin", "資訊",
        ]
        let hanRegex = try NSRegularExpression(pattern: #"[\u4e00-\u9fff]"#)

        let canonicalTable = try #require(
            Self.stringsTable(for: .simplifiedChinese),
            "Failed to load canonical Localizable.strings for zh-Hans"
        )
        let removedKeys = [
            "轮询间隔",
            "每隔 %ld 秒检查一次新消息。",
            "已授权完全磁盘访问",
            "需要完全磁盘访问权限",
            "刷新权限",
            "im.conversation.me",
        ]
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Failed to load Localizable.strings for \(language.rawValue)"
            )
            for removedKey in removedKeys {
                #expect(table[removedKey] == nil, "\(language.rawValue) still contains removed key '\(removedKey)'")
            }
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(!value.isEmpty, "\(language.rawValue) has empty value for '\(key)'")
                let expectedPlaceholders = Self.placeholders(in: canonicalTable[key] ?? key)
                #expect(
                    Self.placeholders(in: value) == expectedPlaceholders,
                    "\(language.rawValue) placeholder mismatch for '\(key)': '\(value)'"
                )
                if key.hasPrefix("im."), ![AppLanguage.simplifiedChinese, .traditionalChinese, .japanese].contains(language) {
                    let hasHan = hanRegex.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) != nil
                    #expect(!hasHan, "\(language.rawValue) contains Han characters for '\(key)': '\(value)'")
                }
            }
            for key in echoScopedKeys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(value.contains("Echo"), "\(language.rawValue) does not mention Echo in '\(key)': '\(value)'")
            }
            let messagesLabel = try #require(table["im.platform.messages"])
            #expect(
                !forbiddenMessagesLabels.contains(messagesLabel),
                "\(language.rawValue) im.platform.messages collided with Info label: '\(messagesLabel)'"
            )
        }

        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "en")) == "Messages")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "de")) == "Nachrichten")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "fr")) == "Messages")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "ja")) == "メッセージ")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "ar")) == "الرسائل")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "zh-Hans")) == "信息")
        #expect(AppLocalization.string("im.platform.messages", locale: Locale(identifier: "zh-Hant")) == "訊息")
        #expect(AppLocalization.string("Echo", locale: Locale(identifier: "en")) == "Echo")
        #expect(AppLocalization.string("隐私模式", locale: Locale(identifier: "ja")) == "プライベートモード")
    }

    @Test @MainActor
    func pluginDelegatesCategoriesDeleteRestoreAndPermanentDelete() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.imNotificationsEnabled = true
        settingsStore.settings.imNotificationsMessagesEnabled = true

        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: InMemoryIMSecretStore(),
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .granted }
        )
        defer { plugin.shutdown() }

        let sample = IMConversationSummary(
            id: "messages:chat-del",
            platform: .messages,
            channelID: "chat-del",
            title: "Alice",
            latestMessage: IMNotificationMessage(
                platform: .messages,
                messageID: "d1",
                sender: "Alice",
                channelID: "chat-del",
                previewText: "Hi",
                timestamp: Date(timeIntervalSince1970: 100),
                isKnownSender: false
            ),
            unreadCount: 1,
            messageCount: 1,
            replyTargetMessage: nil,
            isKnownSender: false
        )
        plugin.deleteConversation(sample)
        #expect(plugin.deletedConversations(for: .messages).map(\.channelID) == ["chat-del"])
        #expect(plugin.deletedConversations(for: .slack).isEmpty)

        let record = try #require(plugin.deletedConversations(for: .messages).first)
        plugin.permanentlyDeleteConversation(record)
        #expect(plugin.deletedConversations(for: nil).isEmpty)
    }

    @Test @MainActor
    func deleteConversationAlertUsesNativeDestructiveNSAlertWithoutSheet() {
        let zh = Locale(identifier: "zh-Hans")
        let alert = IMNotificationsModuleView.makeDeleteConversationAlert(locale: zh)
        #expect(alert.alertStyle == .warning)
        #expect(alert.messageText == AppLocalization.string("im.conversation.delete", locale: zh))
        #expect(alert.informativeText == AppLocalization.string("im.conversation.delete_confirm_message", locale: zh))
        #expect(alert.buttons.count == 2)
        #expect(alert.buttons[0].hasDestructiveAction)
        #expect(alert.buttons[0].title == AppLocalization.string("im.conversation.delete", locale: zh))
        #expect(alert.buttons[1].title == AppLocalization.string("取消", locale: zh))
        #expect(alert.buttons[1].keyEquivalent == "\u{1b}")
    }

    @Test @MainActor
    func iMessageBubbleShapeAndCoreAnimationEffectsRenderCleanly() {
        let rect = CGRect(x: 0, y: 0, width: 120, height: 34)
        let outgoingPlain = IMessageBubbleShape(isFromMe: true, hasTail: false).path(in: rect)
        let outgoingTail = IMessageBubbleShape(isFromMe: true, hasTail: true).path(in: rect)
        let incomingTail = IMessageBubbleShape(isFromMe: false, hasTail: true).path(in: rect)
        #expect(!outgoingPlain.isEmpty)
        #expect(!outgoingTail.isEmpty)
        #expect(!incomingTail.isEmpty)
        #expect(outgoingTail.boundingRect != outgoingPlain.boundingRect || outgoingTail != outgoingPlain)
        #expect(outgoingTail != incomingTail)
        // Downward droplet reaches rect.maxY while the bottom join stays flat without an upward notch.
        #expect(outgoingTail.boundingRect.maxY >= rect.maxY - 0.5)
        #expect(outgoingTail.contains(CGPoint(x: 120 - 4.5 - 7.5, y: 31.0)))
        #expect(incomingTail.contains(CGPoint(x: 4.5 + 7.5, y: 31.0)))

        // Exercise every Core Animation screen effect + invisible ink emitter layer.
        _ = NSApplication.shared
        let screenEffects: [IMMessageEffect] = [
            .fireworks, .confetti, .balloons, .love, .lasers, .celebration, .shootingStar, .echo, .spotlight,
        ]
        for effect in screenEffects {
            let view = IMCoreAnimationEffectView(frame: CGRect(x: 0, y: 0, width: 480, height: 320))
            view.play(effect: effect, text: "新年快乐", isFromMe: true, token: UUID())
            view.layoutSubtreeIfNeeded()
            let sublayers = view.layer?.sublayers?.first?.sublayers ?? []
            #expect(!sublayers.isEmpty, "Effect \(effect) produced no GPU sublayers")
            if effect == .fireworks || effect == .confetti {
                let emitters = sublayers.compactMap { $0 as? CAEmitterLayer }
                #expect(!emitters.isEmpty, "Effect \(effect) should emit particles via CAEmitterLayer")
                for emitter in emitters {
                    #expect(emitter.birthRate == 0, "Effect \(effect) emitter model birthRate must stay 0")
                    #expect(emitter.animation(forKey: "birthRate") != nil, "Effect \(effect) missing birthRate keyframe")
                }
            }
            view.tearDown()
        }

        let inkView = IMInvisibleInkHostView(frame: CGRect(x: 0, y: 0, width: 120, height: 32))
        inkView.layoutSubtreeIfNeeded()
        inkView.configure(isActive: true)
        #expect(inkView.layer?.sublayers?.contains { $0 is CAEmitterLayer } == true)
        inkView.configure(isActive: false)
        inkView.tearDown()
    }

    @Test @MainActor
    func moduleViewRendersAttachmentCardsAndNeverLocksIslandTransientHold() throws {
        _ = NSApplication.shared
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-ui-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let suiteName = "zisla-im-ui-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.imNotificationsEnabled = true
        settingsStore.settings.imNotificationsMessagesEnabled = true
        let plugin = IMNotificationsPlugin(
            settingsStore: settingsStore,
            secretStore: InMemoryIMSecretStore(),
            contactResolver: EmptyTestContactResolver(),
            readStateDefaults: defaults,
            permissionReader: { .granted }
        )
        defer { plugin.shutdown() }

        var transientEvents: [Bool] = []
        let moduleHost = NSHostingView(
            rootView: IMNotificationsModuleView(
                plugin: plugin,
                onTransientInteractionChanged: { transientEvents.append($0) }
            )
            .frame(width: 560, height: 380)
        )
        moduleHost.frame = NSRect(x: 0, y: 0, width: 560, height: 380)
        moduleHost.layoutSubtreeIfNeeded()
        #expect(!transientEvents.contains(true))

        let pngBytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==") ?? Data()
        let photoURL = tempDir.appendingPathComponent("sample.png")
        try pngBytes.write(to: photoURL)
        let imgCard = NSHostingView(
            rootView: IMAttachmentCardView(
                attachment: IMAttachment(
                    id: "att-img",
                    filename: "sample.png",
                    mimeType: "image/png",
                    totalBytes: Int64(pngBytes.count),
                    localFileURL: photoURL
                ),
                isFromMe: false,
                visualStyle: .transparent,
                reduceTransparency: false,
                locale: Locale(identifier: "zh-Hans")
            )
        )
        imgCard.frame = NSRect(x: 0, y: 0, width: 220, height: 120)
        imgCard.layoutSubtreeIfNeeded()
        #expect(imgCard.fittingSize.width > 0 && imgCard.fittingSize.height > 0)

        let pdfCard = NSHostingView(
            rootView: IMAttachmentCardView(
                attachment: IMAttachment(
                    id: "att-pdf",
                    filename: "brief.pdf",
                    mimeType: "application/pdf",
                    totalBytes: 2048,
                    localFileURL: nil
                ),
                isFromMe: true,
                visualStyle: .transparent,
                reduceTransparency: false,
                locale: Locale(identifier: "zh-Hans")
            )
        )
        pdfCard.frame = NSRect(x: 0, y: 0, width: 220, height: 60)
        pdfCard.layoutSubtreeIfNeeded()
        #expect(pdfCard.fittingSize.width > 0 && pdfCard.fittingSize.height > 0)
    }

    private static let indirectKeys = [
        "Echo",
        "汇总信息、Slack 与飞书通知，支持隐私预览与快捷回复。",
        "im.platform.messages",
        "im.feishu.region.feishu",
        "im.feishu.region.lark",
        "im.category.all",
        "im.category.known",
        "im.category.unknown",
        "im.category.unread",
        "im.category.recently_deleted",
        "飞书",
        "隐私模式",
        "静音提醒",
        "启用信息（iMessage）",
        "启用 Slack",
        "启用飞书",
    ]

    private static let sourceFiles = [
        "Zisla/Plugins/IMNotifications/IMNotificationsPlugin.swift",
        "Zisla/Plugins/IMNotifications/IMNotificationsModuleView.swift",
        "Zisla/Plugins/IMNotifications/IMNotificationsSettingsView.swift",
        "ZislaKit/IMessageAdapter.swift",
        "ZislaKit/FeishuIMAdapter.swift",
    ]

    private static func imNotificationLocalizationKeys() throws -> [String] {
        let call = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.(?:string|format)|AppLocalizedText|titleKey|detailKey)\s*\(\s*"((?:[^"\\]|\\.)*)""#
        )
        let namedArg = try NSRegularExpression(
            pattern: #"(?:titleKey|detailKey)\s*:\s*"((?:[^"\\]|\\.)*)""#
        )
        var keys = Set(indirectKeys)

        for name in sourceFiles {
            let source = try String(contentsOf: sourcesURL.appendingPathComponent(name), encoding: .utf8)
            let range = NSRange(source.startIndex..., in: source)
            for regex in [call, namedArg] {
                for match in regex.matches(in: source, range: range) {
                    guard let keyRange = Range(match.range(at: 1), in: source) else { continue }
                    let candidate = String(source[keyRange])
                    if !candidate.isEmpty { keys.insert(candidate) }
                }
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = packageRootURL
            .appendingPathComponent("Resources/Localization/\(language.rawValue).lproj/Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var sourcesURL: URL {
        packageRootURL.appendingPathComponent("Sources", isDirectory: true)
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
