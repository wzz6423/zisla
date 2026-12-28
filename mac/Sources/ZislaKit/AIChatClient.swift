import Foundation
import ZislaCore

public enum AIChatClientError: LocalizedError, Equatable {
    case invalidEndpoint(String)
    case invalidResponse
    case http(statusCode: Int)

    public var errorDescription: String? {
        switch self {
        case .invalidEndpoint: "端点地址无效"
        case .invalidResponse: "模型返回了无法识别的响应"
        case let .http(statusCode): AppLocalization.text("模型请求失败（HTTP %ld）", statusCode)
        }
    }
}

public struct AIOutboundMessage: Sendable {
    public var role: AIChatRole
    public var content: String

    public var jpeg: Data?

    public init(role: AIChatRole, content: String, jpeg: Data? = nil) {
        self.role = role
        self.content = content
        self.jpeg = jpeg
    }

    fileprivate func payload(_ kind: AgentChannelProtocol) -> Any {
        if kind == .openAIResponses {
            var parts: [[String: Any]] = []
            if role == .assistant {
                if !content.isEmpty { parts.append(["type": "output_text", "text": content]) }
                return parts
            }
            if !content.isEmpty { parts.append(["type": "input_text", "text": content]) }
            if let jpeg {
                parts.append(["type": "input_image", "image_url": "data:image/jpeg;base64," + jpeg.base64EncodedString()])
            }
            return parts
        }
        if kind == .geminiGenerateContent {
            var parts: [[String: Any]] = content.isEmpty ? [] : [["text": content]]
            if let jpeg { parts.append(["inlineData": ["mimeType": "image/jpeg", "data": jpeg.base64EncodedString()]]) }
            return parts
        }
        guard let jpeg else { return content }
        let data = jpeg.base64EncodedString()
        let image: [String: Any] = kind == .anthropicMessages
            ? ["type": "image", "source": ["type": "base64", "media_type": "image/jpeg", "data": data]]
            : ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64," + data]]
        return content.isEmpty ? [image] : [["type": "text", "text": content], image]
    }
}

public struct AIChatResponse: Sendable {
    public var content: String
    public var toolCalls: [AIChatTools.Call]

    public init(content: String, toolCalls: [AIChatTools.Call] = []) {
        self.content = content
        self.toolCalls = toolCalls
    }
}

enum AIEndpointSecurity {
    static func permits(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              let host = url.host?.lowercased(),
              !host.isEmpty else {
            return false
        }
        if scheme == "https" { return true }
        guard scheme == "http" else { return false }
        return host == "localhost" || host == "::1" || host == "[::1]" || isIPv4Loopback(host)
    }

    private static func isIPv4Loopback(_ host: String) -> Bool {
        let components = host.split(separator: ".", omittingEmptySubsequences: false)
        guard components.count == 4,
              components.first == "127",
              components.allSatisfy({ component in
                  guard !component.isEmpty, component.allSatisfy(\.isNumber), let value = Int(component) else {
                      return false
                  }
                  return (0...255).contains(value)
              }) else {
            return false
        }
        return true
    }
}

/// OpenAI Chat Completions-compatible client. Ollama's /v1 endpoint speaks the same protocol, used for local small models to process voice input.
public struct AIChatClient: Sendable {
    private let session: URLSession

    public static let agent = AIChatClient(session: URLSession(
        configuration: .ephemeral, delegate: SubscriptionRedirectBlocker(), delegateQueue: nil
    ))

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func complete(
        endpoint: AIEndpoint,
        protocolKind: AgentChannelProtocol = .openAICompatible,
        model: String,
        systemPrompt: String,
        messages: [AIOutboundMessage],
        apiKey: String? = nil,
        effort: AgentModelEffort? = nil,
        localInference: Bool = false,
        localThinkingEnabled: Bool = false,
        maxOutputTokens: Int? = nil,
        tools: AIChatTools? = nil
    ) async throws -> AIChatResponse {
        let request = try makeRequest(
            endpoint: endpoint,
            protocolKind: protocolKind,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            apiKey: apiKey,
            effort: effort,
            localInference: localInference,
            localThinkingEnabled: localThinkingEnabled,
            stream: false,
            maxOutputTokens: maxOutputTokens,
            tools: tools
        )
        let blocker = messages.contains { $0.jpeg != nil } ? SubscriptionRedirectBlocker() : nil
        let (bytes, response) = try await session.bytes(for: request, delegate: blocker)
        guard let http = response as? HTTPURLResponse else { throw AIChatClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw AIChatClientError.http(statusCode: http.statusCode)
        }
        let limit = 8 * 1_024 * 1_024
        guard response.expectedContentLength <= limit else { throw AIChatClientError.invalidResponse }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw AIChatClientError.invalidResponse }
            data.append(byte)
        }
        let reply = try decodeResponse(data, protocolKind: protocolKind, tools: tools)
        if !reply.toolCalls.isEmpty {
            guard reply.toolCalls.count <= 4, Set(reply.toolCalls.map(\.id)).count == reply.toolCalls.count
            else { throw AIChatClientError.invalidResponse }
            return reply
        }
        let trimmed = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIChatClientError.invalidResponse }
        if localInference, ["<think>", "</think>"].contains(where: { trimmed.localizedCaseInsensitiveContains($0) }) {
            throw AIChatClientError.invalidResponse
        }
        return AIChatResponse(content: trimmed)
    }

    public func stream(
        endpoint: AIEndpoint,
        protocolKind: AgentChannelProtocol = .openAICompatible,
        model: String,
        systemPrompt: String,
        messages: [AIOutboundMessage],
        apiKey: String? = nil,
        effort: AgentModelEffort? = nil,
        localInference: Bool = false,
        localThinkingEnabled: Bool = false,
        maxOutputTokens: Int? = nil,
        onDelta: @Sendable (String) -> Void
    ) async throws -> AIChatResponse {
        let request = try makeRequest(
            endpoint: endpoint,
            protocolKind: protocolKind,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            apiKey: apiKey,
            effort: effort,
            localInference: localInference,
            localThinkingEnabled: localThinkingEnabled,
            stream: true,
            maxOutputTokens: maxOutputTokens
        )
        let blocker = messages.contains { $0.jpeg != nil } ? SubscriptionRedirectBlocker() : nil
        let (bytes, response) = try await session.bytes(for: request, delegate: blocker)
        guard let http = response as? HTTPURLResponse else { throw AIChatClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            throw AIChatClientError.http(statusCode: http.statusCode)
        }
        let limit = 8 * 1_024 * 1_024
        guard response.expectedContentLength <= limit else { throw AIChatClientError.invalidResponse }
        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if !contentType.contains("event-stream") {
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw AIChatClientError.invalidResponse }
                data.append(byte)
            }
            let content = try decodeResponse(data, protocolKind: protocolKind, tools: nil).content
            let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { throw AIChatClientError.invalidResponse }
            if localInference, ["<think>", "</think>"].contains(where: { trimmed.localizedCaseInsensitiveContains($0) }) {
                throw AIChatClientError.invalidResponse
            }
            onDelta(trimmed)
            return AIChatResponse(content: trimmed)
        }
        var totalBytes = 0
        var accumulated = ""
        for try await line in bytes.lines {
            try Task.checkCancellation()
            totalBytes += line.utf8.count
            guard totalBytes <= limit else { throw AIChatClientError.invalidResponse }
            guard line.hasPrefix("data:") else { continue }
            let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
            if payload == "[DONE]" { break }
            if payload.isEmpty { continue }
            guard let chunk = Self.streamDelta(from: Data(payload.utf8), protocolKind: protocolKind),
                  !chunk.isEmpty else { continue }
            accumulated += chunk
            onDelta(chunk)
        }
        let trimmed = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIChatClientError.invalidResponse }
        if localInference, ["<think>", "</think>"].contains(where: { trimmed.localizedCaseInsensitiveContains($0) }) {
            throw AIChatClientError.invalidResponse
        }
        return AIChatResponse(content: trimmed)
    }

    private func makeRequest(
        endpoint: AIEndpoint,
        protocolKind: AgentChannelProtocol,
        model: String,
        systemPrompt: String,
        messages: [AIOutboundMessage],
        apiKey: String?,
        effort: AgentModelEffort?,
        localInference: Bool,
        localThinkingEnabled: Bool,
        stream: Bool,
        maxOutputTokens: Int? = nil,
        tools: AIChatTools? = nil
    ) throws -> URLRequest {
        var url = try completionURL(for: endpoint, protocolKind: protocolKind, model: model, stream: stream)
        if stream, protocolKind == .geminiGenerateContent,
           var components = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            var items = components.queryItems ?? []
            items.append(URLQueryItem(name: "alt", value: "sse"))
            components.queryItems = items
            if let updated = components.url { url = updated }
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        // Local servers may need to load the model before returning the first token.
        request.timeoutInterval = localInference ? 120 : 30
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(stream ? "text/event-stream, application/json" : "application/json", forHTTPHeaderField: "Accept")
        let apiKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !apiKey.isEmpty {
            switch protocolKind {
            case .openAICompatible, .openAIResponses:
                request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            case .anthropicMessages:
                request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            case .geminiGenerateContent:
                request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
            }
        }
        var body = requestBody(
            protocolKind: protocolKind,
            model: model,
            systemPrompt: systemPrompt,
            messages: messages,
            effort: effort,
            stream: stream,
            maxOutputTokens: maxOutputTokens
        )
        if localInference {
            switch protocolKind {
            case .openAICompatible:
                body["temperature"] = 0
                body["reasoning_effort"] = localThinkingEnabled ? (effort ?? .medium).rawValue : "none"
            case .openAIResponses:
                body["reasoning"] = ["effort": localThinkingEnabled ? Self.openAIReasoningEffort(effort ?? .medium) : "none"]
            case .anthropicMessages, .geminiGenerateContent:
                break
            }
        }
        try tools?.configure(&body, protocolKind: protocolKind)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return request
    }

    private static func openAIReasoningEffort(_ effort: AgentModelEffort) -> String {
        switch effort {
        case .low, .medium, .high, .xhigh: effort.rawValue
        case .max, .ultra: "xhigh"
        }
    }

    private static func geminiThinkingBudget(_ effort: AgentModelEffort) -> Int {
        switch effort {
        case .low: 1_024
        case .medium: 4_096
        case .high: 8_192
        case .xhigh: 16_384
        case .max: 24_576
        case .ultra: 32_768
        }
    }

    private static func streamDelta(from data: Data, protocolKind: AgentChannelProtocol) -> String? {
        switch protocolKind {
        case .openAICompatible:
            return try? JSONDecoder().decode(ChatCompletionStreamChunk.self, from: data)
                .choices.first?.delta.content
        case .openAIResponses:
            guard let event = try? JSONDecoder().decode(OpenAIResponsesStreamChunk.self, from: data),
                  event.type == "response.output_text.delta" else { return nil }
            return event.delta
        case .anthropicMessages:
            guard let event = try? JSONDecoder().decode(AnthropicStreamChunk.self, from: data),
                  event.type == "content_block_delta" else { return nil }
            return event.delta?.text
        case .geminiGenerateContent:
            return try? JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data)
                .candidates.first?.content.parts.compactMap(\.visibleText).joined()
        }
    }

    private func completionURL(
        for endpoint: AIEndpoint,
        protocolKind: AgentChannelProtocol,
        model: String,
        stream: Bool = false
    ) throws -> URL {
        let source = endpoint.baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var url = URL(string: source), AIEndpointSecurity.permits(url) else {
            throw AIChatClientError.invalidEndpoint(source)
        }
        switch protocolKind {
        case .openAICompatible:
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if url.lastPathComponent == "completions" { url.deleteLastPathComponent() }
            if url.lastPathComponent == "chat" { url.deleteLastPathComponent() }
            if !path.split(separator: "/").contains("v1") {
                url.appendPathComponent("v1", isDirectory: true)
            }
            url.appendPathComponent("chat")
            url.appendPathComponent("completions")
        case .openAIResponses:
            if url.lastPathComponent == "responses" { url.deleteLastPathComponent() }
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if !path.split(separator: "/").contains("v1") {
                url.appendPathComponent("v1", isDirectory: true)
            }
            url.appendPathComponent("responses")
        case .anthropicMessages:
            let parts = url.path.split(separator: "/").map(String.init)
            if !parts.contains("v1") { url.appendPathComponent("v1", isDirectory: true) }
            if url.lastPathComponent != "messages" { url.appendPathComponent("messages") }
        case .geminiGenerateContent:
            let parts = url.path.split(separator: "/").map(String.init)
            if !parts.contains("v1beta") { url.appendPathComponent("v1beta", isDirectory: true) }
            if url.lastPathComponent != "models" { url.appendPathComponent("models", isDirectory: true) }
            let modelName = model.replacingOccurrences(of: "models/", with: "")
            url.appendPathComponent("\(modelName):\(stream ? "streamGenerateContent" : "generateContent")")
        }
        return url
    }

    private func requestBody(
        protocolKind: AgentChannelProtocol,
        model: String,
        systemPrompt: String,
        messages: [AIOutboundMessage],
        effort: AgentModelEffort?,
        stream: Bool = false,
        maxOutputTokens: Int? = nil
    ) -> [String: Any] {
        switch protocolKind {
        case .openAICompatible:
            var body: [String: Any] = [
                "model": model,
                "stream": stream,
                "messages": makeMessages(systemPrompt: systemPrompt, messages: messages),
            ]
            if let effort { body["reasoning_effort"] = effort.rawValue }
            if let maxOutputTokens, maxOutputTokens > 0 { body["max_tokens"] = maxOutputTokens }
            return body
        case .openAIResponses:
            var body: [String: Any] = [
                "model": model,
                "stream": stream,
                "input": messages.compactMap { message -> [String: Any]? in
                    guard !message.content.isEmpty || message.jpeg != nil else { return nil }
                    let role = message.role == .assistant ? "assistant" : "user"
                    return ["role": role, "content": message.payload(.openAIResponses)]
                },
            ]
            if !systemPrompt.isEmpty { body["instructions"] = systemPrompt }
            if let effort { body["reasoning"] = ["effort": Self.openAIReasoningEffort(effort)] }
            if let maxOutputTokens, maxOutputTokens > 0 { body["max_output_tokens"] = maxOutputTokens }
            return body
        case .anthropicMessages:
            var body: [String: Any] = [
                "model": model,
                "stream": stream,
                "max_tokens": maxOutputTokens.flatMap { $0 > 0 ? $0 : nil } ?? 4_096,
                "messages": messages.compactMap { message -> [String: Any]? in
                    guard !message.content.isEmpty || message.jpeg != nil else { return nil }
                    let role = message.role == .assistant ? "assistant" : "user"
                    return ["role": role, "content": message.payload(protocolKind)]
                },
            ]
            if !systemPrompt.isEmpty { body["system"] = systemPrompt }
            if let effort { body["output_config"] = ["effort": effort.rawValue] }
            return body
        case .geminiGenerateContent:
            var body: [String: Any] = [
                "contents": messages.compactMap { message -> [String: Any]? in
                    guard !message.content.isEmpty || message.jpeg != nil else { return nil }
                    let role = message.role == .assistant ? "model" : "user"
                    return ["role": role, "parts": message.payload(protocolKind)]
                },
            ]
            if !systemPrompt.isEmpty {
                body["systemInstruction"] = ["parts": [["text": systemPrompt]]]
            }
            var generationConfig: [String: Any] = [:]
            if let maxOutputTokens, maxOutputTokens > 0 {
                generationConfig["maxOutputTokens"] = maxOutputTokens
            }
            let lowerModel = model.lowercased()
            if let effort,
               lowerModel.contains("2.5") || lowerModel.contains("thinking") || lowerModel.contains("gemini-3") {
                generationConfig["thinkingConfig"] = ["thinkingBudget": Self.geminiThinkingBudget(effort)]
            }
            if !generationConfig.isEmpty {
                body["generationConfig"] = generationConfig
            }
            return body
        }
    }

    private func decodeResponse(_ data: Data, protocolKind: AgentChannelProtocol, tools: AIChatTools?) throws -> AIChatResponse {
        let toolsEnabled = tools != nil
        let allowedTools = Set(tools?.enabledNames ?? [])
        func validatedToolCall(
            id: String,
            name: String,
            arguments: [String: String],
            providerID: String? = nil,
            signature: String? = nil
        ) throws -> AIChatTools.Call {
            let call = try AIChatTools.Call(id: id, name: name, arguments: arguments, providerID: providerID, signature: signature)
            guard allowedTools.contains(call.name) else { throw AIChatClientError.invalidResponse }
            return call
        }
        do {
            switch protocolKind {
            case .openAICompatible:
                guard let message = try JSONDecoder().decode(ChatCompletionResponse.self, from: data)
                    .choices.first?.message else {
                    throw AIChatClientError.invalidResponse
                }
                let calls = try (toolsEnabled ? message.tool_calls ?? [] : []).map { call in
                    guard call.type == "function" else { throw AIChatClientError.invalidResponse }
                    let input = try JSONDecoder().decode([String: String].self, from: Data(call.function.arguments.utf8))
                    return try validatedToolCall(id: call.id, name: call.function.name, arguments: input)
                }
                return AIChatResponse(content: message.content ?? "", toolCalls: calls)
            case .openAIResponses:
                let response = try JSONDecoder().decode(OpenAIResponsesResponse.self, from: data)
                var textParts: [String] = []
                var calls: [AIChatTools.Call] = []
                for item in response.output ?? [] {
                    switch item.type {
                    case "message":
                        for part in item.content ?? [] where part.type == "output_text" {
                            if let text = part.text, !text.isEmpty { textParts.append(text) }
                        }
                    case "function_call":
                        guard toolsEnabled, let name = item.name, let rawArguments = item.arguments else { continue }
                        let id = item.call_id ?? item.id ?? UUID().uuidString
                        let input = try JSONDecoder().decode([String: String].self, from: Data(rawArguments.utf8))
                        calls.append(try validatedToolCall(id: id, name: name, arguments: input))
                    default:
                        continue
                    }
                }
                if textParts.isEmpty, let fallback = response.output_text, !fallback.isEmpty {
                    textParts.append(fallback)
                }
                return AIChatResponse(content: textParts.joined(separator: "\n"), toolCalls: calls)
            case .anthropicMessages:
                let blocks = try JSONDecoder().decode(AnthropicMessagesResponse.self, from: data).content
                let calls = try blocks.filter { toolsEnabled && $0.type == "tool_use" }.map { block in
                    guard let id = block.id, let name = block.name, let input = block.input else {
                        throw AIChatClientError.invalidResponse
                    }
                    return try validatedToolCall(id: id, name: name, arguments: input)
                }
                return AIChatResponse(content: blocks.compactMap(\.text).joined(separator: "\n"), toolCalls: calls)
            case .geminiGenerateContent:
                let parts = try JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data).candidates.first?.content.parts ?? []
                let calls = try parts.compactMap { part -> AIChatTools.Call? in
                    guard toolsEnabled, let call = part.functionCall else { return nil }
                    return try validatedToolCall(id: call.id ?? UUID().uuidString, name: call.name, arguments: call.args,
                                                 providerID: call.id, signature: part.thoughtSignature)
                }
                return AIChatResponse(content: parts.compactMap(\.visibleText).joined(separator: "\n"), toolCalls: calls)
            }
        } catch let error as AIChatClientError {
            throw error
        } catch {
            throw AIChatClientError.invalidResponse
        }
    }

    private func makeMessages(systemPrompt: String, messages: [AIOutboundMessage]) -> [[String: Any]] {
        var result: [[String: Any]] = []
        if !systemPrompt.isEmpty {
            result.append(["role": AIChatRole.system.rawValue, "content": systemPrompt])
        }
        for message in messages {
            if message.content.isEmpty, message.jpeg == nil { continue }
            result.append(["role": message.role.rawValue, "content": message.payload(.openAICompatible)])
        }
        return result
    }
}

private struct ChatCompletionResponse: Decodable {
    struct Choice: Decodable {
        var message: Message
    }

    struct Message: Decodable {
        var content: String?
        var tool_calls: [ToolCall]?
    }

    struct ToolCall: Decodable {
        struct Function: Decodable { let name: String; let arguments: String }
        let type: String
        let id: String
        let function: Function
    }

    var choices: [Choice]
}

private struct OpenAIResponsesStreamChunk: Decodable {
    var type: String
    var delta: String?
}

private struct OpenAIResponsesResponse: Decodable {
    struct OutputItem: Decodable {
        var id: String?
        var call_id: String?
        var type: String
        var content: [ContentPart]?
        var name: String?
        var arguments: String?
    }

    struct ContentPart: Decodable {
        var type: String
        var text: String?
    }

    var output: [OutputItem]?
    var output_text: String?
}

private struct ChatCompletionStreamChunk: Decodable {
    struct Choice: Decodable {
        var delta: Delta
    }

    struct Delta: Decodable {
        var content: String?
    }

    var choices: [Choice]
}

private struct AnthropicStreamChunk: Decodable {
    struct Delta: Decodable { var text: String? }
    var type: String
    var delta: Delta?
}

private struct AnthropicMessagesResponse: Decodable {
    struct Block: Decodable {
        var text: String?
        var type: String?
        var id: String?
        var name: String?
        var input: [String: String]?
    }
    var content: [Block]
}

private struct GeminiGenerateContentResponse: Decodable {
    struct Candidate: Decodable { var content: Content }
    struct Content: Decodable { var parts: [Part] }
    struct Part: Decodable {
        let text: String?
        let thought: Bool?
        let functionCall: FunctionCall?
        let thoughtSignature: String?
        var visibleText: String? { thought == true ? nil : text }
    }

    struct FunctionCall: Decodable {
        let id: String?
        let name: String
        let args: [String: String]
    }

    var candidates: [Candidate]
}
