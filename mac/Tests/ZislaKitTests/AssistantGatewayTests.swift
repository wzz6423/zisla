import Foundation
import Testing
import ZislaCore
@testable import ZislaKit

struct AssistantGatewayTests {
    @Test
    func gatewayDiscoveryStaysOnLoopbackAndChecksTheProvider() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GatewayStub.self]
        let gateway = AssistantGateway.magpie
        #expect(try await gateway.models(port: 3425, configuration: config) == ["org/agent", "org/chat"])
        #expect(try await AssistantGateway.ccSwitch.models(port: 15721, configuration: config) == ["org/agent", "org/chat"])
        await #expect(throws: AssistantGateway.Failure.self) {
            try await gateway.models(port: 3426, configuration: config)
        }
        await #expect(throws: AssistantGateway.Failure.unavailable) {
            try await gateway.models(port: 3427, configuration: config)
        }
        await #expect(throws: AssistantGateway.Failure.unavailable) {
            try await AssistantGateway.ccSwitch.models(port: 15722, configuration: config)
        }
        #expect(try await AssistantGateway.ccSwitch.models(port: 15723, configuration: config) == ["ok"])
        #expect(try gateway.address(port: 1024) == "http://127.0.0.1:1024")
        #expect(throws: AssistantGateway.Failure.invalidPort) { try gateway.address(port: 0) }
        #expect(throws: AssistantGateway.Failure.invalidPort) { try gateway.address(port: 1023) }
        #expect(throws: AssistantGateway.Failure.invalidPort) { try gateway.address(port: 65536) }
        await #expect(throws: AssistantGateway.Failure.invalidPort) {
            try await gateway.models(port: 1023, configuration: config)
        }
    }

    @Test @MainActor
    func addingGatewayKeepsExistingKeysAndModelSelection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let secrets = GatewaySecrets()
        let store = AIAgentStore(storageURL: root.appendingPathComponent("test.json"), secretStore: secrets)
        let account = AgentAccount(name: "Personal", provider: "personal")
        try store.upsertAccount(account, secret: "personal-test-key")
        let gateway = AssistantGateway.magpie
        try gateway.add(model: " org/agent ", port: 3425, to: store)
        try gateway.add(model: "org/agent", port: 3425, to: store)
        let channel = try #require(store.state.channels.first)
        #expect(channel.defaultModel == "org/agent")
        #expect(channel.protocolKind == .openAICompatible)
        #expect(channel.endpointGroups[0].baseURLs == ["http://127.0.0.1:3425/v1"])
        #expect(store.state.channels.count == 1 && store.state.accounts.count == 2)
        let gatewayAccount = try #require(store.account(id: channel.endpointGroups[0].accountIDs[0]))
        #expect(try store.secret(for: gatewayAccount) == "magpie-zisla")
        #expect(try store.secret(for: account) == "personal-test-key")
        #expect(throws: AssistantGateway.Failure.model) { try gateway.add(model: " ", port: 3425, to: store) }
        #expect(throws: AssistantGateway.Failure.model) { try gateway.add(model: "bad\nmodel", port: 3425, to: store) }
        #expect(throws: AssistantGateway.Failure.model) {
            try gateway.add(model: String(repeating: "a", count: 257), port: 3425, to: store)
        }
        #expect(throws: AssistantGateway.Failure.invalidPort) { try gateway.add(model: "org/agent", port: 1023, to: store) }
        #expect(store.state.channels.count == 1 && store.state.accounts.count == 2)

        try AssistantGateway.ccSwitch.add(model: "claude", port: 15721, to: store)
        let ccSwitchChannel = try #require(store.state.channels.last)
        #expect(ccSwitchChannel.protocolKind == .anthropicMessages)
        #expect(ccSwitchChannel.endpointGroups[0].baseURLs == ["http://127.0.0.1:15721"])
        let ccSwitchAccount = try #require(store.account(id: ccSwitchChannel.endpointGroups[0].accountIDs[0]))
        #expect(try store.secret(for: ccSwitchAccount) == "PROXY_MANAGED")
        #expect(try store.secret(for: account) == "personal-test-key")

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GatewayStub.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let reply = try await AIChatClient(session: session).complete(
            endpoint: AIEndpoint(name: ccSwitchChannel.name, baseURL: ccSwitchChannel.endpointGroups[0].baseURLs[0]),
            protocolKind: ccSwitchChannel.protocolKind,
            model: ccSwitchChannel.defaultModel,
            systemPrompt: "",
            messages: [.init(role: .user, content: "ping")],
            apiKey: try store.secret(for: ccSwitchAccount)
        )
        #expect(reply.content == "pong")

        store.flushPendingChanges()
        let saved = try String(contentsOf: root.appendingPathComponent("test.json"), encoding: .utf8)
        #expect(!saved.contains("personal-test-key") && !saved.contains("magpie-zisla") && !saved.contains("PROXY_MANAGED"))
    }

    @Test
    func agentChannelOfficialCLICodability() throws {
        let legacyID = UUID()
        let legacyJSON = """
        {"id":"\(legacyID.uuidString)","name":"Legacy","protocolKind":"openAICompatible","defaultModel":"gpt","endpointGroups":[],"isEnabled":true}
        """
        let legacy = try JSONDecoder().decode(AgentChannel.self, from: Data(legacyJSON.utf8))
        #expect(legacy.officialCLI == nil)

        for cli in AgentCLIKind.relayCases {
            let channel = AgentChannel(name: cli.displayName, protocolKind: .openAICompatible, defaultModel: "", endpointGroups: [], officialCLI: cli)
            let decoded = try JSONDecoder().decode(AgentChannel.self, from: JSONEncoder().encode(channel))
            #expect(decoded.officialCLI == cli)
        }
    }

    @Test @MainActor
    func multiModelGatewayAddMergesContextWindowsAndIgnoresLegacyCLIChannels() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let secrets = GatewaySecrets()
        let store = AIAgentStore(storageURL: root.appendingPathComponent("test.json"), secretStore: secrets)
        store.upsertChannel(AgentChannel(
            name: "Legacy CLI",
            protocolKind: .openAICompatible,
            defaultModel: "legacy",
            endpointGroups: [AgentEndpointGroup(name: "g", baseURLs: ["http://127.0.0.1:3425/v1"], accountIDs: [])],
            officialCLI: .claude
        ))
        try AssistantGateway.magpie.add(model: "org/chat", port: 3425, contextWindow: 131_072, to: store)
        try AssistantGateway.magpie.add(model: "org/agent", port: 3425, contextWindow: 200_000, to: store)
        let httpChannels = store.state.channels.filter { $0.officialCLI == nil }
        try #require(httpChannels.count == 1)
        #expect(httpChannels[0].effectiveModels == ["org/chat", "org/agent"])
        #expect(httpChannels[0].modelContextWindows == ["org/chat": 131_072, "org/agent": 200_000])

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [GatewayStub.self]
        let discovered = try await AssistantGateway.magpie.modelsWithContext(port: 3425, configuration: config)
        #expect(discovered.map(\.name) == ["org/agent", "org/chat"])
    }
}

private final class GatewaySecrets: AIAgentSecretStoring, @unchecked Sendable {
    private var values: [String: String] = [:]
    func secret(for reference: String) throws -> String? { values[reference] }
    func setSecret(_ secret: String, for reference: String) throws { values[reference] = secret }
    func removeSecret(for reference: String) throws { values.removeValue(forKey: reference) }
}

private final class GatewayStub: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, url.host == "127.0.0.1" else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let body: String
        var status = 200
        switch (url.port, url.path) {
        case (3425, "/api/hello"): body = #"{"name":"magpie"}"#
        case (3426, "/api/hello"): body = #"{"name":"another app"}"#
        case (3427, "/api/hello"):
            status = 500
            body = #"{"name":"magpie"}"#
        case (3425, "/v1/models"), (15721, "/v1/models"):
            #expect(request.value(forHTTPHeaderField: "Authorization") == (url.port == 3425 ? "Bearer magpie-zisla" : "Bearer PROXY_MANAGED"))
            body = #"{"data":[{"id":"org/chat"},{"id":"org/agent"},{"id":"org/chat"}]}"#
        case (15722, "/v1/models"):
            body = #"{"data":[{"id":""},{"id":""# + String(repeating: "x", count: 257) + #""}]}"#
        case (15723, "/v1/models"):
            body = #"{"data":[{"id":"ok"},{"id":""# + String(repeating: "x", count: 257) + #""}]}"#
        case (15721, "/v1/messages"):
            #expect(request.httpMethod == "POST")
            #expect(request.value(forHTTPHeaderField: "x-api-key") == "PROXY_MANAGED")
            #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
            body = #"{"content":[{"type":"text","text":"pong"}]}"#
        default:
            client?.urlProtocol(self, didFailWithError: URLError(.unsupportedURL))
            return
        }
        if let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil, headerFields: nil) {
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        }
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
