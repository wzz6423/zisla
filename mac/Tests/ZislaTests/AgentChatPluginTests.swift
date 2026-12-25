import Foundation
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct AgentChatPluginTests {
    @Test
    func quotedSelectionPreservesMultilineTextForCommentsAndReplies() {
        #expect(AgentChatSession.quotedSelection("第一行\n第二行", action: .comment) == "评论：\n> 第一行\n> 第二行\n\n")
        #expect(AgentChatSession.quotedSelection("选择的句子", action: .reply) == "回复：\n> 选择的句子\n\n")
        #expect(AgentChatSession.quotedSelection("  \n ", action: .comment).isEmpty)
    }

    @Test
    func selectedTextUsesTextViewUTF16RangesAndRejectsInvalidBounds() {
        let message = "A😀BC"
        let selected = (message as NSString).range(of: "😀B")
        #expect(AgentChatTextSelection.text(in: message, range: selected) == "😀B")
        #expect(AgentChatTextSelection.text(in: message, range: NSRange(location: NSNotFound, length: 2)).isEmpty)
        #expect(AgentChatTextSelection.text(in: message, range: NSRange(location: 5, length: 3)).isEmpty)
    }

    private static let sampleModel = AgentChatModel(
        reference: .local(UUID()),
        name: "qwen-test",
        endpoint: "http://127.0.0.1:11434/v1",
        accountID: nil,
        protocolKind: .openAICompatible
    )

    @Test
    func opensFromThePaletteWithoutVoiceOrActivityMonitoring() throws {
        var settings = FeatureSettings.default
        settings.voiceInputEnabled = false
        settings.aiProgressEnabled = false
        let disabled = CommandPaletteCatalog.commands(settings: settings, locale: AppLanguage.english.locale)
        #expect(!disabled.contains { $0.action == .module(.agentChat) })
        #expect(!SettingsSection.agentChat.isVisible(settings: settings, enabledPlugins: [.glide]))
        #expect(SettingsSection.ai.isVisible(settings: settings, enabledPlugins: [.agentChat]))
        let commands = CommandPaletteCatalog.commands(settings: settings, locale: AppLanguage.english.locale, enabledPlugins: [.agentChat])
        let item = try #require(commands.first { $0.action == .module(.agentChat) })
        #expect(item.title == "Luma")
        #expect(item.detail == AppLocalization.string("灵动岛", locale: AppLanguage.english.locale))
        #expect(item.aliases.contains("agent chat"))
    }

    @Test
    func islandPageFollowsPluginVisibilityOrderAndKeyboardNavigation() throws {
        var settings = FeatureSettings.default
        settings.quickNotesEnabled = false
        settings.aiProgressEnabled = false
        let enabled: Set<SettingsSection> = [.agentChat]
        let original = IslandModule.enabledOrder(settings, enabledPlugins: [.glide])
        #expect(!original.contains(.agentChat))
        #expect(!settings.moduleOrder.contains(.agentChat))
        #expect(IslandModule.enabledOrder(settings, enabledPlugins: enabled) == original + [.agentChat])
        #expect(IslandModule.agentChat.layout == .notes)
        #expect(IslandModule.agentChat.title == "Luma")
        #expect(IslandModule.agentChat.symbol == AgentChatPlugin.symbol)
        #expect(IslandModule.agentChat.allowsIslandKeyboardFocus)
        #expect(IslandModuleOrder.agentChat.rawValue == "plugin:\(AgentChatPlugin.id)")
        settings.moduleOrder = [.dashboard, .agentChat, .shelf, .agentChat]
        let restored = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(!IslandModule.enabledOrder(restored).contains(.agentChat))
        #expect(IslandModuleOrder.includingPlugins(restored.moduleOrder, enabledPlugins: []).firstIndex(of: .agentChat) == 1)
        let order = IslandModule.enabledOrder(restored, enabledPlugins: enabled)
        #expect(order.prefix(3) == [.dashboard, .agentChat, .shelf])
        #expect(order.filter { $0 == .agentChat }.count == 1)
        let navigation = IslandModuleNavigation()
        #expect(navigation.adjacentTarget(in: .next, selectedModule: .dashboard, settings: restored,
                                          enabledPlugins: enabled) == .agentChat)
        #expect(navigation.adjacentTarget(in: .previous, selectedModule: .dashboard, settings: restored,
                                          enabledPlugins: enabled, isRightToLeft: true) == .agentChat)
        #expect(navigation.adjacentTarget(in: .next, selectedModule: .dashboard, settings: restored) == .shelf)
    }

    @Test
    func settingsSearchFindsOfficialPluginInChineseAndEnglish() {
        let byName = SettingsSearchIndex.results(for: "Luma", settings: .default, locale: AppLanguage.english.locale,
                                                 displayCount: 1, enabledPlugins: [.agentChat])
        #expect(byName.first?.section != .agentChat)
        let zhMatches = SettingsSearchIndex.results(for: "智能体对话", settings: .default, locale: AppLanguage.simplifiedChinese.locale, displayCount: 1)
        #expect(zhMatches.contains { $0.section == .plugins && $0.title == AgentChatPlugin.titleKey })
        let enMatches = SettingsSearchIndex.results(for: "Agent Chat", settings: .default, locale: AppLanguage.english.locale,
                                                    displayCount: 1, enabledPlugins: [.agentChat])
        #expect(!enMatches.contains { $0.section == .agentChat && $0.title == AgentChatPlugin.titleKey })
    }

    @Test
    func pluginDirectoryFiltersBuiltInAgentChatSeparatelyFromThirdParty() throws {
        let item = try #require(BuiltInOfficialPlugin.all.first { $0.id == AgentChatPlugin.id })
        let all = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                         filter: .all, query: "", locale: AppLanguage.english.locale)
        #expect(all.builtInOfficial.map(\.section) == [.glide, .agentChat, .orbit, .lipReading])
        #expect(!all.isEmpty)

        let officialByQuery = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                                     filter: .official, query: "plugin:dev.zisla.agent-chat",
                                                     locale: AppLanguage.english.locale)
        #expect(officialByQuery.builtInOfficial == [item])

        for language in AppLanguage.allCases {
            let query = AppLocalization.string("智能体对话", language: language)
            let byName = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                                filter: .official, query: query, locale: language.locale)
            #expect(byName.builtInOfficial == [item], "Missing previous name for \(language.rawValue)")
        }

        let thirdParty = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                                filter: .thirdParty, query: "Agent Chat",
                                                locale: AppLanguage.english.locale)
        #expect(thirdParty.builtInOfficial.isEmpty)
        #expect(thirdParty.isEmpty)

        let miss = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                          filter: .all, query: "nonexistent-plugin-xyz",
                                          locale: AppLanguage.english.locale)
        #expect(miss.builtInOfficial.isEmpty)
        #expect(miss.isEmpty)
    }

    @Test
    func availableModelsFilterUnsupportedAndDisabledEntries() {
        let localID = UUID()
        let disabledLocalID = UUID()
        let emptyLocalID = UUID()
        let apiKeyAccountID = UUID()
        let cliAccountID = UUID()
        let disabledAccountID = UUID()
        let openAIChannelID = UUID()
        let anthropicChannelID = UUID()
        let geminiChannelID = UUID()
        let cliChannelID = UUID()
        let disabledChannelID = UUID()

        let state = AIAgentState(
            accounts: [
                AgentAccount(id: apiKeyAccountID, name: "API", provider: "openai", credentialKind: .apiKey),
                AgentAccount(id: cliAccountID, name: "CLI", provider: "codex", credentialKind: .cliProfile),
                AgentAccount(id: disabledAccountID, name: "Off", provider: "openai", credentialKind: .apiKey, isEnabled: false),
            ],
            channels: [
                AgentChannel(id: openAIChannelID, name: "OpenAI", protocolKind: .openAICompatible, defaultModel: "gpt-test",
                             endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://api.example/v1"], accountIDs: [apiKeyAccountID])]),
                AgentChannel(id: anthropicChannelID, name: "Claude", protocolKind: .anthropicMessages, defaultModel: "claude-test",
                             endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://claude.example"], accountIDs: [apiKeyAccountID])]),
                AgentChannel(id: geminiChannelID, name: "Gemini", protocolKind: .geminiGenerateContent, defaultModel: "gemini-test",
                             endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://gemini.example"], accountIDs: [apiKeyAccountID])]),
                AgentChannel(id: cliChannelID, name: "CLI", protocolKind: .openAICompatible, defaultModel: "cli-test",
                             endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://api.example/v1"], accountIDs: [cliAccountID])]),
                AgentChannel(id: disabledChannelID, name: "Off", protocolKind: .openAICompatible, defaultModel: "off-test",
                             endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://api.example/v1"], accountIDs: [disabledAccountID])]),
            ],
            localModels: [
                AIAgentLocalModel(id: localID, name: "Local", endpoint: AIEndpoint(name: "Ollama", baseURL: "http://127.0.0.1:11434/v1"), modelName: "qwen3"),
                AIAgentLocalModel(id: disabledLocalID, name: "Off", endpoint: AIEndpoint(name: "Ollama", baseURL: "http://127.0.0.1:11434/v1"), modelName: "qwen3", isEnabled: false),
                AIAgentLocalModel(id: emptyLocalID, name: "Empty", endpoint: AIEndpoint(name: "Ollama", baseURL: "http://127.0.0.1:11434/v1"), modelName: "   "),
            ]
        )

        let available = AgentChatModel.available(in: state)
        #expect(available.map(\.reference) == [
            .local(localID),
            .channel(openAIChannelID, modelName: "gpt-test"),
            .channel(anthropicChannelID, modelName: "claude-test"),
            .channel(geminiChannelID, modelName: "gemini-test"),
        ])
    }

    @Test
    func pinnedModelRejectsCompletionAfterEndpointChanges() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-agent-chat-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let localID = UUID()
        let initialEndpoint = AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:11434/v1")
        let store = AIAgentStore(
            storageURL: dir.appendingPathComponent("ai-agent.json"),
            secretStore: MemorySecretStore(),
            persistenceDelay: 0,
            persistenceWriter: { _, _ in }
        )
        store.upsertLocalModel(AIAgentLocalModel(id: localID, name: "Local", endpoint: initialEndpoint, modelName: "qwen3"))
        let pinned = try #require(AgentChatModel.available(in: store.state).first)
        store.upsertLocalModel(AIAgentLocalModel(id: localID, name: "Local", endpoint: AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:1234/v1"), modelName: "qwen3"))

        await #expect(throws: AgentChatSession.Failure.configuration) {
            _ = try await pinned.complete(store: store, prompt: "Hi", messages: [.init(role: .user, content: "Ping")], tools: nil)
        }
    }

    @Test
    func legacyOfficialCLIChannelIsIgnoredAndMultiModelChannelsExpand() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-multi-channel-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = AIAgentStore(
            storageURL: dir.appendingPathComponent("ai-agent.json"),
            secretStore: MemorySecretStore(),
            persistenceDelay: 0,
            persistenceWriter: { _, _ in }
        )
        store.upsertChannel(AgentChannel(name: "LegacyCLI", officialCLI: .claude))
        #expect(AgentChatModel.available(in: store.state).isEmpty)

        let account = AgentAccount(name: "RelayKey", provider: "relay", credentialKind: .apiKey)
        try store.upsertAccount(account, secret: "sk-relay")
        let channelID = UUID()
        store.upsertChannel(AgentChannel(
            id: channelID,
            name: "Relay",
            protocolKind: .openAIResponses,
            models: ["gpt-5", "claude-sonnet-5"],
            modelContextWindows: ["gpt-5": 200_000, "claude-sonnet-5": 131_072],
            endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["https://relay.example/v1"], accountIDs: [account.id])]
        ))

        let models = AgentChatModel.available(in: store.state)
        #expect(models.map(\.reference) == [
            .channel(channelID, modelName: "gpt-5"),
            .channel(channelID, modelName: "claude-sonnet-5"),
        ])
        #expect(models.map(\.contextWindow) == [200_000, 131_072])

        // Legacy persisted AgentChatModel without contextWindow or modelName still matches.
        let legacyJSON = try JSONEncoder().encode(models[0])
        var legacyObj = try #require(JSONSerialization.jsonObject(with: legacyJSON) as? [String: Any])
        legacyObj.removeValue(forKey: "contextWindow")
        var legacyRef = try #require(legacyObj["reference"] as? [String: Any])
        legacyRef.removeValue(forKey: "modelName")
        legacyObj["reference"] = legacyRef
        let legacyDecoded = try JSONDecoder().decode(AgentChatModel.self, from: JSONSerialization.data(withJSONObject: legacyObj))
        #expect(legacyDecoded.contextWindow == nil)
        #expect(legacyDecoded.matches(models[0]))

        // Endpoint change invalidates match.
        let moved = AgentChatModel(
            reference: models[0].reference,
            name: models[0].name,
            endpoint: "https://other.example/v1",
            accountID: account.id,
            protocolKind: .openAIResponses
        )
        #expect(!moved.matches(models[0]))
    }

    @Test
    func sessionSettingsContextTrimmingAndAllFiveToolsAcrossPermissionModes() async throws {
        let model = AgentChatModel(
            reference: .local(UUID()),
            name: "qwen-8k",
            endpoint: "http://127.0.0.1:1234/v1",
            accountID: nil,
            protocolKind: .openAICompatible,
            contextWindow: 8_192
        )
        let session = AgentChatSession(model: model)
        session.effort = .high
        session.thinkingDisabled = true
        session.contextLimit = 16_384
        session.permissionMode = .autoApprove
        #expect(session.effectiveContextLimit == 8_192)

        // Round-trip new Record fields and decode legacy Record missing them.
        let encoded = try JSONEncoder().encode(session.record)
        let restored = AgentChatSession(record: try JSONDecoder().decode(AgentChatSession.Record.self, from: encoded))
        #expect(restored.effort == .high)
        #expect(restored.thinkingDisabled)
        #expect(restored.contextLimit == 16_384)
        #expect(restored.permissionMode == .autoApprove)

        var legacyObject = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["effort", "thinkingDisabled", "contextLimit", "permissionMode"] {
            legacyObject.removeValue(forKey: key)
        }
        let legacyRecord = try JSONDecoder().decode(AgentChatSession.Record.self, from: JSONSerialization.data(withJSONObject: legacyObject))
        #expect(legacyRecord.effort == nil && !legacyRecord.thinkingDisabled && legacyRecord.contextLimit == nil && legacyRecord.permissionMode == .askEveryTime)

        // Tool execution across permission modes.
        let locale = AppLanguage.english.locale
        let timeResult = await session.executeDetailed(try makeCall(id: "t1", name: .currentTime, input: "UTC"), locale: locale, now: Date(timeIntervalSince1970: 0), createNote: { _ in false }, operateMac: { _, _ in (false, "") })
        #expect(!timeResult.failed && timeResult.output.contains("1970"))
        let searchResult = await session.executeDetailed(try makeCall(id: "t2", name: .searchSettings, input: "Luma"), locale: locale, now: Date(), createNote: { _ in false }, operateMac: { _, _ in (false, "") })
        #expect(!searchResult.failed && !searchResult.output.isEmpty)
        let taskResult = await session.executeDetailed(try makeCall(id: "t3", name: .updateTasks, input: "[x] Done\n[ ] Next"), locale: locale, now: Date(), createNote: { _ in false }, operateMac: { _, _ in (false, "") })
        #expect(!taskResult.failed && session.steps.count == 2)

        // askEveryTime requires approval for operate_mac and supports denial.
        session.permissionMode = .askEveryTime
        var macCalls: [(String, Bool)] = []
        let pending = Task {
            let call = try makeCall(id: "m1", name: .operateMac, input: "open Notes")
            return await session.executeDetailed(
                call,
                locale: locale,
                now: Date(),
                createNote: { _ in false },
                operateMac: { instruction, auto in macCalls.append((instruction, auto)); return (true, "Opened") }
            )
        }
        for await value in session.$proposedMacAction.values {
            if value == "open Notes" { break }
        }
        session.decideMacAction(allow: false)
        let denied = try await pending.value
        #expect(!denied.failed && macCalls.isEmpty)

        // autoApprove dispatches operate_mac with autoApproveSteps = false and auto-saves note.
        session.permissionMode = .autoApprove
        var savedNote = ""
        let noteOK = await session.executeDetailed(
            try makeCall(id: "n1", name: .createNote, input: "My Note"),
            locale: locale,
            now: Date(),
            createNote: { savedNote = $0; return true },
            operateMac: { _, _ in (false, "") }
        )
        #expect(!noteOK.failed && savedNote == "My Note")
        let autoMac = await session.executeDetailed(
            try makeCall(id: "m2", name: .operateMac, input: "play music"),
            locale: locale,
            now: Date(),
            createNote: { _ in false },
            operateMac: { instruction, auto in macCalls.append((instruction, auto)); return (true, "Playing") }
        )
        #expect(!autoMac.failed && autoMac.output == "Playing")
        #expect(macCalls.count == 1 && macCalls[0].0 == "play music" && macCalls[0].1 == false)

        // fullAccess passes autoApproveSteps = true and propagates failure summary.
        session.permissionMode = .fullAccess
        let fullMac = await session.executeDetailed(
            try makeCall(id: "m3", name: .operateMac, input: "search web"),
            locale: locale,
            now: Date(),
            createNote: { _ in false },
            operateMac: { instruction, auto in macCalls.append((instruction, auto)); return (false, "Glider busy") }
        )
        #expect(fullMac.failed && fullMac.output == "Glider busy")
        #expect(macCalls.count == 2 && macCalls[1].1 == true)

        // Token-budget trimming drops old turns once context limit is exceeded.
        let tiny = AgentChatModel(
            reference: .local(UUID()),
            name: "tiny",
            endpoint: "http://127.0.0.1:1234/v1",
            accountID: nil,
            protocolKind: .openAICompatible,
            contextWindow: 2_048
        )
        let trimSession = AgentChatSession(model: tiny)
        trimSession.contextLimit = 2_048
        let longText = String(repeating: "a", count: 4_000)
        for i in 0..<3 {
            trimSession.draft = "\(i)-\(longText)"
            trimSession.send(locale: locale, complete: { _, _, messages, _ in
                if i == 2 {
                    // Only the latest message fits inside the 2048-token budget.
                    #expect(messages.count < 5)
                }
                return AIChatResponse(content: "reply-\(i)")
            }, createNote: { _ in false })
            await trimSession.run?.value
        }
        #expect(trimSession.estimatedContextTokens > 0)
    }

    @Test
    func forkedConversationKeepsHistoryThroughTheSelectedTurn() async {
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "第一问"
        session.send(locale: AppLanguage.simplifiedChinese.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "第一答")
        }, createNote: { _ in false })
        await session.run?.value
        session.draft = "第二问"
        session.send(locale: AppLanguage.simplifiedChinese.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "第二答")
        }, createNote: { _ in false })
        await session.run?.value

        let fork = session.forked(through: session.turns[0].id, locale: AppLanguage.simplifiedChinese.locale)
        #expect(fork.name == "分叉对话")
        #expect(fork.turns.count == 1)
        #expect(fork.turns[0].question == "第一问")
        #expect(fork.turns[0].answer == "第一答")
    }

    @Test
    func pluginMarksActivityBlockedWhileWaitingForMacActionApproval() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let monitor = AIStateMonitor()
        let plugin = AgentChatPlugin(defaults: defaults, monitor: monitor)
        plugin.options.enabled = true
        let chat = plugin.selected
        chat.model = Self.sampleModel
        chat.permissionMode = .askEveryTime
        chat.draft = "Open Finder"
        chat.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: true,
            complete: { _, _, _, tools in
                #expect(tools?.allowsMacControl == true)
                return AIChatResponse(content: "", toolCalls: [try makeCall(id: "mac-1", name: .operateMac, input: "Open Finder")])
            },
            createNote: { _ in false },
            operateMac: { _, _ in (true, "Opened") }
        )
        for await value in chat.$proposedMacAction.values {
            if value == "Open Finder" { break }
        }
        #expect(monitor.inAppTasks[AgentChatPlugin.id]?.status == .blocked)
        chat.decideMacAction(allow: false)
        await chat.run?.value
    }

    @Test
    func automationsComputeSchedulesPersistAndRunWithoutBursting() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 8, minute: 0, second: 0))) // Monday

        let future = now.addingTimeInterval(3_600)
        #expect(AgentChatAutomation(name: "Once", prompt: "hi", schedule: .once(future)).nextDate(after: now, calendar: calendar) == future)
        #expect(AgentChatAutomation(name: "Past", prompt: "hi", schedule: .once(now.addingTimeInterval(-60))).nextDate(after: now, calendar: calendar) == nil)
        #expect(AgentChatAutomation(name: "Min", prompt: "hi", schedule: .intervalMinutes(1)).nextDate(after: now, calendar: calendar) == now.addingTimeInterval(300))
        #expect(AgentChatAutomation(name: "Daily", prompt: "hi", schedule: .daily(hour: 9, minute: 30)).nextDate(after: now, calendar: calendar)
            == calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 9, minute: 30, second: 0)))
        #expect(AgentChatAutomation(name: "Weekly", prompt: "hi", schedule: .weekly(weekdays: [4, 6], hour: 10, minute: 0)).nextDate(after: now, calendar: calendar)
            == calendar.date(from: DateComponents(year: 2026, month: 12, day: 23, hour: 10, minute: 0, second: 0)))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("luma-auto-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storageURL = dir.appendingPathComponent("sessions.json")

        let plugin = AgentChatPlugin(defaults: defaults, storageURL: storageURL)
        plugin.options.enabled = true
        var dispatched: [(AgentChatAutomation, AgentChatSession)] = []
        plugin.onAutomation = { automation, chat in dispatched.append((automation, chat)) }

        let once = AgentChatAutomation(name: "OneShot", prompt: "Summarize", schedule: .once(now.addingTimeInterval(120)), permissionMode: .autoApprove)
        plugin.upsertAutomation(once, now: now)
        let recurring = AgentChatAutomation(name: "EveryHour", prompt: "Ping", schedule: .intervalMinutes(60), permissionMode: .fullAccess)
        plugin.upsertAutomation(recurring, now: now)
        #expect(plugin.automations.count == 2)

        // Cap at maxCount = 30.
        for i in 0..<35 {
            plugin.upsertAutomation(AgentChatAutomation(name: "Extra \(i)", prompt: "P", schedule: .intervalMinutes(60)), now: now)
        }
        #expect(plugin.automations.count == AgentChatAutomation.maxCount)

        // Due run fires each due automation once, disables .once, advances recurring, and does not burst.
        let later = now.addingTimeInterval(4 * 3_600)
        plugin.runDue(at: later)
        plugin.runDue(at: later)
        #expect(dispatched.count == AgentChatAutomation.maxCount)
        let savedOnce = try #require(plugin.automations.first { $0.id == once.id })
        #expect(!savedOnce.isEnabled && savedOnce.nextRunAt == nil && savedOnce.lastRunAt == later)
        let savedRecurring = try #require(plugin.automations.first { $0.id == recurring.id })
        let nextRecurring = try #require(savedRecurring.nextRunAt)
        #expect(savedRecurring.isEnabled && nextRecurring > later)
        #expect(dispatched[0].1.permissionMode == .autoApprove)

        // triggerAutomationNow reuses dedicated session and skips when draft is present.
        let reused = try #require(plugin.triggerAutomationNow(id: recurring.id, now: later.addingTimeInterval(10)))
        #expect(reused.id == savedRecurring.sessionID)
        reused.draft = "unsent"
        #expect(plugin.triggerAutomationNow(id: recurring.id, now: later.addingTimeInterval(20)) == nil)
        reused.draft = ""

        // Toggle off clears nextRunAt, remove deletes.
        plugin.setAutomationEnabled(recurring.id, enabled: false, now: later)
        #expect(plugin.automations.first { $0.id == recurring.id }?.nextRunAt == nil)
        plugin.removeAutomation(id: once.id)
        plugin.flushPendingChanges()

        // Reload round-trip.
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: storageURL)
        #expect(reloaded.automations.count == AgentChatAutomation.maxCount - 1)
        #expect(reloaded.automations.first { $0.id == once.id } == nil)

        // Legacy sessions.json without automations decodes cleanly.
        let raw = try Data(contentsOf: storageURL)
        var obj = try #require(JSONSerialization.jsonObject(with: raw) as? [String: Any])
        obj.removeValue(forKey: "automations")
        let legacyURL = dir.appendingPathComponent("legacy.json")
        try JSONSerialization.data(withJSONObject: obj).write(to: legacyURL)
        let legacyLoaded = AgentChatPlugin(defaults: defaults, storageURL: legacyURL)
        #expect(legacyLoaded.automations.isEmpty)
    }

    @Test
    func sessionRunsToolLoopAndKeepsOnlyFinalAnswersInHistory() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        var capturedMessages: [[AIOutboundMessage]] = []
        var step = 0
        let timeCall = try makeCall(id: "t1", name: .currentTime, input: "UTC")
        let taskCall = try makeCall(id: "t2", name: .updateTasks, input: "[x] Read\n[ ] Ship")

        session.draft = "First question"
        session.send(locale: AppLanguage.english.locale, complete: { _, _, messages, tools in
            capturedMessages.append(messages)
            step += 1
            if step == 1 {
                return AIChatResponse(content: "", toolCalls: [timeCall, taskCall])
            }
            #expect(tools?.rounds.count == 1)
            return AIChatResponse(content: "First answer")
        }, createNote: { _ in false })
        await session.run?.value

        #expect(session.turns.count == 1)
        #expect(session.turns[0].answer == "First answer")
        #expect(session.turns[0].results.count == 2)
        #expect(session.steps == [.init(title: "Read", done: true), .init(title: "Ship", done: false)])

        session.draft = "Follow up"
        session.send(locale: AppLanguage.english.locale, complete: { _, prompt, messages, _ in
            capturedMessages.append(messages)
            #expect(prompt.contains("[x] Read"))
            return AIChatResponse(content: "Second answer")
        }, createNote: { _ in false })
        await session.run?.value

        let followUpHistory = capturedMessages[2]
        #expect(followUpHistory.map(\.role) == [.user, .assistant, .user])
        #expect(followUpHistory.map(\.content) == ["First question", "First answer", "Follow up"])
    }

    @Test
    func sessionEnforcesHistoryLimits() async {
        let session = AgentChatSession(model: Self.sampleModel)
        for index in 0..<15 {
            session.draft = "Q\(index)"
            session.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
                AIChatResponse(content: "A\(index)")
            }, createNote: { _ in false })
            await session.run?.value
        }

        var seenMessages: [AIOutboundMessage] = []
        session.draft = "Final"
        session.send(locale: AppLanguage.english.locale, complete: { _, _, messages, _ in
            seenMessages = messages
            return AIChatResponse(content: "Done")
        }, createNote: { _ in false })
        await session.run?.value

        #expect(seenMessages.count == 25)
        #expect(seenMessages.first?.content == "Q3")
        #expect(seenMessages.last?.content == "Final")
    }

    @Test
    func sessionHandlesToolLimitsDuplicateCallsAndAutomaticTools() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        let call = try makeCall(id: "dup", name: .currentTime, input: "UTC")
        session.draft = "Repeat"
        session.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "", toolCalls: [call])
        }, createNote: { _ in false })
        await session.run?.value
        #expect(session.turns[0].failure == .limit)
        #expect(session.turns[0].results.count == 1)
        #expect(session.draft.isEmpty)

        var round = 0
        let roundSession = AgentChatSession(model: Self.sampleModel)
        roundSession.draft = "Six plus"
        roundSession.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            round += 1
            return AIChatResponse(content: "", toolCalls: [try makeCall(id: "r\(round)", name: .currentTime, input: "UTC")])
        }, createNote: { _ in false })
        await roundSession.run?.value
        #expect(roundSession.turns[0].failure == .limit)
        #expect(roundSession.turns[0].results.count == 6)

        let automatic = AgentChatSession(model: Self.sampleModel)
        automatic.draft = "Time"
        automatic.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            let tools = try #require(tools)
            return tools.rounds.isEmpty ? AIChatResponse(content: "", toolCalls: [call]) : AIChatResponse(content: "Done")
        }, createNote: { _ in false })
        await automatic.run?.value
        #expect(automatic.turns[0].results.count == 1)
        #expect(automatic.turns[0].finishedAt != nil)
        #expect(automatic.currentCall == nil)
    }

    @Test
    func persistsFoldersArchivesAndConfirmedDeletionWithoutChangingTheModel() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let url = dir.appendingPathComponent("sessions.json")
        let defaults = try #require(UserDefaults(suiteName: dir.lastPathComponent))
        defer { defaults.removePersistentDomain(forName: dir.lastPathComponent) }
        let plugin = AgentChatPlugin(defaults: defaults, storageURL: url)
        let chat = plugin.selected
        chat.model = Self.sampleModel
        plugin.rename(chat, to: "  用户项目  ")
        plugin.move(chat, to: dir.appendingPathComponent("one/../one/Project"))
        chat.draft = "keep"
        chat.send(locale: AppLanguage.english.locale, complete: { _, _, messages, tools in
            #expect(!messages.contains { $0.content.contains(dir.path) })
            if tools?.rounds.isEmpty == true {
                return AIChatResponse(content: "", toolCalls: [try makeCall(id: "test", name: .currentTime, input: "UTC")])
            }
            return AIChatResponse(content: "saved")
        }, createNote: { _ in false })
        await chat.run?.value
        chat.draft = "unsent"
        plugin.archive(chat)
        #expect(plugin.selected !== chat && plugin.sessions.count == 1)
        plugin.move(plugin.selected, to: dir.appendingPathComponent("two/Project"))
        plugin.flushPendingChanges()
        let reopened = AgentChatPlugin(defaults: defaults, storageURL: url)
        let archived = try #require(reopened.archived.first)
        #expect(archived.id == chat.id)
        #expect(archived.title == "用户项目")
        #expect(archived.draft == "unsent")
        #expect(archived.turns.first?.answer == "saved")
        #expect(archived.turns.first?.results.first?.input == "UTC")
        #expect(archived.model == Self.sampleModel)
        #expect(reopened.projects.count == 2)
        reopened.unarchive(archived)
        #expect(reopened.selected === archived && reopened.archived.isEmpty)
        reopened.move(archived, to: nil)
        #expect(archived.project == nil)
        reopened.remove(archived)
        reopened.flushPendingChanges()
        let bytes = try String(contentsOf: url, encoding: .utf8)
        #expect(!bytes.contains("unsent") && !bytes.contains("用户项目") && !bytes.contains("saved"))
    }

    @Test
    func corruptedConversationDataIsNotOverwritten() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        try Data("broken".utf8).write(to: url)
        let plugin = AgentChatPlugin(storageURL: url)
        plugin.newChat(model: nil)
        plugin.flushPendingChanges()
        #expect(plugin.storageFailed)
        #expect(try Data(contentsOf: url) == Data("broken".utf8))
    }

    @Test
    func toolValidationRejectsInvalidInputsAndPreservesTasks() async throws {
        let session = AgentChatSession(model: Self.sampleModel)
        session.steps = [.init(title: "Keep me", done: false)]

        let badZone = await session.execute(
            try makeCall(id: "z1", name: .currentTime, input: "Not/A_Zone"),
            locale: AppLanguage.english.locale, now: Date(timeIntervalSince1970: 0), createNote: { _ in false }
        )
        #expect(badZone == "Tool failed")

        let badFormat = await session.execute(
            try makeCall(id: "u1", name: .updateTasks, input: "plain line without box"),
            locale: AppLanguage.english.locale, now: Date(timeIntervalSince1970: 0), createNote: { _ in false }
        )
        #expect(badFormat == "Tool failed")
        #expect(session.steps == [.init(title: "Keep me", done: false)])

        let thirteenLines = (1...13).map { "[ ] Task \($0)" }.joined(separator: "\n")
        let tooMany = await session.execute(
            try makeCall(id: "u2", name: .updateTasks, input: thirteenLines),
            locale: AppLanguage.english.locale, now: Date(timeIntervalSince1970: 0), createNote: { _ in false }
        )
        #expect(tooMany == "Tool failed")
        #expect(session.steps == [.init(title: "Keep me", done: false)])
    }

    @Test
    func noteApprovalDeniesSavesAndHandlesStopSafely() async throws {
        // Deny branch must never invoke createNote.
        let denySession = AgentChatSession(model: Self.sampleModel)
        var deniedSaveCount = 0
        var denyStep = 0
        denySession.draft = "Draft note"
        denySession.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            denyStep += 1
            if denyStep == 1 {
                return AIChatResponse(content: "", toolCalls: [try makeCall(id: "n1", name: .createNote, input: "Title\nBody")])
            }
            #expect(tools?.rounds.first?.first?.output == "Canceled")
            return AIChatResponse(content: "Not saved")
        }, createNote: { _ in
            deniedSaveCount += 1
            return true
        })
        for await value in denySession.$proposedNote.values {
            if value != nil { break }
        }
        #expect(denySession.proposedNote == "Title\nBody")
        denySession.decideNote(allow: false)
        await denySession.run?.value
        #expect(deniedSaveCount == 0)
        #expect(denySession.turns[0].answer == "Not saved")

        // Approve branch calls createNote once with exact proposed text.
        let approveSession = AgentChatSession(model: Self.sampleModel)
        var savedTexts: [String] = []
        var approveStep = 0
        approveSession.draft = "Save note"
        approveSession.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            approveStep += 1
            if approveStep == 1 {
                return AIChatResponse(content: "", toolCalls: [try makeCall(id: "n2", name: .createNote, input: "Memo\nHello")])
            }
            return AIChatResponse(content: "Saved")
        }, createNote: { text in
            savedTexts.append(text)
            return true
        })
        for await value in approveSession.$proposedNote.values {
            if value != nil { break }
        }
        approveSession.decideNote(allow: true)
        await approveSession.run?.value
        #expect(savedTexts == ["Memo\nHello"])

        // Stop while awaiting approval restores the draft and removes the empty turn.
        let stopSession = AgentChatSession(model: Self.sampleModel)
        stopSession.draft = "Pending stop"
        stopSession.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "", toolCalls: [try makeCall(id: "n3", name: .createNote, input: "Draft")])
        }, createNote: { _ in true })
        for await value in stopSession.$proposedNote.values {
            if value != nil { break }
        }
        stopSession.stop()
        #expect(stopSession.proposedNote == nil)
        #expect(stopSession.turns.isEmpty)
        #expect(stopSession.draft == "Pending stop")

        // Stop after tool results keeps the partial turn and marks it stopped.
        let partialSession = AgentChatSession(model: Self.sampleModel)
        var partialStep = 0
        partialSession.draft = "Partial"
        partialSession.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            partialStep += 1
            if partialStep == 1 {
                return AIChatResponse(content: "", toolCalls: [try makeCall(id: "p1", name: .currentTime, input: "UTC")])
            }
            return AIChatResponse(content: "", toolCalls: [try makeCall(id: "p2", name: .createNote, input: "Wait")])
        }, createNote: { _ in true })
        for await value in partialSession.$proposedNote.values {
            if value != nil { break }
        }
        partialSession.stop()
        #expect(partialSession.turns.count == 1)
        #expect(partialSession.turns[0].results.count == 1)
        #expect(partialSession.turns[0].failure == .stopped)
    }

    @Test
    func togglingThePluginRetainsOnlyPreferencesAndStopsEveryChat() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(suite, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [])
        let plugin = AgentChatPlugin(defaults: defaults, monitor: monitor)
        #expect(!plugin.options.enabled)
        plugin.options.enabled = true
        plugin.options.model = Self.sampleModel.reference
        #expect(AgentChatPlugin(defaults: defaults).options == plugin.options)
        monitor.inAppTasks[GlidePlugin.id] = AIProgressTask(
            id: GlidePlugin.id, provider: .harness, title: GlidePlugin.name, detail: "", progress: nil,
            status: .running, updatedAt: Date(), startedAt: Date()
        )
        let first = plugin.selected
        first.model = Self.sampleModel
        first.draft = "Private message"
        first.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "", toolCalls: [try makeCall(id: "note", name: .createNote, input: "Private note")])
        }, createNote: { _ in
            Issue.record("Disabling the plugin must not approve a pending note")
            return false
        })
        let active = try #require(monitor.state.tasks.first { $0.id == AgentChatPlugin.id })
        #expect(active.status == .running)
        #expect(active.title == AppLocalization.text(AgentChatPlugin.titleKey))
        #expect(AIMascotIdentity(noticeID: AIMascotLibrary.activeNoticeID(for: active)) == .agentChat)
        for await value in first.$proposedNote.values {
            if value != nil { break }
        }
        plugin.newChat(model: Self.sampleModel)
        let second = plugin.selected
        second.draft = "Another task"
        second.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "Done")
        }, createNote: { _ in false })
        await second.run?.value
        let waiting = try #require(monitor.state.tasks.first { $0.id == AgentChatPlugin.id })
        #expect(waiting.status == .blocked)
        #expect(waiting.startedAt == active.startedAt)
        #expect(waiting.detail == AppLocalization.text("正在等待操作"))
        #expect(monitor.state.tasks.count == 2)
        let pending = first.run
        plugin.options.enabled = false
        await pending?.value
        #expect(first.run == nil && first.proposedNote == nil)
        #expect(monitor.state.tasks.map(\.id) == [GlidePlugin.id])
        let reloaded = AgentChatPlugin(defaults: defaults)
        #expect(!reloaded.options.enabled)
        #expect(reloaded.options.model == Self.sampleModel.reference)
        #expect(reloaded.sessions.count == 1 && reloaded.selected.turns.isEmpty && reloaded.selected.draft.isEmpty)
    }

    @Test
    func pluginManagesSessionsAndDefaultModelSelection() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults)
        let localID = UUID()
        let state = AIAgentState(localModels: [
            AIAgentLocalModel(id: localID, name: "Local", endpoint: AIEndpoint(name: "Ollama", baseURL: "http://127.0.0.1:11434/v1"), modelName: "qwen3"),
        ])

        #expect(plugin.selected.model == nil)
        plugin.selectDefaultModelIfNeeded(in: state)
        #expect(plugin.selected.model?.reference == .local(localID))
        plugin.options.enabled = true
        plugin.options.model = Self.sampleModel.reference
        plugin.selectDefaultModelIfNeeded(in: state)
        #expect(plugin.selected.model == nil, "Do not send a new chat to an unrelated model when the preferred one is unavailable")
        plugin.options.model = .local(localID)
        plugin.selectDefaultModelIfNeeded(in: state)
        #expect(plugin.selected.model?.reference == .local(localID))

        // Selecting a default must not overwrite an existing choice.
        plugin.selected.model = Self.sampleModel
        plugin.selectDefaultModelIfNeeded(in: state)
        #expect(plugin.selected.model == Self.sampleModel)

        let first = plugin.selected
        plugin.newChat(model: Self.sampleModel)
        let second = plugin.selected
        #expect(plugin.sessions.count == 2)
        #expect(plugin.sessions[0] === second)

        plugin.remove(second)
        #expect(plugin.sessions.count == 1)
        #expect(plugin.selected === first)

        plugin.remove(first)
        #expect(plugin.sessions.count == 1)
        #expect(plugin.selected !== first)
    }

    @Test
    func newChatShortcutDefaultsAndCustomizationRoundTrip() throws {
        var options = AgentChatPlugin.Options()
        #expect(options.newChatHotkey == AgentChatPlugin.Options.defaultNewChatHotkey)
        #expect(options.newChatHotkey.keyCode == 20)

        let custom = VoiceInputHotkeyPreset(keyCode: 21, carbonModifiers: 0x0100 | 0x0200, keyDisplayName: "4")
        options.newChatHotkey = custom
        let restored = try JSONDecoder().decode(AgentChatPlugin.Options.self, from: JSONEncoder().encode(options))
        #expect(restored.newChatHotkey == custom)
    }

    @Test
    func numberAndArrowNavigationSelectSessionsInListOrder() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults)
        let first = plugin.selected
        plugin.newChat(model: Self.sampleModel)
        let second = plugin.selected
        plugin.newChat(model: Self.sampleModel)
        let third = plugin.selected
        #expect(plugin.sessions[0] === third)

        plugin.selectSession(at: 1)
        #expect(plugin.selected === second)
        plugin.selectSession(at: 2)
        #expect(plugin.selected === first)
        plugin.selectSession(at: 3)
        #expect(plugin.selected === first)

        plugin.selectAdjacentSession(by: -1)
        #expect(plugin.selected === second)
        plugin.selectAdjacentSession(by: 1)
        #expect(plugin.selected === first)
        plugin.selectSession(at: 0)
        plugin.selectAdjacentSession(by: -1)
        #expect(plugin.selected === first)
    }

    @Test
    func everyLanguageTranslatesAgentChatKeys() throws {
        let keys = try Self.agentChatLocalizationKeys()
        #expect(keys.count >= 25, "Key scan found only \(keys.count) keys")
        #expect(AppLanguage.allCases.count == 17)

        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language), "Cannot parse \(language.rawValue) Localizable.strings")
            for key in keys {
                let value = try #require(table[key], "\(language.rawValue) missing '\(key)'")
                #expect(!value.isEmpty, "\(language.rawValue) has empty value for '\(key)'")
                #expect(Self.placeholders(in: value) == Self.placeholders(in: key), "\(language.rawValue) placeholder mismatch for '\(key)': \(value)")
            }
        }

        #expect(AppLocalization.string("智能体对话", locale: AppLanguage.english.locale) == "Agent Chat")
        #expect(AppLocalization.string("官方插件", locale: AppLanguage.english.locale) == "Official plugins")
        #expect(AppLocalization.string("正在处理", locale: AppLanguage.english.locale) == "Processing")
        #expect(AppLocalization.string("智能体对话", locale: AppLanguage.arabic.locale) == "دردشة الوكيل")
        #expect(AppLocalization.string("官方插件", locale: AppLanguage.arabic.locale) == "الإضافات الرسمية")
    }

    private func makeCall(id: String, name: AIChatTools.Name, input: String) throws -> AIChatTools.Call {
        try AIChatTools.Call(id: id, name: name.rawValue, arguments: ["input": input])
    }

    private static let indirectKeys = [
        "智能体对话",
        SettingsSection.agentChat.subtitle,
        SettingsSection.orbit.subtitle,
        "已归档的对话",
        "对话和归档保存在本机。",
        "官方插件",
        "如何更改 Zisla 的界面语言？",
        "帮我列一份周报准备清单",
        "本地 · %@",
        "远端 · %@",
        "请检查模型配置，或新建对话选择其他模型。",
        "请求失败，请检查模型和网络。",
        "已达到本轮工具调用上限。",
        "已停止",
        "工具执行失败",
        "未找到设置项",
        "已完成",
        "已取消",
        "已创建随记",
    ]

    private static func agentChatLocalizationKeys() throws -> [String] {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let files = try ["AgentChat", "Orbit"].flatMap { name in
            let folder = packageRoot.appendingPathComponent("Sources/Zisla/Plugins/\(name)", isDirectory: true)
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "swift" }
        }
        let call = try NSRegularExpression(pattern: #"(?:AppLocalization\.(?:text|string|format)|AppLocalized(?:Format)?Text|localized)\(([^()]*)\)"#)
        let literal = try NSRegularExpression(pattern: #""((?:[^"\\]|\\.)*)""#)
        var keys = Set(indirectKeys)
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for match in call.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                guard let range = Range(match.range(at: 1), in: source) else { continue }
                let args = String(source[range])
                for hit in literal.matches(in: args, range: NSRange(args.startIndex..., in: args)) {
                    guard let keyRange = Range(hit.range(at: 1), in: args) else { continue }
                    let key = String(args[keyRange])
                    if key.range(of: #"\p{Han}"#, options: .regularExpression) != nil {
                        keys.insert(key)
                    }
                }
            }
        }
        return keys.sorted()
    }

    private static func stringsTable(for language: AppLanguage) -> [String: String]? {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let url = packageRoot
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

private final class MemorySecretStore: AIAgentSecretStoring, @unchecked Sendable {
    private var values: [String: String] = [:]
    func secret(for reference: String) throws -> String? { values[reference] }
    func setSecret(_ secret: String, for reference: String) throws { values[reference] = secret }
    func removeSecret(for reference: String) throws { values.removeValue(forKey: reference) }
}
