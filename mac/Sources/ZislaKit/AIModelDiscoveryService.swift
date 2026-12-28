import Foundation
import ZislaCore

public enum AIModelDiscoveryError: LocalizedError, Sendable {
    case invalidEndpoint(String)
    case invalidResponse
    case http(statusCode: Int)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint: "端点地址无效"
        case .invalidResponse: "端点返回了无法识别的模型目录"
        case let .http(statusCode): AppLocalization.text("读取模型目录失败（HTTP %ld）", statusCode)
        }
    }
}

public struct AILocalModelCatalog: Equatable, Sendable {
    public enum ServerState: Sendable {
        case ready
        case stopped
        case unreachable
    }

    public var models: [AIDiscoveredModel]
    public var serverState: ServerState

    public init(models: [AIDiscoveredModel], serverState: ServerState = .ready) {
        self.models = models
        self.serverState = serverState
    }
}

/// Reads the model catalog from a running local service or an OpenAI-compatible service without changing the workspace's chat or key-routing state.
public struct AIModelDiscoveryService: Sendable {
    private let session: URLSession
    private let lmStudio: LMStudioService

    public init(session: URLSession = .shared) {
        self.session = session
        self.lmStudio = LMStudioService()
    }

    init(session: URLSession, lmStudio: LMStudioService) {
        self.session = session
        self.lmStudio = lmStudio
    }

    public func localCatalog(for endpoint: AIEndpoint, apiKey: String? = nil) async throws -> AILocalModelCatalog {
        do {
            return AILocalModelCatalog(models: try await localHTTPModels(for: endpoint, apiKey: apiKey))
        } catch let error as URLError where error.code == .cannotConnectToHost
            && LMStudioService.serverAddress(for: endpoint) != nil {
            let running = try await lmStudio.isServerRunning()
            let installed = try await lmStudio.installedModels()
            return AILocalModelCatalog(models: installed, serverState: running ? .unreachable : .stopped)
        }
    }

    public func startLMStudioServer(for endpoint: AIEndpoint, apiKey: String? = nil) async throws -> AILocalModelCatalog {
        try await lmStudio.startServer(for: endpoint)
        return AILocalModelCatalog(models: try await localHTTPModels(for: endpoint, apiKey: apiKey))
    }

    public func models(for endpoint: AIEndpoint, apiKey: String? = nil) async throws -> [AIDiscoveredModel] {
        let data = try await catalogData(at: modelsURL(for: endpoint), apiKey: apiKey)
        let names: [String]
        switch endpoint.kind {
        case .ollama:
            names = try JSONDecoder().decode(OllamaTagsResponse.self, from: data).models.map(\.name)
        case .openAICompatible:
            names = try JSONDecoder().decode(OpenAIModelsResponse.self, from: data).data.map(\.id)
        }
        return Self.normalizedModels(names)
    }

    private func localHTTPModels(for endpoint: AIEndpoint, apiKey: String?) async throws -> [AIDiscoveredModel] {
        guard LMStudioService.serverAddress(for: endpoint) != nil else {
            return try await models(for: endpoint, apiKey: apiKey)
        }
        var url = try baseURL(from: endpoint)
        url.deleteLastPathComponent()
        url.appendPathComponent("api/v1/models")
        do {
            // The native catalog includes unloaded models and distinguishes embeddings from LLMs.
            let data = try await catalogData(at: url, apiKey: apiKey)
            let models = try JSONDecoder().decode(LMStudioModelsResponse.self, from: data).models
            return Self.normalizedModels(models.filter { $0.type == "llm" }.map(\.key))
        } catch AIModelDiscoveryError.http(let status) where status == 404 || status == 405 {
            return try await models(for: endpoint, apiKey: apiKey)
        }
    }

    private func catalogData(at url: URL, apiKey: String?) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 30
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let authorization = Self.authorizationHeader(for: apiKey) {
            request.setValue(authorization, forHTTPHeaderField: "Authorization")
        }

        let (data, response) = try await session.data(for: request, delegate: SubscriptionRedirectBlocker())
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
            throw AIModelDiscoveryError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AIModelDiscoveryError.http(statusCode: http.statusCode)
        }

        return data
    }

    static func normalizedModels(_ names: [String]) -> [AIDiscoveredModel] {
        let normalizedNames = names
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let uniqueNames = Set(normalizedNames)
        return uniqueNames
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { AIDiscoveredModel(name: $0) }
    }

    static func authorizationHeader(for apiKey: String?) -> String? {
        guard let apiKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines), !apiKey.isEmpty else {
            return nil
        }
        return "Bearer \(apiKey)"
    }

    private func modelsURL(for endpoint: AIEndpoint) throws -> URL {
        var url = try baseURL(from: endpoint)
        switch endpoint.kind {
        case .ollama:
            if url.lastPathComponent.lowercased() == "v1" {
                url.deleteLastPathComponent()
            }
            url.appendPathComponent("api")
            url.appendPathComponent("tags")
        case .openAICompatible:
            let pathComponents = url.path.split(separator: "/")
            if !pathComponents.contains(where: { $0.lowercased() == "v1" }) {
                url.appendPathComponent("v1", isDirectory: true)
            }
            url.appendPathComponent("models")
        }
        return url
    }

    private func baseURL(from endpoint: AIEndpoint) throws -> URL {
        let source = endpoint.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var components = URLComponents(string: source),
              let url = components.url,
              AIEndpointSecurity.permits(url) else {
            throw AIModelDiscoveryError.invalidEndpoint(source)
        }
        components.query = nil
        components.fragment = nil
        return components.url ?? url
    }
}

private struct OllamaTagsResponse: Decodable {
    struct Model: Decodable {
        var name: String
    }

    var models: [Model]
}

private struct OpenAIModelsResponse: Decodable {
    struct Model: Decodable {
        var id: String
    }

    var data: [Model]
}

private struct LMStudioModelsResponse: Decodable {
    struct Model: Decodable {
        var type: String
        var key: String
    }

    var models: [Model]
}
