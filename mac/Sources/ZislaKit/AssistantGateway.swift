import Foundation
import ZislaCore

public enum AssistantGateway: String, CaseIterable, Sendable {
    case magpie
    case ccSwitch = "CC Switch"

    public enum Failure: Error { case invalidPort, unavailable, model }
    public var defaultPort: Int { self == .magpie ? 3425 : 15721 }

    // These are client labels. The gateway chooses the upstream account and keeps its credentials.
    private var clientLabel: String { self == .magpie ? "magpie-zisla" : "PROXY_MANAGED" }

    func address(port: Int) throws -> String {
        guard (1024...65535).contains(port) else { throw Failure.invalidPort }
        return "http://127.0.0.1:\(port)"
    }

    public func models(port: Int, configuration: URLSessionConfiguration = .ephemeral) async throws -> [String] {
        try await modelsWithContext(port: port, configuration: configuration).map(\.name)
    }

    public func modelsWithContext(
        port: Int,
        configuration: URLSessionConfiguration = .ephemeral
    ) async throws -> [(name: String, contextWindow: Int?)] {
        let base = try address(port: port)
        configuration.timeoutIntervalForResource = 6
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        let session = URLSession(configuration: configuration, delegate: SubscriptionRedirectBlocker(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        if self == .magpie {
            guard let hello = URL(string: base + "/api/hello") else { throw Failure.invalidPort }
            let (data, response) = try await session.data(from: hello)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object["name"] as? String == "magpie" else { throw Failure.unavailable }
        }
        let route = AgentRoute(channelID: UUID(), endpointGroupID: UUID(), accountID: UUID(),
                               baseURL: base, protocolKind: .openAICompatible, model: "")
        let catalog = await AIAgentModelCatalogService(session: session).fetch(route: route, apiKey: clientLabel)
        try Task.checkCancellation()
        let result = Set(catalog.models.filter { !$0.isEmpty && $0.count <= 256 })
        guard !result.isEmpty else { throw Failure.unavailable }
        return result.sorted().map { name in
            (name: name, contextWindow: catalog.contextWindows[name] ?? AIContextWindowEstimator.inferFromModelName(name))
        }
    }

    @MainActor
    public func add(model: String, port: Int, contextWindow: Int? = nil, to store: AIAgentStore) throws {
        let base = try address(port: port) + (self == .magpie ? "/v1" : "")
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !model.isEmpty, model.count <= 256, model.rangeOfCharacter(from: .controlCharacters) == nil else { throw Failure.model }
        let kind: AgentChannelProtocol = self == .magpie ? .openAICompatible : .anthropicMessages
        if var existing = store.state.channels.first(where: {
            $0.officialCLI == nil && $0.endpointGroups.first?.baseURLs.first == base && $0.protocolKind == kind
        }) {
            var list = existing.effectiveModels
            if !list.contains(model) { list.append(model) }
            existing.models = list
            if existing.defaultModel.isEmpty { existing.defaultModel = model }
            if let contextWindow, contextWindow > 0 {
                existing.modelContextWindows[model] = contextWindow
            }
            store.upsertChannel(existing)
            return
        }
        let account = AgentAccount(name: rawValue, provider: rawValue)
        try store.upsertAccount(account, secret: clientLabel)
        let group = AgentEndpointGroup(name: rawValue, baseURLs: [base], accountIDs: [account.id])
        let windows = contextWindow.flatMap { $0 > 0 ? [model: $0] : nil } ?? [:]
        store.upsertChannel(AgentChannel(
            name: rawValue,
            protocolKind: kind,
            defaultModel: model,
            models: [model],
            modelContextWindows: windows,
            endpointGroups: [group]
        ))
    }
}
