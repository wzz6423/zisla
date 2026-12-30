import Foundation
import os
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

struct DevPortsPluginTests {
    @Test
    func directorySearchAndGatingRespectDefaultOffState() throws {
        let item = try #require(BuiltInOfficialPlugin.all.first { $0.id == DevPortsPlugin.id })
        let official = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .official,
            query: "plugin:\(DevPortsPlugin.id)",
            locale: AppLanguage.english.locale
        )
        #expect(official.builtInOfficial == [item])

        let thirdParty = PluginDirectoryResults(
            catalog: nil,
            installed: [],
            builtInOfficial: BuiltInOfficialPlugin.all,
            filter: .thirdParty,
            query: "Dev Ports",
            locale: AppLanguage.english.locale
        )
        #expect(thirdParty.builtInOfficial.isEmpty)

        var settings = FeatureSettings.default
        #expect(!settings.devPortsEnabled)
        #expect(!SettingsSection.devPorts.isVisible(settings: settings, enabledPlugins: []))
        #expect(SettingsSection.devPorts.isVisible(settings: settings, enabledPlugins: [.devPorts]))
        #expect(!IslandModule.enabledOrder(settings, enabledPlugins: []).contains(.devPorts))
        #expect(IslandModule.enabledOrder(settings, enabledPlugins: [.devPorts]).last == .devPorts)
        #expect(IslandModule.devPorts.allowsIslandKeyboardFocus)
        #expect(IslandModule.devPorts.layout == .system)

        settings.moduleOrder = [.dashboard, .devPorts, .shelf, .devPorts]
        let saved = IslandModuleOrder.includingPlugins(settings.moduleOrder, enabledPlugins: [.devPorts])
        #expect(saved.prefix(3) == [.dashboard, .devPorts, .shelf])

        let disabledSearch = SettingsSearchIndex.results(
            for: "Dev Ports",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: []
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == DevPortsPlugin.titleKey })

        let enabledSearch = SettingsSearchIndex.results(
            for: "Port Range",
            settings: .default,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.devPorts]
        )
        #expect(enabledSearch.contains { $0.section == .devPorts && $0.title == "端口范围" })

        let disabledCommands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: AppLanguage.english.locale,
            enabledPlugins: []
        )
        #expect(!disabledCommands.contains { $0.action == .module(.devPorts) })

        let enabledCommands = CommandPaletteCatalog.commands(
            settings: .default,
            locale: AppLanguage.english.locale,
            enabledPlugins: [.devPorts]
        )
        #expect(enabledCommands.contains { $0.action == .module(.devPorts) })
    }

    @Test
    @MainActor
    func pluginScansOnlyWhenEnabledAndClearsBadgeOnDisable() async throws {
        let suiteName = "dev.zisla.tests.dev-ports.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = FeatureSettingsStore(defaults: defaults)
        let notices = SideNoticeQueue()
        defer { notices.removeAll() }

        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-dev-ports-plugin-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let scanCount = OSAllocatedUnfairLock(initialState: 0)
        let raw = "p4242\ncnode\nu501\nn127.0.0.1:3000\np4243\ncpython3\nu501\nn*:8000\n"
        let scanner = DevPortsScanner(
            currentUID: 501,
            runLsof: {
                scanCount.withLock { $0 += 1 }
                return Data(raw.utf8)
            },
            resolveWorkingDirectory: { pid in pid == 4242 ? folder.path : nil },
            resolveCommandLine: { pid in pid == 4242 ? "node /.bin/vite" : nil }
        )

        var opened: [URL] = []
        var copied: [String] = []
        var revealed: [URL] = []
        let terminated = OSAllocatedUnfairLock(initialState: [pid_t]())
        let guardService = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { pid in
                DevPortProcessIdentity(
                    pid: pid,
                    realUID: 501,
                    effectiveUID: 501,
                    savedUID: 501,
                    startedAtSeconds: 1_800_000_000,
                    startedAtMicroseconds: 1,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { pid in terminated.withLock { $0.append(pid) }; return true }
        )

        let plugin = DevPortsPlugin(
            settingsStore: store,
            notices: notices,
            scanner: scanner,
            terminationGuard: guardService,
            openURL: { opened.append($0) },
            copyString: { copied.append($0) },
            revealURL: { revealed.append($0) },
            sleeper: { _ in try await Task.sleep(for: .seconds(60)) }
        )

        plugin.refresh()
        #expect(scanCount.withLock { $0 } == 0)
        #expect(notices.left.isEmpty)

        store.settings.devPortsSettings.showCollapsedBadge = true
        plugin.isEnabled = true
        await waitUntil { !plugin.isScanning && plugin.entries.count == 2 }
        #expect(scanCount.withLock { $0 } >= 1)
        #expect(notices.left.first?.id == "\(DevPortsScanner.noticeIDPrefix)left")
        #expect(notices.left.first?.detail == "2")

        let viteEntry = try #require(plugin.filteredEntries.first { $0.port == 3000 })
        plugin.openInBrowser(viteEntry)
        plugin.copyURL(viteEntry)
        plugin.revealProjectFolder(viteEntry)
        #expect(opened == [URL(string: "http://localhost:3000")!])
        #expect(copied == ["http://localhost:3000"])
        #expect(revealed == [folder.standardizedFileURL])

        #expect(plugin.stopProcess(viteEntry) == .terminated)
        #expect(terminated.withLock { $0 } == [4242])

        plugin.ignorePort(8000)
        #expect(plugin.filteredEntries.isEmpty)
        plugin.unignorePort(8000)
        plugin.updatePortRange(minPort: 7000, maxPort: 9000)
        #expect(plugin.filteredEntries.map(\.port) == [8000])

        plugin.isEnabled = false
        #expect(plugin.entries.isEmpty)
        #expect(plugin.lastScanError == nil)
        #expect(plugin.statusMessage == nil)
        #expect(notices.left.isEmpty)
        #expect(notices.right.isEmpty)
    }

    @Test
    @MainActor
    func localPluginManifestCannotOverrideOfficialDevPortsID() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-local-dev-ports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let manifest = #"{"schemaVersion":1,"id":"\#(DevPortsPlugin.id)","version":"1.0.0","title":"Fake","message":"Nope"}"#
        try Data(manifest.utf8).write(to: root.appendingPathComponent("plugin.json"))

        let library = PluginLibrary(directory: root)
        await #expect(throws: LocalPluginError.duplicate) {
            try await library.install(from: root)
        }
    }

    @Test
    func everyLanguageTranslatesDevPortsKeysWithMatchingPlaceholders() throws {
        let keys = try Self.devPortsLocalizationKeys()
        #expect(keys.count >= 35, "Key scanner returned only \(keys.count) keys")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Unable to parse Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for '\(key)': \(value)"
                )
            }
        }

        #expect(AppLocalization.string("本地端口", locale: Locale(identifier: "en")) == "Dev Ports")
        #expect(AppLocalization.string("本地端口", locale: Locale(identifier: "ar")) == "المنافذ المحلية")
        #expect(AppLocalization.string("本地端口", locale: Locale(identifier: "ja")) == "ローカルポート")
        #expect(AppLocalization.string("本地端口", locale: Locale(identifier: "zh-Hant")) == "本機連接埠")
    }

    private static let indirectKeys = [
        "本地端口",
        "查看本机开发服务器监听端口，快速打开浏览器、定位项目目录或安全停止进程。",
        "无法扫描监听端口",
        "未检测到监听端口",
        "没有匹配的端口",
        "请输入 1 到 65535 之间的有效端口范围",
        "请输入 1 到 65535 之间的端口号",
        "已阻止停止受保护的系统进程",
        "不能停止 zisla 自身进程",
        "仅允许停止当前用户拥有的进程",
        "进程或端口状态已变化，请刷新后重试",
        "未找到目标进程",
        "无效的端口号",
        "停止进程失败",
        "本地端口 %ld",
    ]

    private static let sourceFiles = [
        "Zisla/Plugins/DevPorts/DevPortsPlugin.swift",
        "Zisla/Plugins/DevPorts/DevPortsModuleView.swift",
        "Zisla/Plugins/DevPorts/DevPortsSettingsView.swift",
    ]

    private static func devPortsLocalizationKeys() throws -> [String] {
        let call = try NSRegularExpression(
            pattern: #"(?:AppLocalization\.(?:text|string|format)|AppLocalizedText)\("((?:[^"\\]|\\.)*)""#
        )
        var keys = Set(indirectKeys)
        for relative in sourceFiles {
            let source = try String(
                contentsOf: packageRootURL.appendingPathComponent("Sources/\(relative)"),
                encoding: .utf8
            )
            for match in call.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                keys.insert(String(source[range]))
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

    private static var packageRootURL: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    @MainActor
    private func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        for _ in 0..<100 {
            if condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
    }
}
