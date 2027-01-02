import Foundation
import Testing
import ZislaCore
@testable import Zisla

struct LiveActivityTests {
    @Test
    func resolvesAllSixAllowlistedZislaActionURLsAndRejectsInvalidOrDisabledTargets() throws {
        var settings = FeatureSettings.default
        settings.aiProgressEnabled = true
        settings.clipboardHistoryEnabled = false
        settings.systemMonitorEnabled = true

        // Home, dashboard, open, and plugins routes.
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://home")), settings: settings, enabledPlugins: []) == .module(.dashboard))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://dashboard")), settings: settings, enabledPlugins: []) == .module(.dashboard))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://open")), settings: settings, enabledPlugins: []) == .expand)
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://plugins")), settings: settings, enabledPlugins: []) == .settings(.plugins))

        // Settings route honors visible sections and falls back to nil for missing/hidden/unknown sections.
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://settings")), settings: settings, enabledPlugins: []) == .settings(nil))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://settings/plugins")), settings: settings, enabledPlugins: []) == .settings(.plugins))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://settings/lipReading")), settings: settings, enabledPlugins: []) == .settings(nil))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://settings/unknown")), settings: settings, enabledPlugins: []) == .settings(nil))

        // Module route resolves path or `id` query item and maps `.battery` to `.system`.
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module/aiMonitor")), settings: settings, enabledPlugins: []) == .module(.aiMonitor))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module/battery")), settings: settings, enabledPlugins: []) == .module(.system))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module?id=clipboard")), settings: settings, enabledPlugins: []) == nil)
        settings.clipboardHistoryEnabled = true
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module?id=clipboard")), settings: settings, enabledPlugins: []) == .module(.clipboard))
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module")), settings: settings, enabledPlugins: []) == nil)
        #expect(LiveActivityURLRoute.resolve(try #require(URL(string: "zisla://module/unknown")), settings: settings, enabledPlugins: []) == nil)

        // Rejected schemes, non-allowlisted hosts, ports, and traversal stay blocked.
        let rejected = [
            "https://example.com",
            "zisla://exec/whoami",
            "zisla://home:80/test",
            "zisla://settings/../secrets",
        ]
        for raw in rejected {
            #expect(LiveActivityURLRoute.resolve(try #require(URL(string: raw)), settings: settings, enabledPlugins: []) == nil, "Expected nil for \(raw)")
        }
    }

    @Test
    func officialPluginRegistrationVisibilityRoutingAndSearchFollowEnabledState() throws {
        let plugin = try #require(BuiltInOfficialPlugin.all.first { $0.id == BuiltInOfficialPlugin.liveActivityID })
        #expect(plugin.section == .liveActivity)
        #expect(plugin.category == .developer)
        #expect(plugin.hasSettingsPage)

        var settings = FeatureSettings.default
        settings.aiProgressEnabled = false

        #expect(!SettingsSection.liveActivity.isVisible(settings: settings, enabledPlugins: []))
        #expect(SettingsSection.liveActivity.isVisible(settings: settings, enabledPlugins: [.liveActivity]))
        // Enabling the developer Live Activity plugin must not surface the AI section.
        #expect(!SettingsSection.ai.isVisible(settings: settings, enabledPlugins: [.liveActivity]))

        let routeURL = try #require(URL(string: "zisla://settings/liveActivity"))
        #expect(LiveActivityURLRoute.resolve(routeURL, settings: settings, enabledPlugins: []) == .settings(nil))
        #expect(LiveActivityURLRoute.resolve(routeURL, settings: settings, enabledPlugins: [.liveActivity]) == .settings(.liveActivity))

        let locale = AppLanguage.simplifiedChinese.locale
        let disabledMatches = SettingsSearchIndex.results(
            for: "实时活动",
            settings: settings,
            locale: locale,
            enabledPlugins: []
        )
        #expect(disabledMatches.contains { $0.section == .plugins && $0.anchor == .row("实时活动") })
        #expect(SettingsSearchIndex.results(
            for: "本机 HTTP 接口",
            settings: settings,
            locale: locale,
            enabledPlugins: []
        ).isEmpty)

        let enabledMatches = SettingsSearchIndex.results(
            for: "实时活动",
            settings: settings,
            locale: locale,
            enabledPlugins: [.liveActivity]
        )
        #expect(enabledMatches.contains { $0.section == .liveActivity && $0.anchor == .row("实时活动") })
        #expect(SettingsSearchIndex.results(
            for: "本机 HTTP 接口",
            settings: settings,
            locale: locale,
            enabledPlugins: [.liveActivity]
        ).contains { $0.section == .liveActivity && $0.anchor == .row("本机 HTTP 接口") })
        #expect(SettingsSearchIndex.results(
            for: "发送测试",
            settings: settings,
            locale: locale,
            enabledPlugins: [.liveActivity]
        ).isEmpty)
    }

    @Test
    func tokenDisplayAndCLIExampleHelpersMatchDebugBundleAndMaskingRules() throws {
        let token = "0123456789abcdef0123456789abcdef"
        #expect(LiveActivitySettingsView.displayToken("", revealed: false).isEmpty)
        #expect(LiveActivitySettingsView.displayToken("", revealed: true).isEmpty)
        #expect(LiveActivitySettingsView.displayToken(token, revealed: true) == token)
        #expect(LiveActivitySettingsView.displayToken(token, revealed: false) == "••••••••••••cdef")
        #expect(LiveActivitySettingsView.displayToken("short", revealed: false) == "••••••••••••")

        let tempRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-live-cli-\(UUID().uuidString)", isDirectory: true)
        let debugBundle = tempRoot.appendingPathComponent("zisla-debug.app", isDirectory: true)
        let helpersDir = debugBundle.appendingPathComponent("Contents/Helpers", isDirectory: true)
        let helperURL = helpersDir.appendingPathComponent("zislactl", isDirectory: false)
        try FileManager.default.createDirectory(at: helpersDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempRoot) }

        #expect(LiveActivitySettingsView.resolvedCLIExecutable(bundleURL: debugBundle) == "zislactl")
        try Data("#!/bin/sh\n".utf8).write(to: helperURL)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: helperURL.path)
        let resolved = LiveActivitySettingsView.resolvedCLIExecutable(bundleURL: debugBundle)
        #expect(resolved == LiveActivitySettingsView.shellQuotedPath(helperURL.path))

        let debugSupportDir = URL(fileURLWithPath: "/tmp/Application Support/zisla-debug", isDirectory: true)
        let prodSupportDir = URL(fileURLWithPath: "/tmp/Application Support/zisla", isDirectory: true)
        let bundledExample = LiveActivitySettingsView.cliExample(directoryURL: debugSupportDir, executable: resolved)
        #expect(!bundledExample.hasPrefix("ZISLA_DEBUG=1 "))
        #expect(bundledExample.hasPrefix(resolved + " live-activity push "))

        let fallbackDebugExample = LiveActivitySettingsView.cliExample(directoryURL: debugSupportDir, executable: "zislactl")
        #expect(fallbackDebugExample.hasPrefix("ZISLA_DEBUG=1 zislactl live-activity push "))

        let prodExample = LiveActivitySettingsView.cliExample(directoryURL: prodSupportDir, executable: "zislactl")
        #expect(prodExample.hasPrefix("zislactl live-activity push "))
    }
}
