import AppKit
import Carbon.HIToolbox
import Foundation
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@Suite(.serialized)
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

    @Test
    func selectableTextStylesDarkModeHugsContentAndActivitySeparatesFields() throws {
        let dark = AgentChatSelectableText.styledAttributedString(from: AttributedString("Orbit OK"), colorScheme: .dark)
        let darkColor = try #require(dark.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        let darkSRGB = try #require(darkColor.usingColorSpace(.sRGB))
        #expect(darkSRGB.brightnessComponent >= 0.85)
        #expect(dark.attribute(.font, at: 0, effectiveRange: nil) is NSFont)

        let light = AgentChatSelectableText.styledAttributedString(from: AttributedString("Orbit OK"), colorScheme: .light)
        let lightColor = try #require(light.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor)
        #expect(lightColor == NSColor.labelColor)

        let shortSize = AgentChatSelectableText.measuredSize(for: dark, proposedWidth: 520)
        #expect(shortSize.width < 200)
        let longText = AgentChatSelectableText.styledAttributedString(
            from: AttributedString(String(repeating: "Long line wrapping check ", count: 8)),
            colorScheme: .dark
        )
        let longSize = AgentChatSelectableText.measuredSize(for: longText, proposedWidth: 260)
        #expect(longSize.width <= 260)
        #expect(longSize.height > 30)

        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let activitySource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatActivity.swift"),
            encoding: .utf8
        )
        #expect(activitySource.contains("TrajectoryMiniGraph"))
        #expect(activitySource.contains("StreamingLabelSheen"))
        #expect(activitySource.contains("LatestActivityWheel"))
        #expect(activitySource.contains("accessibilityReduceMotion"))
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
        #expect(SettingsSection.agentChat.isVisible(settings: settings, enabledPlugins: [.agentChat]))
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
        #expect(byName.contains { $0.section == .agentChat })
        let zhMatches = SettingsSearchIndex.results(for: "智能体对话", settings: .default, locale: AppLanguage.simplifiedChinese.locale, displayCount: 1)
        #expect(zhMatches.contains { $0.section == .plugins && $0.title == AgentChatPlugin.titleKey })
        #expect(!zhMatches.contains { $0.section == .agentChat })
        let enMatches = SettingsSearchIndex.results(for: "Agent Chat", settings: .default, locale: AppLanguage.english.locale,
                                                    displayCount: 1, enabledPlugins: [.agentChat])
        #expect(enMatches.contains { $0.section == .agentChat && $0.title == AgentChatPlugin.titleKey })
    }

    @Test
    func pluginDirectoryFiltersBuiltInAgentChatSeparatelyFromThirdParty() throws {
        let item = try #require(BuiltInOfficialPlugin.all.first { $0.id == AgentChatPlugin.id })
        let all = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                         filter: .all, query: "", locale: AppLanguage.english.locale)
        #expect(all.builtInOfficial.map(\.section) == [.glide, .agentChat, .orbit, .lipReading, .devPorts, .cloudShare, .imNotifications])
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
    func forkedConversationKeepsHistoryThroughTheSelectedTurn() async throws {
        let locale = AppLanguage.simplifiedChinese.locale
        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "第一问"
        session.send(locale: locale, complete: { _, _, _, _ in
            AIChatResponse(content: "第一答")
        }, createNote: { _ in false })
        await session.run?.value
        session.draft = "第二问"
        session.send(locale: locale, complete: { _, _, _, _ in
            AIChatResponse(content: "第二答")
        }, createNote: { _ in false })
        await session.run?.value

        let directFork = session.forked(through: session.turns[0].id, locale: locale)
        #expect(directFork.name == "第一问(1)")
        #expect(directFork.turns.count == 1)
        #expect(directFork.turns[0].question == "第一问")
        #expect(directFork.turns[0].answer == "第一答")

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults, isOrbit: false)
        plugin.options.enabled = true
        let original = plugin.selected
        original.model = Self.sampleModel
        original.draft = "第一问"
        original.send(locale: locale, complete: { _, _, _, _ in
            AIChatResponse(content: "第一答")
        }, createNote: { _ in false })
        await original.run?.value

        plugin.fork(original, through: original.turns[0].id, locale: locale)
        let firstFork = plugin.selected
        #expect(firstFork.name == "第一问(1)")

        plugin.fork(original, through: original.turns[0].id, locale: locale)
        #expect(plugin.selected.name == "第一问(2)")

        // Forking an already forked session strips its trailing counter instead of nesting `(1)(1)`.
        plugin.fork(firstFork, through: firstFork.turns[0].id, locale: locale)
        let thirdFork = plugin.selected
        #expect(thirdFork.name == "第一问(3)")

        // Archived titles continue reserving their counter slot.
        plugin.archive(thirdFork)
        plugin.fork(original, through: original.turns[0].id, locale: locale)
        #expect(plugin.selected.name == "第一问(4)")

        original.name = "项目讨论"
        plugin.fork(original, through: original.turns[0].id, locale: locale)
        #expect(plugin.selected.name == "项目讨论(1)")

        original.name = "API (v2)"
        plugin.fork(original, through: original.turns[0].id, locale: locale)
        #expect(plugin.selected.name == "API (v2)(1)")

        original.name = "(1)"
        plugin.fork(original, through: original.turns[0].id, locale: locale)
        #expect(plugin.selected.name == "(1)(1)")

        let emptySession = AgentChatSession(model: Self.sampleModel)
        #expect(emptySession.forked(through: UUID(), locale: locale).name == "新建对话(1)")

        let longTitle = String(repeating: "a", count: 100)
        let longForkName = AgentChatSession.nextForkName(from: longTitle, existingTitles: [])
        #expect(longForkName.hasSuffix("(1)"))
        #expect(longForkName.count <= 100)
        #expect(AgentChatSession.nextForkName(from: "hello(0)", existingTitles: []) == "hello(0)(1)")
        #expect(AgentChatSession.nextForkName(from: "hello(01)", existingTitles: []) == "hello(01)(1)")
    }

    @Test
    func orbitRemovesReadAloudAndLumaShowsInlineForkButtonPreservingProject() async throws {
        let projectURL = URL(fileURLWithPath: "/tmp/zisla-fork-project")
        for isOrbit in [true, false] {
            let suite = UUID().uuidString
            let defaults = try #require(UserDefaults(suiteName: suite))
            defer { defaults.removePersistentDomain(forName: suite) }
            let plugin = AgentChatPlugin(defaults: defaults, isOrbit: isOrbit)
            plugin.options.enabled = true
            let chat = plugin.selected
            chat.model = Self.sampleModel
            chat.project = isOrbit ? nil : projectURL
            chat.draft = "hi"
            chat.send(locale: AppLanguage.simplifiedChinese.locale, complete: { _, _, _, _ in
                AIChatResponse(content: "Hello from assistant")
            }, createNote: { _ in false })
            await chat.run?.value
            chat.draft = "second"
            chat.send(locale: AppLanguage.simplifiedChinese.locale, complete: { _, _, _, _ in
                AIChatResponse(content: "Second reply")
            }, createNote: { _ in false })
            await chat.run?.value
            let store = AIAgentStore(
                storageURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite),
                secretStore: MemorySecretStore(), persistenceDelay: 0, persistenceWriter: { _, _ in }
            )
            let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
            defer { releaseAccessibility() }
            let locale = AppLocalization.currentLanguage.locale
            let pane = AgentChatPane(
                plugin: plugin, chat: chat, store: store,
                submit: { _ in }, copyAnswer: { _ in }, selectModel: { _ in }, archive: {}, delete: {}
            )
            let host = NSHostingView(
                rootView: pane.environment(\.locale, locale).frame(width: 584, height: 420)
            )
            let window = NSWindow(
                contentRect: CGRect(x: -10000, y: 0, width: 584, height: 420),
                styleMask: .borderless, backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.contentView = host
            defer { window.contentView = nil; window.close() }
            await settle(host)

            let copyButtons = buttons(AppLocalization.text("复制"), in: host)
            let readAloudButtons = buttons(AppLocalization.text("朗读"), in: host)
            let forkButtons = buttons(AppLocalization.text("分叉"), in: host)
            #expect(copyButtons.count == 2)
            #expect(readAloudButtons.isEmpty)
            if isOrbit {
                #expect(forkButtons.isEmpty)
            } else {
                #expect(forkButtons.count == 2)
                pressAccessibilityButton(forkButtons[0])
                #expect(plugin.sessions.count == 2)
                #expect(plugin.selected !== chat)
                #expect(plugin.selected.name == "hi(1)")
                #expect(plugin.selected.turns.count == 1)
                #expect(plugin.selected.project == projectURL)
                let forked = plugin.selected
                plugin.fork(forked, through: forked.turns[0].id, locale: locale)
                #expect(plugin.selected.name == "hi(2)")
            }
        }
    }

    @Test
    func dialogOverlayUsesLiquidGlassAndAdaptsCardAndButtonsToDayAndNight() async throws {
        let locale = AppLanguage.simplifiedChinese.locale
        let size = CGSize(width: 320, height: 180)
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        func descendants(of view: NSView) -> [NSView] {
            view.subviews.flatMap { [$0] + descendants(of: $0) }
        }

        func drain(_ host: NSView) async {
            for _ in 0..<6 {
                host.layoutSubtreeIfNeeded()
                await Task.yield()
            }
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
        }

        func makeHost(
            request: AgentChatDialogRequest,
            tone: IslandSurfaceTone,
            reduceTransparency: Bool
        ) -> (NSWindow, NSHostingView<AnyView>) {
            let root = AnyView(
                AgentChatDialogOverlay(request: request, dismiss: {})
                    .environment(\.locale, locale)
                    .environment(\.colorScheme, .dark)
                    .environment(\.islandSurfaceTone, tone)
                    .environment(\._accessibilityReduceTransparency, reduceTransparency)
                    .frame(width: size.width, height: size.height)
            )
            let window = NSWindow(
                contentRect: CGRect(origin: CGPoint(x: -100_000, y: -100_000), size: size),
                styleMask: [.borderless],
                backing: .buffered,
                defer: false
            )
            window.isReleasedWhenClosed = false
            window.appearance = NSAppearance(named: .darkAqua)
            let host = NSHostingView(rootView: root)
            host.sizingOptions = []
            host.frame = CGRect(origin: .zero, size: size)
            window.contentView = host
            return (window, host)
        }

        func render(
            tone: IslandSurfaceTone
        ) async throws -> (NSBitmapImageRep, CGRect, CGRect, Bool) {
            let request = AgentChatDialogRequest(kind: .groupName(
                titleKey: "新建分组",
                initial: "Work",
                existingGroups: [],
                excluding: nil,
                onConfirm: { _ in }
            ))
            let (window, host) = makeHost(request: request, tone: tone, reduceTransparency: true)
            defer { window.contentView = nil; window.close() }
            await drain(host)
            let cancelElement = try #require(buttons(AppLocalization.string("取消", locale: locale), in: host).first)
            let saveElement = try #require(buttons(AppLocalization.string("保存", locale: locale), in: host).first)
            let cancelScreen = try #require((read(cancelElement, "accessibilityFrame") as? NSValue)?.rectValue)
            let saveScreen = try #require((read(saveElement, "accessibilityFrame") as? NSValue)?.rectValue)
            func localRect(_ screenRect: CGRect) -> CGRect {
                let winRect = window.convertFromScreen(screenRect)
                return host.convert(winRect, from: nil)
            }
            let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
            host.cacheDisplay(in: host.bounds, to: bitmap)
            #expect(!window.isVisible)
            return (bitmap, localRect(cancelScreen), localRect(saveScreen), host.isFlipped)
        }

        func sampleColor(_ bitmap: NSBitmapImageRep, hostPoint: CGPoint, flipped: Bool) throws -> NSColor {
            let scaleX = CGFloat(bitmap.pixelsWide) / size.width
            let scaleY = CGFloat(bitmap.pixelsHigh) / size.height
            let pyHost = flipped ? hostPoint.y : (size.height - hostPoint.y)
            let px = min(bitmap.pixelsWide - 1, max(0, Int(hostPoint.x * scaleX)))
            let py = min(bitmap.pixelsHigh - 1, max(0, Int(pyHost * scaleY)))
            return try #require(bitmap.colorAt(x: px, y: py)?.usingColorSpace(.sRGB))
        }

        if #available(macOS 26.0, *) {
            let groupRequest = AgentChatDialogRequest(kind: .groupName(
                titleKey: "新建分组",
                initial: "Work",
                existingGroups: [],
                excluding: nil,
                onConfirm: { _ in }
            ))
            let (glassWindow, glassHost) = makeHost(request: groupRequest, tone: .day, reduceTransparency: false)
            defer { glassWindow.contentView = nil; glassWindow.close() }
            await drain(glassHost)
            let dayGlass = try #require(descendants(of: glassHost)
                .compactMap { $0 as? NSGlassEffectView }.first { $0.style == .regular })
            #expect(dayGlass.appearance?.name == .darkAqua)
            #expect(abs(try #require(dayGlass.tintColor).alphaComponent - 0.23) < 0.02)

            glassHost.rootView = AnyView(
                AgentChatDialogOverlay(request: groupRequest, dismiss: {})
                    .environment(\.locale, locale)
                    .environment(\.colorScheme, .dark)
                    .environment(\.islandSurfaceTone, .night)
                    .environment(\._accessibilityReduceTransparency, false)
                    .frame(width: size.width, height: size.height)
            )
            await drain(glassHost)
            let nightGlass = try #require(descendants(of: glassHost)
                .compactMap { $0 as? NSGlassEffectView }.first { $0.style == .regular })
            #expect(nightGlass.appearance?.name == .darkAqua)
            #expect(abs(try #require(nightGlass.tintColor).alphaComponent - 0.38) < 0.02)
        }

        let (dayBitmap, dayCancelRect, daySaveRect, dayFlipped) = try await render(tone: .day)
        let (nightBitmap, nightCancelRect, nightSaveRect, nightFlipped) = try await render(tone: .night)

        let cardPoint = CGPoint(x: 270, y: dayFlipped ? (size.height / 2 - 40) : (size.height / 2 + 40))
        let dayCard = try sampleColor(dayBitmap, hostPoint: cardPoint, flipped: dayFlipped)
        let nightCard = try sampleColor(nightBitmap, hostPoint: cardPoint, flipped: nightFlipped)
        #expect(dayCard.redComponent - nightCard.redComponent > 0.08, "Dialog card must render brighter in day tone")

        let dayCancelPoint = CGPoint(x: dayCancelRect.minX + 6, y: dayCancelRect.midY)
        let nightCancelPoint = CGPoint(x: nightCancelRect.minX + 6, y: nightCancelRect.midY)
        let dayCancel = try sampleColor(dayBitmap, hostPoint: dayCancelPoint, flipped: dayFlipped)
        let nightCancel = try sampleColor(nightBitmap, hostPoint: nightCancelPoint, flipped: nightFlipped)
        #expect(abs(dayCancel.redComponent - dayCancel.blueComponent) < 0.05)
        #expect(dayCancel.redComponent - nightCancel.redComponent > 0.08, "Cancel glass button must adapt to day/night")

        let daySavePoint = CGPoint(x: daySaveRect.minX + 6, y: daySaveRect.midY)
        let nightSavePoint = CGPoint(x: nightSaveRect.minX + 6, y: nightSaveRect.midY)
        let daySave = try sampleColor(dayBitmap, hostPoint: daySavePoint, flipped: dayFlipped)
        let nightSave = try sampleColor(nightBitmap, hostPoint: nightSavePoint, flipped: nightFlipped)
        #expect(daySave.redComponent - nightSave.redComponent > 0.04 || daySave.blueComponent - nightSave.blueComponent > 0.04)
    }

    @Test @MainActor
    func agentChatDeleteAlertUsesNativeSystemNSAlertWithoutCustomOverlay() throws {
        let locale = AppLanguage.simplifiedChinese.locale
        let groupReq = AgentChatDialogRequest(kind: .groupName(
            titleKey: "新建分组",
            initial: "Work",
            existingGroups: [],
            excluding: nil,
            onConfirm: { _ in }
        ))
        #expect(!groupReq.isDeleteConfirmation)
        #expect(AgentChatDeleteAlert.makeAlert(for: groupReq, locale: locale) == nil)

        var botConfirmed = 0
        let botReq = AgentChatDialogRequest(kind: .deleteChat(title: "Release review", isOrbit: true) { botConfirmed += 1 })
        #expect(botReq.isDeleteConfirmation)
        let botAlert = try #require(AgentChatDeleteAlert.makeAlert(for: botReq, locale: locale))
        #expect(botAlert.alertStyle == .warning)
        #expect(botAlert.messageText == AppLocalization.string("删除 Bot 及其历史和记忆？", locale: locale))
        #expect(botAlert.informativeText == "Release review")
        #expect(botAlert.buttons.count == 2)
        #expect(botAlert.buttons[0].hasDestructiveAction)
        #expect(botAlert.buttons[1].keyEquivalent == "\u{1b}")
        #expect(!AgentChatDeleteAlert.confirm(botReq, locale: locale) { _ in .alertSecondButtonReturn })
        #expect(botConfirmed == 0)
        #expect(AgentChatDeleteAlert.confirm(botReq, locale: locale) { _ in .alertFirstButtonReturn })
        #expect(botConfirmed == 1)

        var chatConfirmed = 0
        let chatReq = AgentChatDialogRequest(kind: .deleteChat(title: "Sprint notes", isOrbit: false) { chatConfirmed += 1 })
        #expect(chatReq.isDeleteConfirmation)
        let chatAlert = try #require(AgentChatDeleteAlert.makeAlert(for: chatReq, locale: locale))
        #expect(chatAlert.messageText == AppLocalization.string("删除对话？", locale: locale))
        #expect(chatAlert.informativeText == "Sprint notes")
        #expect(chatAlert.buttons[0].hasDestructiveAction)
        #expect(AgentChatDeleteAlert.confirm(chatReq, locale: locale) { _ in .alertFirstButtonReturn })
        #expect(chatConfirmed == 1)

        var batchConfirmed = 0
        let batchReq = AgentChatDialogRequest(kind: .batchDeleteChats(count: 3, preview: "A, B, C") { batchConfirmed += 1 })
        #expect(batchReq.isDeleteConfirmation)
        let batchAlert = try #require(AgentChatDeleteAlert.makeAlert(for: batchReq, locale: locale))
        #expect(batchAlert.messageText == AppLocalization.format("删除 %ld 个对话？", locale: locale, [3]))
        #expect(batchAlert.informativeText.contains("A, B, C"))
        #expect(batchAlert.informativeText.contains(AppLocalization.string("删除后无法恢复。", locale: locale)))
        #expect(AgentChatDeleteAlert.confirm(batchReq, locale: locale) { _ in .alertFirstButtonReturn })
        #expect(batchConfirmed == 1)

        var groupDeleted = false
        let deleteGroupReq = AgentChatDialogRequest(kind: .deleteGroup(name: "Work") { groupDeleted = true })
        #expect(deleteGroupReq.isDeleteConfirmation)
        let deleteGroupAlert = try #require(AgentChatDeleteAlert.makeAlert(for: deleteGroupReq, locale: locale))
        #expect(deleteGroupAlert.messageText == AppLocalization.string("删除分组？", locale: locale))
        #expect(deleteGroupAlert.informativeText == AppLocalization.format("分组“%@”中的 Bot 会移回未分组，不会被删除。", locale: locale, ["Work"]))
        #expect(deleteGroupAlert.buttons[0].hasDestructiveAction)
        #expect(AgentChatDeleteAlert.confirm(deleteGroupReq, locale: locale) { _ in .alertFirstButtonReturn })
        #expect(groupDeleted)
    }

    @Test
    func orbitVoiceConversationStopsOrRestartsWithoutReadAloud() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let voice = OrbitVoice()
        #expect(voice.mode == nil)
        voice.finished(AgentChatSession.Turn(question: "q", answer: "a"))
        #expect(voice.mode == nil)
        voice.stop()
        #expect(voice.mode == nil)
    }

    @Test
    func agentChatMarkdownRendersBlocksInlineStylesAndBlocksUnsafeLinks() throws {
        let source = """
        # Title H1
        ## Title H2
        ### Title H3
        #### Title H4

        Intro **bold** *italic* ***both*** ~~strike~~ `inline` [ok](https://example.com) [mail](mailto:a@b.com) [js](javascript:alert(1)) [file](file:///etc/passwd) [data](data:text/html,hi)
        Soft second line

        - Checking the current time
          - Nested item
        - [ ] Todo
        - [x] Done

        1. First
        2. Second

        > Quote **text**

        ```swift
        let raw = "**not bold**"
        ```

        | Col A | Col B |
        | --- | --- |
        | `v1` | **v2** |

        ---
        ```unclosed
        streamed line
        """

        let blocks = AgentChatMarkdown.parse(source)
        #expect(blocks.contains(.heading(level: 1, text: "Title H1")))
        #expect(blocks.contains(.heading(level: 2, text: "Title H2")))
        #expect(blocks.contains(.heading(level: 3, text: "Title H3")))
        #expect(blocks.contains(.heading(level: 4, text: "Title H4")))
        #expect(blocks.contains { block in
            if case let .paragraph(text) = block { return text.contains("Soft second line") && text.contains("\n") }
            return false
        })
        #expect(blocks.contains(.bulletList(items: [
            .init(depth: 0, number: nil, text: "Checking the current time"),
            .init(depth: 1, number: nil, text: "Nested item"),
            .init(depth: 0, number: nil, text: "☐ Todo"),
            .init(depth: 0, number: nil, text: "☑ Done"),
        ])))
        #expect(blocks.contains(.orderedList(items: [
            .init(depth: 0, number: 1, text: "First"),
            .init(depth: 0, number: 2, text: "Second"),
        ])))
        #expect(blocks.contains(.blockquote(lines: ["Quote **text**"])))
        #expect(blocks.contains(.codeBlock(language: "swift", content: #"let raw = "**not bold**""#)))
        #expect(blocks.contains(.table(header: ["Col A", "Col B"], rows: [["`v1`", "**v2**"]])))
        #expect(blocks.contains(.horizontalRule))
        #expect(blocks.contains(.codeBlock(language: "unclosed", content: "streamed line")))

        #expect(AgentChatMarkdown.isSafeLink(try #require(URL(string: "https://example.com"))))
        #expect(AgentChatMarkdown.isSafeLink(try #require(URL(string: "http://example.com"))))
        #expect(AgentChatMarkdown.isSafeLink(try #require(URL(string: "mailto:a@b.com"))))
        #expect(!AgentChatMarkdown.isSafeLink(try #require(URL(string: "javascript:alert(1)"))))
        #expect(!AgentChatMarkdown.isSafeLink(try #require(URL(string: "file:///etc/passwd"))))
        #expect(!AgentChatMarkdown.isSafeLink(try #require(URL(string: "data:text/html,hi"))))

        let renderedDark = AgentChatMarkdown.attributedString(from: source, colorScheme: .dark)
        let plain = renderedDark.string as NSString
        func attribute(_ key: NSAttributedString.Key, for token: String) -> Any? {
            let range = plain.range(of: token)
            return range.location == NSNotFound ? nil : renderedDark.attribute(key, at: range.location, effectiveRange: nil)
        }

        let boldFont = try #require(attribute(.font, for: "bold") as? NSFont)
        #expect(NSFontManager.shared.traits(of: boldFont).contains(.boldFontMask))
        let italicFont = try #require(attribute(.font, for: "italic") as? NSFont)
        #expect(NSFontManager.shared.traits(of: italicFont).contains(.italicFontMask))
        let strike = try #require(attribute(.strikethroughStyle, for: "strike") as? Int)
        #expect(strike != 0)
        #expect(attribute(.backgroundColor, for: "inline") is NSColor)
        let codeFont = try #require(attribute(.font, for: "inline") as? NSFont)
        #expect(codeFont.fontDescriptor.symbolicTraits.contains(.monoSpace))
        #expect(plain.contains(#"let raw = "**not bold**""#))
        #expect(!plain.contains("**bold**"))
        #expect((attribute(.link, for: "ok") as? URL)?.absoluteString == "https://example.com")
        #expect((attribute(.link, for: "mail") as? URL)?.scheme == "mailto")
        #expect(attribute(.link, for: "js") == nil)
        #expect(attribute(.link, for: "file") == nil)
        #expect(attribute(.link, for: "data") == nil)
        #expect(plain.contains("Checking the current time"))
        #expect(plain.contains("•\tChecking"))
        let h1Font = try #require(attribute(.font, for: "Title H1") as? NSFont)
        #expect(h1Font.pointSize > NSFont.systemFontSize)
    }

    @Test
    func agentChatNewLocalizationKeysCoverAll17Locales() throws {
        let keys = [
            "分叉", "从此处分叉", "发送到 Luma", "发送到 Orbit",
            "打开 Orbit", "创建 Bot", "管理 Bot", "协作 Bot",
            "技能库", "复制 Bot", "从侧栏隐藏", "取消隐藏",
            "已隐藏的 Bot", "快速切换 Bot", "搜索 Bot 或技能", "共享技能",
            "管理记忆", "自动记忆", "共享记忆", "隐私模式",
            "隐私模式已开启，本次对话不会写入记忆", "Bot 记忆", "每日日志", "搜索记忆",
            "添加一条记忆", "忘记", "清空记忆", "核心备注",
            "引用了 %ld 条记忆", "暂无记忆",
            "创建", "基本信息", "记忆与技能", "从预设创建", "启用定时任务",
            "可选：描述角色或要求，也可以创建后直接对话告知",
            "开启后，Bot 会按设定周期自动执行任务提示词。",
            "思考中…", "生成回复中…", "正在执行 %@", "已思考", "已思考 %@",
            "已工作", "已工作 %@", "已停止 %@", "执行出错 %@",
            "%ld 项工具", "%ld 项失败", "输入", "输出", "执行中",
            "展开过程", "收起过程",
        ]
        for language in AppLanguage.allCases {
            let table = try #require(Self.stringsTable(for: language), "Missing table for \(language.rawValue)")
            for key in keys {
                let value = try #require(table[key], "Missing '\(key)' in \(language.rawValue)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                #expect(Self.placeholders(in: value) == Self.placeholders(in: key),
                        "Placeholder mismatch for '\(key)' in \(language.rawValue): \(value)")
            }
        }
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .arabic])
    func lumaSidebarOrdersTopButtonsCorrectly(language: AppLanguage) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults, isOrbit: false)
        plugin.options.enabled = true
        plugin.selected.name = "Sample"
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let view = AgentChatSidebar(
            plugin: plugin,
            newChat: { _ in },
            delete: { _ in },
            onOpenAutomations: {},
            onOpenArchived: {}
        )
        .environment(\.locale, language.locale)
        .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
        .frame(width: 166, height: 220)

        let host = NSHostingView(rootView: view)
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 166, height: 220),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        await settle(host)

        func xPos(_ key: String) throws -> CGFloat {
            let label = AppLocalization.string(key, locale: language.locale)
            let matches = buttons(label, in: host).compactMap { element -> (NSObject, CGRect)? in
                guard let frame = (read(element, "accessibilityFrame") as? NSValue)?.rectValue else { return nil }
                return (element, frame)
            }
            // Prefer the topmost match in Cocoa screen coordinates to avoid matching the empty session row title.
            let headerMatch = try #require(matches.max { $0.1.midY < $1.1.midY }, "Missing button \(label)")
            return headerMatch.1.midX
        }
        let historyX = try xPos("已归档的对话")
        let automationsX = try xPos("定时任务")
        let projectX = try xPos("选择文件夹")
        let newChatX = try xPos("新建对话")
        let summary = "history=\(historyX) auto=\(automationsX) project=\(projectX) new=\(newChatX)"
        if language.isRightToLeft {
            #expect(historyX > automationsX && automationsX > projectX && projectX > newChatX, "\(summary)")
        } else {
            #expect(historyX < automationsX && automationsX < projectX && projectX < newChatX, "\(summary)")
        }
    }

    @Test(arguments: [false, true])
    func transcriptUsesLegacyThinScrollerAndAttachmentButtonMatchesVoiceCircle(isOrbit: Bool) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults, isOrbit: isOrbit)
        plugin.options.enabled = true
        let chat = plugin.selected
        chat.model = Self.sampleModel
        for idx in 0..<6 {
            chat.draft = "Question \(idx)"
            chat.send(locale: AppLanguage.simplifiedChinese.locale, complete: { _, _, _, _ in
                AIChatResponse(content: String(repeating: "Line \(idx) answer content.\n", count: 8))
            }, createNote: { _ in false })
            await chat.run?.value
        }
        let store = AIAgentStore(
            storageURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite),
            secretStore: MemorySecretStore(), persistenceDelay: 0, persistenceWriter: { _, _ in }
        )
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        let locale = AppLanguage.simplifiedChinese.locale
        let pane = AgentChatPane(
            plugin: plugin, chat: chat, store: store,
            submit: { _ in }, copyAnswer: { _ in }, selectModel: { _ in }, archive: {}, delete: {}
        )
        .environment(\.locale, locale)
        .frame(width: 584, height: 320)

        let host = NSHostingView(rootView: pane)
        let window = NSWindow(
            contentRect: CGRect(x: -100_000, y: -100_000, width: 584, height: 320),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        for _ in 0..<10 {
            await settle(host)
        }

        func descendants(_ view: NSView) -> [NSView] {
            view.subviews.flatMap { [$0] + descendants($0) }
        }
        let scroll = try #require(descendants(host).compactMap { $0 as? NSScrollView }.first)
        scroll.tile()
        #expect(scroll.scrollerStyle == .legacy)
        let scroller = try #require(scroll.verticalScroller as? ThinScroller)
        #expect(scroller.thinKnobRect.width == 3)

        let addLabel = AppLocalization.string("更多操作", locale: locale)
        let addElement = try #require(elements(host).first {
            if read($0, "accessibilityIdentifier") as? String == "agentChat.attachmentMenu" {
                return true
            }
            let role = read($0, "accessibilityRole") as? String
            return (role == NSAccessibility.Role.button.rawValue
                || role == NSAccessibility.Role.menuButton.rawValue
                || role == NSAccessibility.Role.popUpButton.rawValue)
                && read($0, "accessibilityLabel") as? String == addLabel
        }, "Missing attachment menu control")
        #expect(read(addElement, "accessibilityLabel") as? String == addLabel)
        let voiceElement = try #require(buttons(AppLocalization.string("语音输入", locale: locale), in: host).first)
        let addFrame = try #require((read(addElement, "accessibilityFrame") as? NSValue)?.rectValue)
        let voiceFrame = try #require((read(voiceElement, "accessibilityFrame") as? NSValue)?.rectValue)
        #expect(abs(addFrame.width - 28) <= 1.5 && abs(addFrame.height - 28) <= 1.5,
                "Attachment button must remain a 28x28 circle, got \(addFrame.size)")
        #expect(abs(addFrame.width - voiceFrame.width) <= 1.5)
    }

    @Test
    func markdownCacheReusesRenderedTextAndSessionCachesHistoryTokens() async {
        AgentChatMarkdown.clearRenderCache()
        let sample = "# Heading\n\nSome **bold** text."
        let firstDark = AgentChatMarkdown.attributedString(from: sample, colorScheme: .dark)
        let secondDark = AgentChatMarkdown.attributedString(from: sample, colorScheme: .dark)
        let firstLight = AgentChatMarkdown.attributedString(from: sample, colorScheme: .light)
        #expect(firstDark === secondDark)
        #expect(firstDark !== firstLight)
        #expect(AgentChatMarkdown.cacheHits == 1)

        let session = AgentChatSession(model: Self.sampleModel)
        session.draft = "Hello world"
        session.send(locale: AppLanguage.english.locale, complete: { _, _, _, _ in
            AIChatResponse(content: "Reply text here")
        }, createNote: { _ in false })
        await session.run?.value
        let baseline = session.estimatedContextTokens
        let expectedHistory = AIContextWindowEstimator.estimateTokens(text: "Hello world")
            + AIContextWindowEstimator.estimateTokens(text: "Reply text here")
        #expect(baseline >= expectedHistory)
        session.draft = "12345678"
        let withDraft = session.estimatedContextTokens
        #expect(withDraft == baseline + AIContextWindowEstimator.estimateTokens(text: "12345678"))
        session.draft = ""
        #expect(session.estimatedContextTokens == baseline)
    }

    @Test
    func selectedModelEnablesBuiltInComputerUseWhenGliderIsOff() {
        let modelID = UUID()
        let endpoint = AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:11434/v1")
        let configuration = AIAgentLocalModel(id: modelID, name: "Local", endpoint: endpoint, modelName: "vision-test")
        let state = AIAgentState(localModels: [configuration])
        let model = AgentChatModel(reference: .local(modelID), name: "vision-test", endpoint: endpoint.baseURL,
                                   accountID: nil, protocolKind: .openAICompatible)
        func route(orbit: Bool = true, enabled: Bool = false, configured: Bool = false,
                   in current: AIAgentState) -> AgentComputerUse? {
            AgentComputerUse.route(isOrbit: orbit, model: model, state: current,
                                   gliderEnabled: enabled, gliderConfigured: configured)
        }
        #expect(route(in: state) == .builtIn(model))
        #expect(route(orbit: false, in: state) == nil)
        #expect(route(enabled: true, in: state) == nil)
        #expect(route(enabled: true, configured: true, in: state) == .glider)
        #expect(route(orbit: false, enabled: true, configured: true, in: state) == .glider)
        let disabled = AIAgentLocalModel(id: modelID, name: "Off", endpoint: endpoint, modelName: "vision-test", isEnabled: false)
        #expect(route(in: AIAgentState(localModels: [disabled])) == nil)
        let moved = AIAgentLocalModel(id: modelID, name: "Other", endpoint: .init(name: "Other", baseURL: "https://other.invalid"),
                                      modelName: "vision-test")
        #expect(route(in: AIAgentState(localModels: [moved])) == nil)
    }

    @Test(arguments: ["allow", "deny", "changed", "stop", "secure", "full"])
    func computerUseReviewsSensitiveStepsInTheOriginatingBot(decision: String) async throws {
        let chat = AgentChatSession(model: Self.sampleModel)
        chat.bot = OrbitBot()
        chat.permissionMode = decision == "full" ? .fullAccess : .autoApprove
        chat.draft = "Choose item"
        var performed = 0
        var identity = 1
        var finished = false
        let session = GlideSession(runtime: {
            GlideRuntime(capture: { Data([1]) }, plan: { messages in
                #expect(messages.last?.jpeg == Data([1]))
                return performed > 0 ? #"["done","Ready",false]"# : #"["press","Select item",true,1]"#
            }, target: { _ in
                GlideTarget(pid: 1, label: "Item", requiresReview: true, identity: CFHashCode(identity))
            }, perform: { _ in performed += 1 }, finish: { finished = true }, sleep: { _ in })
        }, highlight: { _ in })
        defer { chat.stop(); session.stop() }
        chat.send(locale: .current, allowsMacControl: true, usesBuiltInComputerUse: true, complete: { _, _, _, tools in
            guard tools?.rounds.isEmpty == true else { return AIChatResponse(content: "Result") }
            let call = try makeCall(id: "step", name: .operateMac, input: "Choose item")
            return AIChatResponse(content: "", toolCalls: [call])
        }, createNote: { _ in false }, operateMac: { input, auto in
            await AgentComputerUse.run(input, in: session, reviewingIn: chat, autoApproveSteps: auto)
        })
        let running = try #require(chat.run)
        #expect(chat.usesBuiltInComputerUse)
        if decision != "full" {
            for _ in 0..<200 where chat.proposedMacAction == nil && chat.run != nil {
                try await Task.sleep(for: .milliseconds(5))
            }
            try #require(chat.proposedMacAction == "Select item")
            #expect(performed == 0)
            let busy = await AgentComputerUse.run("Other", in: session, reviewingIn: AgentChatSession(), autoApproveSteps: true)
            #expect(!busy.succeeded)
            switch decision {
            case "stop": chat.stop()
            case "secure": session.stopForSecureInput()
            case "deny": chat.decideMacAction(allow: false)
            case "changed":
                // First drift triggers one re-observation; a second drift fails closed without performing the action.
                identity += 1
                chat.decideMacAction(allow: true)
                for _ in 0..<200 where chat.proposedMacAction == nil && chat.run != nil {
                    try await Task.sleep(for: .milliseconds(5))
                }
                try #require(chat.proposedMacAction == "Select item")
                #expect(performed == 0)
                identity += 1
                chat.decideMacAction(allow: true)
            default:
                chat.decideMacAction(allow: true)
            }
        }
        await running.value
        let allowed = decision == "allow" || decision == "full"
        #expect(performed == (allowed ? 1 : 0))
        #expect(chat.proposedMacAction == nil && session.phase == .idle && finished)
        if decision == "stop" {
            #expect(chat.turns.isEmpty && chat.draft == "Choose item")
        } else {
            #expect(chat.turns.last?.results.first?.failed == !allowed)
        }
    }

    @Test
    func aModelCannotCallComputerUseWhenItWasNotOffered() async {
        let chat = AgentChatSession(model: Self.sampleModel)
        chat.permissionMode = .fullAccess
        chat.draft = "hello"
        chat.send(locale: .current, complete: { _, _, _, _ in
            AIChatResponse(content: "", toolCalls: [try makeCall(id: "unexpected", name: .operateMac, input: "Open Finder")])
        }, createNote: { _ in false }, operateMac: { _, _ in
            Issue.record("Unexpected computer use")
            return (false, "")
        })
        await chat.run?.value
        #expect(chat.turns.last?.failure == .request)
        #expect(chat.turns.last?.results.isEmpty == true)
    }

    @Test
    func computerActionsRunAutomaticallyWhenAvailable() async throws {
        let desktop = AgentChatSession(model: Self.sampleModel)
        desktop.permissionMode = .fullAccess
        desktop.draft = "Open Finder and select Downloads"
        var computerActions = [String]()
        desktop.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: true,
            complete: { _, instructions, _, tools in
                #expect(instructions.contains("Use operate_mac automatically whenever completing"))
                #expect(tools?.enabledNames.contains(.operateMac) == true)
                guard tools?.rounds.isEmpty == true else { return AIChatResponse(content: "Downloads is selected") }
                return AIChatResponse(content: "", toolCalls: [
                    try makeCall(id: "computer-1", name: .operateMac, input: "Open Finder and select Downloads")
                ])
            },
            createNote: { _ in false },
            operateMac: { instruction, autoApproveSteps in
                computerActions.append(instruction)
                #expect(autoApproveSteps)
                return (true, "Downloads is selected")
            }
        )
        await desktop.run?.value
        #expect(computerActions == ["Open Finder and select Downloads"])
        #expect(desktop.turns.last?.answer == "Downloads is selected")
        #expect(desktop.turns.last?.results.first?.name == .operateMac)

        let unavailable = AgentChatSession(model: Self.sampleModel)
        unavailable.draft = "Open Finder"
        unavailable.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: false,
            complete: { _, instructions, _, tools in
                #expect(!instructions.contains("Use operate_mac automatically whenever completing"))
                #expect(tools?.enabledNames.contains(.operateMac) == false)
                return AIChatResponse(content: "I cannot control the computer without Glider.")
            },
            createNote: { _ in false }
        )
        await unavailable.run?.value
        #expect(unavailable.turns.last?.answer == "I cannot control the computer without Glider.")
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
    func lumaPersistsChatsArchivesFoldersAutomationsAndLegacyMigrationInSQLite() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("luma-sqlite-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // First verify one-time migration from legacy sessions.json into sessions.sqlite without altering the backup.
        let legacyURL = dir.appendingPathComponent("sessions.json")
        let sqliteURL = dir.appendingPathComponent("sessions.sqlite")
        let legacyPlugin = AgentChatPlugin(defaults: defaults, storageURL: legacyURL)
        legacyPlugin.selected.model = Self.sampleModel
        legacyPlugin.rename(legacyPlugin.selected, to: "Legacy Chat")
        legacyPlugin.move(legacyPlugin.selected, to: dir.appendingPathComponent("Folder"))
        legacyPlugin.flushPendingChanges()
        let backupBytes = try Data(contentsOf: legacyURL)

        let plugin = AgentChatPlugin(defaults: defaults, storageURL: sqliteURL)
        #expect(!plugin.storageFailed)
        #expect(plugin.selected.title == "Legacy Chat")
        #expect(plugin.projects.count == 1)
        #expect(try Data(contentsOf: sqliteURL).prefix(16) == Data("SQLite format 3\0".utf8))
        let attrs = try FileManager.default.attributesOfItem(atPath: sqliteURL.path)
        #expect(attrs[.posixPermissions] as? Int == 0o600)
        #expect(try Data(contentsOf: legacyURL) == backupBytes)

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        plugin.upsertAutomation(.init(name: "Once", prompt: "P1", schedule: .once(now.addingTimeInterval(600))), now: now)
        plugin.upsertAutomation(.init(name: "Interval", prompt: "P2", schedule: .intervalMinutes(30)), now: now)
        plugin.upsertAutomation(.init(name: "Daily", prompt: "P3", schedule: .daily(hour: 9, minute: 15)), now: now)
        plugin.upsertAutomation(.init(name: "Weekly", prompt: "P4", schedule: .weekly(weekdays: [2, 6], hour: 18, minute: 0)), now: now)

        let secretChat = plugin.selected
        secretChat.draft = "sensitive-luma-secret"
        plugin.archive(secretChat)
        plugin.flushPendingChanges()

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: sqliteURL)
        #expect(!reloaded.storageFailed)
        #expect(reloaded.archived.first?.title == "Legacy Chat")
        #expect(reloaded.archived.first?.draft == "sensitive-luma-secret")
        #expect(reloaded.projects.count == 1)
        #expect(reloaded.automations.count == 4)
        #expect(reloaded.automations.map(\.name) == ["Once", "Interval", "Daily", "Weekly"])

        // Deleting erases content from the SQLite file immediately under secure_delete=ON.
        let archived = try #require(reloaded.archived.first)
        reloaded.remove(archived)
        reloaded.flushPendingChanges()
        let dbBytes = try Data(contentsOf: sqliteURL)
        #expect(dbBytes.range(of: Data("sensitive-luma-secret".utf8)) == nil)

        // Corrupt SQLite files are never overwritten.
        let corruptURL = dir.appendingPathComponent("corrupt.sqlite")
        try Data("not-sqlite".utf8).write(to: corruptURL)
        let corrupt = AgentChatPlugin(defaults: defaults, storageURL: corruptURL)
        corrupt.newChat(model: nil)
        corrupt.flushPendingChanges()
        #expect(corrupt.storageFailed)
        #expect(try Data(contentsOf: corruptURL) == Data("not-sqlite".utf8))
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
        #expect(options.newChatHotkey == VoiceInputHotkeyPreset(
            keyCode: 45, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "N"
        ))

        let custom = VoiceInputHotkeyPreset(keyCode: 21, carbonModifiers: 0x0100 | 0x0200, keyDisplayName: "4")
        options.newChatHotkey = custom
        let restored = try JSONDecoder().decode(AgentChatPlugin.Options.self, from: JSONEncoder().encode(options))
        #expect(restored.newChatHotkey == custom)
    }

    @Test @MainActor
    func lumaSettingsViewRendersShortcutCardCompactly() throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults)
        let card = LumaSettingsView(plugin: plugin).shortcutCard
            .environment(\.locale, AppLanguage.simplifiedChinese.locale)
            .frame(width: 658)
        let height = NSHostingView(rootView: card).fittingSize.height
        #expect((88...132).contains(height))
    }

    @Test(arguments: [AppLanguage.simplifiedChinese, .arabic]) @MainActor
    func lumaSettingsShortcutLabelVerticallyAlignsWithRecorder(language: AppLanguage) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults)
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let host = NSHostingView(
            rootView: LumaSettingsView(plugin: plugin).shortcutCard
                .environment(\.locale, language.locale)
                .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
                .frame(width: 658)
        )
        let panel = NSPanel(
            contentRect: CGRect(x: -10000, y: 0, width: 658, height: 160),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        panel.isReleasedWhenClosed = false
        panel.contentView = host
        defer { panel.contentView = nil; panel.close() }
        await settle(host)

        func textFrame(_ title: String) throws -> CGRect {
            let item = try #require(elements(host).first {
                read($0, "accessibilityLabel") as? String == title ||
                    read($0, "accessibilityValue") as? String == title
            } as? any NSAccessibilityElementProtocol, "Missing text element: \(title)")
            return item.accessibilityFrame()
        }
        func recorders(in view: NSView) -> [HotkeyRecorderButton] {
            var matches: [HotkeyRecorderButton] = []
            if let button = view as? HotkeyRecorderButton { matches.append(button) }
            for subview in view.subviews { matches.append(contentsOf: recorders(in: subview)) }
            return matches
        }

        let shortcutFrame = try textFrame(AppLocalization.string("快捷键", locale: language.locale))
        let newChatFrame = try textFrame(AppLocalization.string("新建对话", locale: language.locale))
        let recorder = try #require(recorders(in: host).first)
        let recorderFrame = panel.convertToScreen(recorder.convert(recorder.bounds, to: nil))

        #expect(abs(shortcutFrame.midY - newChatFrame.midY) <= 1.5,
                "shortcut midY \(shortcutFrame.midY) vs sublabel midY \(newChatFrame.midY)")
        #expect(abs(shortcutFrame.midY - recorderFrame.midY) <= 1.5,
                "shortcut midY \(shortcutFrame.midY) vs recorder midY \(recorderFrame.midY)")
    }

    @Test
    func lumaSessionRowsShowTitlesFoldersAndRunningAnimationWithoutModelNames() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let source = try String(
            contentsOf: root.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatView.swift"),
            encoding: .utf8
        )
        let start = try #require(source.range(of: "struct AgentChatRow: View"))
        let end = try #require(source[start.upperBound...].range(of: "private struct AgentChatPendingAttachment"))
        let row = String(source[start.lowerBound..<end.lowerBound])

        #expect(row.contains("chat.title"))
        #expect(row.contains(#"Image(systemName: "folder")"#))
        #expect(row.contains("AgentChatRunningIndicator()"))
        #expect(!row.contains("chat.model?.name"))
        #expect(!row.contains(#"Image(systemName: "bubble.left")"#))
    }

    @Test
    func composerMenuPopupLeavesClearGapBelowTriggerAndMatchesPillGeometry() {
        #expect(AgentComposerMenuLayout.pillHeight == 24)
        #expect(AgentComposerMenuLayout.cornerRadius == AgentComposerMenuLayout.pillHeight / 2)
        #expect(AgentComposerMenuLayout.popupGap >= 6)

        let single: [AgentComposerMenuItem] = [
            .item(title: "Local · qwen", symbol: "cpu", isSelected: true) {},
        ]
        #expect(AgentComposerMenuLayout.contentHeight(for: single) == AgentComposerMenuLayout.pillHeight)

        let multi: [AgentComposerMenuItem] = [
            .item(title: "Alpha", symbol: "cpu", isSelected: true) {},
            .divider,
            .item(title: "Beta", symbol: "shield", isSelected: false) {},
        ]
        #expect(AgentComposerMenuLayout.dividerHeight == 9)
        #expect(
            AgentComposerMenuLayout.contentHeight(for: multi) == 57
        )
        #expect(AgentComposerMenuLayout.contentHeight(for: []) == 0)

        let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let anchor = CGRect(x: 200, y: 300, width: 120, height: AgentComposerMenuLayout.pillHeight)
        let singleHeight = AgentComposerMenuLayout.contentHeight(for: single)
        let ltr = AgentComposerMenuLayout.popupFrame(
            anchorScreenFrame: anchor,
            contentSize: CGSize(width: 210, height: singleHeight),
            visibleScreenFrame: screen,
            isRightToLeft: false
        )
        #expect(ltr.minX == anchor.minX)
        #expect(ltr.height == AgentComposerMenuLayout.pillHeight)
        #expect(anchor.minY - ltr.maxY == AgentComposerMenuLayout.popupGap)
        #expect(ltr.width == 210)

        let rtl = AgentComposerMenuLayout.popupFrame(
            anchorScreenFrame: anchor,
            contentSize: CGSize(width: 210, height: singleHeight),
            visibleScreenFrame: screen,
            isRightToLeft: true
        )
        #expect(rtl.maxX == anchor.maxX)
        #expect(anchor.minY - rtl.maxY == AgentComposerMenuLayout.popupGap)

        let clampedWidth = AgentComposerMenuLayout.popupFrame(
            anchorScreenFrame: CGRect(x: 900, y: 300, width: 80, height: AgentComposerMenuLayout.pillHeight),
            contentSize: CGSize(width: 500, height: singleHeight),
            visibleScreenFrame: screen,
            isRightToLeft: false
        )
        #expect(clampedWidth.width == AgentComposerMenuLayout.maximumPopupWidth)
        #expect(clampedWidth.maxX == screen.maxX - AgentComposerMenuLayout.screenMargin)

        let nearBottomAnchor = CGRect(x: 200, y: 10, width: 120, height: AgentComposerMenuLayout.pillHeight)
        let flippedAbove = AgentComposerMenuLayout.popupFrame(
            anchorScreenFrame: nearBottomAnchor,
            contentSize: CGSize(width: 180, height: singleHeight),
            visibleScreenFrame: screen,
            isRightToLeft: false
        )
        #expect(flippedAbove.minY == nearBottomAnchor.maxY + AgentComposerMenuLayout.popupGap)
    }

    @Test
    func composerDropdownOpensGlassPanelMatchesPillHeightAndSupportsKeyboardAndSelection() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults, isOrbit: false)
        plugin.options.enabled = true
        let chat = plugin.selected
        let store = AIAgentStore(
            storageURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite),
            secretStore: MemorySecretStore(), persistenceDelay: 0, persistenceWriter: { _, _ in }
        )
        store.upsertLocalModel(AIAgentLocalModel(
            id: UUID(), name: "Local", endpoint: AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:11434/v1"),
            modelName: "qwen/qwen3.5-9b"
        ))
        var transientWindow: NSWindow?
        let locale = AppLanguage.simplifiedChinese.locale
        let pane = AgentChatPane(plugin: plugin, chat: chat, store: store, submit: { _ in },
                                 copyAnswer: { _ in }, selectModel: { _ in }, archive: {}, delete: {})
            .environment(\.locale, locale)
            .environment(\.islandTransientWindowChanged) { _, window, _ in
                transientWindow = window
            }
            .frame(width: 584, height: 396)
        let host = NSHostingView(rootView: pane)
        let window = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 584, height: 396),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        window.orderFront(nil)
        defer {
            window.contentView = nil
            window.close()
        }
        await settle(host)

        func menuButtons(in view: NSView) -> [AgentComposerMenuButton] {
            var found: [AgentComposerMenuButton] = []
            if let button = view as? AgentComposerMenuButton { found.append(button) }
            for subview in view.subviews { found.append(contentsOf: menuButtons(in: subview)) }
            return found
        }

        let model = try #require(chat.model)
        let buttons = menuButtons(in: host)
        let modelButton = try #require(buttons.first { $0.accessibilityHelp() == model.title(locale: locale) })
        let effortButton = try #require(buttons.first { $0.accessibilityHelp() == AppLocalization.text("思考强度") })

        modelButton.performClick(nil)
        let modelPanel = try #require(modelButton.popupPanel)
        defer { modelButton.closeMenu() }
        let modelAnchor = window.convertToScreen(modelButton.convert(modelButton.bounds, to: nil))
        #expect(modelPanel.isVisible)
        #expect(modelPanel.frame.height == AgentComposerMenuLayout.pillHeight)
        #expect(abs((modelAnchor.minY - modelPanel.frame.maxY) - AgentComposerMenuLayout.popupGap) < 0.5)
        #expect(modelPanel.frame.width >= modelAnchor.width)
        #expect(transientWindow === modelPanel)

        #expect(modelButton.handleKeyCode(kVK_Escape))
        #expect(modelButton.popupPanel == nil)
        #expect(transientWindow == nil)

        effortButton.performClick(nil)
        let effortPanel = try #require(effortButton.popupPanel)
        defer { effortButton.closeMenu() }
        #expect(effortPanel.frame.height == AgentComposerMenuLayout.pillHeight * 2)
        #expect(effortButton.handleKeyCode(kVK_DownArrow))
        #expect(effortButton.handleKeyCode(kVK_DownArrow))
        #expect(effortButton.handleKeyCode(kVK_Return))
        #expect(chat.thinkingDisabled)
        #expect(effortButton.popupPanel == nil)
        #expect(transientWindow == nil)
    }

    @Test
    func effortIconTransitionAndSidebarSelectionContract() {
        #expect(AgentChatPane.effortSymbol(thinkingDisabled: false) == "lightbulb")
        #expect(AgentChatPane.effortSymbol(thinkingDisabled: true) == "lightbulb.slash")
        #expect(!AgentChatView.usesHorizontalSlideTransition)

        let pinnedID = UUID()
        let otherID = UUID()
        #expect(!AgentChatSidebar.usesAccentSelectionGlow(isOrbit: true, selectedID: pinnedID, pinnedBotID: pinnedID))
        #expect(AgentChatSidebar.usesAccentSelectionGlow(isOrbit: true, selectedID: otherID, pinnedBotID: pinnedID))
        #expect(AgentChatSidebar.usesAccentSelectionGlow(isOrbit: false, selectedID: pinnedID, pinnedBotID: pinnedID))

        #expect(AgentChatSidebar.focusDepth(rowIndex: 2, focusedIndex: 2) == 0)
        #expect(AgentChatSidebar.focusDepth(rowIndex: 4, focusedIndex: 2) == 0.5)
        #expect(AgentChatSidebar.focusDepth(rowIndex: 8, focusedIndex: 2) == 1.0)
        #expect(AgentChatSidebar.focusDepth(rowIndex: 2, focusedIndex: nil) == 0)
    }

    @Test
    func lumaRealMultiTurnConversationToolsForkAndPersistenceFlow() async throws {
        final class LoopbackState: @unchecked Sendable {
            let lock = NSLock()
            var callCount = 0
            var bodies: [[String: Any]] = []
            func next(body: [String: Any]) -> (Int, [String: Any]) {
                lock.withLock {
                    bodies.append(body)
                    callCount += 1
                    return (callCount, body)
                }
            }
            func reset() {
                lock.withLock {
                    callCount = 0
                    bodies.removeAll()
                }
            }
        }
        final class LumaLoopbackProtocol: URLProtocol, @unchecked Sendable {
            static let state = LoopbackState()
            override class func canInit(with request: URLRequest) -> Bool {
                request.url?.host == "127.0.0.1" && request.url?.port == 18441
            }
            override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
            override func startLoading() {
                do {
                    let stream = try #require(request.httpBodyStream ?? request.httpBody.map(InputStream.init(data:)))
                    stream.open()
                    defer { stream.close() }
                    let body = try #require(JSONSerialization.jsonObject(with: stream) as? [String: Any])
                    let (step, _) = Self.state.next(body: body)
                    let message: [String: Any]
                    switch step {
                    case 1:
                        message = [
                            "role": "assistant",
                            "tool_calls": [
                                ["id": "c1", "type": "function", "function": ["name": "current_time", "arguments": #"{"input":"Asia/Shanghai"}"#]],
                                ["id": "c2", "type": "function", "function": ["name": "update_tasks", "arguments": #"{"input":"[x] Plan\n[ ] Verify"}"#]],
                            ],
                        ]
                    case 2:
                        message = [
                            "role": "assistant",
                            "tool_calls": [
                                ["id": "c3", "type": "function", "function": ["name": "create_note", "arguments": #"{"input":"Daily Note"}"#]],
                            ],
                        ]
                    case 3:
                        message = ["role": "assistant", "content": "All done"]
                    default:
                        message = ["role": "assistant", "content": "Summary ready"]
                    }
                    let payload: [String: Any] = ["choices": [["message": message]]]
                    let data = try JSONSerialization.data(withJSONObject: payload)
                    let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
                                                   headerFields: ["Content-Type": "application/json"])!
                    client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
                    client?.urlProtocol(self, didLoad: data)
                    client?.urlProtocolDidFinishLoading(self)
                } catch {
                    client?.urlProtocol(self, didFailWithError: error)
                }
            }
            override func stopLoading() {}
        }

        LumaLoopbackProtocol.state.reset()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [LumaLoopbackProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: config))

        let suite = UUID().uuidString
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: dir) }
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let storageURL = dir.appendingPathComponent("sessions.json")
        let plugin = AgentChatPlugin(defaults: defaults, storageURL: storageURL, isOrbit: false)
        plugin.options.enabled = true
        let endpoint = AIEndpoint(name: "Loopback", baseURL: "http://127.0.0.1:18441/v1", isEnabled: true)
        let model = AgentChatModel(
            reference: .local(UUID()),
            name: "qwen-loopback",
            endpoint: endpoint.baseURL,
            accountID: nil,
            protocolKind: .openAICompatible
        )
        let chat = plugin.selected
        chat.model = model

        var createdNotes: [String] = []
        chat.draft = "Check time, update tasks, and save a note"
        chat.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: false,
            complete: { _, instructions, messages, tools in
                try await client.complete(
                    endpoint: endpoint,
                    protocolKind: .openAICompatible,
                    model: model.name,
                    systemPrompt: instructions,
                    messages: messages,
                    localInference: true,
                    tools: tools
                )
            },
            createNote: { text in
                createdNotes.append(text)
                return true
            }
        )
        for _ in 0..<200 where chat.proposedNote == nil {
            try await Task.sleep(for: .milliseconds(5))
        }
        #expect(chat.proposedNote == "Daily Note")
        chat.decideNote(allow: true)
        await chat.run?.value

        #expect(chat.turns.count == 1)
        #expect(chat.turns[0].answer == "All done")
        #expect(chat.turns[0].results.map(\.name) == [.currentTime, .updateTasks, .createNote])
        #expect(chat.turns[0].results.allSatisfy { !$0.failed })
        #expect(chat.steps.map(\.title) == ["Plan", "Verify"])
        #expect(createdNotes == ["Daily Note"])

        // Turn 2 must include Turn 1's question and final answer in history.
        chat.draft = "Summarize"
        chat.send(
            locale: AppLanguage.english.locale,
            allowsMacControl: false,
            complete: { _, instructions, messages, tools in
                try await client.complete(
                    endpoint: endpoint,
                    protocolKind: .openAICompatible,
                    model: model.name,
                    systemPrompt: instructions,
                    messages: messages,
                    localInference: true,
                    tools: tools
                )
            },
            createNote: { _ in false }
        )
        await chat.run?.value
        #expect(chat.turns.count == 2)
        #expect(chat.turns[1].answer == "Summary ready")
        let capturedTurn2 = LumaLoopbackProtocol.state.lock.withLock { LumaLoopbackProtocol.state.bodies[3] }
        let wireMessages = try #require(capturedTurn2["messages"] as? [[String: Any]])
        #expect(wireMessages.contains { ($0["role"] as? String) == "assistant" && ($0["content"] as? String) == "All done" })
        let turn1Tools = try #require(LumaLoopbackProtocol.state.lock.withLock {
            LumaLoopbackProtocol.state.bodies[0]["tools"] as? [[String: Any]]
        })
        let toolNames = turn1Tools.compactMap { ($0["function"] as? [String: Any])?["name"] as? String }
        #expect(toolNames.contains("current_time"))
        #expect(toolNames.contains("create_note"))
        #expect(!toolNames.contains("update_memory"))

        plugin.fork(chat, through: chat.turns[0].id, locale: AppLanguage.english.locale)
        let forkedID = plugin.selected.id
        #expect(plugin.selected.turns.count == 1)
        plugin.archive(chat)
        #expect(plugin.archived.contains { $0.id == chat.id })
        plugin.unarchive(chat)
        #expect(plugin.sessions.contains { $0.id == chat.id })
        plugin.flushPendingChanges()

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: storageURL, isOrbit: false)
        #expect(reloaded.sessions.contains { $0.id == forkedID && $0.turns.count == 1 })
        #expect(reloaded.sessions.contains { $0.id == chat.id && $0.turns.count == 2 && $0.steps.count == 2 })
    }

    @Test(.serialized, arguments: [false, true], [AppLanguage.simplifiedChinese, .english, .arabic])
    func chatComposerLayout(isOrbit: Bool, language: AppLanguage) async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults, isOrbit: isOrbit)
        plugin.options.enabled = true
        let chat = plugin.selected
        let store = AIAgentStore(
            storageURL: FileManager.default.temporaryDirectory.appendingPathComponent(suite),
            secretStore: MemorySecretStore(), persistenceDelay: 0, persistenceWriter: { _, _ in }
        )
        store.upsertLocalModel(AIAgentLocalModel(
            id: UUID(), name: "Local", endpoint: AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:11434/v1"),
            modelName: "qwen/qwen3.5-9b-extended-model-name-with-a-long-suffix"
        ))
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        let locale = language.locale
        let previousLanguage = UserDefaults.standard.string(forKey: AppLocalization.defaultsKey)
        UserDefaults.standard.set(language.rawValue, forKey: AppLocalization.defaultsKey)
        defer {
            if let previousLanguage { UserDefaults.standard.set(previousLanguage, forKey: AppLocalization.defaultsKey) }
            else { UserDefaults.standard.removeObject(forKey: AppLocalization.defaultsKey) }
        }
        let pane = AgentChatPane(plugin: plugin, chat: chat, store: store, submit: { session in
            session.send(locale: locale, complete: { _, _, _, _ in
                AIChatResponse(content: String(repeating: "Short line\n", count: 24))
            }, createNote: { _ in false })
        }, copyAnswer: { _ in }, selectModel: { _ in }, archive: {}, delete: {})
        let bounds = NSRect(x: -10000, y: 0, width: 584, height: 396)
        let host = NSHostingView(rootView: pane.environment(\.locale, locale)
            .environment(\.layoutDirection, language.isRightToLeft ? .rightToLeft : .leftToRight)
            .frame(width: bounds.width, height: bounds.height))
        let window = NSWindow(contentRect: bounds, styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        func layout(_ text: String) async {
            chat.draft = text
            await settle(host)
        }
        func frame(_ name: String, key: String = "accessibilityLabel") throws -> CGRect {
            let item = try #require(elements(host).first { read($0, key) as? String == name }
                as? any NSAccessibilityElementProtocol, "Missing control: \(name)")
            return item.accessibilityFrame()
        }
        func field() throws -> CGRect {
            try frame(NSAccessibility.Role.textField.rawValue, key: "accessibilityRole")
        }
        func helpFrame(_ value: String) throws -> CGRect {
            let item = try #require(elements(host).first { read($0, "accessibilityHelp") as? String == value }
                as? any NSAccessibilityElementProtocol, "Missing help control: \(value)")
            return item.accessibilityFrame()
        }
        func input(in view: NSView) -> NSTextField? {
            if let field = view as? NSTextField, field.isEditable { return field }
            return view.subviews.lazy.compactMap { input(in: $0) }.first
        }

        await layout("")
        let send = try frame(AppLocalization.text("发送"))
        let model = try #require(chat.model)
        let menu = try helpFrame(model.title(locale: locale))
        let empty = try field()
        #expect(!elements(host).contains { read($0, "accessibilityLabel") as? String == AppLocalization.text("交给 Glider") })
        #expect(!elements(host).contains { read($0, "accessibilityLabel") as? String == AppLocalization.string("帮我列一份周报准备清单", locale: locale) })
        #expect(!elements(host).contains { read($0, "accessibilityLabel") as? String == AppLocalization.string("如何更改 Zisla 的界面语言？", locale: locale) })
        if isOrbit {
            #expect(chat.name == IslandModuleOrder.orbit.title)
            #expect(!elements(host).contains { read($0, "accessibilityLabel") as? String == AppLocalization.string("选择助手", locale: locale) })
        }
        #expect((0...6).contains(menu.minY - window.frame.minY))
        #expect(abs(empty.midY - send.midY) < 2)
        #expect((0...16).contains(send.minY - menu.maxY))
        #expect(menu.width > 60)
        let mic = try frame(AppLocalization.text("语音输入"))
        let composerControls = elements(host).compactMap { element -> CGRect? in
            guard let role = read(element, "accessibilityRole") as? String,
                  role == "AXButton" || role == "AXMenuButton" else { return nil }
            let frame = (element as? any NSAccessibilityElementProtocol)?.accessibilityFrame() ?? .zero
            return abs(frame.midY - send.midY) < 14 ? frame : nil
        }
        #expect(composerControls.contains { language.isRightToLeft ? $0.minX > send.maxX : $0.maxX < empty.minX })
        #expect(abs(send.midX - mic.midX) < 36)
        #expect(abs(mic.midY - send.midY) < 2)

        await layout("One line")
        #expect(try field().height == empty.height)
        await layout(String(repeating: "自动换行", count: 16))
        let wrapped = try field()
        #expect(wrapped.height > empty.height)
        await layout("1\n2\n3\n4\n5")
        let five = try field()
        #expect(abs(five.height - 5 * empty.height) <= 1)

        let overflow = "1\n2\n3\n4\n5\n6\n7"
        await layout(overflow)
        let seven = try field()
        #expect(abs(seven.height - five.height) <= 1 / window.backingScaleFactor)
        let prompt = try #require(input(in: host))
        try #require(window.makeFirstResponder(prompt))
        let editor = try #require(prompt.currentEditor() as? NSTextView)
        #expect(editor.string == overflow)
        editor.scrollRangeToVisible(NSRange(location: 0, length: 1))
        let first = editor.visibleRect.intersection(editor.bounds)
        editor.scrollRangeToVisible(NSRange(location: overflow.utf16.count - 1, length: 1))
        let last = editor.visibleRect.intersection(editor.bounds)
        #expect(last.minY > first.minY && last.maxY == editor.bounds.maxY)
        #expect(chat.draft == overflow)
        editor.scrollRangeToVisible(NSRange(location: 0, length: 1))
        #expect(editor.visibleRect.intersection(editor.bounds).minY == editor.bounds.minY)
        #expect(chat.draft == overflow)
        window.makeFirstResponder(nil)
        await layout("")
        #expect(try field() == empty)

        await layout("Follow-up")
        try pressButton(AppLocalization.text("发送"), in: host)
        await chat.run?.value
        #expect(chat.turns.map(\.question) == ["Follow-up"])
        await layout(overflow)
        let nextPrompt = try field()
        let nextMenu = try helpFrame(model.title(locale: locale))
        #expect(nextPrompt == seven)
        #expect(nextMenu.minY == menu.minY)

        chat.draft = "Keep my draft"
        store.state = AIAgentState()
        await settle(host)
        #expect(!prompt.isEnabled)
        #expect(chat.draft == "Keep my draft")
        let chooser = try #require(elements(host).first { read($0, "accessibilityHelp") as? String == model.title(locale: locale) })
        #expect(read(chooser, "isAccessibilityEnabled") as? Bool == false)
    }

    private func settle(_ host: NSView) async {
        for _ in 0..<3 {
            host.layoutSubtreeIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    private func read(_ object: NSObject, _ key: String) -> Any? {
        object.responds(to: NSSelectorFromString(key)) ? object.value(forKey: key) : nil
    }

    private func elements(_ root: NSObject) -> [NSObject] {
        [root] + (read(root, "accessibilityChildren") as? [NSObject] ?? []).flatMap(elements)
    }

    private func buttons(_ title: String, in root: NSObject) -> [NSObject] {
        elements(root).filter {
            read($0, "accessibilityRole") as? String == NSAccessibility.Role.button.rawValue &&
                read($0, "accessibilityLabel") as? String == title
        }
    }

    private func pressButton(_ title: String, in host: NSView) throws {
        let element = try #require(buttons(title, in: host).first)
        let action = NSSelectorFromString("accessibilityPerformPress")
        try #require(element.responds(to: action))
        element.performSelector(onMainThread: action, with: nil, waitUntilDone: true)
    }

    @Test
    func inIslandGlassDialogOverlayAndArchivedChatsAvoidNSAlert() async throws {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let fileManager = FileManager.default
        for subdir in ["Sources/Zisla/Plugins/AgentChat", "Sources/Zisla/Plugins/Orbit"] {
            let dir = packageRoot.appendingPathComponent(subdir)
            let files = try fileManager.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
                .filter { $0.pathExtension == "swift" }
            for file in files {
                let source = try String(contentsOf: file, encoding: .utf8)
                #expect(!source.contains("NSAlert"), "\(file.lastPathComponent) must not use system NSAlert")
            }
        }

        let dialogSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatView.swift"),
            encoding: .utf8
        )
        #expect(!dialogSource.contains("Color.black.opacity(0.42)"), "Dialog overlay must not dim the island with a rectangular scrim")
        let automationsSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatAutomationsView.swift"),
            encoding: .utf8
        )
        #expect(automationsSource.contains(#"Image(systemName: "clock")"#))
        #expect(!automationsSource.contains("clock.arrow.circlepath"))
        let sidebarSource = try String(
            contentsOf: packageRoot.appendingPathComponent("Sources/Zisla/Plugins/AgentChat/AgentChatSidebar.swift"),
            encoding: .utf8
        )
        #expect(sidebarSource.contains(#"Image(systemName: "clock")"#))
        #expect(sidebarSource.contains(#"Image(systemName: "clock.arrow.circlepath")"#))
        #expect(!dialogSource.contains(".archiveChat("))
        #expect(dialogSource.contains(".accessibilityAddTraits(.isButton)"))
        #expect(dialogSource.contains("AgentChatDialogGlassSurface"))
        #expect(dialogSource.contains("AgentChatDialogGlassButtonBackground"))
        #expect(dialogSource.contains("isBlockedByDialog: activeDialog != nil"))
        #expect(dialogSource.contains("(focused && !isBlockedByDialog)"))

        let locale = AppLanguage.simplifiedChinese.locale
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }

        func hostDialog(_ request: AgentChatDialogRequest, dismiss: @escaping () -> Void) -> (NSWindow, NSHostingView<AnyView>) {
            let host = NSHostingView(rootView: AnyView(
                AgentChatDialogOverlay(request: request, dismiss: dismiss)
                    .environment(\.locale, locale)
                    .frame(width: 600, height: 320)
            ))
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 320), styleMask: .borderless,
                                  backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            return (window, host)
        }

        // Delete confirmations run through native NSAlert via AgentChatDeleteAlert.
        var confirmed = 0
        #expect(!AgentChatDeleteAlert.confirm(
            AgentChatDialogRequest(kind: .deleteChat(title: "Release review", isOrbit: true) { confirmed += 1 }),
            locale: locale
        ) { _ in .alertSecondButtonReturn })
        #expect(confirmed == 0)
        #expect(AgentChatDeleteAlert.confirm(
            AgentChatDialogRequest(kind: .deleteChat(title: "Release review", isOrbit: true) { confirmed += 1 }),
            locale: locale
        ) { _ in .alertFirstButtonReturn })
        #expect(confirmed == 1)

        var batchDeleted = 0
        #expect(!AgentChatDeleteAlert.confirm(
            AgentChatDialogRequest(kind: .batchDeleteChats(count: 3, preview: "A, B, C") { batchDeleted += 1 }),
            locale: locale
        ) { _ in .alertSecondButtonReturn })
        #expect(batchDeleted == 0)
        #expect(AgentChatDeleteAlert.confirm(
            AgentChatDialogRequest(kind: .batchDeleteChats(count: 3, preview: "A, B, C") { batchDeleted += 1 }),
            locale: locale
        ) { _ in .alertFirstButtonReturn })
        #expect(batchDeleted == 1)

        // Group name dialog: duplicate name disables Save and shows duplicate warning.
        var savedGroup: String?
        let groupTuple = hostDialog(
            AgentChatDialogRequest(kind: .groupName(
                titleKey: "新建分组",
                initial: "work",
                existingGroups: ["Work"],
                excluding: nil
            ) { savedGroup = $0 }),
            dismiss: {}
        )
        defer { groupTuple.0.contentView = nil; groupTuple.0.close() }
        for _ in 0..<8 {
            groupTuple.1.layoutSubtreeIfNeeded()
            groupTuple.1.displayIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            if buttons(AppLocalization.string("保存", locale: locale), in: groupTuple.1).count == 1 { break }
        }
        let saveButton = try #require(buttons(AppLocalization.string("保存", locale: locale), in: groupTuple.1).first)
        #expect(read(saveButton, "isAccessibilityEnabled") as? Bool == false)
        #expect(savedGroup == nil)
        #expect(elements(groupTuple.1).contains {
            read($0, "accessibilityValue") as? String == AppLocalization.string("分组名称已存在", locale: locale)
                || read($0, "accessibilityLabel") as? String == AppLocalization.string("分组名称已存在", locale: locale)
        })

        // Valid group name trims whitespace and saves.
        let validGroupTuple = hostDialog(
            AgentChatDialogRequest(kind: .groupName(
                titleKey: "新建分组",
                initial: "  Research  ",
                existingGroups: ["Work"],
                excluding: nil
            ) { savedGroup = $0 }),
            dismiss: {}
        )
        defer { validGroupTuple.0.contentView = nil; validGroupTuple.0.close() }
        for _ in 0..<8 {
            validGroupTuple.1.layoutSubtreeIfNeeded()
            validGroupTuple.1.displayIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            if buttons(AppLocalization.string("保存", locale: locale), in: validGroupTuple.1).count == 1 { break }
        }
        try pressButton(AppLocalization.string("保存", locale: locale), in: validGroupTuple.1)
        #expect(savedGroup == "Research")

        var deletedGroup = false
        #expect(AgentChatDeleteAlert.confirm(
            AgentChatDialogRequest(kind: .deleteGroup(name: "Work") { deletedGroup = true }),
            locale: locale
        ) { _ in .alertFirstButtonReturn })
        #expect(deletedGroup)

        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let plugin = AgentChatPlugin(defaults: defaults)
        let target = plugin.selected
        target.name = "Release review"
        plugin.archive(target)
        let retained = plugin.selected

        let host = NSHostingView(rootView: ArchivedChats(plugin: plugin)
            .environment(\.locale, locale)
            .frame(width: 430, height: 240)
            .background(.white))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 430, height: 240), styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }

        for _ in 0..<12 {
            host.layoutSubtreeIfNeeded()
            host.displayIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            if buttons(AppLocalization.string("删除", locale: locale), in: host).count == 1
                && buttons(AppLocalization.string("取消归档", locale: locale), in: host).count == 1 {
                break
            }
        }
        #expect(buttons(AppLocalization.string("删除", locale: locale), in: host).count == 1)
        #expect(buttons(AppLocalization.string("取消归档", locale: locale), in: host).count == 1)
        #expect(buttons(AppLocalization.string("批量删除", locale: locale), in: host).count == 1)
        #expect(plugin.sessions.contains { $0 === retained })

        // In-island archived view: instant unarchive without confirmation and batch-delete selection.
        var capturedDialog: AgentChatDialogRequest?
        let archivedViewHost = NSHostingView(rootView: AnyView(
            AgentChatArchivedView(
                plugin: plugin,
                presentDialog: { capturedDialog = $0 },
                onBack: {}
            )
            .environment(\.locale, locale)
            .frame(width: 600, height: 320)
        ))
        let archivedWindow = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 600, height: 320), styleMask: .borderless,
                                      backing: .buffered, defer: false)
        archivedWindow.isReleasedWhenClosed = false
        archivedWindow.contentView = archivedViewHost
        defer { archivedWindow.contentView = nil; archivedWindow.close() }
        for _ in 0..<12 {
            archivedViewHost.layoutSubtreeIfNeeded()
            archivedViewHost.displayIfNeeded()
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
            if buttons(AppLocalization.string("取消归档", locale: locale), in: archivedViewHost).count == 1 { break }
        }
        try pressButton(AppLocalization.string("取消归档", locale: locale), in: archivedViewHost)
        #expect(capturedDialog == nil)
        #expect(plugin.archived.isEmpty)
        #expect(plugin.selected === target)

        // Batch delete removes archived and active chats together and keeps at least one active session.
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let storageURL = dir.appendingPathComponent("sessions.json")
        let batchSuite = UUID().uuidString
        let batchDefaults = try #require(UserDefaults(suiteName: batchSuite))
        defer { batchDefaults.removePersistentDomain(forName: batchSuite) }
        let batchPlugin = AgentChatPlugin(defaults: batchDefaults, storageURL: storageURL)
        let c1 = batchPlugin.selected
        batchPlugin.rename(c1, to: "First")
        batchPlugin.newChat(model: Self.sampleModel)
        let c2 = batchPlugin.selected
        batchPlugin.rename(c2, to: "Second")
        batchPlugin.newChat(model: Self.sampleModel)
        let c3 = batchPlugin.selected
        batchPlugin.rename(c3, to: "Third")
        batchPlugin.archive(c1)
        let c4 = AgentChatSession()
        #expect(AgentChatDialogRequest.batchDeletePreview(for: []) == nil)
        #expect(AgentChatDialogRequest.batchDeletePreview(for: [c1, c2, c3, c4]) == "First, Second, Third…")
        batchPlugin.removeMany([])
        #expect(batchPlugin.sessions.count == 2 && batchPlugin.archived.count == 1)
        batchPlugin.removeMany([c1, c2, c3])
        #expect(batchPlugin.archived.isEmpty)
        #expect(batchPlugin.sessions.count == 1)
        #expect(batchPlugin.selected.id != c1.id && batchPlugin.selected.id != c2.id && batchPlugin.selected.id != c3.id)
        let persisted = try String(contentsOf: storageURL, encoding: .utf8)
        #expect(!persisted.contains("First") && !persisted.contains("Second") && !persisted.contains("Third"))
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
        #expect(AppLocalization.string("长期记忆", locale: AppLanguage.english.locale) == "Long-term memory")
        #expect(AppLocalization.string("新建 Bot", locale: AppLanguage.english.locale) == "New bot")
        #expect(AppLocalization.string("选择头像图片", locale: AppLanguage.english.locale) == "Choose Avatar Image")
        #expect(AppLocalization.string("智能体对话", locale: AppLanguage.arabic.locale) == "دردشة الوكيل")
        #expect(AppLocalization.string("官方插件", locale: AppLanguage.arabic.locale) == "الإضافات الرسمية")
        #expect(AppLocalization.string("长期记忆", locale: AppLanguage.arabic.locale) == "الذاكرة طويلة المدى")
        #expect(AppLocalization.string("新建 Bot", locale: AppLanguage.arabic.locale) == "بوت جديد")
        #expect(AppLocalization.string("选择头像图片", locale: AppLanguage.arabic.locale) == "اختيار صورة رمزية")
    }

    private func makeCall(id: String, name: AIChatTools.Name, input: String) throws -> AIChatTools.Call {
        try AIChatTools.Call(id: id, name: name.rawValue, arguments: ["input": input])
    }

    private static let indirectKeys = [
        "智能体对话",
        SettingsSection.agentChat.subtitle,
        SettingsSection.orbit.subtitle,
        "已归档的对话",
        "删除所选 (%ld)",
        "新建分组",
        "新建分组…",
        "重命名分组",
        "删除分组",
        "删除分组？",
        "分组“%@”中的 Bot 会移回未分组，不会被删除。",
        "移动到分组",
        "移出分组",
        "所属分组",
        "分组名称",
        "未分组",
        "对话和归档保存在本机。",
        "Bot 和长期记忆保存在本机。",
        "消息、记忆和工具结果会发送给所选模型。",
        "新建 Bot",
        "长期记忆",
        "选择头像图片",
        "图片无效",
        "Bot 名称已存在",
        "无法保存 Bot",
        "无法加载助手预设",
        "删除 Bot 及其历史和记忆？",
        "允许 %@ 接收此 Bot 的历史消息和记忆？",
        "允许当前模型查看目标窗口并操作电脑？",
        "官方插件",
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

    @Test
    func nanobotActivityTracksStreamingRoundsPersistsTurnActivitiesAndRendersStates() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("luma-activity-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("sessions.sqlite")
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        // Pure helper contracts.
        #expect(AgentChatActivity.compactReasoningPreview("## Step 1\n- Check time\n\n  now") == "Step 1 Check time now")
        #expect(AgentChatActivity.formatDuration(0.42, precise: true) == "0.4s")
        #expect(AgentChatActivity.formatDuration(0.4, precise: false) == "1s")
        #expect(AgentChatActivity.formatDuration(65, precise: false) == "1m 5s")
        let pretty = AgentChatActivity.prettyFormattedInput(#"{"b":"2","a":"1"}"#)
        #expect(pretty.contains("\"a\"") && pretty.contains("\n"))
        #expect(AgentChatActivity.prettyFormattedInput("plain text") == "plain text")

        // Legacy turn with results only synthesizes activity steps.
        let legacyTurn = AgentChatSession.Turn(
            question: "Old",
            results: [.init(id: "t1", name: .currentTime, input: "UTC", output: "2026-12-28", failed: false)],
            answer: "Done"
        )
        #expect(AgentChatActivity.effectiveActivities(for: legacyTurn, running: nil, streamingReasoning: "").count == 1)
        #expect(AgentChatActivity.resolveStatus(turn: legacyTurn, hasFailedStep: false) == .done)
        #expect(AgentChatActivity.resolveStatus(turn: legacyTurn, hasFailedStep: true) == .error)

        // Multi-round interleaved reasoning -> tool -> reasoning -> answer streaming.
        let luma = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: false)
        let chat = luma.selected
        chat.model = Self.sampleModel
        chat.draft = "Check UTC time"
        var step = 0
        chat.send(
            locale: AppLanguage.simplifiedChinese.locale,
            complete: { _, _, _, _ in Issue.record("Expected streamComplete"); return AIChatResponse(content: "") },
            createNote: { _ in false },
            streamComplete: { _, _, _, _, onReasoning, onContent in
                step += 1
                if step == 1 {
                    onReasoning("First I will query UTC.")
                    let call = try AIChatTools.Call(id: "time-1", name: AIChatTools.Name.currentTime.rawValue, arguments: ["input": "UTC"])
                    return AIChatResponse(content: "", toolCalls: [call], reasoning: "First I will query UTC.")
                }
                onReasoning("Now summarizing the result.")
                onContent("Current time is ready.")
                return AIChatResponse(content: "Current time is ready.", reasoning: "Now summarizing the result.")
            }
        )
        await chat.run?.value
        #expect(chat.streamingReasoning.isEmpty)
        #expect(chat.streamingAnswer.isEmpty)
        let finishedTurn = try #require(chat.turns.last)
        #expect(finishedTurn.answer == "Current time is ready.")
        #expect(finishedTurn.activities.map(\.kind) == [.reasoning, .tool, .reasoning])
        #expect(finishedTurn.activities.allSatisfy { $0.finishedAt != nil })
        #expect(finishedTurn.activities[1].toolName == .currentTime)

        // Persist and reload turn_activities via SQLite v6.
        luma.flushPendingChanges()
        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: dbURL, isOrbit: false)
        #expect(!reloaded.storageFailed)
        let reloadedTurn = try #require(reloaded.selected.turns.last)
        #expect(reloadedTurn.activities.map(\.kind) == [.reasoning, .tool, .reasoning])
        #expect(reloadedTurn.activities[0].text == "First I will query UTC.")
        #expect(reloadedTurn.activities[1].toolName == .currentTime)
        #expect(reloadedTurn.activities[2].text == "Now summarizing the result.")

        // Render active, completed, and bounded 12-step views offscreen without errors.
        let releaseAccessibility = EnhancedAccessibilityTestScope.acquire()
        defer { releaseAccessibility() }
        func measureHeight(_ view: some View) async -> CGFloat {
            let host = NSHostingView(
                rootView: view
                    .environment(\.locale, AppLanguage.simplifiedChinese.locale)
                    .frame(width: 480)
            )
            let panel = NSPanel(
                contentRect: CGRect(x: -100_000, y: 0, width: 480, height: 600),
                styleMask: .borderless, backing: .buffered, defer: false
            )
            panel.isReleasedWhenClosed = false
            panel.contentView = host
            defer { panel.contentView = nil; panel.close() }
            for _ in 0..<4 {
                host.layoutSubtreeIfNeeded()
                await Task.yield()
            }
            return host.fittingSize.height
        }

        let completedHeight = await measureHeight(AgentChatActivity(turn: finishedTurn, running: nil))
        #expect(completedHeight >= 24 && completedHeight < 80)

        let baseTime = Date()
        var activeSteps: [AgentChatSession.ActivityStep] = []
        for index in 0..<12 {
            let isReasoning = index.isMultiple(of: 2)
            let kind: AgentChatSession.ActivityStep.Kind = isReasoning ? .reasoning : .tool
            let toolName: AIChatTools.Name? = isReasoning ? nil : .operateMac
            let toolInput: String? = isReasoning ? nil : "Click \(index)"
            let started = baseTime.addingTimeInterval(-Double(12 - index))
            let finished: Date? = index == 11 ? nil : baseTime.addingTimeInterval(-Double(11 - index))
            activeSteps.append(AgentChatSession.ActivityStep(
                id: "s\(index)",
                kind: kind,
                text: "Step \(index)",
                toolName: toolName,
                toolInput: toolInput,
                failed: index == 3,
                startedAt: started,
                finishedAt: finished
            ))
        }
        let activeTurn = AgentChatSession.Turn(question: "Work", activities: activeSteps)
        let boundedHeight = await measureHeight(
            AgentChatActivity(turn: activeTurn, running: nil, streamingReasoning: "Working")
        )
        #expect(boundedHeight > 120 && boundedHeight <= 420)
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

@MainActor
private func pressAccessibilityButton(_ element: NSObject) {
    let action = NSSelectorFromString("accessibilityPerformPress")
    guard element.responds(to: action) else { return }
    element.performSelector(onMainThread: action, with: nil, waitUntilDone: true)
}

private final class MemorySecretStore: AIAgentSecretStoring, @unchecked Sendable {
    private var values: [String: String] = [:]
    func secret(for reference: String) throws -> String? { values[reference] }
    func setSecret(_ secret: String, for reference: String) throws { values[reference] = secret }
    func removeSecret(for reference: String) throws { values.removeValue(forKey: reference) }
}
