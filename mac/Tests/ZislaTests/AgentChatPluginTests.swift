import Foundation
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
struct AgentChatPluginTests {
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
        #expect(byName.first?.section == .agentChat)
        let zhMatches = SettingsSearchIndex.results(for: "智能体对话", settings: .default, locale: AppLanguage.simplifiedChinese.locale, displayCount: 1)
        #expect(zhMatches.contains { $0.section == .plugins && $0.title == AgentChatPlugin.titleKey })
        let enMatches = SettingsSearchIndex.results(for: "Agent Chat", settings: .default, locale: AppLanguage.english.locale,
                                                    displayCount: 1, enabledPlugins: [.agentChat])
        #expect(enMatches.contains { $0.section == .agentChat && $0.title == AgentChatPlugin.titleKey })
    }

    @Test
    func pluginDirectoryFiltersBuiltInAgentChatSeparatelyFromThirdParty() throws {
        let item = try #require(BuiltInOfficialPlugin.all.first { $0.id == AgentChatPlugin.id })
        let all = PluginDirectoryResults(catalog: nil, installed: [], builtInOfficial: BuiltInOfficialPlugin.all,
                                         filter: .all, query: "", locale: AppLanguage.english.locale)
        #expect(all.builtInOfficial.map(\.section) == [.glide, .agentChat, .orbit])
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
        #expect(available.map(\.reference) == [.local(localID), .channel(openAIChannelID), .channel(anthropicChannelID), .channel(geminiChannelID)])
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
    func officialCLIChannelRoutesThroughRelayWithoutImagesOrTools() async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-official-cli-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }

        let store = AIAgentStore(
            storageURL: dir.appendingPathComponent("ai-agent.json"),
            secretStore: MemorySecretStore(),
            persistenceDelay: 0,
            persistenceWriter: { _, _ in }
        )
        store.replaceCLIStatuses([
            AgentCLIStatus(kind: .claude, executablePath: "/usr/local/bin/claude"),
            AgentCLIStatus(kind: .codex, executablePath: nil),
            AgentCLIStatus(kind: .kimi, executablePath: "/usr/local/bin/kimi"),
        ])
        #expect(SettingsView.OfficialAccountSignInRow.installedRelayCLIs(in: store.state) == [.claude])

        SettingsView.OfficialAccountSignInRow.upsertChannel(for: .claude, in: store)
        SettingsView.OfficialAccountSignInRow.upsertChannel(for: .claude, in: store)
        #expect(store.state.channels.count == 1)
        #expect(store.state.accounts.isEmpty)
        var channel = try #require(store.state.channels.first)
        channel.isEnabled = false
        store.upsertChannel(channel)
        #expect(AgentChatModel.available(in: store.state).isEmpty)
        SettingsView.OfficialAccountSignInRow.upsertChannel(for: .claude, in: store)
        store.upsertChannel(AgentChannel(name: "Unsupported", officialCLI: .kimi))

        let models = AgentChatModel.available(in: store.state)
        #expect(models.count == 1)
        let pinned = try #require(models.first)
        #expect(pinned.officialCLI == .claude)
        #expect(pinned.title(locale: AppLanguage.english.locale) == "Remote · Claude")

        let legacyModelData = try JSONEncoder().encode(Self.sampleModel)
        var legacyObject = try #require(JSONSerialization.jsonObject(with: legacyModelData) as? [String: Any])
        legacyObject.removeValue(forKey: "officialCLI")
        let legacyDecoded = try JSONDecoder().decode(AgentChatModel.self, from: JSONSerialization.data(withJSONObject: legacyObject))
        #expect(legacyDecoded.officialCLI == nil)
        let roundTrip = try JSONDecoder().decode(AgentChatModel.self, from: JSONEncoder().encode(pinned))
        #expect(roundTrip == pinned)

        final class RelayCapture: @unchecked Sendable {
            private let lock = NSLock()
            var callCount = 0
            var lastMessages: [AIOutboundMessage] = []
            var lastModel: String?
            var lastKind: AgentCLIKind?
            func record(messages: [AIOutboundMessage], model: String?, kind: AgentCLIKind) {
                lock.withLock {
                    callCount += 1
                    lastMessages = messages
                    lastModel = model
                    lastKind = kind
                }
            }
        }
        let capture = RelayCapture()
        let fakeRelay: AgentChatModel.Relay = { messages, model, kind in
            capture.record(messages: messages, model: model, kind: kind)
            return "relay-reply"
        }

        let response = try await pinned.complete(
            store: store,
            prompt: "System rules",
            messages: [.init(role: .user, content: "Hello")],
            tools: AIChatTools(),
            relay: fakeRelay
        )
        #expect(response.content == "relay-reply")
        #expect(response.toolCalls.isEmpty)
        #expect(capture.callCount == 1)
        #expect(capture.lastKind == .claude)
        #expect(capture.lastModel == nil)
        #expect(capture.lastMessages.map(\.role) == [.system, .user])
        #expect(capture.lastMessages.map(\.content) == ["System rules", "Hello"])

        await #expect(throws: AgentChatSession.Failure.configuration) {
            _ = try await pinned.complete(
                store: store,
                prompt: "System rules",
                messages: [.init(role: .user, content: "Look", jpeg: Data([1, 2, 3]))],
                tools: nil,
                relay: fakeRelay
            )
        }
        #expect(capture.callCount == 1)

        let session = AgentChatSession(model: pinned)
        session.draft = "No tools"
        session.send(locale: AppLanguage.english.locale, complete: { _, _, _, tools in
            #expect(tools == nil)
            return AIChatResponse(content: "ok")
        }, createNote: { _ in false })
        await session.run?.value
        #expect(session.turns.first?.answer == "ok")

        var named = try #require(store.channel(id: channel.id))
        named.defaultModel = " sonnet "
        store.upsertChannel(named)
        let namedModel = try #require(AgentChatModel.available(in: store.state).first)
        #expect(namedModel.title(locale: AppLanguage.english.locale) == "Remote · sonnet · Claude")
        _ = try await namedModel.complete(store: store, prompt: "p", messages: [.init(role: .user, content: "hi")], tools: nil, relay: fakeRelay)
        #expect(capture.lastModel == "sonnet")

        var switched = named
        switched.officialCLI = .codex
        store.upsertChannel(switched)
        await #expect(throws: AgentChatSession.Failure.configuration) {
            _ = try await pinned.complete(store: store, prompt: "p", messages: [.init(role: .user, content: "hi")], tools: nil, relay: fakeRelay)
        }
        #expect(capture.callCount == 2)

        store.removeChannel(id: channel.id)
        #expect(AgentChatModel.available(in: store.state).isEmpty)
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
