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
        switch endpoint.kind {
        case .ollama:
            let names = try JSONDecoder().decode(OllamaTagsResponse.self, from: data).models.map(\.name)
            let base = Self.normalizedModels(names)
            return await attachOllamaContextWindows(to: base, endpoint: endpoint, apiKey: apiKey)
        case .openAICompatible:
            // Strictly validate the required {"data":[{"id":"..."}]} envelope before reading optional metadata fields.
            _ = try JSONDecoder().decode(OpenAIModelsResponse.self, from: data)
            let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
            return Self.parseOpenAIModels(from: object)
        }
    }

    private func localHTTPModels(for endpoint: AIEndpoint, apiKey: String?) async throws -> [AIDiscoveredModel] {
        guard LMStudioService.serverAddress(for: endpoint) != nil else {
            return try await models(for: endpoint, apiKey: apiKey)
        }
        var url = try baseURL(from: endpoint)
        url.deleteLastPathComponent()
        url.appendPathComponent("api/v1/models")
        do {
            // The native catalog includes unloaded models, active context lengths, and distinguishes embeddings from LLMs.
            let data = try await catalogData(at: url, apiKey: apiKey)
            let models = try JSONDecoder().decode(LMStudioModelsResponse.self, from: data).models
            let llmModels = models.filter { $0.type == "llm" }
            var contextByKey: [String: Int] = [:]
            for item in llmModels {
                let active = item.loaded_instances?.compactMap { $0.config?.context_length }.first { $0 > 0 }
                let resolved = active ?? item.max_context_length.flatMap { $0 > 0 ? $0 : nil }
                    ?? AIContextWindowEstimator.inferFromModelName(item.key)
                if let resolved {
                    contextByKey[item.key] = resolved
                }
            }
            return Self.normalizedModels(llmModels.map(\.key), contextWindows: contextByKey)
        } catch AIModelDiscoveryError.http(let status) where status == 404 || status == 405 {
            return try await models(for: endpoint, apiKey: apiKey)
        }
    }

    private func attachOllamaContextWindows(
        to models: [AIDiscoveredModel],
        endpoint: AIEndpoint,
        apiKey: String?
    ) async -> [AIDiscoveredModel] {
        guard !models.isEmpty, var showURL = try? baseURL(from: endpoint) else { return models }
        if showURL.lastPathComponent.lowercased() == "v1" {
            showURL.deleteLastPathComponent()
        }
        showURL.appendPathComponent("api")
        showURL.appendPathComponent("show")
        let session = session
        let authorization = Self.authorizationHeader(for: apiKey)
        var updated = models
        await withTaskGroup(of: (Int, Int?).self) { group in
            var nextIndex = 0
            let maxConcurrency = min(8, updated.count)
            func enqueue(_ index: Int) {
                let modelName = updated[index].name
                let targetURL = showURL
                group.addTask {
                    var request = URLRequest(url: targetURL)
                    request.httpMethod = "POST"
                    request.timeoutInterval = 6
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    if let authorization {
                        request.setValue(authorization, forHTTPHeaderField: "Authorization")
                    }
                    request.httpBody = try? JSONSerialization.data(withJSONObject: ["model": modelName, "name": modelName])
                    guard let (data, response) = try? await session.data(for: request, delegate: SubscriptionRedirectBlocker()),
                          let http = response as? HTTPURLResponse,
                          http.url == request.url,
                          (200..<300).contains(http.statusCode)
                    else {
                        return (index, AIContextWindowEstimator.inferFromModelName(modelName))
                    }
                    return (index, Self.ollamaContextWindow(from: data, modelName: modelName))
                }
            }
            for _ in 0..<maxConcurrency {
                enqueue(nextIndex)
                nextIndex += 1
            }
            while let (index, context) = await group.next() {
                updated[index].contextWindow = context
                if nextIndex < updated.count {
                    enqueue(nextIndex)
                    nextIndex += 1
                }
            }
        }
        return updated
    }

    /// Reads Modelfile `num_ctx` first so Ollama memory sizing wins over the model's theoretical maximum.
    public static func ollamaContextWindow(from data: Data, modelName: String) -> Int? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return AIContextWindowEstimator.inferFromModelName(modelName)
        }
        if let parameters = object["parameters"] as? String {
            for line in parameters.split(whereSeparator: \.isNewline) {
                let fields = line.split(whereSeparator: \.isWhitespace)
                if fields.count >= 2, fields[0] == "num_ctx", let value = Int(fields[1]), value > 0 {
                    return value
                }
            }
        }
        if let named = AIContextWindowEstimator.inferFromModelName(modelName) {
            return named
        }
        if let modelInfo = object["model_info"] as? [String: Any] {
            for (key, rawValue) in modelInfo where key.hasSuffix(".context_length") {
                if let value = rawValue as? Int, value > 0 { return value }
                if let value = rawValue as? Double, value.isFinite, value > 0 { return Int(value) }
            }
        }
        return nil
    }

    static func parseOpenAIModels(from object: [String: Any]) -> [AIDiscoveredModel] {
        let items = object["data"] as? [[String: Any]] ?? []
        var names: [String] = []
        var contextWindows: [String: Int] = [:]
        for item in items {
            guard let id = item["id"] as? String else { continue }
            let trimmed = id.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            names.append(trimmed)
            if let window = extractContextWindow(from: item, modelName: trimmed) {
                contextWindows[trimmed] = window
            }
        }
        return normalizedModels(names, contextWindows: contextWindows)
    }

    static func extractContextWindow(from item: [String: Any], modelName: String) -> Int? {
        func positiveInt(_ value: Any?) -> Int? {
            if let int = value as? Int, int > 0 { return int }
            if let number = value as? NSNumber, number.intValue > 0 { return number.intValue }
            if let string = value as? String, let int = Int(string.trimmingCharacters(in: .whitespacesAndNewlines)), int > 0 {
                return int
            }
            return nil
        }
        let keys = [
            "context_window",
            "context_length",
            "max_context_length",
            "max_model_len",
            "input_token_limit",
            "inputTokenLimit",
            "max_input_tokens",
        ]
        for key in keys {
            if let value = positiveInt(item[key]) { return value }
        }
        if let topProvider = item["top_provider"] as? [String: Any],
           let value = positiveInt(topProvider["context_length"]) {
            return value
        }
        return AIContextWindowEstimator.inferFromModelName(modelName)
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

    static func normalizedModels(_ names: [String], contextWindows: [String: Int] = [:]) -> [AIDiscoveredModel] {
        let normalizedNames = names
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let uniqueNames = Set(normalizedNames)
        return uniqueNames
            .sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
            .map { AIDiscoveredModel(name: $0, contextWindow: contextWindows[$0] ?? AIContextWindowEstimator.inferFromModelName($0)) }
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
    struct InstanceConfig: Decodable {
        var context_length: Int?
    }

    struct Instance: Decodable {
        var config: InstanceConfig?
    }

    struct Model: Decodable {
        var type: String
        var key: String
        var max_context_length: Int?
        var loaded_instances: [Instance]?
    }

    var models: [Model]
}
