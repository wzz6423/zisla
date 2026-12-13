import Foundation
import SwiftUI
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct AIAccountBalanceRegionSettingsTests {
    @Test func unavailableCredentialsDisableSavedProvidersWithoutEnablingNewOnes() {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude, .zed, .coder],
                                       aiAccountBalanceDisplayedProviders: [.claude, .zed, .coder],
                                       aiAccountBalanceQoderRegions: [.global, .china])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        SettingsView.reconcileBalanceProviders(
            settings: binding,
            installedProviders: [.claude, .zed, .coder],
            credentials: [
                .init(id: "claude", providers: [.claude], status: .available),
                .init(id: "zed", providers: [.zed], status: .credentialsUnavailable),
                .init(id: "qoder-cn", providers: [.coder], status: .available, qoderRegion: .china),
                .init(id: "qoder-global", providers: [.coder], status: .additionalCredentialsRequired, qoderRegion: .global),
            ]
        )
        #expect(settings.aiAccountBalanceMonitoredProviders == [.claude, .coder])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.claude, .coder])
        #expect(settings.aiAccountBalanceQoderRegions == [.china])
        SettingsView.reconcileBalanceProviders(settings: binding, installedProviders: [], credentials: [])
        #expect(settings.aiAccountBalanceMonitoredProviders.isEmpty && settings.aiAccountBalanceDisplayedProviders.isEmpty)
    }

    @Test func unavailableQuotaSourcesCloseTheirOwnSwitchesWithoutCouplingIndependentDisplay() {
        var settings = FeatureSettings(
            aiAccountBalanceMonitoredProviders: [.gemini, .antigravity],
            aiAccountBalanceDisplayedProviders: [.gemini, .antigravity],
            aiAccountBalanceMonitoredAntigravityGroups: [.claudeGPT, .gemini],
            aiAccountBalanceDisplayedAntigravityGroups: [.claudeGPT, .gemini],
            aiAccountBalanceMonitoredGeminiSources: [.cli, .app],
            aiAccountBalanceDisplayedGeminiSources: [.cli, .app]
        )
        SettingsView.reconcileBalanceProviders(
            settings: Binding(get: { settings }, set: { settings = $0 }),
            installedProviders: [.gemini, .antigravity],
            credentials: [
                .init(id: "gemini-cli", providers: [.gemini], status: .available, quotaGroup: "cli"),
                .init(id: "gemini-app", providers: [.gemini], status: .additionalCredentialsRequired, quotaGroup: "app"),
                .init(id: "antigravity-gemini", providers: [.antigravity], status: .credentialsExpired, quotaGroup: "gemini"),
                .init(id: "antigravity-claude", providers: [.antigravity], status: .available, quotaGroup: "claudeGPT"),
            ]
        )
        #expect(settings.aiAccountBalanceMonitoredProviders == [.gemini, .antigravity])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.gemini, .antigravity])
        #expect(settings.aiAccountBalanceMonitoredGeminiSources == [.cli])
        #expect(settings.aiAccountBalanceDisplayedGeminiSources == [.cli])
        #expect(settings.aiAccountBalanceMonitoredAntigravityGroups == [.claudeGPT])
        #expect(settings.aiAccountBalanceDisplayedAntigravityGroups == [.claudeGPT])
    }

    @Test func transientRegionFailurePreservesSelectionsAndSkipsUnchangedWrites() {
        let settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.coder], aiAccountBalanceQoderRegions: [.china])
        SettingsView.reconcileBalanceProviders(
            settings: Binding(get: { settings }, set: { _ in Issue.record("No saved selection changed") }),
            installedProviders: [.coder],
            credentials: [
                .init(id: "global", providers: [.coder], status: .notSignedIn, qoderRegion: .global),
                .init(id: "china", providers: [.coder], status: .rateLimited, qoderRegion: .china),
            ]
        )
    }

    @Test func transientQuotaErrorsDoNotEraseSavedAccountSelections() {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.cursor], aiAccountBalanceDisplayedProviders: [.cursor])
        SettingsView.reconcileBalanceProviders(
            settings: Binding(get: { settings }, set: { settings = $0 }),
            installedProviders: [.cursor],
            credentials: [.init(id: "cursor", providers: [.cursor], status: .rateLimited)]
        )
        #expect(settings.aiAccountBalanceMonitoredProviders == [.cursor])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.cursor])
    }
    @Test(arguments: [false, true], [false, true])
    func unavailableProviderSwitchesStayOffAndCannotEnableSavedSelections(monitored: Bool, available: Bool) {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.zed], aiAccountBalanceDisplayedProviders: [.zed])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let toggle = SettingsView.balanceProviderBinding(.zed, monitored: monitored, settings: binding, isAvailable: available)
        #expect(toggle.wrappedValue == available)
        toggle.wrappedValue = false
        toggle.wrappedValue = true
        #expect(toggle.wrappedValue == available)
        #expect((monitored ? settings.aiAccountBalanceMonitoredProviders : settings.aiAccountBalanceDisplayedProviders).contains(.zed) == available)
        #expect((monitored ? settings.aiAccountBalanceDisplayedProviders : settings.aiAccountBalanceMonitoredProviders) == [.zed])
    }

    @Test func unavailableRegionsAndGeminiSourcesCannotEnableOrBorrowOtherCredentials() {
        var settings = FeatureSettings(aiAccountBalanceQoderRegions: [.global, .china])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let china = SettingsView.qoderRegionBinding(.china, settings: binding, isAvailable: false)
        let app = SettingsView.geminiSourceBinding(.app, monitored: true, settings: binding, isAvailable: false)
        let antigravity = SettingsView.antigravityGroupBinding(.gemini, monitored: true, settings: binding, isAvailable: false)
        #expect(!china.wrappedValue && !app.wrappedValue)
        #expect(!antigravity.wrappedValue)
        china.wrappedValue = false
        app.wrappedValue = false
        antigravity.wrappedValue = false
        china.wrappedValue = true
        app.wrappedValue = true
        antigravity.wrappedValue = true
        #expect(settings.aiAccountBalanceQoderRegions == [.global])
        #expect(settings.aiAccountBalanceMonitoredGeminiSources == [.cli])
        #expect(settings.aiAccountBalanceMonitoredAntigravityGroups == [.claudeGPT])
    }
    @Test func geminiSourceBindingsSeparateMonitoringFromDisplayWithoutChangingProviderSelection() {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.gemini, .claude],
                                       aiAccountBalanceDisplayedProviders: [.gemini],
                                       aiAccountBalanceMonitoredGeminiSources: [], aiAccountBalanceDisplayedGeminiSources: [.cli])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let cli = SettingsView.geminiSourceBinding(.cli, monitored: true, settings: binding)
        let app = SettingsView.geminiSourceBinding(.app, monitored: true, settings: binding)
        let displayed = SettingsView.geminiSourceBinding(.app, monitored: false, settings: binding)
        cli.wrappedValue = true
        app.wrappedValue = true
        cli.wrappedValue = false
        displayed.wrappedValue = true
        #expect(settings.aiAccountBalanceMonitoredGeminiSources == [.app])
        #expect(settings.aiAccountBalanceDisplayedGeminiSources == [.cli, .app])
        #expect(settings.aiAccountBalanceMonitoredProviders == [.gemini, .claude])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.gemini])
        app.wrappedValue = false
        #expect(settings.aiAccountBalanceMonitoredGeminiSources.isEmpty)
    }

    @Test func geminiSourceStatusAndCardsNeverBorrowTheOtherSourcesAllowance() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-gemini-status-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let monitor = AIStateMonitor(directoryURL: root, activityDetectors: [], accountBalanceDetector: GeminiStatusDetector(),
                                     accountBalanceNotificationCenter: NotificationCenter(), detectorRefreshInterval: 3_600)
        defer { monitor.stop() }
        let cli = AIAccountBalanceProviderStatus(monitor: monitor, provider: .gemini, language: .english, geminiSource: .cli)
        let app = AIAccountBalanceProviderStatus(monitor: monitor, provider: .gemini, language: .english, geminiSource: .app)
        #expect(cli.status == .notSignedIn && app.status == .additionalCredentialsRequired)
        monitor.configureAccountBalanceProviders([.gemini])
        monitor.start()
        try #require(await waitFor { monitor.accountBalances.count == 2 })
        #expect(cli.status == .credentialsExpired && app.status == .available)
        #expect(cli.title == "Gemini CLI" && app.title == "Gemini App")
        let section = AIAccountBalanceSection(balances: monitor.accountBalances, displayedProviders: [.gemini],
                                              monitoredProviders: [.gemini], language: .english, displayedGeminiSources: [.cli])
        #expect(section.displayedBalances.isEmpty)
        monitor.configureAccountBalanceProviders([.gemini], geminiSources: [.cli])
        #expect(app.status == .additionalCredentialsRequired)
        try #require(await waitFor { !monitor.isRefreshingAccountBalances })
    }

    @Test func antigravityGroupBindingsDoNotChangeProviderOrOtherGroupSelections() {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.antigravity, .claude],
                                       aiAccountBalanceDisplayedProviders: [.antigravity],
                                       aiAccountBalanceMonitoredAntigravityGroups: [], aiAccountBalanceDisplayedAntigravityGroups: [.gemini])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let gemini = SettingsView.antigravityGroupBinding(.gemini, monitored: true, settings: binding)
        let claude = SettingsView.antigravityGroupBinding(.claudeGPT, monitored: true, settings: binding)
        let shownClaude = SettingsView.antigravityGroupBinding(.claudeGPT, monitored: false, settings: binding)
        gemini.wrappedValue = true
        claude.wrappedValue = true
        gemini.wrappedValue = false
        shownClaude.wrappedValue = true
        #expect(settings.aiAccountBalanceMonitoredAntigravityGroups == [.claudeGPT])
        #expect(settings.aiAccountBalanceDisplayedAntigravityGroups == [.gemini, .claudeGPT])
        #expect(settings.aiAccountBalanceMonitoredProviders == [.antigravity, .claude])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.antigravity])
    }

    @Test(arguments: AppLanguage.allCases)
    func qoderRegionsFitOneRowWithAndWithoutStatus(language: AppLanguage) {
        let monitor = AIStateMonitor(activityDetectors: [], accountBalanceNotificationCenter: NotificationCenter())
        for regions: Set<AIAccountBalanceQoderRegion> in [[], [.global], [.china], [.global, .china]] {
            let settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.coder], aiAccountBalanceQoderRegions: regions)
            let row = SettingsView.qoderRegionRow(settings: .constant(settings), monitor: monitor, language: language)
                .font(.system(size: 11))
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            let host = NSHostingController(rootView: row)
            let size = host.sizeThatFits(in: CGSize(width: 520, height: 100))
            #expect(size.width <= 520, "Both region labels must fit in a narrow settings window")
            if regions.count < 2 {
                let wide = host.sizeThatFits(in: CGSize(width: 750, height: 100))
                #expect(size.width == wide.width, "Extra space must not push the two checkboxes apart")
            }
            #expect(size.height <= (regions.isEmpty ? 20 : 32), "Both checkboxes must share a row, including their status labels")
        }
    }

    @Test func qoderRegionBindingsAllowBothOrNeitherWithoutChangingProviderSelection() {
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.coder, .trae, .zed],
                                       aiAccountBalanceDisplayedProviders: [.trae, .zed], aiAccountBalanceQoderRegions: [])
        let binding = Binding(get: { settings }, set: { settings = $0 })
        let global = SettingsView.qoderRegionBinding(.global, settings: binding)
        let china = SettingsView.qoderRegionBinding(.china, settings: binding)
        #expect(!global.wrappedValue && !china.wrappedValue)
        global.wrappedValue = true
        #expect(global.wrappedValue && !china.wrappedValue)
        china.wrappedValue = true
        #expect(global.wrappedValue && china.wrappedValue)
        global.wrappedValue = false
        #expect(!global.wrappedValue && china.wrappedValue)
        china.wrappedValue = false
        #expect(!global.wrappedValue && !china.wrappedValue)
        #expect(settings.aiAccountBalanceQoderRegions.isEmpty)
        #expect(settings.aiAccountBalanceMonitoredProviders == [.coder, .trae, .zed])
        #expect(settings.aiAccountBalanceDisplayedProviders == [.trae, .zed])
    }

    @Test func antigravityStatusesAndCardsUseTheirOwnPoolSelection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-antigravity-status-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let monitor = AIStateMonitor(directoryURL: root, activityDetectors: [], accountBalanceDetector: AntigravityStatusDetector(),
                                     accountBalanceNotificationCenter: NotificationCenter(), detectorRefreshInterval: 3_600)
        defer { monitor.stop() }
        let gemini = AIAccountBalanceProviderStatus(monitor: monitor, provider: .antigravity, language: .english, antigravityGroup: .gemini)
        let claude = AIAccountBalanceProviderStatus(monitor: monitor, provider: .antigravity, language: .english, antigravityGroup: .claudeGPT)
        monitor.configureAccountBalanceProviders([.antigravity])
        monitor.start()
        try #require(await waitFor { monitor.accountBalances.count == 2 })
        #expect(gemini.status == .unavailable && claude.status == .available)
        #expect(gemini.title == "Gemini")
        #expect(claude.title == AppLocalization.string("Claude 与 GPT 模型", language: .english))
        let section = AIAccountBalanceSection(balances: monitor.accountBalances, displayedProviders: [.antigravity],
                                              monitoredProviders: [.antigravity], language: .english,
                                              displayedAntigravityGroups: [.gemini])
        #expect(section.displayedBalances.isEmpty, "An unavailable Gemini pool cannot show the available Claude/GPT balance")
        monitor.configureAccountBalanceProviders([.antigravity], antigravityGroups: [.gemini])
        #expect(claude.status == .notSignedIn, "A removed pool must not borrow the remaining pool's status")
        try #require(await waitFor { !monitor.isRefreshingAccountBalances })
    }

    @Test(arguments: AppLanguage.allCases)
    func qoderRegionStatusUsesTheMatchingRegionAndCannotBorrowTheOtherStatus(language: AppLanguage) async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-qoder-status-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let detector = RegionStatusDetector()
        let monitor = AIStateMonitor(directoryURL: root, activityDetectors: [], accountBalanceDetector: detector,
                                     accountBalanceNotificationCenter: NotificationCenter(), detectorRefreshInterval: 3_600)
        defer { monitor.stop() }
        let global = AIAccountBalanceProviderStatus(monitor: monitor, provider: .coder, language: language, qoderRegion: .global)
        let china = AIAccountBalanceProviderStatus(monitor: monitor, provider: .coder, language: language, qoderRegion: .china)
        #expect(global.status == .additionalCredentialsRequired && china.status == .additionalCredentialsRequired)
        #expect(global.title == AppLocalization.string("国际区", language: language))
        #expect(china.title == AppLocalization.string("中国区", language: language))
        monitor.configureAccountBalanceProviders([.coder], qoderRegions: [.global, .china])
        monitor.start()
        try #require(await waitFor { monitor.accountBalances.count == 2 })
        #expect(global.status == .credentialsExpired, "The global status must ignore the earlier China balance")
        #expect(china.status == .available)
        monitor.configureAccountBalanceProviders([.coder], qoderRegions: [.china])
        #expect(global.status == .additionalCredentialsRequired, "A removed region must not borrow the remaining region's available status")
        #expect(china.status == .available)
        try #require(await waitFor { !monitor.isRefreshingAccountBalances })
    }

    private func waitFor(_ condition: () -> Bool) async throws -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            if condition() { return true }
            try await Task.sleep(for: .milliseconds(10))
        }
        return condition()
    }
}

private struct AntigravityStatusDetector: AIAccountBalanceDetecting {
    func accountBalances(for providers: Set<AIProvider>, qoderRegions: Set<AIAccountBalanceQoderRegion>) async throws -> [AIAccountBalance] {
        AIAccountBalanceCatalog.antigravityBalances(.init(id: "antigravity", providers: [.antigravity], status: .available,
                                                          windows: [.init(id: "additional:claude-gpt:weekly", kind: .weekly,
                                                                          remainingPercent: 80, durationSeconds: 604_800, name: "Claude/GPT")])).reversed()
    }
}

private struct RegionStatusDetector: AIAccountBalanceDetecting {
    func accountBalances(for providers: Set<AIProvider>, qoderRegions: Set<AIAccountBalanceQoderRegion>) async throws -> [AIAccountBalance] {
        AIAccountBalanceQoderRegion.allCases.reversed().filter { qoderRegions.contains($0) }.map { region in
            var row = AIAccountBalanceCatalog.placeholder(for: [.coder], qoderRegion: region)
            row.status = region == .china ? .available : .credentialsExpired
            if region == .china { row.windows = [.init(id: "credits", kind: .all, remainingPercent: 70)] }
            return row
        }
    }
}

private struct GeminiStatusDetector: AIAccountBalanceDetecting {
    func accountBalances(for providers: Set<AIProvider>, qoderRegions: Set<AIAccountBalanceQoderRegion>) async throws -> [AIAccountBalance] {
        [.init(id: "gemini:app", providers: [.gemini], status: .available,
               windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 80)], quotaGroup: "app"),
         .init(id: "gemini:cli", providers: [.gemini], status: .credentialsExpired, quotaGroup: "cli")]
    }
}
