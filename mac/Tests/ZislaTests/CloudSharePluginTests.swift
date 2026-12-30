import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

struct CloudSharePluginTests {
    @Test @MainActor
    func officialRegistrationSearchAndShelfMenuGating() {
        #expect(BuiltInOfficialPlugin.all.contains { $0.id == CloudSharePlugin.id && $0.section == .cloudShare })
        #expect(!SettingsSection.cloudShare.isVisible(settings: .default, enabledPlugins: []))
        #expect(SettingsSection.cloudShare.isVisible(settings: .default, enabledPlugins: [.cloudShare]))

        let disabledDirectory = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .official,
            query: "plugin:\(CloudSharePlugin.id)",
            locale: AppLanguage.english.locale
        )
        #expect(disabledDirectory.builtInOfficial.map(\.id) == [CloudSharePlugin.id])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Cloud Share",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: []
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == CloudSharePlugin.titleKey })
        #expect(!disabledSearch.contains { $0.section == .cloudShare })

        let enabledSearch = SettingsSearchIndex.results(
            for: "Cloud Share",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.cloudShare]
        )
        #expect(enabledSearch.contains { $0.section == .cloudShare && $0.title == CloudSharePlugin.titleKey })

        #expect(ShelfModuleView.cloudShareMenuActions(pluginEnabled: false, isEnabled: true, share: {}).isEmpty)
        let menuActions = ShelfModuleView.cloudShareMenuActions(pluginEnabled: true, isEnabled: true, share: {})
        #expect(menuActions.map(\.title) == [CloudSharePlugin.titleKey])
    }

    @Test func everyLanguageTranslatesCloudShareKeysWithMatchingPlaceholders() throws {
        let keys = try Self.cloudShareLocalizationKeys()
        #expect(keys.count >= 50, "Expected at least 50 CloudShare keys, found \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language), "Unable to read \(language.rawValue) Localizable.strings")
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing CloudShare key: \(key)")
                #expect(!value.isEmpty, "\(language.rawValue) empty translation for: \(key)")
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for \(key): \(value)"
                )
            }
        }
        #expect(AppLocalization.string("云端分享", locale: AppLanguage.english.locale) == "Cloud Share")
        #expect(AppLocalization.string("云端分享", locale: AppLanguage.arabic.locale) == "المشاركة السحابية")
    }

    @Test @MainActor
    func pluginDisableCleansStateAndSecretsStayInCredentialStore() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("cloud-share-plugin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let credentials = InMemoryCredentialStore()
        let persistence = CloudSharePersistence(directory: root.appendingPathComponent("state"))
        let plugin = CloudSharePlugin(
            shelf: FileShelfStore(storageURL: root.appendingPathComponent("shelf.json")),
            settingsStore: settingsStore,
            persistence: persistence,
            credentialStore: credentials,
            temporaryDirectory: root.appendingPathComponent("tmp")
        )
        defer { plugin.shutdown() }

        #expect(!plugin.isEnabled)
        #expect(plugin.saveCredentials(accessKeyID: "AKIA_TEST_KEY", secretAccessKey: "SECRET_TEST_VALUE"))
        #expect(plugin.hasStoredCredentials)

        plugin.configuration.s3Bucket = "team-bucket"
        let configJSON = try String(contentsOf: persistence.configurationURL, encoding: .utf8)
        #expect(!configJSON.contains("AKIA_TEST_KEY"))
        #expect(!configJSON.contains("SECRET_TEST_VALUE"))
        #expect(!String(data: try JSONEncoder().encode(settingsStore.settings), encoding: .utf8)!.contains("SECRET_TEST_VALUE"))

        plugin.isEnabled = true
        #expect(settingsStore.settings.cloudShareEnabled)
        plugin.isEnabled = false
        #expect(plugin.uploadState == .idle)
        #expect(plugin.connectionTestState == .idle)
    }

    private static let indirectKeys = [
        "S3 / R2", "iCloud Drive",
        "路径样式", "虚拟主机样式",
        "15 分钟", "1 小时", "24 小时", "7 天",
        "云端分享", "上传文件至自建 S3 / R2 或 iCloud Drive，生成分享链接与二维码。",
        "已保存", "未保存", "已复制", "复制链接",
    ]

    private static let sourceFiles = [
        "ZislaKit/AWSSigV4Signer.swift",
        "ZislaKit/CloudShareService.swift",
        "ZislaKit/ICloudDriveShareProvider.swift",
        "Zisla/Plugins/CloudShare/CloudSharePlugin.swift",
        "Zisla/Plugins/CloudShare/CloudShareSettingsView.swift",
        "Zisla/Plugins/CloudShare/CloudShareWindow.swift",
    ]

    private static func cloudShareLocalizationKeys() throws -> [String] {
        let patterns = [
            try NSRegularExpression(pattern: #"AppLocalization\.(?:text|string|format)\(\s*"((?:[^"\\]|\\.)*)""#),
            try NSRegularExpression(pattern: #"AppLocalized(?:Format)?Text\(\s*"((?:[^"\\]|\\.)*)""#),
            try NSRegularExpression(pattern: #"(?:textFieldRow|row|glassOption)\(\s*"((?:[^"\\]|\\.)*)""#),
        ]
        var keys = Set(indirectKeys)
        for relative in sourceFiles {
            let source = try String(contentsOf: sourcesURL.appendingPathComponent(relative), encoding: .utf8)
            let range = NSRange(source.startIndex..., in: source)
            for pattern in patterns {
                for match in pattern.matches(in: source, range: range) {
                    if let keyRange = Range(match.range(at: 1), in: source) {
                        keys.insert(String(source[keyRange]))
                    }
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
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd]|%)"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var sourcesURL: URL { packageRootURL.appendingPathComponent("Sources") }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}

private final class InMemoryCredentialStore: CloudShareCredentialStoring, @unchecked Sendable {
    private var stored: AWSSigV4Signer.Credentials?
    func credentials() throws -> AWSSigV4Signer.Credentials? { stored }
    func save(_ credentials: AWSSigV4Signer.Credentials) throws { stored = credentials }
    func delete() throws { stored = nil }
}
