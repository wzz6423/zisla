import Foundation
import Testing
@testable import ZislaCore

struct AIAgentModelsTests {
    @Test
    func skillSyncDestinationsCoverEveryManagedCLI() {
        let dedicatedDestinations = AgentCLIKind.managedCases
            .filter { $0 != .glm && $0 != .agy }
            .map(\.rawValue)

        #expect(Set(AgentSkillSyncDestination.allCases.map(\.rawValue)) == Set(dedicatedDestinations + ["agents"]))
    }

    @Test
    func skillSyncConfigurationDefaultsOffForNewState() throws {
        let state = AIAgentState()
        let roundTripped = try JSONDecoder().decode(
            AIAgentState.self,
            from: JSONEncoder().encode(state)
        )

        #expect(state.skillSyncConfiguration == AgentSkillSyncConfiguration())
        #expect(state.skillSyncConfiguration.mode == .symbolicLink)
        #expect(state.skillSyncConfiguration.enabledDestinations.isEmpty)
        #expect(!state.cliAutoUpdateEnabled)
        #expect(AgentCLIKind.managedCases.allSatisfy { !state.isCLIAutoUpdateEnabled(for: $0) })
        #expect(roundTripped.skillSyncConfiguration == state.skillSyncConfiguration)
    }

    @Test(arguments: [
        "{}",
        #"{"accounts":[],"channels":[],"skills":[]}"#,
        #"{"skillSyncConfiguration":null}"#,
    ])
    func skillSyncConfigurationDefaultsOffWithoutSavedPreference(payload: String) throws {
        let state = try JSONDecoder().decode(AIAgentState.self, from: Data(payload.utf8))

        #expect(state.skillSyncConfiguration.mode == .symbolicLink)
        #expect(state.skillSyncConfiguration.enabledDestinations.isEmpty)
        #expect(!state.cliAutoUpdateEnabled)
    }

    @Test(arguments: AgentSkillSyncMode.allCases, [
        [], [.codex], [.claude], [.agents],
        [.codex, .claude], [.codex, .agents], [.claude, .agents],
        [.codex, .claude, .agents],
        AgentSkillSyncDestination.allCases,
    ] as [[AgentSkillSyncDestination]])
    func savedSkillSyncPreferencesSurviveLoadingAndRoundTrip(
        mode: AgentSkillSyncMode,
        destinations: [AgentSkillSyncDestination]
    ) throws {
        let savedDestinations = destinations.map { "\"\($0.rawValue)\"" }.joined(separator: ",")
        let payload = """
        {"skillSyncConfiguration":{"mode":"\(mode.rawValue)","enabledDestinations":[\(savedDestinations)]}}
        """
        let state = try JSONDecoder().decode(AIAgentState.self, from: Data(payload.utf8))
        let roundTripped = try JSONDecoder().decode(
            AIAgentState.self,
            from: JSONEncoder().encode(state)
        )

        #expect(state.skillSyncConfiguration.mode == mode)
        #expect(state.skillSyncConfiguration.enabledDestinations == Set(destinations))
        #expect(roundTripped.skillSyncConfiguration == state.skillSyncConfiguration)
    }

    @Test(arguments: [
        "true", "{}",
        #"{"mode":"unknown","enabledDestinations":[]}"#,
        #"{"mode":"symbolicLink","enabledDestinations":["unknown"]}"#,
        #"{"mode":"fileCopy","enabledDestinations":false}"#,
    ])
    func malformedSkillSyncPreferencesRemainRejected(configuration: String) {
        let payload = "{\"skillSyncConfiguration\":\(configuration)}"

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(AIAgentState.self, from: Data(payload.utf8))
        }
    }

    @Test(arguments: [false, true])
    func cliAutoUpdateSettingDefaultsOffForLegacyStateAndPreservesSavedChoices(enabled: Bool) throws {
        let legacy = try JSONDecoder().decode(
            AIAgentState.self,
            from: Data(#"{"accounts":[],"channels":[],"cliStatuses":[]}"#.utf8)
        )
        let configured = AIAgentState(cliAutoUpdateEnabled: enabled)
        let roundTripped = try JSONDecoder().decode(
            AIAgentState.self,
            from: JSONEncoder().encode(configured)
        )

        #expect(!legacy.cliAutoUpdateEnabled)
        #expect(roundTripped.cliAutoUpdateEnabled == enabled)
        #expect(AgentCLIKind.managedCases.allSatisfy { roundTripped.isCLIAutoUpdateEnabled(for: $0) == enabled })
    }

    @Test
    func cliAutoUpdateOverridesSurviveRoundTrip() throws {
        let data = Data(#"{"cliAutoUpdateEnabled":false,"cliAutoUpdateOverrides":{"codex":true,"claude":false,"future-cli":true}}"#.utf8)
        let state = try JSONDecoder().decode(AIAgentState.self, from: data)
        let encoded = try #require(
            JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any]
        )

        #expect(encoded["cliAutoUpdateOverrides"] as? [String: Bool] == [
            "codex": true,
            "claude": false,
            "future-cli": true,
        ])
        #expect(state.isCLIAutoUpdateEnabled(for: .codex))
        #expect(!state.isCLIAutoUpdateEnabled(for: .claude))
        #expect(!state.isCLIAutoUpdateEnabled(for: .gemini))
    }

    @Test(arguments: [true, false], AgentCLIKind.managedCases)
    func cliAutoUpdateOverridesOnlyChangeTheSelectedCLI(legacyEnabled: Bool, kind: AgentCLIKind) throws {
        let data = try JSONSerialization.data(withJSONObject: ["cliAutoUpdateEnabled": legacyEnabled])
        var state = try JSONDecoder().decode(AIAgentState.self, from: data)
        #expect(AgentCLIKind.managedCases.allSatisfy { state.isCLIAutoUpdateEnabled(for: $0) == legacyEnabled })

        state.cliAutoUpdateOverrides[kind.rawValue] = !legacyEnabled
        let restored = try JSONDecoder().decode(AIAgentState.self, from: JSONEncoder().encode(state))

        for candidate in AgentCLIKind.managedCases {
            #expect(restored.isCLIAutoUpdateEnabled(for: candidate) == (candidate == kind ? !legacyEnabled : legacyEnabled))
        }
    }

    @Test(arguments: ["[]", "false", #"{"codex":"true"}"#, #"{"codex":1}"#])
    func cliAutoUpdateOverridesRejectInvalidPreferences(value: String) {
        let data = Data("{\"cliAutoUpdateOverrides\":\(value)}".utf8)

        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(AIAgentState.self, from: data)
        }
    }

    @Test
    func channelEffortDefaultsForLegacyDataAndRoundTrips() throws {
        let legacy = try JSONDecoder().decode(
            AgentChannel.self,
            from: Data(#"{"id":"00000000-0000-0000-0000-000000000001","name":"远端","protocolKind":"openAICompatible","defaultModel":"gpt-test","endpointGroups":[],"isEnabled":true}"#.utf8)
        )
        let configured = AgentChannel(name: "远端", defaultModel: "gpt-test", effort: .ultra)
        let roundTripped = try JSONDecoder().decode(
            AgentChannel.self,
            from: JSONEncoder().encode(configured)
        )

        #expect(legacy.effort == .high)
        #expect(roundTripped.effort == .ultra)
        #expect(AgentModelEffort.allCases == [.low, .medium, .high, .xhigh, .max, .ultra])
    }

    @Test
    func routeRouterRotatesURLAndKeyPairsAndSkipsInsufficientBalance() {
        let lowBalance = AgentAccount(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
            name: "余额不足",
            provider: "OpenAI",
            balanceProbe: AgentBalanceProbe(minimumBalance: 5),
            balance: AgentBalanceSnapshot(available: 1)
        )
        let first = AgentAccount(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000002")!,
            name: "账号一",
            provider: "OpenAI"
        )
        let second = AgentAccount(
            id: UUID(uuidString: "00000000-0000-0000-0000-000000000003")!,
            name: "账号二",
            provider: "OpenAI"
        )
        let group = AgentEndpointGroup(
            name: "主组",
            baseURLs: ["https://one.example/v1", "https://two.example/v1"],
            accountIDs: [lowBalance.id, first.id, second.id],
            priority: 10
        )
        let channel = AgentChannel(
            name: "主渠道",
            defaultModel: "gpt-test",
            endpointGroups: [group]
        )
        var router = AgentRouteRouter()

        guard let route1 = router.nextRoute(for: channel, accounts: [lowBalance, first, second]),
              let route2 = router.nextRoute(for: channel, accounts: [lowBalance, first, second]),
              let route3 = router.nextRoute(for: channel, accounts: [lowBalance, first, second]) else {
            Issue.record("路由器应返回可用 URL / Key 组合")
            return
        }

        #expect(route1.baseURL == "https://one.example/v1")
        #expect(route1.accountID == first.id)
        #expect(route2.baseURL == "https://one.example/v1")
        #expect(route2.accountID == second.id)
        #expect(route3.baseURL == "https://two.example/v1")
        #expect(route3.accountID == first.id)
    }

    @Test
    func routerFallsBackToLowerPriorityGroupWhenPrimaryAccountsAreUnavailable() {
        let unavailable = AgentAccount(
            name: "主账号",
            provider: "OpenAI",
            balanceProbe: AgentBalanceProbe(minimumBalance: 1),
            balance: AgentBalanceSnapshot(available: 0)
        )
        let backup = AgentAccount(name: "备用账号", provider: "OpenAI")
        let primary = AgentEndpointGroup(
            name: "主",
            baseURLs: ["https://primary.example/v1"],
            accountIDs: [unavailable.id],
            priority: 10
        )
        let secondary = AgentEndpointGroup(
            name: "备",
            baseURLs: ["https://backup.example/v1"],
            accountIDs: [backup.id],
            priority: 0
        )
        let channel = AgentChannel(
            name: "渠道",
            defaultModel: "model",
            endpointGroups: [primary, secondary]
        )
        var router = AgentRouteRouter()

        guard let route = router.nextRoute(for: channel, accounts: [unavailable, backup]) else {
            Issue.record("路由器应回退到低优先级渠道")
            return
        }
        #expect(route.endpointGroupID == secondary.id)
        #expect(route.accountID == backup.id)
    }

    @Test
    func routerProvidesAllCombinationsAndIsolatesFailuresByURL() throws {
        let first = AgentAccount(name: "账号一", provider: "OpenAI")
        let second = AgentAccount(name: "账号二", provider: "OpenAI")
        let group = AgentEndpointGroup(
            name: "主组",
            baseURLs: ["https://one.example/v1", "https://two.example/v1"],
            accountIDs: [first.id, second.id]
        )
        let channel = AgentChannel(
            name: "渠道",
            defaultModel: "model",
            endpointGroups: [group]
        )
        let now = Date(timeIntervalSinceReferenceDate: 700_000_000)
        var router = AgentRouteRouter()

        let initial = router.routes(for: channel, accounts: [first, second], at: now)

        #expect(initial.count == 4)
        let failed = try #require(initial.first { $0.baseURL == "https://one.example/v1" })
        router.recordFailure(for: failed, at: now)
        router.recordFailure(for: failed, at: now)

        let remaining = router.routes(
            for: channel,
            accounts: [first, second],
            at: now.addingTimeInterval(1)
        )
        #expect(remaining.count == 2)
        #expect(remaining.allSatisfy { $0.baseURL == "https://two.example/v1" })
        #expect(Set(remaining.map(\.accountID)) == Set([first.id, second.id]))

        let recovered = router.routes(
            for: channel,
            accounts: [first, second],
            at: now.addingTimeInterval(301)
        )
        #expect(recovered.count == 4)
    }

    @Test
    func legacyAgentStateIgnoresRemovedConversationFields() throws {
        let data = Data(#"{"accounts":[],"channels":[],"chatThreads":[],"automations":[],"messageConnections":[]}"#.utf8)
        let state = try JSONDecoder().decode(AIAgentState.self, from: data)

        #expect(state.localModels.isEmpty)
        #expect(state.skills.isEmpty)
    }

    @Test
    func detectableCLIKindsIncludeSupportedCodingAgents() {
        #expect(AgentCLIKind.kimi.displayName == "Kimi Code")
        #expect(AgentCLIKind.kimi.executableName == "kimi")
        #expect(AgentCLIKind.qwen.npmPackageName == "@qwen-code/qwen-code")
        #expect(AgentCLIKind.qoder.npmPackageName == "@qoder-ai/qodercli")
        #expect(AgentCLIKind.copilot.npmPackageName == "@github/copilot")
        #expect(AgentCLIKind.qwen.displayName == "Qwen Code")
        #expect(AgentCLIKind.qwen.executableName == "qwen")
        #expect(AgentCLIKind.qoder.displayName == "Qoder CLI")
        #expect(AgentCLIKind.qoder.executableName == "qodercli")
        #expect(AgentCLIKind.copilot.displayName == "GitHub Copilot")
        #expect(AgentCLIKind.copilot.executableName == "copilot")
        #expect(AgentCLIKind.dsh.displayName == "DeepSeek Harness")
        #expect(AgentCLIKind.dsh.executableName == "dsh")
        #expect(AgentCLIKind.dsh.npmPackageName == "@deepseek-ai/dsh")
        #expect(AgentCLIKind.allCases.last == .pi)
        #expect(AgentCLIKind.pi.displayName == "Pi")
        #expect(AgentCLIKind.pi.executableName == "pi")
        #expect(AgentCLIKind.pi.npmPackageName == "@earendil-works/pi-coding-agent")

        #expect(AgentCLIKind.detectableCases.contains(.kimi))
        #expect(AgentCLIKind.detectableCases.contains(.qwen))
        #expect(AgentCLIKind.detectableCases.contains(.qoder))
        #expect(AgentCLIKind.detectableCases.contains(.copilot))
        #expect(AgentCLIKind.detectableCases.contains(.dsh))
        #expect(!AgentCLIKind.relayCases.contains(.kimi))
        #expect(!AgentCLIKind.profileCases.contains(.kimi))
        #expect(AgentCLIKind.managedCases.contains(.kimi))
        #expect(AgentCLIKind.managedCases.contains(.qwen))
        #expect(AgentCLIKind.managedCases.contains(.qoder))
        #expect(AgentCLIKind.managedCases.contains(.copilot))
        #expect(AgentCLIKind.managedCases.contains(.dsh))
        #expect(AgentCLIKind.allCases.prefix(5) == [.claude, .codex, .gemini, .grok, .opencode])
    }

    @Test
    func glmCLIKindUsesOfficialPackageMetadata() throws {
        let glm = try #require(AgentCLIKind(rawValue: "glm"))

        #expect(glm.displayName == "GLM Coding")
        #expect(glm.executableName == "chelper")
        #expect(glm.npmPackageName == "@z_ai/coding-helper")
        #expect(AgentCLIKind.detectableCases.contains(glm))
        #expect(AgentCLIKind.managedCases.contains(glm))
        #expect(!AgentCLIKind.relayCases.contains(glm))
        #expect(!AgentCLIKind.profileCases.contains(glm))
    }

    @Test
    func channelProtocolsSupportAllFourSelfImplementedTransports() {
        #expect(AgentChannelProtocol.allCases == [
            .openAICompatible,
            .openAIResponses,
            .anthropicMessages,
            .geminiGenerateContent,
        ])
        #expect(AgentChannelProtocol.openAICompatible.displayName == "OpenAI 兼容")
        #expect(AgentChannelProtocol.openAIResponses.displayName == "OpenAI Responses")
        #expect(AgentChannelProtocol.anthropicMessages.displayName == "Anthropic 兼容")
        #expect(AgentChannelProtocol.geminiGenerateContent.displayName == "Gemini 兼容")
    }

    @Test
    func channelParsesDeduplicatesAndPreservesLegacyMultiModelMetadata() throws {
        #expect(AgentChannel.parseModelList("gpt-5, claude-sonnet-5\n gpt-5 \r\n, ,gemini-2.5") == [
            "gpt-5", "claude-sonnet-5", "gemini-2.5",
        ])

        let legacyJSON = #"{"id":"00000000-0000-0000-0000-000000000010","name":"Legacy","protocolKind":"openAIResponses","defaultModel":"gpt-5","endpointGroups":[],"isEnabled":true}"#
        let legacy = try JSONDecoder().decode(AgentChannel.self, from: Data(legacyJSON.utf8))
        #expect(legacy.protocolKind == .openAIResponses)
        #expect(legacy.models.isEmpty)
        #expect(legacy.effectiveModels == ["gpt-5"])
        #expect(legacy.modelContextWindows.isEmpty)
        #expect(legacy.icon == nil)

        let channel = AgentChannel(
            name: "Relay",
            protocolKind: .openAIResponses,
            models: ["model-a", "model-b", "model-a"],
            modelContextWindows: ["model-a": 128_000, "invalid": 0],
            icon: .symbol("network")
        )
        #expect(channel.defaultModel == "model-a")
        #expect(channel.effectiveModels == ["model-a", "model-b"])
        #expect(channel.modelContextWindows == ["model-a": 128_000])
        let roundTrip = try JSONDecoder().decode(AgentChannel.self, from: JSONEncoder().encode(channel))
        #expect(roundTrip == channel)
    }

    @Test
    func modelReferenceAndIconValidateMetadataAndBounds() throws {
        let id = UUID()
        let ref = AIModelConfigurationReference.channel(id, modelName: "  gpt-5.5  ")
        #expect(ref.modelName == "gpt-5.5")
        let blank = AIModelConfigurationReference.channel(id, modelName: "   ")
        #expect(blank.modelName == nil)
        let legacyRefJSON = "{\"source\":\"channel\",\"id\":\"\(id.uuidString)\"}"
        let decodedLegacy = try JSONDecoder().decode(AIModelConfigurationReference.self, from: Data(legacyRefJSON.utf8))
        #expect(decodedLegacy.modelName == nil)

        let validBytes = Data(repeating: 0xAB, count: 64)
        let icon = try #require(AgentChannelIcon.validatedImage(validBytes))
        #expect(icon.decodedImageData == validBytes)
        #expect(AgentChannelIcon.validatedImage(Data()) == nil)
        #expect(AgentChannelIcon.validatedImage(Data(repeating: 1, count: AgentChannelIcon.maximumImageBytes + 1)) == nil)
    }

    @Test
    func permissionModesAndContextWindowEstimatorCoverTiersAndSuffixes() throws {
        #expect(AgentPermissionMode.allCases == [.askEveryTime, .autoApprove, .fullAccess])
        #expect(AgentPermissionMode.askEveryTime.displayName == "每次询问")
        #expect(AgentPermissionMode.autoApprove.displayName == "自动审批")
        #expect(AgentPermissionMode.fullAccess.displayName == "完整访问权限")
        for mode in AgentPermissionMode.allCases {
            #expect(try JSONDecoder().decode(AgentPermissionMode.self, from: JSONEncoder().encode(mode)) == mode)
        }

        #expect(AIContextWindowEstimator.inferFromModelName("qwen/qwen3.5-9b") == nil)
        #expect(AIContextWindowEstimator.inferFromModelName("model-128k") == 131_072)
        #expect(AIContextWindowEstimator.inferFromModelName("gemini-1m-pro") == 1_048_576)
        #expect(AIContextWindowEstimator.inferFromModelName("tiny-0.5k") == nil)
        #expect(AIContextWindowEstimator.presetLimits(maximum: 8_192) == [8_192])
        #expect(AIContextWindowEstimator.presetLimits(maximum: 20_000) == [8_192, 16_384, 20_000])
        #expect(AIContextWindowEstimator.formatTokens(8_192) == "8K")
        #expect(AIContextWindowEstimator.formatTokens(1_048_576) == "1M")
        #expect(AIContextWindowEstimator.estimateTokens(text: "") == 0)
        #expect(AIContextWindowEstimator.estimateTokens(text: "", hasImage: true) == 1_024)
        #expect(AIContextWindowEstimator.estimateTokens(text: "hello world") > 0)
        #expect(AIContextWindowEstimator.estimateTokens(text: "你好世界") > 0)
    }
}
