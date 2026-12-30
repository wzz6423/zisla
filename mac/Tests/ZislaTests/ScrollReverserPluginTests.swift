import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct ScrollReverserPluginTests {
    @Test
    func localManifestCannotOverrideOfficialScrollReverserID() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("scroll-reverser-spoof-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let package = root.appendingPathComponent("Spoof", isDirectory: true)
        try FileManager.default.createDirectory(at: package, withIntermediateDirectories: true)
        let manifest = """
        {"schemaVersion":1,"id":"\(ScrollReverserPlugin.id)","version":"1.0.0","title":"Spoof","message":"nope"}
        """
        try Data(manifest.utf8).write(to: package.appendingPathComponent("plugin.json"))

        let library = PluginLibrary(directory: root.appendingPathComponent("registry", isDirectory: true))
        await #expect(throws: LocalPluginError.duplicate) { try await library.install(from: package) }
        #expect(library.installed.isEmpty)
        #expect(BuiltInOfficialPlugin.all.contains { $0.id == ScrollReverserPlugin.id && $0.section == .scrollReverser })
    }

    @Test
    func visibilitySettingsSearchAndCommandPaletteGateOnEnabledState() {
        var settings = FeatureSettings.default
        #expect(!SettingsSection.scrollReverser.isVisible(settings: settings, enabledPlugins: []))
        #expect(SettingsSection.scrollReverser.isVisible(settings: settings, enabledPlugins: [.scrollReverser]))

        let disabledSearch = SettingsSearchIndex.results(
            for: "plugin:\(ScrollReverserPlugin.id)",
            settings: settings,
            locale: AppLanguage.english.locale,
            displayCount: 1
        )
        #expect(disabledSearch.contains { $0.section == .plugins && $0.anchor == .row(ScrollReverserPlugin.titleKey) })

        let enabledSearch = SettingsSearchIndex.results(
            for: "mouse vertical",
            settings: settings,
            locale: AppLanguage.english.locale,
            displayCount: 1,
            enabledPlugins: [.scrollReverser]
        )
        #expect(enabledSearch.contains { $0.section == .scrollReverser && $0.anchor == .row("反转鼠标垂直滚动") })

        let disabledCommands = CommandPaletteCatalog.commands(settings: settings, locale: AppLanguage.english.locale)
        let disabledToggle = disabledCommands.first { $0.action == .toggle(\.scrollReverserEnabled) }
        #expect(disabledToggle?.detail == AppLocalization.string("已关闭", locale: AppLanguage.english.locale))

        settings.scrollReverserEnabled = true
        let enabledCommands = CommandPaletteCatalog.commands(
            settings: settings,
            locale: AppLanguage.english.locale,
            enabledPlugins: [.scrollReverser]
        )
        let enabledToggle = enabledCommands.first { $0.action == .toggle(\.scrollReverserEnabled) }
        #expect(enabledToggle?.detail == AppLocalization.string("已开启", locale: AppLanguage.english.locale))
    }

    @Test
    func pluginRequestsAccessibilityOnlyOnEnableAndStopsTapOnPauseDisableAndShutdown() throws {
        let suite = "scroll-reverser-plugin-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        var permissions = ScrollReverserPermissions(accessibility: false)
        var accessibilityRequests = 0
        var openURLResult = false
        var createCount = 0
        var invalidateCount = 0
        var enableHistory: [Bool] = []
        var sourceHistory: [String] = []
        var activePort: CFMachPort?
        defer {
            if let activePort { CFMachPortInvalidate(activePort) }
        }

        let service = ScrollReverserService(
            backend: .init(
                currentPermissions: { permissions },
                createEventTap: { _, _ in
                    createCount += 1
                    let port = CFMachPortCreate(kCFAllocatorDefault, { _, _, _, _ in }, nil, nil)
                    activePort = port
                    return port
                },
                createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                addRunLoopSource: { _ in sourceHistory.append("add") },
                removeRunLoopSource: { _ in sourceHistory.append("remove") },
                enableTap: { _, enabled in enableHistory.append(enabled) },
                invalidatePort: {
                    invalidateCount += 1
                    CFMachPortInvalidate($0)
                },
                frontmostBundleIdentifier: { "com.apple.Safari" }
            )
        )

        let plugin = ScrollReverserPlugin(
            settingsStore: store,
            service: service,
            requestAccessibility: {
                accessibilityRequests += 1
                permissions.accessibility = true
                return true
            },
            openURL: { _ in openURLResult },
            runningAppsProvider: {
                [
                    ScrollReverserPlugin.RunningApp(bundleIdentifier: "com.apple.safari", name: "Safari"),
                    ScrollReverserPlugin.RunningApp(bundleIdentifier: "com.apple.finder", name: "Finder"),
                ]
            }
        )

        plugin.syncIfEnabled(requestPermissions: false)
        #expect(accessibilityRequests == 0)
        #expect(createCount == 0)
        #expect(plugin.status == .stopped)

        plugin.setEnabled(true)
        #expect(accessibilityRequests == 1)
        #expect(createCount == 1)
        #expect(plugin.status == .running)
        #expect(sourceHistory == ["add"])
        #expect(enableHistory == [true])

        plugin.setPaused(true)
        #expect(plugin.isPaused)
        #expect(plugin.status == .stopped)
        #expect(invalidateCount == 1)
        #expect(sourceHistory == ["add", "remove"])
        #expect(enableHistory == [true, false])

        plugin.setPaused(false)
        #expect(!plugin.isPaused)
        #expect(plugin.status == .running)
        #expect(accessibilityRequests == 1)

        plugin.addExcludedApp(bundleIdentifier: "COM.APPLE.SAFARI")
        #expect(plugin.excludedBundleIDs == ["com.apple.safari"])
        #expect(plugin.availableRunningApps().map(\.bundleIdentifier) == ["com.apple.finder"])
        plugin.removeExcludedApp(bundleIdentifier: "Com.Apple.Safari")
        #expect(plugin.excludedBundleIDs.isEmpty)

        plugin.requestAccessibilityPermission()
        #expect(plugin.openSettingsError == AppLocalization.text("无法打开系统设置的辅助功能页面"))
        openURLResult = true
        plugin.requestAccessibilityPermission()
        #expect(plugin.openSettingsError == nil)

        plugin.setEnabled(false)
        #expect(plugin.status == .stopped)
        #expect(invalidateCount == 2)

        plugin.shutdown()
        #expect(plugin.status == .stopped)
        #expect(invalidateCount == 2)
    }

    @Test
    func pluginStartsOnAppActivationAfterGrantAndRefreshesPermissionsWhenDisabled() throws {
        let suite = "scroll-reverser-activation-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = FeatureSettingsStore(defaults: defaults, persistenceDelay: .seconds(60))
        let notificationCenter = NotificationCenter()
        var permissions = ScrollReverserPermissions(accessibility: false)
        var createCount = 0
        var activePort: CFMachPort?
        defer {
            if let activePort { CFMachPortInvalidate(activePort) }
        }

        let service = ScrollReverserService(
            backend: .init(
                currentPermissions: { permissions },
                createEventTap: { _, _ in
                    createCount += 1
                    let port = CFMachPortCreate(kCFAllocatorDefault, { _, _, _, _ in }, nil, nil)
                    activePort = port
                    return port
                },
                createRunLoopSource: { CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0) },
                addRunLoopSource: { _ in },
                removeRunLoopSource: { _ in },
                enableTap: { _, _ in },
                invalidatePort: { CFMachPortInvalidate($0) },
                frontmostBundleIdentifier: { "com.apple.Safari" }
            )
        )

        let plugin = ScrollReverserPlugin(
            settingsStore: store,
            service: service,
            requestAccessibility: { false },
            openURL: { _ in true },
            runningAppsProvider: { [] },
            notificationCenter: notificationCenter
        )

        plugin.setEnabled(true)
        #expect(plugin.status == .permissionRequired)
        #expect(!plugin.permissions.accessibility)
        #expect(createCount == 0)

        permissions.accessibility = true
        notificationCenter.post(name: NSApplication.didBecomeActiveNotification, object: nil)
        #expect(plugin.permissions.accessibility)
        #expect(plugin.status == .running)
        #expect(createCount == 1)

        permissions.accessibility = false
        plugin.setEnabled(false)
        #expect(plugin.status == .stopped)
        #expect(!plugin.permissions.accessibility)

        permissions.accessibility = true
        plugin.refreshPermissions()
        #expect(plugin.permissions.accessibility)
        #expect(plugin.status == .stopped)
    }

    @Test
    func everyLanguageTranslatesScrollReverserKeys() throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let localizationRoot = packageRoot
            .appendingPathComponent("Resources", isDirectory: true)
            .appendingPathComponent("Localization", isDirectory: true)

        let sourceFiles = [
            "Sources/Zisla/Plugins/ScrollReverser/ScrollReverserPlugin.swift",
            "Sources/Zisla/Plugins/ScrollReverser/ScrollReverserSettingsView.swift",
        ]
        var keys: Set<String> = [
            ScrollReverserPlugin.titleKey,
            ScrollReverserPlugin.subtitleKey,
            "滚轮反转运行中",
            "需要辅助功能权限才能反转滚动方向。",
            "无法启动滚动事件监听，请检查辅助功能权限。",
            "暂停滚轮反转",
            "开启后临时停止拦截滚动事件，不会清除当前设置。",
            "所需权限",
            "滚动方向",
            "反转鼠标垂直滚动",
            "反转鼠标水平滚动",
            "反转触控板垂直滚动",
            "反转触控板水平滚动",
            "鼠标与触控板独立设置。开启对应选项后，滚动方向将立即反转。",
            "排除的应用",
            "在以下应用中保持系统原始滚动方向（按 Bundle ID 匹配，忽略大小写）。",
            "从运行中应用添加",
            "暂无排除的应用",
            "没有可添加的运行中应用",
            "已暂停",
            "已停止",
            "添加应用",
            "删除",
            "打开系统设置",
            "重试",
            OnboardingPermissionID.accessibility.titleKey,
            "onboarding.granted",
            "onboarding.not_granted",
            "onboarding.grant",
            "无法打开系统设置的辅助功能页面",
        ]
        let callPattern = try NSRegularExpression(pattern: #"(?:AppLocalizedText|AppLocalization\.(?:string|text|format))\(\s*"((?:[^"\\]|\\.)*)""#)
        for relativePath in sourceFiles {
            let source = try String(contentsOf: packageRoot.appendingPathComponent(relativePath), encoding: .utf8)
            for match in callPattern.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                keys.insert(String(source[range]))
            }
        }

        let newKeys = [
            ScrollReverserPlugin.titleKey,
            ScrollReverserPlugin.subtitleKey,
            "滚轮反转运行中",
            "需要辅助功能权限才能反转滚动方向。",
            "无法启动滚动事件监听，请检查辅助功能权限。",
            "暂停滚轮反转",
            "开启后临时停止拦截滚动事件，不会清除当前设置。",
            "所需权限",
            "滚动方向",
            "反转鼠标垂直滚动",
            "反转鼠标水平滚动",
            "反转触控板垂直滚动",
            "反转触控板水平滚动",
            "鼠标与触控板独立设置。开启对应选项后，滚动方向将立即反转。",
            "排除的应用",
            "在以下应用中保持系统原始滚动方向（按 Bundle ID 匹配，忽略大小写）。",
            "从运行中应用添加",
            "暂无排除的应用",
            "没有可添加的运行中应用",
        ]

        #expect(AppLanguage.allCases.count == 17)
        for language in AppLanguage.allCases {
            let url = localizationRoot
                .appendingPathComponent("\(language.rawValue).lproj", isDirectory: true)
                .appendingPathComponent("Localizable.strings")
            let table = try #require(NSDictionary(contentsOf: url) as? [String: String])
            for key in keys.sorted() {
                let value = try #require(table[key], "\(language.rawValue) missing \(key)")
                #expect(!value.isEmpty, "\(language.rawValue) has empty translation for \(key)")
                #expect(Self.placeholders(in: value) == Self.placeholders(in: key))
                #expect(AppLocalization.string(key, locale: language.locale) == value)
            }
            if language != .simplifiedChinese {
                for key in newKeys {
                    #expect(table[key] != key, "\(language.rawValue) left \(key) untranslated")
                }
            }
        }
        #expect(AppLocalization.string(ScrollReverserPlugin.titleKey, locale: Locale(identifier: "en")) == "Scroll Reverser")
        #expect(AppLocalization.string(ScrollReverserPlugin.titleKey, locale: Locale(identifier: "ar")) == "عكس التمرير")
    }

    private static func placeholders(in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: #"%(?:ld|@|\d*\.?\d*[fd])"#) else { return [] }
        return regex
            .matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text).map { String(text[$0]) } }
            .sorted()
    }
}
