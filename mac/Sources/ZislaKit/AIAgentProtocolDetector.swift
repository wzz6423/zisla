import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import ZislaCore

public struct AIAgentProtocolDetector: Sendable {
    public struct ProtocolDetectionResult: Identifiable, Equatable, Sendable {
        public var id: AgentChannelProtocol { protocolKind }
        public let protocolKind: AgentChannelProtocol
        public let normalizedBaseURL: String
        public let testedModel: String
        public let supported: Bool
        public let statusCode: Int?
        public let latencyMilliseconds: Int?
        public let detail: String?

        public init(
            protocolKind: AgentChannelProtocol,
            normalizedBaseURL: String,
            testedModel: String,
            supported: Bool,
            statusCode: Int? = nil,
            latencyMilliseconds: Int? = nil,
            detail: String? = nil
        ) {
            self.protocolKind = protocolKind
            self.normalizedBaseURL = normalizedBaseURL
            self.testedModel = testedModel
            self.supported = supported
            self.statusCode = statusCode
            self.latencyMilliseconds = latencyMilliseconds
            self.detail = detail
        }
    }

    public struct ModelTestResult: Identifiable, Equatable, Sendable {
        public var id: String { model }
        public let model: String
        public let succeeded: Bool
        public let statusCode: Int?
        public let latencyMilliseconds: Int?
        public let detail: String?

        public init(
            model: String,
            succeeded: Bool,
            statusCode: Int? = nil,
            latencyMilliseconds: Int? = nil,
            detail: String? = nil
        ) {
            self.model = model
            self.succeeded = succeeded
            self.statusCode = statusCode
            self.latencyMilliseconds = latencyMilliseconds
            self.detail = detail
        }
    }

    private static let defaultSession: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        return URLSession(configuration: configuration, delegate: SubscriptionRedirectBlocker(), delegateQueue: nil)
    }()

    private let session: URLSession
    var effectiveSession: URLSession { session }

    public init(session: URLSession? = nil) {
        self.session = session ?? Self.defaultSession
    }

    /// Normalizes a pasted endpoint URL to the base format expected by each protocol.
    public static func normalizeBaseURL(_ raw: String, for protocolKind: AgentChannelProtocol) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while value.hasSuffix("/") { value.removeLast() }
        for suffix in ["/chat/completions", "/responses", "/v1/messages", "/messages"] {
            if value.lowercased().hasSuffix(suffix) {
                value.removeLast(suffix.count)
                break
            }
        }
        if let range = value.range(of: #"/models/[^/]+:(?:streamGenerateContent|generateContent)$"#, options: [.regularExpression, .caseInsensitive]) {
            value.removeSubrange(range)
        }
        while value.hasSuffix("/") { value.removeLast() }
        guard !value.isEmpty, var components = URLComponents(string: value), components.host?.isEmpty == false else {
            return value
        }
        var path = components.path
        while path.hasSuffix("/") { path.removeLast() }
        switch protocolKind {
        case .anthropicMessages:
            if path.lowercased().hasSuffix("/v1") {
                path.removeLast(3)
            }
        case .openAICompatible, .openAIResponses:
            if path.isEmpty {
                path = "/v1"
            }
        case .geminiGenerateContent:
            if path.isEmpty {
                path = "/v1beta"
            } else if path.lowercased() == "/v1" {
                path = "/v1beta"
            } else if !path.lowercased().contains("v1beta") && !path.lowercased().contains("v1alpha") {
                path += "/v1beta"
            }
        }
        components.path = path
        components.query = nil
        components.fragment = nil
        var result = components.string ?? value
        while result.hasSuffix("/") { result.removeLast() }
        return result
    }

    public func detectProtocols(
        baseURL: String,
        apiKey: String,
        probeModel: String = "",
        candidateModels: [String] = []
    ) async -> [ProtocolDetectionResult] {
        let trimmedModel = probeModel.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidates = candidateModels
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        if trimmedModel.isEmpty, candidates.isEmpty {
            let normalized = Self.normalizeBaseURL(baseURL, for: .openAICompatible)
            let route = AgentRoute(
                channelID: UUID(),
                endpointGroupID: UUID(),
                accountID: UUID(),
                baseURL: normalized,
                protocolKind: .openAICompatible,
                model: ""
            )
            let fetched = await AIAgentModelCatalogService(session: session).fetch(route: route, apiKey: apiKey)
            candidates = fetched.models
        }
        return await withTaskGroup(of: (Int, ProtocolDetectionResult).self) { group in
            for (index, kind) in AgentChannelProtocol.allCases.enumerated() {
                let model = trimmedModel.isEmpty ? Self.pickModel(from: candidates, for: kind) : trimmedModel
                group.addTask {
                    let result = await self.probeProtocol(kind, baseURL: baseURL, apiKey: apiKey, model: model)
                    return (index, result)
                }
            }
            var ordered = Array<ProtocolDetectionResult?>(repeating: nil, count: AgentChannelProtocol.allCases.count)
            for await (index, result) in group {
                ordered[index] = result
            }
            return ordered.compactMap { $0 }
        }
    }

    public func testModels(
        baseURL: String,
        protocolKind: AgentChannelProtocol,
        apiKey: String,
        models: [String]
    ) async -> [ModelTestResult] {
        let clean = models.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !clean.isEmpty else { return [] }
        let concurrencyLimit = min(6, clean.count)
        return await withTaskGroup(of: (Int, ModelTestResult).self) { group in
            var nextIndex = 0
            for _ in 0..<concurrencyLimit {
                let index = nextIndex
                let model = clean[index]
                nextIndex += 1
                group.addTask {
                    let result = await self.testModel(baseURL: baseURL, protocolKind: protocolKind, apiKey: apiKey, model: model)
                    return (index, result)
                }
            }
            var ordered = Array<ModelTestResult?>(repeating: nil, count: clean.count)
            for await (index, result) in group {
                ordered[index] = result
                if nextIndex < clean.count {
                    let scheduledIndex = nextIndex
                    let model = clean[scheduledIndex]
                    nextIndex += 1
                    group.addTask {
                        let result = await self.testModel(baseURL: baseURL, protocolKind: protocolKind, apiKey: apiKey, model: model)
                        return (scheduledIndex, result)
                    }
                }
            }
            return ordered.compactMap { $0 }
        }
    }

    public func testModel(
        baseURL: String,
        protocolKind: AgentChannelProtocol,
        apiKey: String,
        model: String
    ) async -> ModelTestResult {
        let probe = await probeProtocol(protocolKind, baseURL: baseURL, apiKey: apiKey, model: model)
        return ModelTestResult(
            model: model,
            succeeded: probe.supported,
            statusCode: probe.statusCode,
            latencyMilliseconds: probe.latencyMilliseconds,
            detail: probe.detail
        )
    }

    private func probeProtocol(
        _ kind: AgentChannelProtocol,
        baseURL: String,
        apiKey: String,
        model: String
    ) async -> ProtocolDetectionResult {
        let normalized = Self.normalizeBaseURL(baseURL, for: kind)
        guard let url = URL(string: normalized), AIEndpointSecurity.permits(url) else {
            return ProtocolDetectionResult(
                protocolKind: kind,
                normalizedBaseURL: normalized,
                testedModel: model,
                supported: false,
                detail: AppLocalization.text("端点地址无效")
            )
        }
        guard !model.isEmpty else {
            return ProtocolDetectionResult(
                protocolKind: kind,
                normalizedBaseURL: normalized,
                testedModel: "",
                supported: false,
                detail: AppLocalization.text("请先填写试用模型或获取模型列表")
            )
        }
        let startedAt = Date()
        var response = await sendProbe(kind, normalizedBaseURL: normalized, apiKey: apiKey, model: model, disableReasoning: true)
        if kind == .openAIResponses, response.statusCode == 400 {
            // Some compatible relays reject the optional reasoning field on minimal probes.
            response = await sendProbe(kind, normalizedBaseURL: normalized, apiKey: apiKey, model: model, disableReasoning: false)
        }
        let latency = Int(Date().timeIntervalSince(startedAt) * 1_000)
        return ProtocolDetectionResult(
            protocolKind: kind,
            normalizedBaseURL: normalized,
            testedModel: model,
            supported: response.supported,
            statusCode: response.statusCode,
            latencyMilliseconds: latency,
            detail: response.detail
        )
    }

    private func sendProbe(
        _ kind: AgentChannelProtocol,
        normalizedBaseURL: String,
        apiKey: String,
        model: String,
        disableReasoning: Bool
    ) async -> (supported: Bool, statusCode: Int?, detail: String?) {
        do {
            guard let request = try buildProbeRequest(
                kind,
                normalizedBaseURL: normalizedBaseURL,
                apiKey: apiKey,
                model: model,
                disableReasoning: disableReasoning
            ) else {
                return (false, nil, AppLocalization.text("端点地址无效"))
            }
            let (data, rawResponse) = try await session.data(for: request, delegate: SubscriptionRedirectBlocker())
            guard let http = rawResponse as? HTTPURLResponse else {
                return (false, nil, AppLocalization.text("渠道返回了无法识别的结果"))
            }
            guard (200..<300).contains(http.statusCode) else {
                return (false, http.statusCode, AppLocalization.text("渠道请求失败（HTTP %ld）", http.statusCode))
            }
            let valid = Self.isValidProbePayload(data, for: kind)
            return (
                valid,
                http.statusCode,
                valid ? nil : AppLocalization.text("渠道返回了无法识别的结果")
            )
        } catch {
            return (false, nil, error.localizedDescription)
        }
    }

    func buildProbeRequest(
        _ kind: AgentChannelProtocol,
        normalizedBaseURL: String,
        apiKey: String,
        model: String,
        disableReasoning: Bool
    ) throws -> URLRequest? {
        guard var url = URL(string: normalizedBaseURL), AIEndpointSecurity.permits(url) else { return nil }
        let body: [String: Any]
        switch kind {
        case .openAICompatible:
            let parts = url.path.split(separator: "/").map(String.init)
            if !parts.contains("v1") { url.appendPathComponent("v1", isDirectory: true) }
            url.appendPathComponent("chat")
            url.appendPathComponent("completions")
            body = [
                "model": model,
                "messages": [["role": "user", "content": "."]],
                "max_tokens": 16,
            ]
        case .openAIResponses:
            let parts = url.path.split(separator: "/").map(String.init)
            if !parts.contains("v1") { url.appendPathComponent("v1", isDirectory: true) }
            url.appendPathComponent("responses")
            var payload: [String: Any] = [
                "model": model,
                "input": [["role": "user", "content": [["type": "input_text", "text": "."]]]],
                "max_output_tokens": 16,
            ]
            if disableReasoning {
                payload["reasoning"] = ["effort": "none"]
            }
            body = payload
        case .anthropicMessages:
            let parts = url.path.split(separator: "/").map(String.init)
            if !parts.contains("v1") { url.appendPathComponent("v1", isDirectory: true) }
            url.appendPathComponent("messages")
            body = [
                "model": model,
                "messages": [["role": "user", "content": "."]],
                "max_tokens": 16,
            ]
        case .geminiGenerateContent:
            guard let modelName = AIEndpointSecurity.validatedGeminiModelName(model) else {
                return nil
            }
            let parts = url.path.split(separator: "/").map { $0.lowercased() }
            if !parts.contains("v1beta"), !parts.contains("v1alpha") {
                url.appendPathComponent("v1beta", isDirectory: true)
            }
            if url.lastPathComponent != "models" {
                url.appendPathComponent("models", isDirectory: true)
            }
            url.appendPathComponent("\(modelName):generateContent")
            body = [
                "contents": [["role": "user", "parts": [["text": "."]]]],
                "generationConfig": ["maxOutputTokens": 16],
            ]
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if kind == .anthropicMessages {
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty {
            switch kind {
            case .openAICompatible, .openAIResponses:
                request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            case .anthropicMessages:
                request.setValue(key, forHTTPHeaderField: "x-api-key")
            case .geminiGenerateContent:
                request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    /// Reasoning models may spend all 16 probe tokens inside reasoning output; validate the envelope rather than text length.
    static func isValidProbePayload(_ data: Data, for kind: AgentChannelProtocol) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return false }
        switch kind {
        case .openAICompatible:
            return object["choices"] is [[String: Any]]
        case .openAIResponses:
            return object["output"] is [[String: Any]] || object["output_text"] is String
        case .anthropicMessages:
            return object["content"] is [[String: Any]]
        case .geminiGenerateContent:
            return object["candidates"] is [[String: Any]]
        }
    }

    private static func pickModel(from models: [String], for kind: AgentChannelProtocol) -> String {
        guard !models.isEmpty else { return "" }
        let preferred: [String] = switch kind {
        case .anthropicMessages: ["claude"]
        case .geminiGenerateContent: ["gemini"]
        case .openAIResponses, .openAICompatible: ["gpt", "o1", "o3", "o4", "qwen"]
        }
        return models.first { model in
            let lower = model.lowercased()
            return preferred.contains { lower.contains($0) }
        } ?? models[0]
    }
}

public enum AIAgentIconService {
    public enum IconError: Error, Equatable {
        case invalidURL
        case unavailable
        case invalidImage
    }

    public static let maximumDownloadBytes = 256 * 1_024
    public static let iconPixelDimension = 64

    public static func fetchFavicon(for baseURL: String, session: URLSession? = nil) async throws -> Data {
        guard let parsed = URL(string: baseURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              parsed.scheme?.lowercased() == "https",
              let host = parsed.host,
              !host.isEmpty,
              AIEndpointSecurity.permits(parsed)
        else {
            throw IconError.invalidURL
        }
        var origin = URLComponents()
        origin.scheme = "https"
        origin.host = host
        origin.port = parsed.port
        guard let originURL = origin.url else { throw IconError.invalidURL }

        let client: URLSession
        let ownsSession: Bool
        if let session {
            client = session
            ownsSession = false
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 10
            configuration.timeoutIntervalForResource = 12
            configuration.httpCookieStorage = nil
            configuration.urlCredentialStorage = nil
            client = URLSession(configuration: configuration, delegate: SubscriptionRedirectBlocker(), delegateQueue: nil)
            ownsSession = true
        }
        defer { if ownsSession { client.invalidateAndCancel() } }

        for path in ["apple-touch-icon.png", "favicon.ico"] {
            let candidate = originURL.appendingPathComponent(path)
            var request = URLRequest(url: candidate)
            request.timeoutInterval = 10
            guard let (bytes, response) = try? await client.bytes(for: request, delegate: SubscriptionRedirectBlocker()),
                  let http = response as? HTTPURLResponse,
                  (200..<300).contains(http.statusCode),
                  response.expectedContentLength <= maximumDownloadBytes
            else { continue }
            var data = Data()
            var overflowed = false
            do {
                for try await byte in bytes {
                    if data.count >= maximumDownloadBytes {
                        overflowed = true
                        break
                    }
                    data.append(byte)
                }
            } catch {
                continue
            }
            if overflowed || data.isEmpty { continue }
            if let normalized = try? normalizeImageData(data) {
                return normalized
            }
        }
        throw IconError.unavailable
    }

    public static func normalizeImageData(_ data: Data) throws -> Data {
        guard !data.isEmpty, data.count <= 4 * 1_024 * 1_024,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else {
            throw IconError.invalidImage
        }
        let maxSide = CGFloat(iconPixelDimension)
        let width = CGFloat(image.width)
        let height = CGFloat(image.height)
        guard width > 0, height > 0 else { throw IconError.invalidImage }
        let scale = min(1, maxSide / max(width, height))
        let targetWidth = max(1, Int((width * scale).rounded()))
        let targetHeight = max(1, Int((height * scale).rounded()))
        guard let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(
                  data: nil,
                  width: targetWidth,
                  height: targetHeight,
                  bitsPerComponent: 8,
                  bytesPerRow: 0,
                  space: colorSpace,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
              )
        else {
            throw IconError.invalidImage
        }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: targetWidth, height: targetHeight))
        guard let resized = context.makeImage() else { throw IconError.invalidImage }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.png.identifier as CFString, 1, nil) else {
            throw IconError.invalidImage
        }
        CGImageDestinationAddImage(destination, resized, nil)
        guard CGImageDestinationFinalize(destination) else { throw IconError.invalidImage }
        let png = output as Data
        guard !png.isEmpty, png.count <= AgentChannelIcon.maximumImageBytes else {
            throw IconError.invalidImage
        }
        return png
    }
}
