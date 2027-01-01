import Foundation
import Testing
import ZislaCore
import ZislaKit

@testable import Zisla

private actor MockShortcutsClient: ShortcutsPanelClient {
    var listed: [AppleShortcut] = []
    var listError: Error?
    var runError: Error?
    private(set) var listCalls = 0
    private(set) var runCalls: [UUID] = []
    private var continuations: [CheckedContinuation<Void, Error>] = []
    private var listContinuations: [CheckedContinuation<[AppleShortcut], Error>] = []
    private var startWaiters: [(Int, CheckedContinuation<Void, Never>)] = []
    private var listWaiters: [CheckedContinuation<Void, Never>] = []
    private var suspendRuns = false
    private var suspendLists = false

    func configure(
        listed: [AppleShortcut] = [],
        listError: Error? = nil,
        runError: Error? = nil,
        suspendRuns: Bool = false,
        suspendLists: Bool = false
    ) {
        self.listed = listed
        self.listError = listError
        self.runError = runError
        self.suspendRuns = suspendRuns
        self.suspendLists = suspendLists
    }

    func list() async throws -> [AppleShortcut] {
        listCalls += 1
        let pendingWaiters = listWaiters
        listWaiters.removeAll()
        for waiter in pendingWaiters { waiter.resume() }
        if suspendLists {
            return try await withCheckedThrowingContinuation { continuation in
                listContinuations.append(continuation)
            }
        }
        if let listError { throw listError }
        return listed
    }

    func waitUntilListStarted() async {
        guard listCalls == 0 else { return }
        await withCheckedContinuation { continuation in
            listWaiters.append(continuation)
        }
    }

    func resumeAllLists(with result: Result<[AppleShortcut], Error>) {
        let pending = listContinuations
        listContinuations.removeAll()
        for continuation in pending {
            continuation.resume(with: result)
        }
    }

    func run(_ shortcut: AppleShortcut) async throws {
        runCalls.append(shortcut.id)
        let satisfied = startWaiters.filter { runCalls.count >= $0.0 }
        startWaiters.removeAll { runCalls.count >= $0.0 }
        for (_, waiter) in satisfied { waiter.resume() }
        if suspendRuns {
            try await withCheckedThrowingContinuation { continuation in
                continuations.append(continuation)
            }
        }
        if let runError { throw runError }
    }

    func waitUntilRunStarted(count: Int) async {
        guard runCalls.count < count else { return }
        await withCheckedContinuation { continuation in
            startWaiters.append((count, continuation))
        }
    }

    func resumeAllRuns(with error: Error? = nil) {
        let pending = continuations
        continuations.removeAll()
        for continuation in pending {
            if let error {
                continuation.resume(throwing: error)
            } else {
                continuation.resume()
            }
        }
    }
}

private actor ResetGate {
    private var continuations: [CheckedContinuation<Void, Error>] = []
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func sleep(_: Duration) async throws {
        try await withCheckedThrowingContinuation { continuation in
            continuations.append(continuation)
            let pending = waiters
            waiters.removeAll()
            for waiter in pending { waiter.resume() }
        }
    }

    func waitUntilWaiting() async {
        guard continuations.isEmpty else { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func releaseAll() {
        let pending = continuations
        continuations.removeAll()
        for continuation in pending {
            continuation.resume()
        }
    }
}

private struct MockShortcutsFailure: LocalizedError {
    let errorDescription: String?
}

@MainActor
private func makeTestPlugin(
    enabled: Bool = false,
    client: MockShortcutsClient = MockShortcutsClient(),
    feedback: @escaping (ShortcutsPanelFeedbackEvent) -> Void = { _ in },
    sleeper: @escaping @Sendable (Duration) async throws -> Void = { _ in }
) throws -> (ShortcutsPanelPlugin, FeatureSettingsStore, URL) {
    let dir = FileManager.default.temporaryDirectory
        .appendingPathComponent("zisla-shortcuts-plugin-\(UUID().uuidString)", isDirectory: true)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let suite = "dev.zisla.tests.shortcuts.\(UUID().uuidString)"
    let defaults = try #require(UserDefaults(suiteName: suite))
    defaults.removePersistentDomain(forName: suite)
    let settingsStore = FeatureSettingsStore(defaults: defaults)
    settingsStore.settings.shortcutsPanelEnabled = enabled
    let store = ShortcutsPanelStore(fileURL: dir.appendingPathComponent("pins.json"))
    let plugin = ShortcutsPanelPlugin(
        settingsStore: settingsStore,
        store: store,
        client: client,
        feedbackResetDelay: .seconds(1),
        feedbackResetSleeper: sleeper,
        onFeedback: feedback
    )
    return (plugin, settingsStore, dir)
}

@MainActor
struct ShortcutsPanelPluginTests {
    @Test
    func officialRegistrationGatingAndSettingsFallbackWork() async throws {
        let entry = try #require(BuiltInOfficialPlugin.all.first { $0.id == ShortcutsPanelPlugin.id })
        #expect(ShortcutsPanelPlugin.titleKey == "Relay")
        #expect(IslandModule.shortcutsPanel.title == "Relay")
        #expect(entry.section == .shortcutsPanel)
        #expect(entry.section.group == .plugins)
        #expect(!entry.section.isVisible(settings: .default, enabledPlugins: []))
        #expect(entry.section.isVisible(settings: .default, enabledPlugins: [.shortcutsPanel]))

        let disabledModules = IslandModule.enabledOrder(.default, enabledPlugins: [])
        #expect(!disabledModules.contains(.shortcutsPanel))
        let enabledModules = IslandModule.enabledOrder(.default, enabledPlugins: [.shortcutsPanel])
        #expect(enabledModules.last == .shortcutsPanel)

        // Local plugin manifests cannot override the built-in official ID.
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-shortcuts-override-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let packageDir = dir.appendingPathComponent("spoof", isDirectory: true)
        try FileManager.default.createDirectory(at: packageDir, withIntermediateDirectories: true)
        let manifest = """
        {"schemaVersion":1,"id":"\(ShortcutsPanelPlugin.id)","version":"1.0.0","title":"Spoof","message":"nope"}
        """
        try Data(manifest.utf8).write(to: packageDir.appendingPathComponent("plugin.json"))
        let library = PluginLibrary(directory: dir)
        await #expect(throws: LocalPluginError.duplicate) {
            try await library.install(from: packageDir)
        }

        // Settings Search and Command Palette expose the plugin only in appropriate sections.
        let disabledSearch = SettingsSearchIndex.results(
            for: "plugin:\(ShortcutsPanelPlugin.id)", settings: .default,
            locale: AppLanguage.english.locale, displayCount: 1
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.title == ShortcutsPanelPlugin.titleKey })
        #expect(!disabledSearch.contains { $0.section == .shortcutsPanel })

        for query in ["Relay", "Shortcuts", "快捷指令面板"] {
            let enabledSearch = SettingsSearchIndex.results(
                for: query, settings: .default,
                locale: AppLanguage.english.locale, displayCount: 1, enabledPlugins: [.shortcutsPanel]
            )
            #expect(enabledSearch.contains { $0.section == .shortcutsPanel && $0.title == "Relay" })
        }

        let disabledCommands = CommandPaletteCatalog.commands(
            settings: .default, locale: AppLanguage.english.locale, enabledPlugins: []
        )
        #expect(!disabledCommands.contains { $0.action == .module(.shortcutsPanel) })
        let enabledCommands = CommandPaletteCatalog.commands(
            settings: .default, locale: AppLanguage.english.locale, enabledPlugins: [.shortcutsPanel]
        )
        #expect(enabledCommands.contains { $0.action == .module(.shortcutsPanel) && $0.aliases.contains("Shortcuts") })

        // Back/forward navigation skips disabled plugin section.
        let input = SettingsInput()
        input.select(.shortcutsPanel)
        input.select(.general)
        #expect(!input.canNavigate(backward: true, settings: .default, enabledPlugins: []))
        #expect(input.canNavigate(backward: true, settings: .default, enabledPlugins: [.shortcutsPanel]))
    }

    @Test
    func initDoesNotListShortcutsAndRefreshSyncsNames() async throws {
        let client = MockShortcutsClient()
        let id = UUID()
        await client.configure(listed: [AppleShortcut(id: id, name: "New Name")])
        let (plugin, _, dir) = try makeTestPlugin(enabled: false, client: client)
        defer {
            plugin.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        // Disabled plugin must never call `shortcuts list` on init or explicit refresh.
        #expect(await client.listCalls == 0)
        #expect(plugin.refreshShortcuts() == nil)
        #expect(await client.listCalls == 0)

        plugin.isEnabled = true
        plugin.pin(AppleShortcut(id: id, name: "Old Name"))
        await plugin.refreshShortcuts()?.value
        #expect(await client.listCalls == 1)
        #expect(plugin.configuration.pins.first?.name == "New Name")
        #expect(plugin.availableShortcuts == [AppleShortcut(id: id, name: "New Name")])

        await client.configure(listError: MockShortcutsFailure(errorDescription: "list failed"))
        await plugin.refreshShortcuts()?.value
        #expect(!plugin.isRefreshing)
        #expect(plugin.refreshError == "list failed")
    }

    @Test
    func executionStateMachineDuplicateGuardAndErrorsWork() async throws {
        let client = MockShortcutsClient()
        let resetGate = ResetGate()
        let id = UUID()
        let shortcut = AppleShortcut(id: id, name: "Morning Routine")
        var events: [ShortcutsPanelFeedbackEvent] = []
        let (plugin, _, dir) = try makeTestPlugin(
            enabled: true,
            client: client,
            feedback: { events.append($0) },
            sleeper: { try await resetGate.sleep($0) }
        )
        defer {
            plugin.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        plugin.pin(shortcut)
        let pin = try #require(plugin.configuration.pins.first)

        // Running + duplicate-launch guard.
        await client.configure(suspendRuns: true)
        let firstTask = try #require(plugin.run(pin))
        #expect(plugin.executionState(for: id) == .running)
        #expect(plugin.run(pin) == nil)
        await client.waitUntilRunStarted(count: 1)
        #expect(await client.runCalls == [id])
        #expect(events == [.running(id: id, name: shortcut.name, symbol: pin.symbol)])

        await client.resumeAllRuns()
        await firstTask.value
        #expect(events.contains(.completed(id: id, name: shortcut.name)))
        #expect(plugin.executionState(for: id) == .succeeded)
        await resetGate.waitUntilWaiting()
        await resetGate.releaseAll()
        await Task.yield()
        await Task.yield()
        #expect(plugin.executionState(for: id) == .idle)

        // Failure path surfaces localized/error message in both executionState and dismissible banner state.
        events.removeAll()
        await client.configure(runError: MockShortcutsFailure(errorDescription: "boom"), suspendRuns: false)
        await plugin.run(pin)?.value
        #expect(plugin.executionState(for: id) == .failed("boom"))
        #expect(plugin.latestRunError == "boom")
        await resetGate.waitUntilWaiting()
        await resetGate.releaseAll()
        await Task.yield()
        await Task.yield()
        #expect(plugin.executionState(for: id) == .idle)
        #expect(plugin.latestRunError == nil)
        #expect(events == [
            .running(id: id, name: shortcut.name, symbol: pin.symbol),
            .failed(id: id, name: shortcut.name, message: "boom"),
        ])

        // Manual dismiss clears the banner, and starting another run clears any previous failure banner.
        await plugin.run(pin)?.value
        #expect(plugin.latestRunError == "boom")
        plugin.dismissRunError()
        #expect(plugin.latestRunError == nil)
        await plugin.run(pin)?.value
        #expect(plugin.latestRunError == "boom")
        await client.configure(runError: nil, suspendRuns: true)
        let retryTask = try #require(plugin.run(pin))
        #expect(plugin.latestRunError == nil)
        await client.waitUntilRunStarted(count: 5)
        await client.resumeAllRuns()
        await retryTask.value

        // Cancellation clears without emitting failure.
        events.removeAll()
        await client.configure(runError: CancellationError(), suspendRuns: false)
        await plugin.run(pin)?.value
        #expect(events == [
            .running(id: id, name: shortcut.name, symbol: pin.symbol),
            .cleared(id: id),
        ])
        #expect(plugin.executionState(for: id) == .idle)
        #expect(plugin.latestRunError == nil)

        // Missing shortcut fails without invoking runner and surfaces the banner message.
        events.removeAll()
        await client.configure(listed: [], suspendRuns: false)
        await plugin.refreshShortcuts()?.value
        #expect(plugin.isMissing(pin))
        let callsBeforeMissing = await client.runCalls.count
        #expect(plugin.run(pin) == nil)
        #expect(await client.runCalls.count == callsBeforeMissing)
        let missingMessage = AppLocalization.text("快捷指令不存在或已被删除")
        #expect(plugin.latestRunError == missingMessage)
        #expect(events == [
            .failed(
                id: id,
                name: shortcut.name,
                message: missingMessage
            ),
        ])

        // Unpinning the failing shortcut clears its banner message.
        plugin.unpin(id: id)
        #expect(plugin.latestRunError == nil)
    }

    @Test
    func disablingPluginCancelsRunningTaskAndClearsTransientState() async throws {
        let client = MockShortcutsClient()
        let id = UUID()
        let shortcut = AppleShortcut(id: id, name: "Long Shortcut")
        var events: [ShortcutsPanelFeedbackEvent] = []
        let (plugin, _, dir) = try makeTestPlugin(enabled: true, client: client, feedback: { events.append($0) })
        defer { try? FileManager.default.removeItem(at: dir) }

        plugin.pin(shortcut)
        let pin = try #require(plugin.configuration.pins.first)
        await client.configure(listed: [shortcut], suspendRuns: true)
        await plugin.refreshShortcuts()?.value
        let runTask = try #require(plugin.run(pin))
        #expect(plugin.executionState(for: id) == .running)

        plugin.isEnabled = false
        try await Task.sleep(for: .milliseconds(20))
        await client.resumeAllRuns()
        await runTask.value

        #expect(plugin.executionStates.isEmpty)
        #expect(plugin.availableShortcuts == nil)
        #expect(plugin.searchQuery.isEmpty)
        #expect(events.last == .clearedAll)
    }

    @Test
    func autoRefreshGuardAndMissingShortcutDetectionWork() async throws {
        let client = MockShortcutsClient()
        let present = AppleShortcut(id: UUID(), name: "Present")
        let missing = AppleShortcut(id: UUID(), name: "Deleted")
        let (plugin, _, dir) = try makeTestPlugin(enabled: false, client: client)
        defer {
            plugin.shutdown()
            try? FileManager.default.removeItem(at: dir)
        }

        // Disabled plugin must not auto-refresh even when availableShortcuts is nil.
        #expect(plugin.availableShortcuts == nil)
        #expect(!plugin.shouldAutoRefresh)

        plugin.isEnabled = true
        plugin.pin(present)
        plugin.pin(missing)
        let presentPin = try #require(plugin.configuration.pins.first { $0.id == present.id })
        let missingPin = try #require(plugin.configuration.pins.first { $0.id == missing.id })
        #expect(plugin.shouldAutoRefresh)

        await client.configure(suspendLists: true)
        let refreshTask = try #require(plugin.refreshShortcuts())
        await client.waitUntilListStarted()
        #expect(plugin.isRefreshing)
        #expect(!plugin.shouldAutoRefresh)

        await client.resumeAllLists(with: .success([present]))
        await refreshTask.value
        #expect(!plugin.shouldAutoRefresh)
        #expect(!plugin.isMissing(presentPin))
        #expect(plugin.isMissing(missingPin))

        // An empty refreshed list is still loaded state, so auto-refresh stays off and marks pins missing.
        let emptyClient = MockShortcutsClient()
        await emptyClient.configure(listed: [])
        let (emptyPlugin, _, emptyDir) = try makeTestPlugin(enabled: true, client: emptyClient)
        defer {
            emptyPlugin.shutdown()
            try? FileManager.default.removeItem(at: emptyDir)
        }
        emptyPlugin.pin(present)
        let pin = try #require(emptyPlugin.configuration.pins.first)
        #expect(emptyPlugin.shouldAutoRefresh)
        await emptyPlugin.refreshShortcuts()?.value
        #expect(emptyPlugin.availableShortcuts == [])
        #expect(!emptyPlugin.shouldAutoRefresh)
        #expect(emptyPlugin.isMissing(pin))
    }
}

struct ShortcutsPanelLocalizationTests {
    @Test
    func everyLanguageTranslatesAllShortcutsPanelKeysWithMatchingPlaceholders() throws {
        let keys = Self.requiredKeys
        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let table = try #require(
                Self.stringsTable(for: language),
                "Missing Localizable.strings for \(language.rawValue)"
            )
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(!value.isEmpty, "\(language.rawValue) has empty value for '\(key)'")
                #expect(
                    Self.placeholders(in: value) == Self.placeholders(in: key),
                    "\(language.rawValue) placeholder mismatch for '\(key)': '\(value)'"
                )
                #expect(AppLocalization.string(key, locale: language.locale) == value)
            }
        }
        #expect(AppLocalization.string("Relay", locale: Locale(identifier: "en")) == "Relay")
        #expect(AppLocalization.string("Relay", locale: Locale(identifier: "ar")) == "Relay")
    }

    private static let requiredKeys = [
        "Relay",
        "在灵动岛中固定并一键运行常用 Apple 快捷指令。",
        "搜索快捷指令",
        "刷新列表",
        "列表",
        "尚未固定快捷指令",
        "请先在「设置 → Relay」中固定常用指令。",
        "没有匹配的快捷指令",
        "已缺失",
        "快捷指令不存在或已被删除",
        "正在运行…",
        "已完成",
        "点击刷新以读取本机 Apple 快捷指令",
        "已固定快捷指令",
        "可用快捷指令",
        "暂无已固定的快捷指令",
        "暂无可用快捷指令",
        "固定",
        "取消固定",
        "已固定",
        "上移",
        "下移",
        "图标",
        "颜色",
        "无法保存快捷指令配置",
        "蓝色", "紫色", "粉色", "红色", "橙色", "黄色", "绿色", "青色", "靛蓝色", "灰色",
        "运行 %@",
        "%@ 正在运行",
        "%@ 已完成",
        "%@ 运行失败：%@",
        "清除",
        "关闭",
        "打开设置",
        "无法读取 Apple 快捷指令",
        "无法运行 Apple 快捷指令",
    ]

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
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
}
