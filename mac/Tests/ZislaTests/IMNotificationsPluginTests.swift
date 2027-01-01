import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

private final class InMemoryIMSecretStore: IMSecretStoring, @unchecked Sendable {
    var storage: [IMSecretKey: String] = [:]
    var failKey: IMSecretKey?
    private(set) var secretReadCount = 0
    private(set) var hasSecretCallCount = 0

    func secret(for key: IMSecretKey) throws -> String? {
        secretReadCount += 1
        return storage[key]
    }

    func hasSecret(for key: IMSecretKey) -> Bool {
        hasSecretCallCount += 1
        return storage[key]?.isEmpty == false
    }

    func setSecret(_ secret: String, for key: IMSecretKey) throws {
        if key == failKey { throw IMSecretStoreError.keychainStatus(-25299) }
        storage[key] = secret
    }

    func removeSecret(for key: IMSecretKey) throws { storage.removeValue(forKey: key) }
}

private final class RecordingWebhookTransport: IMHTTPTransport, @unchecked Sendable {
    private(set) var requests: [URLRequest] = []

    func send(_ request: URLRequest, maxBytes: Int) async throws -> IMHTTPResponse {
        requests.append(request)
        return IMHTTPResponse(statusCode: 200, data: Data(#"{"code":0}"#.utf8))
    }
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
        #expect(IMNotificationsPlugin.localizedError(.apiError("invalid_auth"), locale: Locale(identifier: "zh-Hans")) == "请求失败（invalid_auth）")

        let relative = IMNotificationsModuleView.relativeTimestamp(
            for: Date(timeIntervalSince1970: 1_000),
            now: Date(timeIntervalSince1970: 1_120),
            locale: en
        )
        #expect(relative.contains("2"))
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
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Failed to load Localizable.strings for \(language.rawValue)"
            )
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

    private static let indirectKeys = [
        "Echo",
        "汇总信息、Slack 与飞书通知，支持隐私预览与快捷回复。",
        "im.platform.messages",
        "im.feishu.region.feishu",
        "im.feishu.region.lark",
        "飞书",
        "隐私模式",
        "静音提醒",
        "轮询间隔",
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
