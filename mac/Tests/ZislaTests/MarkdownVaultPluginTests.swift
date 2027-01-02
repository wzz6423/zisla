import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct MarkdownVaultPluginTests {
    @Test
    func defaultsOffDecodesLegacySettingsAndGatesModuleAndSettingsSection() throws {
        #expect(!FeatureSettings.default.markdownVaultEnabled)
        #expect(!IslandModuleOrder.defaultOrder.contains(.markdownVault))
        #expect(!SettingsSection.markdownVault.isVisible(settings: .default, enabledPlugins: []))
        #expect(SettingsSection.markdownVault.isVisible(settings: .default, enabledPlugins: [.markdownVault]))
        #expect(SettingsSection.markdownVault.group == .plugins)

        let legacyJSON = Data(#"{"quickNotesEnabled": true}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacyJSON)
        #expect(!decoded.markdownVaultEnabled)

        var settings = FeatureSettings.default
        let baseOrder = IslandModule.enabledOrder(settings, enabledPlugins: [])
        #expect(!baseOrder.contains(.markdownVault))
        let enabledOrder = IslandModule.enabledOrder(settings, enabledPlugins: [.markdownVault])
        #expect(enabledOrder == baseOrder + [.markdownVault])
        #expect(IslandModule.markdownVault.rawValue == "plugin:\(MarkdownVaultPlugin.id)")
        #expect(IslandModule.markdownVault.layout == .notes)
        #expect(IslandModule.markdownVault.allowsIslandKeyboardFocus)

        settings.moduleOrder = [.dashboard, .markdownVault, .shelf, .markdownVault]
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(!IslandModule.enabledOrder(restored, enabledPlugins: []).contains(.markdownVault))
        #expect(IslandModule.enabledOrder(restored, enabledPlugins: [.markdownVault]).prefix(3) == [.dashboard, .markdownVault, .shelf])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Obsidian",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == MarkdownVaultPlugin.titleKey })

        let enabledSearch = SettingsSearchIndex.results(
            for: "plugin:\(MarkdownVaultPlugin.id)",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.markdownVault]
        )
        #expect(enabledSearch.contains { $0.section == .markdownVault })

        let disabledFrontmatterSearch = SettingsSearchIndex.results(
            for: "Frontmatter",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: []
        )
        #expect(!disabledFrontmatterSearch.contains { $0.section == .markdownVault })

        let enabledFrontmatterSearch = SettingsSearchIndex.results(
            for: "Frontmatter",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.markdownVault]
        )
        #expect(enabledFrontmatterSearch.contains { $0.section == .markdownVault && $0.anchor == .row("Frontmatter 模板") })

        let enabledSubfolderSearch = SettingsSearchIndex.results(
            for: AppLocalization.string("默认子文件夹", locale: AppLanguage.english.locale),
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.markdownVault]
        )
        #expect(enabledSubfolderSearch.contains { $0.section == .markdownVault && $0.anchor == .row("默认子文件夹") })
    }

    @Test @MainActor
    func pluginFallsBackToMinimalBookmarkSurfacesAddErrorsAndSkipsEagerInitScan() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-plugin-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = "zisla.md-plugin.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: dir)
        }

        try Data("# Note".utf8).write(to: dir.appendingPathComponent("Note.md"))

        let fallbackData = try #require(MarkdownVaultPlugin.makeBookmarkData(for: dir) { _ in
            throw CocoaError(.fileReadUnknown)
        })
        let resolved = try #require(MarkdownVaultStore.defaultResolveVaultURL(
            MarkdownVaultEntry(displayName: "V", path: dir.path, bookmarkData: fallbackData)
        ))
        resolved.stopAccessing?()
        #expect(resolved.url.resolvingSymlinksInPath() == dir.resolvingSymlinksInPath())

        // Pre-seed enabled state and a vault config; plugin init must not eagerly scan synchronously.
        let store = MarkdownVaultStore(defaults: defaults, configKey: "cfg")
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.markdownVaultEnabled = true
        _ = try store.addVault(url: dir)
        store.deactivate()

        let plugin = MarkdownVaultPlugin(settingsStore: settingsStore, store: store)
        #expect(plugin.store.notes.isEmpty)
        #expect(!plugin.store.isScanning)

        // Adding a nonexistent path returns false and surfaces an error instead of swallowing it.
        #expect(!plugin.addVault(from: dir.appendingPathComponent("missing-vault", isDirectory: true)))
        #expect(plugin.store.errorMessage == MarkdownVaultError.invalidVaultRoot.localizationKey)
    }

    @Test @MainActor
    func chooseVaultFolderHoldsIslandOpenConfiguresPanelAndBalancesSecurityScope() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-modal-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = "zisla.md-modal.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: dir)
        }

        let store = MarkdownVaultStore(defaults: defaults, configKey: "cfg")
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let plugin = MarkdownVaultPlugin(settingsStore: settingsStore, store: store)

        var okEvents: [Bool] = []
        plugin.chooseVaultFolder(onModalPresentationChanged: { okEvents.append($0) }) { panel in
            #expect(panel.canCreateDirectories)
            #expect(panel.resolvesAliases)
            #expect(okEvents == [true])
            return (.OK, dir)
        }
        #expect(okEvents == [true, false])
        #expect(store.vaults.count == 1)

        var cancelEvents: [Bool] = []
        plugin.chooseVaultFolder(onModalPresentationChanged: { cancelEvents.append($0) }) { _ in
            #expect(cancelEvents == [true])
            return (.cancel, dir)
        }
        #expect(cancelEvents == [true, false])

        // Verify security-scope start/stop symmetry for success, failure, and denied start.
        var scopeLog: [String] = []
        let added = plugin.addVault(
            from: dir,
            startAccessing: { _ in
                scopeLog.append("start")
                return true
            },
            stopAccessing: { _ in
                scopeLog.append("stop")
            }
        )
        #expect(added)
        #expect(scopeLog == ["start", "stop"])

        scopeLog.removeAll()
        let failed = plugin.addVault(
            from: dir.appendingPathComponent("missing-dir", isDirectory: true),
            startAccessing: { _ in
                scopeLog.append("start")
                return true
            },
            stopAccessing: { _ in
                scopeLog.append("stop")
            }
        )
        #expect(!failed)
        #expect(scopeLog == ["start", "stop"])

        scopeLog.removeAll()
        _ = plugin.addVault(
            from: dir,
            startAccessing: { _ in
                scopeLog.append("start-false")
                return false
            },
            stopAccessing: { _ in
                scopeLog.append("unexpected-stop")
            }
        )
        #expect(scopeLog == ["start-false"])
    }

    @Test @MainActor
    func officialPluginIDCannotBeOverriddenByLocalManifest() async throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-override-\(UUID().uuidString)", isDirectory: true)
        let registry = dir.appendingPathComponent("registry", isDirectory: true)
        let pkg = dir.appendingPathComponent("fake-plugin", isDirectory: true)
        try FileManager.default.createDirectory(at: registry, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: pkg, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        #expect(BuiltInOfficialPlugin.all.contains { $0.id == MarkdownVaultPlugin.id && $0.section == .markdownVault })

        let manifest = """
        {
          "schemaVersion": 1,
          "id": "\(MarkdownVaultPlugin.id)",
          "version": "9.9.9",
          "title": "Spoofed Markdown Vault",
          "message": "Should be rejected"
        }
        """
        try Data(manifest.utf8).write(to: pkg.appendingPathComponent("plugin.json"))

        let library = PluginLibrary(directory: registry)
        await #expect(throws: LocalPluginError.duplicate) {
            try await library.install(from: pkg)
        }
    }

    @Test
    func everyLanguageTranslatesMarkdownVaultKeys() throws {
        let keys = try Self.markdownVaultLocalizationKeys()
        #expect(keys.count >= 35, "Expected all Markdown Vault keys, found \(keys.count)")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) is missing '\(key)'")
                #expect(!value.isEmpty, "\(language.rawValue) has empty translation for '\(key)'")
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for '\(key)': \(value)"
                )
            }
        }
        #expect(AppLocalization.string(MarkdownVaultPlugin.titleKey, locale: Locale(identifier: "en")) == "Folio")
        #expect(AppLocalization.string(MarkdownVaultPlugin.titleKey, locale: Locale(identifier: "zh-Hans")) == "Folio")
        #expect(AppLocalization.string("添加笔记库", locale: Locale(identifier: "ar")) == "إضافة خزنة")
    }

    @Test @MainActor
    func pluginForwardsRepeatedStoreErrorsToZislaTransientMessageAndNotices() throws {
        let suite = "zisla.md-errors.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = MarkdownVaultStore(defaults: defaults, configKey: "cfg")
        let settingsStore = FeatureSettingsStore(defaults: defaults)
        let notices = SideNoticeQueue()
        var transientMessages: [String] = []
        let plugin = MarkdownVaultPlugin(
            settingsStore: settingsStore,
            store: store,
            notices: notices,
            onTransientMessage: { transientMessages.append($0) }
        )

        // Two identical consecutive errors must both surface through Zisla's notice channels.
        #expect(plugin.store.createEmptyNote() == nil)
        #expect(plugin.store.createEmptyNote() == nil)

        let expected = AppLocalization.string("尚未添加笔记库", locale: AppLocalization.currentLanguage.locale)
        #expect(transientMessages == [expected, expected])
        let notice = try #require(notices.left.first { $0.id == MarkdownVaultPlugin.errorNoticeID })
        #expect(notice.kind == .error)
        #expect(notice.detail == expected)

        plugin.shutdown()
        #expect(!notices.left.contains { $0.id == MarkdownVaultPlugin.errorNoticeID })
    }

    @Test @MainActor
    func promoteModalAboveIslandRePromotesPanelWhenAppKitResetsLevelToModalPanel() {
        let panel = NSPanel(
            contentRect: CGRect(x: 0, y: 0, width: 320, height: 180),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        let observer = MarkdownVaultPlugin.promoteModalAboveIsland(panel)
        defer { observer.invalidate() }

        #expect(panel.level == WindowPlacement.modalWindowLevel)
        #expect(panel.level.rawValue > IslandPanel.onTopLevel.rawValue)
        #expect(panel.collectionBehavior.contains(.moveToActiveSpace))
        #expect(panel.collectionBehavior.contains(.fullScreenAuxiliary))

        panel.level = .modalPanel
        #expect(panel.level == WindowPlacement.modalWindowLevel)
    }

    private static let directKeys = [
        "Folio",
        "浏览和编辑本地 Markdown 文件夹或 Obsidian 笔记库。",
        "无法访问笔记库文件夹。",
        "笔记路径无效或包含不支持的字符。",
        "已拒绝访问指向笔记库外部的符号链接。",
        "文件超过 2 MiB 大小限制。",
        "同名笔记已存在。",
        "找不到该笔记。",
        "文件已在外部被修改，请先重新加载或确认覆盖保存。",
        "读写笔记文件失败。",
        "选择笔记库",
        "编辑",
        "分栏",
        "预览",
        "刷新笔记库",
        "新建笔记",
        "搜索标题、标签或正文",
        "清除",
        "尚未添加笔记库",
        "暂无笔记",
        "无匹配笔记",
        "选择或新建笔记",
        "添加笔记库",
        "打开设置",
        "未保存",
        "已保存",
        "保存中…",
        "重新加载",
        "覆盖保存",
        "Frontmatter 格式异常",
        "笔记库文件夹",
        "移除",
        "新建笔记默认值",
        "默认子文件夹",
        "留空则保存在根目录",
        "Frontmatter 模板",
        "支持 {{title}} 和 {{date}} 占位符。",
        "在 Finder 中显示",
        "用默认应用打开",
        "复制 Markdown 源码",
        "复制为纯文本",
        "插入 Frontmatter",
        "重命名",
        "移到废纸篓",
        "取消",
        "保存",
        "输入新标题",
        "大纲",
        "暂无标题",
        "反向链接",
        "暂无反向链接",
        "更多操作",
        "标题级别",
        "一级标题",
        "二级标题",
        "三级标题",
        "粗体",
        "斜体",
        "删除线",
        "行内代码",
        "代码块",
        "引用",
        "提示标注",
        "无序列表",
        "待办事项",
        "表格",
        "链接",
        "双链",
        "%ld 字",
        "%ld 字符",
        "约 %ld 分钟",
        "空笔记，开始输入…",
        "复制代码",
    ]

    private static let scannedSourcePaths = [
        "Zisla/Plugins/MarkdownVault/MarkdownVaultPlugin.swift",
        "Zisla/Plugins/MarkdownVault/MarkdownVaultModuleView.swift",
        "Zisla/Plugins/MarkdownVault/MarkdownVaultSettingsView.swift",
        "ZislaKit/MarkdownVaultService.swift",
    ]

    private static func markdownVaultLocalizationKeys() throws -> [String] {
        let call = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.(?:string|text|format)|AppLocalizedText)\("((?:[^"\\]|\\.)*)""#
        )
        var keys = Set(directKeys)
        for path in scannedSourcePaths {
            let source = try String(contentsOf: sourcesURL.appendingPathComponent(path), encoding: .utf8)
            for match in call.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                keys.insert(String(source[range]))
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = localizationURL
            .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
            .appendingPathComponent("Localizable.strings")
        return NSDictionary(contentsOf: url) as? [String: String]
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])|\{\{[a-z]+\}\}"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }

    private static var sourcesURL: URL {
        packageRootURL.appendingPathComponent("Sources", isDirectory: true)
    }

    private static var localizationURL: URL {
        packageRootURL
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("Localization", isDirectory: true)
    }

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }
}
