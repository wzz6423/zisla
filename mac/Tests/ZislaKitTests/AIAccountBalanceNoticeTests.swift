import AppKit
import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

@MainActor
struct AIAccountBalanceNoticeTests {
    @Test(arguments: [false, true], IslandDisplayMode.allCases)
    func cameraQuotaResolvesEachConnectedDisplayInsteadOfTheGlobalPlacement(pinned: Bool, mode: IslandDisplayMode) {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [
            ScreenSnapshot(displayID: 1, frame: .zero, visibleFrame: .zero, persistentID: "one"),
            ScreenSnapshot(displayID: 2, frame: .zero, visibleFrame: .zero, persistentID: "two"),
        ] }
        queue.enqueue(IslandNotice(id: "ai-active-multi", title: "AI"), expiresAfter: nil)
        let settings = FeatureSettings(collapsedIslandBubblesEnabled: true, aiAccountBalanceNoticeEnabled: false,
                                       aiAccountBalancePinnedInCustomIsland: pinned,
                                       aiAccountBalanceMonitoredProviders: [.codex], aiAccountBalanceDisplayedProviders: [.codex],
                                       islandLayoutStyle: .pill,
                                       islandDisplaySettings: [
                                           "one": IslandDisplaySettings(mode: mode),
                                           "two": IslandDisplaySettings(mode: .hidden),
                                       ], islandPlacement: IslandPlacement(mode: .custom))
        let first = balance(70, provider: .codex)
        var second = first
        second.id = "second-account"
        controller.update(balances: [first, second], settings: settings, language: .english,
                          at: Date(timeIntervalSince1970: 100))
        #expect(queue.left.contains { $0.id == AIAccountBalanceNoticeController.pinnedID } == (pinned && mode != .hidden))
        if pinned && mode != .hidden {
            let firstAccount = queue.left.first?.metadata?["quotaAccountID"]
            controller.updatePinned(at: Date(timeIntervalSince1970: 1_000))
            #expect(queue.left.first?.metadata?["quotaAccountID"] != firstAccount)
        }
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill], [false, true])
    func cameraBubbleQuotaRequiresPinningButNotActiveAI(style: IslandLayoutStyle, activeAI: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [] }
        let ai = IslandNotice(id: "ai-active-codex", title: "AI", side: .right)
        if activeAI { queue.enqueue(ai, expiresAfter: nil) }
        let reading = balance(70, provider: .codex)
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false,
                                       aiAccountBalanceMonitoredProviders: [.codex], aiAccountBalanceDisplayedProviders: [.codex],
                                       islandLayoutStyle: style)
        settings.collapsedIslandBubblesEnabled = true
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(!queue.left.contains { $0.id == AIAccountBalanceNoticeController.pinnedID },
                "AI activity must not implicitly enable persistent quota")
        settings.aiAccountBalancePinnedInCustomIsland = true
        controller.update(balances: [reading], settings: settings, language: .english)
        let pinned = try #require(queue.left.first)
        #expect(pinned.id == AIAccountBalanceNoticeController.pinnedID)
        #expect(pinned.metadata?["quotaAccountID"] == reading.id)
        #expect(queue.right == (activeAI ? [ai] : []))
        settings.aiAccountBalanceDisplayedProviders = []
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        settings.aiAccountBalanceDisplayedProviders = [.codex]
        settings.aiAccountBalanceMonitoredProviders = []
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        settings.aiAccountBalanceMonitoredProviders = [.codex]
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.first?.id == AIAccountBalanceNoticeController.pinnedID)
        queue.remove(id: ai.id)
        controller.updatePinned(at: Date())
        #expect(queue.left.first?.id == AIAccountBalanceNoticeController.pinnedID,
                "Enabled persistent quota must survive the end of AI activity")
        settings.aiAccountBalancePinnedInCustomIsland = false
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.isEmpty && queue.right.isEmpty)
    }

    @Test(arguments: ["bubbles", "progress", "notices", "pinning"])
    func cameraBubbleQuotaClearsWhenItsGateCloses(gate: String) {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [] }
        let ai = IslandNotice(id: "ai-active-codex", title: "AI", side: .right)
        queue.enqueue(ai, expiresAfter: nil)
        let reading = balance(70, provider: .codex)
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false,
                                       aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.codex], aiAccountBalanceDisplayedProviders: [.codex])
        settings.collapsedIslandBubblesEnabled = true
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.first?.id == AIAccountBalanceNoticeController.pinnedID)
        switch gate {
        case "bubbles": settings.collapsedIslandBubblesEnabled = false
        case "progress": settings.aiProgressEnabled = false
        case "notices": settings.sideNoticesEnabled = false
        default: settings.aiAccountBalancePinnedInCustomIsland = false
        }
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(queue.left.isEmpty && queue.right == [ai])
    }

    @Test func auxiliaryCameraQuotaRotatesOnlyWhileACapsuleIsAvailable() throws {
        let queue = SideNoticeQueue(capacityPerSide: 4), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [] }
        let ai = IslandNotice(id: "ai-active-codex", title: "AI", side: .right)
        queue.enqueue(ai, expiresAfter: nil)
        let rows = [balance(70), balance(80, provider: .codex)]
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false,
                                       aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .codex],
                                       aiAccountBalanceDisplayedProviders: [.claude, .codex])
        settings.collapsedIslandBubblesEnabled = true
        settings.compactStatusPriority = [.aiActivity] + CompactStatusPriority.defaultOrder.filter { $0 != .aiActivity }
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == "claude")
        controller.updatePinned(at: Date(timeIntervalSince1970: 105))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == "codex",
                "Visible auxiliary quota must rotate even while AI owns the main island")
        let first = IslandNotice(id: "alert-first", title: "First", createdAt: Date(timeIntervalSince1970: 200))
        let second = IslandNotice(id: "alert-second", title: "Second", createdAt: Date(timeIntervalSince1970: 201))
        queue.enqueue(first, expiresAfter: nil)
        queue.enqueue(second, expiresAfter: nil)
        controller.updatePinned(at: Date(timeIntervalSince1970: 106))
        controller.updatePinned(at: Date(timeIntervalSince1970: 120))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == "codex")
        queue.remove(id: first.id)
        queue.remove(id: second.id)
        controller.updatePinned(at: Date(timeIntervalSince1970: 121))
        controller.updatePinned(at: Date(timeIntervalSince1970: 125))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == "codex")
        controller.updatePinned(at: Date(timeIntervalSince1970: 126))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == "claude")
        #expect(queue.right == [ai])
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill], [(false, false), (false, true), (true, false), (true, true)])
    func lowQuotaExpiresWithoutLeavingImplicitPersistentQuota(style: IslandLayoutStyle, state: (Bool, Bool)) async throws {
        let (pinned, activeAI) = state
        let expiry = BalanceExpiryClock()
        let queue = SideNoticeQueue(capacityPerSide: 3, expirySleeper: { try await expiry.wait($0) })
        let controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [] }
        let ai = IslandNotice(id: "ai-active-codex", title: "AI", side: .right)
        if activeAI { queue.enqueue(ai, expiresAfter: nil) }
        let reading = balance(10, provider: .codex)
        let settings = FeatureSettings(collapsedIslandBubblesEnabled: true, aiAccountBalancePinnedInCustomIsland: pinned,
                                       aiAccountBalanceMonitoredProviders: [.codex], aiAccountBalanceDisplayedProviders: [.codex],
                                       islandLayoutStyle: style)
        controller.update(balances: [reading], settings: settings, language: .english)
        let lowNotice = try #require(queue.left.first { $0.id == reading.noticeID })
        let expectedReadingSeconds = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: lowNotice, text: "")
            .accountBalanceReadingSeconds(thickness: max(32, CGFloat(settings.islandPillHeight)), edge: settings.islandPlacement.edge)
        for _ in 0..<400 { if await expiry.duration != nil { break }; await Task.yield() }
        try #require(await expiry.duration != nil)
        #expect(await expiry.duration == .seconds(max(6, expectedReadingSeconds)),
                "Low-quota expiry must preserve the existing reading budget")
        await expiry.release()
        for _ in 0..<400 { if !queue.left.contains(where: { $0.id == reading.noticeID }) { break }; await Task.yield() }
        #expect(!queue.left.contains { $0.id == reading.noticeID }, "Low-quota alerts must expire")
        controller.update(balances: [reading], settings: settings, language: .english)
        #expect(!queue.left.contains { $0.id == reading.noticeID }, "Polling must not restart the expired low-quota episode")
        let quotaItems = CollapsedIslandBubbles(notices: queue.left + queue.right, settings: settings).items.map(\.id)
        #expect(quotaItems.contains(AIAccountBalanceNoticeController.pinnedID) == pinned)
        #expect(queue.right == (activeAI ? [ai] : []))
    }

    @Test func geminiSourceNoticesAreIndependentAndDisabledSourceClearsItsEpisode() {
        let queue = SideNoticeQueue()
        let controller = AIAccountBalanceNoticeController(queue: queue)
        let cli = AIAccountBalance(id: "gemini:cli", providers: [.gemini], status: .available,
                                   windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 10)], quotaGroup: "cli")
        let app = AIAccountBalance(id: "gemini:app", providers: [.gemini], status: .available,
                                   windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 0)], quotaGroup: "app")
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.gemini], aiAccountBalanceDisplayedProviders: [])
        controller.update(balances: [cli, app], settings: settings, language: .english)
        #expect(Set((queue.left + queue.right).map(\.id)) == [cli.noticeID, app.noticeID])
        settings.aiAccountBalanceMonitoredGeminiSources = [.app]
        controller.update(balances: [cli, app], settings: settings, language: .english)
        #expect((queue.left + queue.right).map(\.id) == [app.noticeID])
        #expect((queue.left + queue.right).first?.title.contains("Gemini App") == true)
    }

    @Test func openCodeGoAndOpenCodeGeminiMaintainIndependentLowBalanceNotices() {
        let queue = SideNoticeQueue()
        let controller = AIAccountBalanceNoticeController(queue: queue)
        let go = AIAccountBalance(id: "opencode:go", providers: [.opencode], status: .available,
                                  windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 10)])
        let ultra = AIAccountBalance(id: "opencode:gemini:u1", providers: [.opencode], status: .available,
                                     windows: [.init(id: "monthly", kind: .monthly, remainingPercent: 0)],
                                     quotaGroup: AIAccountBalanceCatalog.googleAIUltraQuotaGroup)
        let settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.opencode], aiAccountBalanceDisplayedProviders: [])
        controller.update(balances: [go, ultra], settings: settings, language: .english)
        #expect(Set((queue.left + queue.right).map(\.id)) == [go.noticeID, ultra.noticeID])
        #expect((queue.left + queue.right).first { $0.id == ultra.noticeID }?.title == "OpenCode · Gemini")
    }

    @Test func antigravityPoolAlertsDoNotBorrowSeverityAndDisplayDoesNotDisableMonitoring() throws {
        let queue = SideNoticeQueue(capacityPerSide: 4), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let sample = AIAccountBalance(id: "antigravity:account", providers: [.antigravity], status: .available, windows: [
            .init(id: "additional:gemini:weekly", kind: .weekly, remainingPercent: 10, durationSeconds: 604_800, name: "Gemini"),
            .init(id: "additional:claude-gpt:weekly", kind: .weekly, remainingPercent: 0, durationSeconds: 604_800, name: "Claude/GPT"),
        ])
        var rows = AIAccountBalanceCatalog.antigravityBalances(sample)
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.antigravity], aiAccountBalanceDisplayedProviders: [.antigravity],
                                       aiAccountBalanceDisplayedAntigravityGroups: [.gemini])
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(Set(queue.left.map(\.id)) == Set(rows.map(\.noticeID)))
        #expect(queue.left.first { $0.id == rows[0].noticeID }?.metadata?["quotaRemainingFraction"] == "0.1")
        #expect(queue.left.first { $0.id == rows[1].noticeID }?.metadata?["quotaRemainingFraction"] == "0.0")
        rows[0].windows = [.init(id: "weekly", kind: .weekly, remainingPercent: 70, durationSeconds: 604_800)]
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(queue.left.map(\.id) == [rows[1].noticeID], "Gemini recovery must not clear the Claude/GPT exhaustion episode")
        settings.aiAccountBalanceMonitoredAntigravityGroups = [.gemini]
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(queue.left.isEmpty, "Disabling monitoring for Claude/GPT must remove only that pool's notice")
    }

    @Test
    func persistentQuotaUsesAConnectedCustomIslandAndDisappearsWhenItIsHidden() throws {
        let queue = SideNoticeQueue()
        let controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        controller.screenSnapshotProvider = { [
            ScreenSnapshot(displayID: 1, frame: .zero, visibleFrame: .zero, persistentID: "built-in"),
            ScreenSnapshot(displayID: 2, frame: .zero, visibleFrame: .zero, persistentID: "external"),
        ] }
        var settings = FeatureSettings(aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.codex], aiAccountBalanceDisplayedProviders: [.codex],
                                       islandDisplaySettings: ["external": IslandDisplaySettings(mode: .pill, placement: IslandPlacement(mode: .custom))])
        let balance = AIAccountBalance(id: "synthetic", providers: [.codex], status: .available,
                                       windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 70)])
        var second = balance
        second.id = "second"
        controller.update(balances: [balance, second], settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        #expect(queue.left.contains { $0.id == AIAccountBalanceNoticeController.pinnedID })
        let firstID = queue.left.first?.metadata?["quotaAccountID"]
        controller.updatePinned(at: Date(timeIntervalSince1970: 1_000))
        #expect(queue.left.first?.metadata?["quotaAccountID"] != firstID)
        settings.islandDisplaySettings["external"]?.mode = .hidden
        controller.update(balances: [balance], settings: settings, language: .english)
        #expect(!queue.left.contains { $0.id == AIAccountBalanceNoticeController.pinnedID })
    }

    @Test func defaultProviderSelectionCannotCreateLowOrPinnedBalanceNotices() {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalancePinnedInCustomIsland: true, islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [balance(0)], settings: settings, language: .english)
        #expect(queue.left.isEmpty && queue.right.isEmpty,
                "New settings must leave real provider monitoring and display explicitly unselected")
    }

    @Test(arguments: AppLanguage.allCases)
    func qoderRegionAlertsStayIndependentAndRecoveryDoesNotRearmTheOtherRegion(language: AppLanguage) throws {
        let queue = SideNoticeQueue(capacityPerSide: 4), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.coder], aiAccountBalanceDisplayedProviders: [.coder],
                                       aiAccountBalanceQoderRegions: [.global, .china])
        var global = AIAccountBalanceCatalog.placeholder(for: [.coder], qoderRegion: .global)
        global.status = .available
        global.windows = [.init(id: "credits", kind: .all, remainingPercent: 10)]
        var china = AIAccountBalanceCatalog.placeholder(for: [.coder], qoderRegion: .china)
        china.status = .available
        china.windows = [.init(id: "credits", kind: .all, remainingPercent: 0)]
        controller.update(balances: [global, china], settings: settings, language: language)
        #expect(Set(queue.left.map(\.id)) == [global.noticeID, china.noticeID])
        #expect(queue.left.first { $0.id == global.noticeID }?.title == global.providerTitle(language: language))
        #expect(queue.left.first { $0.id == china.noticeID }?.title == china.providerTitle(language: language))
        queue.removeAll()
        global.windows = [.init(id: "credits", kind: .all, remainingPercent: 70)]
        controller.update(balances: [global, china], settings: settings, language: language)
        global.windows = [.init(id: "credits", kind: .all, remainingPercent: 10)]
        controller.update(balances: [global, china], settings: settings, language: language)
        #expect(queue.left.map(\.id) == [global.noticeID],
                "Recovering one region must not reissue the dismissed low-quota episode for the other region")
    }

    @Test func pinnedQoderRegionsRotateWithDistinctAccountMetadataAndTitles() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.coder], aiAccountBalanceDisplayedProviders: [.coder],
                                       aiAccountBalanceQoderRegions: [.global, .china], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        let rows = AIAccountBalanceQoderRegion.allCases.map { region in
            var row = AIAccountBalanceCatalog.placeholder(for: [.coder], qoderRegion: region)
            row.status = .available
            row.windows = [.init(id: "credits", kind: .all, remainingPercent: 70)]
            return row
        }
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        let first = try #require(queue.left.first)
        controller.updatePinned(at: Date(timeIntervalSince1970: 1_000))
        let second = try #require(queue.left.first)
        #expect(Set([first.metadata?["quotaAccountID"], second.metadata?["quotaAccountID"]]) == Set(rows.map { Optional($0.id) }))
        #expect(Set([first.title, second.title]) == ["Qoder · Global", "Qoder · China"])
        #expect(queue.left.count == 1, "Region rotation must reuse the one persistent balance slot")
    }

    @Test(arguments: [[AIProvider.codex, .gpt], [.gpt, .codex]], [false, true])
    func sharedAccountNoticesUseOneNameMatchingTheirIcon(providers: [AIProvider], pinned: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "shared", providers: providers, status: .available,
                                       windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 10)])
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: !pinned, aiAccountBalancePinnedInCustomIsland: pinned,
                                       aiAccountBalanceMonitoredProviders: Set(providers), aiAccountBalanceDisplayedProviders: Set(providers),
                                       islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [reading], settings: settings, language: .english)
        let notice = try #require(queue.left.first)
        #expect(notice.title == (providers.first == .gpt ? "ChatGPT" : "Codex"))
        #expect(notice.metadata?["quotaProviderID"] == providers.first?.rawValue)
        #expect(queue.left.count == 1)
    }

    @Test(arguments: MediaCompactStyle.allCases)
    func chatGPTNoticeUsesTheChatGPTMarkAndPerWindowRemainingColors(style: MediaCompactStyle) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "shared", providers: [.codex, .gpt], status: .available,
                                       windows: [.init(id: "5h", kind: .fiveHours, remainingPercent: 10, durationSeconds: 18_000),
                                                 .init(id: "weekly", kind: .weekly, remainingPercent: 51, durationSeconds: 604_800)])
        controller.update(balances: [reading], settings: FeatureSettings(aiAccountBalanceCompactStyle: style,
                                                                         aiAccountBalanceMonitoredProviders: [.gpt], aiAccountBalanceDisplayedProviders: [.gpt]), language: .english)
        let notice = try #require(queue.left.first)
        #expect(notice.title == "ChatGPT" && notice.metadata?["quotaProviderID"] == "gpt")
        #expect(notice.metadata?["quotaLine0"] == "5h 10%" && notice.metadata?["quotaLine1"] == "7d 51%")
        #expect(notice.metadata?["quotaLineSeverity0"] == "2" && notice.metadata?["quotaLineSeverity1"] == "0")
        #expect(notice.metadata?["quotaRemainingFraction"] == "0.1")
    }

    @Test(arguments: AppLanguage.allCases, [false, true])
    func compactCanonicalRowsKeepTheirAbbreviationsAndIndependentColors(language: AppLanguage, weeklyOnly: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let weekly = AIAccountQuotaWindow(id: "weekly", kind: .weekly, remainingPercent: 59, durationSeconds: 604_800)
        let short = AIAccountQuotaWindow(id: "5h", kind: .fiveHours, remainingPercent: 10, durationSeconds: 18_000)
        let reading = AIAccountBalance(id: "shared", providers: [.gpt], status: .available,
                                       windows: weeklyOnly ? [weekly] : [short, weekly])
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.gpt], aiAccountBalanceDisplayedProviders: [.gpt], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [reading], settings: settings, language: language)
        let notice = try #require(queue.left.first)
        let expected = weeklyOnly ? ["7d " + weekly.value(language: language)]
            : ["5h " + short.value(language: language), "7d " + weekly.value(language: language)]
        let presentation = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: notice, text: "")
        #expect(presentation.accountBalanceLines == expected,
                "Default compact quota must keep the real 5h and 7d rows in \(language.rawValue)")
        #expect(notice.metadata?["quotaLineSeverity0"] == (weeklyOnly ? "0" : "2"))
        #expect(notice.metadata?["quotaLineSeverity1"] == (weeklyOnly ? nil : "0"))
        #expect(notice.metadata?["quota5hSeverity"] == (weeklyOnly ? nil : "2"))
        #expect(notice.metadata?["quotaLine2"] == nil)
    }

    @Test(arguments: [false, true])
    func horizontalQuotaMeasurementAndReadingBudgetUseTheRenderedDigitFont(twoLines: Bool) {
        let line = String(repeating: "Review 111% · ", count: 8) + "7d 59%"
        let notice = IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Codex", style: .status,
                                  metadata: twoLines ? ["quotaLine0": "5h 10%", "quotaLine1": line] : ["quotaLine0": line])
        let presentation = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: notice, text: "")
        let font = NSFont.monospacedDigitSystemFont(ofSize: twoLines ? 9 : 11, weight: twoLines ? .medium : .semibold)
        let width = ceil((line as NSString).size(withAttributes: [.font: font]).width)
        #expect(presentation.length(thickness: 34, edge: .top) == CGFloat(224))
        #expect(presentation.accountBalanceReadingSeconds(thickness: 34, edge: .top) == Double(width) / 32 + 2.4,
                "Quota expiry and rotation must give the rendered monospaced digits enough time to reach their tail")
        let shortLines = twoLines ? ["5h 10%", "7d 11%"] : ["7d 11%"]
        let shortNotice = IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Codex", style: .status,
                                       metadata: Dictionary(uniqueKeysWithValues: shortLines.enumerated().map { ("quotaLine\($0.offset)", $0.element) }))
        let shortPresentation = CompactPillStatusPresentation(priority: .aiAccountBalance, notice: shortNotice, text: "")
        let shortWidth = shortLines.map { ceil(($0 as NSString).size(withAttributes: [.font: font]).width) }.max() ?? 0
        #expect(shortPresentation.length(thickness: 34, edge: .top) == 56 + shortWidth,
                "Natural quota length must reserve the actual monospaced label width")
        #expect(shortPresentation.accountBalanceSideWidth(thickness: 34) == max(26, shortWidth) + 12,
                "Camera wings must reserve the same measured label and their compact insets")
    }

    @Test(arguments: [false, true])
    func additionalAndNamedWindowsNeverReplaceCanonicalRingMetadata(hasCanonical: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var windows = [AIAccountQuotaWindow(id: "additional:spark:primary_window", kind: .fiveHours,
                                            remainingPercent: 20, durationSeconds: 18_000, name: "Codex Spark"),
                       .init(id: "additional:spark:secondary_window", kind: .weekly, remainingPercent: 70,
                             durationSeconds: 604_800, name: "Codex Spark"),
                       .init(id: "named-weekly", kind: .weekly, remainingPercent: 30, durationSeconds: 604_800, name: "Sonnet"),
                       .init(id: "localized-weekly", kind: .weekly, remainingPercent: 40, nameKey: "模型额度")]
        if hasCanonical {
            windows += [.init(id: "primary_window", kind: .fiveHours, remainingPercent: 10, durationSeconds: 18_000),
                        .init(id: "secondary_window", kind: .weekly, remainingPercent: 51, durationSeconds: 604_800)]
        }
        controller.update(balances: [.init(id: "shared", providers: [.codex], status: .available, windows: windows)],
                          settings: FeatureSettings(aiAccountBalanceCompactStyle: .detailed,
                                                    aiAccountBalanceMonitoredProviders: [.codex]), language: .simplifiedChinese)
        let notice = try #require(queue.left.first)
        #expect(notice.metadata?["quota5hSeverity"] == (hasCanonical ? "2" : nil))
        #expect(notice.metadata?["quota5hFraction"] == (hasCanonical ? "0.1" : nil))
        #expect(notice.metadata?["quota7dSeverity"] == (hasCanonical ? "0" : nil))
        #expect(notice.metadata?["quota7dFraction"] == (hasCanonical ? "0.51" : nil))
        let all = "全部 Codex Spark · 5h 20% · Codex Spark · 每周额度 70% · Sonnet · 每周额度 30% · 模型额度 40%"
        #expect(notice.metadata?["quotaLine0"] == (hasCanonical ? "5h 10%" : all))
        #expect(notice.metadata?["quotaLine1"] == (hasCanonical ? "7d 51% · " + all : nil))
    }

    @Test func sparseRealWindowsKeepMissingRingsAbsentAndSummaryColorsIndependent() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let fiveHours = AIAccountBalance(id: "5h-only", providers: [.gpt], status: .available,
                                         windows: [.init(id: "primary_window", kind: .fiveHours, remainingPercent: 10, durationSeconds: 18_000)])
        let settings = FeatureSettings(aiAccountBalanceCompactStyle: .detailed, aiAccountBalanceMonitoredProviders: [.gpt])
        controller.update(balances: [fiveHours], settings: settings, language: .simplifiedChinese)
        let short = try #require(queue.left.first)
        #expect(short.metadata?["quotaLine0"] == "5h 10%" && short.metadata?["quotaLine1"] == nil)
        #expect(short.metadata?["quota5hFraction"] == "0.1" && short.metadata?["quota5hSeverity"] == "2")
        #expect(short.metadata?["quota7dFraction"] == nil && short.metadata?["quota7dSeverity"] == nil)

        let weekly = AIAccountBalance(id: "weekly-credits", providers: [.gpt], status: .available,
                                      windows: [.init(id: "secondary_window", kind: .weekly, remainingPercent: 51, durationSeconds: 604_800),
                                                .init(id: "credits", kind: .credits, remaining: 0, unit: .credits)])
        controller.update(balances: [weekly], settings: settings, language: .simplifiedChinese)
        let week = try #require(queue.left.first)
        #expect(week.metadata?["quotaLine0"] == "7d 51%" && week.metadata?["quotaLine1"] == "全部 积分余额 0 积分")
        #expect(week.metadata?["quotaLineSeverity0"] == "0" && week.metadata?["quotaLineSeverity1"] == "3")
        #expect(week.metadata?["quota7dFraction"] == "0.51" && week.metadata?["quota7dSeverity"] == "0")
        #expect(week.metadata?["quota5hFraction"] == nil && week.metadata?["quota5hSeverity"] == nil)
    }

    @Test func longPinnedReadingBeginsAfterTheSelectedReminderDisappears() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let windowNames = ["Weekly", "Opus", "Sonnet", "OAuth", "Routines", "Extra"]
        let claude = AIAccountBalance(id: "claude", providers: [.claude], status: .available,
                                      windows: [.init(id: "5h", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000)]
                                          + windowNames.enumerated().map { .init(id: "window\($0.offset)", kind: .model,
                                                                                 remainingPercent: 70, name: $0.element) })
        let codex = AIAccountBalance(id: "codex", providers: [.codex], status: .available,
                                     windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 10)]
                                         + (0..<3).map { .init(id: "additional:\($0)", kind: .model, remainingPercent: 70, name: "Codex additional \($0)") })
        var settings = FeatureSettings(aiAccountBalanceCompactStyle: .detailed, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .codex], aiAccountBalanceDisplayedProviders: [.claude, .codex],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        controller.update(balances: [claude, codex], settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        let pinned = try #require(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID })
        let reading = max(5, CompactPillStatusPresentation(priority: .aiAccountBalance, notice: pinned, text: "")
            .accountBalanceReadingSeconds(thickness: 34, edge: .left))
        #expect(reading > 10)
        controller.updatePinned(at: Date(timeIntervalSince1970: 100 + reading * 2))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "claude")
        queue.removeAll(withIDPrefix: "ai-balance-low-")
        let exposed = 100 + reading * 2 + 1
        controller.updatePinned(at: Date(timeIntervalSince1970: exposed))
        controller.updatePinned(at: Date(timeIntervalSince1970: exposed + reading - 0.1))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "claude",
                "The long account must retain its entire reading budget after it becomes selected")
        controller.updatePinned(at: Date(timeIntervalSince1970: exposed + reading + 0.1))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "codex")
    }

    @Test func lowReminderCoverageCannotConsumeThePinnedAccountReading() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalanceCompactStyle: .detailed, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .codex], aiAccountBalanceDisplayedProviders: [.claude, .codex],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        let rows = [balance(70), balance(10, provider: .codex)]
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        #expect(SideNoticeLayoutEngine.selectedCompactStatusPriority(for: queue.left, settings: settings) == .transient)
        controller.updatePinned(at: Date(timeIntervalSince1970: 120))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.title == "Claude",
                "An invisible pinned account must not rotate while its low reminder is selected")
        queue.removeAll(withIDPrefix: "ai-balance-low-")
        controller.updatePinned(at: Date(timeIntervalSince1970: 121))
        controller.updatePinned(at: Date(timeIntervalSince1970: 125))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.title == "Claude",
                "The newly exposed account receives its complete five-second reading")
        controller.updatePinned(at: Date(timeIntervalSince1970: 126))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.title == "Codex")
    }

    /// Mandatory voice and recording surfaces must not consume an account's pinned reading budget.
    @Test(arguments: ["voice-processing-fixture", "screen-recording-operation-fixture"])
    func operationCoverageCannotConsumeThePinnedAccountReading(operationID: String) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .codex], aiAccountBalanceDisplayedProviders: [.claude, .codex],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        controller.update(balances: [balance(70), balance(70, provider: .codex)], settings: settings,
                          language: .english, at: Date(timeIntervalSince1970: 100))
        queue.enqueue(IslandNotice(id: operationID, title: "Fixture", side: .left,
                                   createdAt: Date(timeIntervalSince1970: 101)), expiresAfter: nil)
        controller.updatePinned(at: Date(timeIntervalSince1970: 120))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "claude")
        queue.remove(id: operationID)
        controller.updatePinned(at: Date(timeIntervalSince1970: 121))
        controller.updatePinned(at: Date(timeIntervalSince1970: 125))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "claude")
        controller.updatePinned(at: Date(timeIntervalSince1970: 126))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.metadata?["quotaAccountID"] == "codex")
    }

    @Test func equalSummariesKeepAStableAccountIdentityAcrossPollsAndChangeItOnRotation() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let windows = [AIAccountQuotaWindow(id: "5h", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000),
                       .init(id: "weekly", kind: .weekly, remainingPercent: 70)]
        let rows = [AIProvider.claude, .codex].map { AIAccountBalance(id: $0.rawValue, providers: [$0], status: .available, windows: windows) }
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalanceCompactStyle: .detailed,
                                       aiAccountBalancePinnedInCustomIsland: true, aiAccountBalanceMonitoredProviders: [.claude, .codex],
                                       aiAccountBalanceDisplayedProviders: [.claude, .codex], islandLayoutStyle: .pill)
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSince1970: 100))
        let first = try #require(queue.left.first)
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSince1970: 101))
        #expect(queue.left.first?.metadata?["quotaAccountID"] == first.metadata?["quotaAccountID"])
        controller.updatePinned(at: Date(timeIntervalSince1970: 120))
        let second = try #require(queue.left.first)
        #expect(first.metadata?["quotaLine0"] == second.metadata?["quotaLine0"]
            && first.metadata?["quotaLine1"] == second.metadata?["quotaLine1"])
        #expect(first.metadata?["quotaAccountID"] == "claude" && second.metadata?["quotaAccountID"] == "codex")
    }

    @Test func repeatedPollAndUnrelatedAccountChangesCannotRestartOrSkipThePinnedReading() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .gemini], aiAccountBalanceDisplayedProviders: [.claude, .gemini],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        let claude = balance(70), gemini = balance(80, provider: .gemini)
        controller.update(balances: [claude, gemini], settings: settings, language: .english,
                          at: Date(timeIntervalSince1970: 100))
        controller.update(balances: [claude, gemini], settings: settings, language: .english,
                          at: Date(timeIntervalSince1970: 104))
        #expect(queue.left.first?.title == "Claude")
        controller.update(balances: [claude, balance(10, provider: .gemini)], settings: settings, language: .english,
                          at: Date(timeIntervalSince1970: 105))
        #expect(queue.left.first?.title == "Gemini", "The same reading must finish five seconds after its first appearance")
        controller.update(balances: [claude, balance(20, provider: .gemini)], settings: settings, language: .english,
                          at: Date(timeIntervalSince1970: 109))
        controller.updatePinned(at: Date(timeIntervalSince1970: 110))
        #expect(queue.left.first?.title == "Gemini", "A changed quota must get a complete new reading before rotation")
    }

    @Test(arguments: [AIProvider.codex, .gpt], [false, true])
    func selectedAliasKeepsItsOwnIdentityInAlertsAndPinnedQuota(provider: AIProvider, pinned: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "shared", providers: [.codex, .gpt], status: .available,
                                       windows: [.init(id: "weekly", kind: .weekly, remainingPercent: 10)])
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: !pinned,
                                       aiAccountBalancePinnedInCustomIsland: pinned, aiAccountBalanceMonitoredProviders: [provider],
                                       aiAccountBalanceDisplayedProviders: [provider], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [reading], settings: settings, language: .simplifiedChinese)
        let notice = try #require(queue.left.first)
        #expect(queue.left.count == 1)
        #expect(notice.title == (provider == .gpt ? "ChatGPT" : "Codex"))
        #expect(notice.metadata?["quotaProviderID"] == provider.rawValue)
        #expect(notice.metadata?["quotaLine0"] == "7d 10%")
        #expect(notice.metadata?["quotaLine2"] == nil)
    }

    @Test(arguments: [false, true])
    func debugBalancesOverrideRealProviderSelectionsForAlertsAndPinnedQuota(pinned: Bool) throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "debug:gpt", providers: [.gpt], status: .available,
                                       windows: [.init(id: "quota", kind: .all, remainingPercent: 0)], isDebug: true)
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: !pinned,
                                       aiAccountBalancePinnedInCustomIsland: pinned, aiAccountBalanceMonitoredProviders: [],
                                       aiAccountBalanceDisplayedProviders: [], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [reading], settings: settings, language: .english)
        let notice = try #require(queue.left.first)
        #expect(queue.left.count == 1)
        #expect(notice.title == "ChatGPT" && notice.metadata?["quotaProviderID"] == "gpt")
        #expect(notice.metadata?["quotaAccountID"] == "debug:gpt")
        #expect(notice.metadata?["quotaRemainingFraction"] == "0.0")
        #expect(notice.metadata?["quotaSeverity"] == "3")
        var live = reading
        live.isDebug = false
        controller.update(balances: [live], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        var invalid = reading
        invalid.status = .unavailable
        controller.update(balances: [invalid], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
    }

    @Test func longSummaryGetsAFullReadingBeforeExpiryAndPinnedRotation() async throws {
        let expiry = BalanceExpiryClock()
        let queue = SideNoticeQueue(capacityPerSide: 3, expirySleeper: { try await expiry.wait($0) })
        let controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "claude", providers: [.claude], status: .available,
                                       windows: [.init(id: "5h", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000)]
                                           + (0..<7).map { .init(id: "model\($0)", kind: .model, remainingPercent: 70, name: "claude-opus-long-model-\($0)") }
                                           + [.init(id: "extra", kind: .budget, remaining: 0, unit: .usd)])
        var settings = FeatureSettings(aiAccountBalanceCompactStyle: .detailed, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .gemini], aiAccountBalanceDisplayedProviders: [.claude, .gemini],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement = IslandPlacement(mode: .custom, edge: .left)
        controller.update(balances: [reading, balance(70, provider: .gemini)], settings: settings,
                          language: .english, at: Date(timeIntervalSinceReferenceDate: 119))
        for _ in 0..<400 { if await expiry.duration != nil { break }; await Task.yield() }
        #expect(await expiry.duration ?? .zero > .seconds(20), "The long real summary cannot expire on the default six-second timer")
        queue.removeAll(withIDPrefix: "ai-balance-low-")
        controller.updatePinned(at: Date(timeIntervalSinceReferenceDate: 124))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.title == "Claude")
        controller.updatePinned(at: Date(timeIntervalSinceReferenceDate: 10_000))
        #expect(queue.left.first { $0.id == AIAccountBalanceNoticeController.pinnedID }?.title == "Gemini")
        await expiry.release()
    }

    @Test(arguments: [IslandLayoutStyle.notch, .pill], [CGFloat(0), 80, 180])
    func actualBalanceFramesFitTheRingAndQuotaForEveryCameraGap(style: IslandLayoutStyle, gap: CGFloat) throws {
        var settings = FeatureSettings(islandLayoutStyle: style)
        settings.compactStatusPriority = [.transient]
        let notice = IslandNotice(id: "ai-balance-low-layout", title: "Claude", style: .status,
                                  metadata: ["quotaSeverity": "2", "quotaRemainingFraction": "0.1", "quotaLine0": "5h 10%", "quotaLine1": "7d 59%"])
        let screenFrame = CGRect(x: -1440, y: 0, width: 1440, height: 900)
        let screen = ScreenSnapshot(displayID: 1, frame: screenFrame, visibleFrame: screenFrame,
                                    safeAreaInsets: ScreenInsets(top: gap > 0 ? 34 : 0),
                                    auxiliaryTopLeftArea: gap > 0 ? CGRect(x: -1440, y: 866, width: 720 - gap / 2, height: 34) : nil,
                                    auxiliaryTopRightArea: gap > 0 ? CGRect(x: -720 + gap / 2, y: 866, width: 720 - gap / 2, height: 34) : nil,
                                    menuBarHeightFallback: 24)
        let engine = SideNoticeLayoutEngine()
        let actual = try #require(engine.compactBarFrame(for: screen, notices: [notice], settings: settings))
        var configuration = settings.islandScreenConfiguration
        let sizing = try #require(engine.compactBarSizing(for: [notice], settings: settings))
        configuration.expandsForDetailedStatus = sizing.expandsForDetailedStatus
        configuration.compactStatusLength = sizing.customPillLength
        configuration.compactStatusSideWidth = sizing.compactStatusSideWidth
        let layout = ScreenLayoutEngine(configuration: configuration).layout(for: screen)
        let throughLayout = try #require(engine.compactBarFrame(for: layout, notices: [notice], settings: settings))
        #expect(actual == throughLayout, "Both real layout entry points must reserve the same balance bounds")
        if style == .pill || gap > 0 {
            let center = style == .pill ? max(120, gap) : gap
            #expect((76...108).contains(actual.width - center),
                    "Short canonical quota must fit both camera wings without the old 24pt inset per wing; observed \(actual.width - center)pt")
            #expect(actual.midX == screen.frame.midX, "Tightening camera wings must keep the physical camera centered")
        } else {
            #expect(actual.width < 150, "A short reading on a simulated notch must use its ring and text's natural width")
        }
        #expect(actual.width <= screen.frame.width && actual.minX >= screen.frame.minX && actual.maxX <= screen.frame.maxX)
    }

    @Test func ringMetadataUsesTheLimitingWindowInBothSummaryStyles() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let reading = AIAccountBalance(id: "fixture", providers: [.claude], status: .available,
                                       windows: [.init(id: "5h", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000),
                                                 .init(id: "weekly", kind: .weekly, remainingPercent: 10)])
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude], aiAccountBalanceDisplayedProviders: [.claude], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        for style in MediaCompactStyle.allCases {
            settings.aiAccountBalanceCompactStyle = style
            controller.update(balances: [reading], settings: settings, language: .simplifiedChinese)
            let notice = try #require(queue.left.first)
            #expect(notice.metadata?["quotaProviderID"] == "claude")
            #expect(notice.metadata?["quotaRemainingFraction"] == "0.1")
            #expect(notice.metadata?["quotaLine0"] == "5h 70%")
            #expect(notice.metadata?["quotaLine1"] == "7d 10%")
            #expect(notice.metadata?["quotaLineSeverity0"] == "0" && notice.metadata?["quotaLineSeverity1"] == "2")
        }
    }

    @Test func unsupportedAvailableFixtureCannotCreateCardsPinOrLowAlert() {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.qwen], aiAccountBalanceDisplayedProviders: [.qwen], islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller.update(balances: [balance(0, provider: .qwen)], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
    }

    /// Every compact consumer must classify urgent events alike while leaving persistent quota in its own priority.
    @Test func transientClassificationRecognizesAlertsWithoutIncludingPersistentBalance() {
        for notice in [IslandNotice(id: "focus-transition-fixture", title: "Focus"),
                       IslandNotice(id: "headphone-fixture", title: "Audio", style: .headphone),
                       IslandNotice(id: "battery-low", title: "Battery"),
                       IslandNotice(id: "ai-balance-low-fixture", title: "Quota")] {
            let presentation = SideNoticeLayoutEngine.transientCompactPresentation(for: [notice])
            #expect(presentation?.notice == notice)
            #expect(presentation?.dismissalIDs.isEmpty == true)
        }
        for notice in [IslandNotice(id: AIAccountBalanceNoticeController.pinnedID, title: "Quota"),
                       IslandNotice(id: "media-active-fixture", title: "Media")] {
            #expect(SideNoticeLayoutEngine.transientCompactPresentation(for: [notice]) == nil)
        }
    }

    /// Polling and dismissal must not repeat one episode; escalation and recovery must remain observable transitions.
    @Test func remainingThresholdsEscalateToZeroOnceAndRecoveryRearms() throws {
        let queue = SideNoticeQueue()
        let notices = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude])
        for (index, percent) in [21.0, 20, 19, 10, 0].enumerated() {
            notices.update(balances: [balance(percent)], settings: settings, language: .english, at: Date(timeIntervalSince1970: Double(index)))
            if percent > 20 { #expect(queue.left.isEmpty) }
            else { #expect(queue.left.first?.metadata?["quotaSeverity"] == String(AIAccountQuotaSeverity(remainingPercent: percent).rawValue)) }
            if percent == 19 { #expect(queue.left.first?.createdAt == Date(timeIntervalSince1970: 1)) }
        }
        queue.removeAll()
        notices.update(balances: [balance(0)], settings: settings, language: .english)
        #expect(queue.left.isEmpty, "A dismissed exhausted reading must not reappear on every poll")
        notices.update(balances: [balance(70)], settings: settings, language: .english)
        notices.update(balances: [balance(0)], settings: settings, language: .english)
        #expect(queue.left.count == 1)
    }

    /// Display choice must not disable alerts, while monitoring and master toggles must clear and rearm episodes.
    @Test(arguments: AIProvider.allCases.filter(AIAccountBalanceCatalog.supportsBalanceQuery))
    func displayedOffStillAlertsMonitoredOffClearsAndReenabledAlertRearms(provider: AIProvider) {
        let queue = SideNoticeQueue()
        let notices = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [provider], aiAccountBalanceDisplayedProviders: [])
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.count == 1)
        settings.aiAccountBalanceMonitoredProviders = []
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        settings.aiAccountBalanceMonitoredProviders = [provider]
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.count == 1)
        settings.aiAccountBalanceNoticeEnabled = false
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        settings.aiAccountBalanceNoticeEnabled = true
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.count == 1)
        settings.aiProgressEnabled = false
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        settings.aiProgressEnabled = true
        notices.update(balances: [balance(10, provider: provider)], settings: settings, language: .english)
        #expect(queue.left.count == 1)
    }

    /// An unavailable poll neither fabricates exhaustion nor resets a dismissed episode for the same shared account.
    @Test func unavailableDoesNotFabricateZeroOrRearmSameEpisodeAndSharedAliasesUseSelection() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var reading = balance(10)
        controller.update(balances: [reading], settings: FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude]), language: .english)
        reading.status = .unavailable
        controller.update(balances: [reading], settings: FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude]), language: .english)
        #expect(queue.left.isEmpty)
        reading.status = .available
        controller.update(balances: [reading], settings: FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude]), language: .english)
        #expect(queue.left.isEmpty)
        reading.id = "shared-codex"; reading.providers = [.codex, .gpt]
        var settings = FeatureSettings(aiAccountBalanceMonitoredProviders: [.gpt], aiAccountBalanceDisplayedProviders: [.gpt])
        settings.aiAccountBalanceCompactStyle = .detailed
        controller.update(balances: [reading], settings: settings, language: .simplifiedChinese)
        let notice = try #require(queue.left.first)
        #expect(notice.title == "ChatGPT")
        #expect(notice.metadata?["quotaLine0"] != nil && notice.metadata?["quotaLine2"] == nil)
        #expect(queue.left.count == 1)
    }

    /// Amount-only exhaustion must be the limiting compact line even when every percentage window is healthy.
    @Test(arguments: [AIAccountQuotaKind.credits, .budget])
    func compactModeIdentifiesExhaustedCreditsWhenPercentageWindowsAreHealthy(kind: AIAccountQuotaKind) {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        var reading = AIAccountBalance(id: "amount-exhausted", providers: [.claude], status: .available,
                                       windows: [.init(id: "5h", kind: .fiveHours, remainingPercent: 70, durationSeconds: 18_000),
                                                 .init(id: "weekly", kind: .weekly, remainingPercent: 59, durationSeconds: 604_800)])
        let exhausted = AIAccountQuotaWindow(id: "amount", kind: kind, remaining: 0, unit: kind == .credits ? .credits : .usd)
        reading.windows.append(exhausted)
        controller.update(balances: [reading], settings: FeatureSettings(aiAccountBalanceMonitoredProviders: [.claude]), language: .simplifiedChinese)
        #expect(queue.left.first?.metadata?["quotaSeverity"] == String(AIAccountQuotaSeverity.exhausted.rawValue))
        #expect(queue.left.first?.metadata?["quotaLine0"] == exhausted.label(language: .simplifiedChinese) + " "
            + exhausted.value(language: .simplifiedChinese))
        #expect(queue.left.first?.metadata?["quotaLineSeverity0"] == "3")
        #expect(queue.left.first?.metadata?["quotaLine1"] == nil)
    }

    /// Fixed-time rotation covers all selected valid accounts while respecting placement and always-visible policy.
    @Test func persistentBalancesRequireCustomPlacementAndRotateAllValidSelectedAccounts() throws {
        let queue = SideNoticeQueue(), controller = AIAccountBalanceNoticeController(queue: queue)
        defer { queue.removeAll() }
        let rows = [balance(70), balance(50, provider: .gemini), balance(10, provider: .gpt)]
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .gemini, .gpt], aiAccountBalanceDisplayedProviders: [.claude, .gemini, .gpt],
                                       islandLayoutStyle: .pill)
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(queue.left.isEmpty)
        settings.islandPlacement.mode = .custom
        controller.update(balances: rows, settings: settings, language: .english, at: Date(timeIntervalSinceReferenceDate: 0))
        var providers: Set<String> = []
        for second in [0.0, 5, 10] {
            controller.updatePinned(at: Date(timeIntervalSinceReferenceDate: second))
            providers.insert(try #require(queue.left.first?.metadata?["quotaProvider"]))
            #expect(queue.left.first?.id == AIAccountBalanceNoticeController.pinnedID && queue.left.count == 1)
        }
        #expect(providers.count == rows.count)
        settings.aiAccountBalanceDisplayedProviders = [.gemini]
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(queue.left.first?.title == "Gemini")
        settings.islandPlacement.mode = .camera
        controller.update(balances: rows, settings: settings, language: .english)
        #expect(queue.left.isEmpty)
    }

    /// A queued detailed balance must not alter the geometry of a newer headphone or focus transient.
    @Test func queuedBalanceCannotExpandTheNewerUnrelatedTransientNotice() throws {
        var settings = FeatureSettings(aiAccountBalanceCompactStyle: .detailed)
        settings.compactStatusPriority = [.transient]
        let low = IslandNotice(id: "ai-balance-low-fixture", title: "Claude", createdAt: Date(timeIntervalSince1970: 1),
                               style: .status, metadata: ["quotaProvider": "Claude", "quotaLine0": "5h 10%", "quotaLine1": "Weekly 70%"])
        let battery = IslandNotice(id: "battery-low", title: "Battery", detail: "20%", createdAt: Date(timeIntervalSince1970: 2), style: .status)
        let screen = ScreenSnapshot(displayID: 1, frame: CGRect(x: 0, y: 0, width: 1440, height: 900), visibleFrame: CGRect(x: 0, y: 0, width: 1440, height: 900))
        let engine = SideNoticeLayoutEngine()
        let first = try #require(engine.compactBarFrame(for: screen, notices: [low], settings: settings))
        let selectedBattery = try #require(engine.compactBarFrame(for: screen, notices: [low, battery], settings: settings))
        let batteryOnly = try #require(engine.compactBarFrame(for: screen, notices: [battery], settings: settings))
        #expect(selectedBattery == batteryOnly)
        #expect(first.width < 150, "The short quota now uses its ring and actual summary's natural width")
        let presentation = engine.compactPillPresentations(for: [low, battery], settings: settings).first
        #expect(presentation?.notice.id == battery.id)
    }

    /// An injected suspension point proves rotation cancellation and release without removing unrelated notices.
    @Test func disablingPinnedBalanceCancelsRotationAndDeinitClearsOnlyBalanceNotices() async throws {
        let queue = SideNoticeQueue(), clock = BalanceRotationClock()
        let ordinary = IslandNotice(id: "ordinary", title: "Fixture", side: .left)
        queue.enqueue(ordinary, expiresAfter: nil)
        var controller: AIAccountBalanceNoticeController? = AIAccountBalanceNoticeController(queue: queue, sleep: { _ in try await clock.wait() })
        var settings = FeatureSettings(aiAccountBalanceNoticeEnabled: false, aiAccountBalancePinnedInCustomIsland: true,
                                       aiAccountBalanceMonitoredProviders: [.claude, .gemini], aiAccountBalanceDisplayedProviders: [.claude, .gemini],
                                       islandLayoutStyle: .pill)
        settings.islandPlacement.mode = .custom
        controller?.update(balances: [balance(70), balance(80, provider: .gemini)], settings: settings, language: .english)
        for _ in 0..<400 {
            if await clock.waiting { break }
            await Task.yield()
        }
        #expect(await clock.waiting)
        settings.aiAccountBalancePinnedInCustomIsland = false
        controller?.update(balances: [balance(70), balance(80, provider: .gemini)], settings: settings, language: .english)
        #expect(queue.left == [ordinary])
        await clock.advance()
        for _ in 0..<400 {
            if await clock.cancelled { break }
            await Task.yield()
        }
        #expect(await clock.cancelled)
        settings.aiAccountBalanceNoticeEnabled = true
        controller?.update(balances: [balance(10)], settings: settings, language: .english)
        #expect(queue.left.count == 2)
        weak let retained = controller
        controller = nil
        #expect(retained == nil)
        #expect(queue.left == [ordinary], "Releasing the controller must not leave pinned content or clear other events")
        queue.removeAll()
    }

    private func balance(_ percent: Double, provider: AIProvider = .claude) -> AIAccountBalance {
        .init(id: provider.rawValue, providers: [provider], status: .available,
              windows: [.init(id: "quota", kind: .all, remainingPercent: percent)])
    }
}

private actor BalanceExpiryClock {
    private(set) var duration: Duration?
    private var continuation: CheckedContinuation<Void, Never>?
    func wait(_ duration: Duration) async throws {
        self.duration = duration
        await withCheckedContinuation { continuation = $0 }
        try Task.checkCancellation()
    }
    func release() { continuation?.resume(); continuation = nil }
}

private actor BalanceRotationClock {
    private var continuation: CheckedContinuation<Void, Never>?
    private(set) var waiting = false
    private(set) var cancelled = false
    func wait() async throws {
        waiting = true
        await withCheckedContinuation { continuation = $0 }
        cancelled = Task.isCancelled
        try Task.checkCancellation()
    }
    func advance() { continuation?.resume(); continuation = nil }
}
