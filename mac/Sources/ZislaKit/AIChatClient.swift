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
    public var reasoning: String?

    public init(content: String, toolCalls: [AIChatTools.Call] = [], reasoning: String? = nil) {
        self.content = content
        self.toolCalls = toolCalls
        self.reasoning = reasoning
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

    static func validatedGeminiModelName(_ raw: String) -> String? {
        guard !raw.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        var name = raw.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("models/") {
            name.removeFirst("models/".count)
        }
        guard !name.isEmpty,
              !name.contains("/"),
              !name.contains("\\"),
              !name.contains(".."),
              !name.contains("?"),
              !name.contains("#") else {
            return nil
        }
        return name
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
        let (bytes, response) = try await session.bytes(for: request, delegate: SubscriptionRedirectBlocker())
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
            throw AIChatClientError.invalidResponse
        }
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
        return AIChatResponse(content: trimmed, reasoning: reply.reasoning)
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
        let (bytes, response) = try await session.bytes(for: request, delegate: SubscriptionRedirectBlocker())
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
            throw AIChatClientError.invalidResponse
        }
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
        var accumulated = ""
        try await Self.forEachSSEEvent(in: bytes, limit: limit) { eventType, rawPayload in
            if Self.isStreamErrorEventType(eventType) {
                throw AIChatClientError.invalidResponse
            }
            for data in Self.expandSSEPayloads(rawPayload) {
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                if text == "[DONE]" { return false }
                if text.isEmpty { continue }
                if Self.isStreamErrorPayload(data) {
                    throw AIChatClientError.invalidResponse
                }
                guard let chunk = Self.streamDelta(from: data, protocolKind: protocolKind),
                      !chunk.isEmpty else { continue }
                accumulated += chunk
                onDelta(chunk)
            }
            return true
        }
        let trimmed = accumulated.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw AIChatClientError.invalidResponse }
        if localInference, ["<think>", "</think>"].contains(where: { trimmed.localizedCaseInsensitiveContains($0) }) {
            throw AIChatClientError.invalidResponse
        }
        return AIChatResponse(content: trimmed)
    }

    /// Streams reasoning deltas, visible text deltas, and tool calls across all four supported protocols.
    public func completeStreaming(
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
        tools: AIChatTools? = nil,
        onReasoningDelta: (@Sendable (String) -> Void)? = nil,
        onContentDelta: (@Sendable (String) -> Void)? = nil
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
            maxOutputTokens: maxOutputTokens,
            tools: tools
        )
        let (bytes, response) = try await session.bytes(for: request, delegate: SubscriptionRedirectBlocker())
        guard let http = response as? HTTPURLResponse, http.url == request.url else {
            throw AIChatClientError.invalidResponse
        }
        guard (200..<300).contains(http.statusCode) else {
            throw AIChatClientError.http(statusCode: http.statusCode)
        }
        let limit = 8 * 1_024 * 1_024
        guard response.expectedContentLength <= limit else { throw AIChatClientError.invalidResponse }
        let allowedTools = Set(tools?.enabledNames ?? [])
        let toolsEnabled = tools != nil
        let contentType = http.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if !contentType.contains("event-stream") {
            var data = Data()
            for try await byte in bytes {
                guard data.count < limit else { throw AIChatClientError.invalidResponse }
                data.append(byte)
            }
            let raw = try decodeResponse(data, protocolKind: protocolKind, tools: tools)
            let split = Self.splitInlineThinking(content: raw.content, existingReasoning: raw.reasoning)
            if !raw.toolCalls.isEmpty {
                guard raw.toolCalls.count <= 4, Set(raw.toolCalls.map(\.id)).count == raw.toolCalls.count
                else { throw AIChatClientError.invalidResponse }
                if let reasoning = split.reasoning, !reasoning.isEmpty { onReasoningDelta?(reasoning) }
                return AIChatResponse(content: split.content, toolCalls: raw.toolCalls, reasoning: split.reasoning)
            }
            guard !split.content.isEmpty else { throw AIChatClientError.invalidResponse }
            if let reasoning = split.reasoning, !reasoning.isEmpty { onReasoningDelta?(reasoning) }
            onContentDelta?(split.content)
            return AIChatResponse(content: split.content, reasoning: split.reasoning)
        }

        struct PartialToolCall {
            var id = ""
            var name = ""
            var arguments = ""
        }

        var accumulatedContent = ""
        var accumulatedReasoning = ""
        var splitter = InlineThinkingSplitter()
        var partialTools: [Int: PartialToolCall] = [:]
        var geminiCalls: [AIChatTools.Call] = []

        func emitReasoning(_ chunk: String) {
            guard !chunk.isEmpty else { return }
            accumulatedReasoning += chunk
            onReasoningDelta?(chunk)
        }
        func emitContent(_ chunk: String) {
            guard !chunk.isEmpty else { return }
            accumulatedContent += chunk
            onContentDelta?(chunk)
        }

        try await Self.forEachSSEEvent(in: bytes, limit: limit) { eventType, rawPayload in
            if Self.isStreamErrorEventType(eventType) {
                throw AIChatClientError.invalidResponse
            }
            for data in Self.expandSSEPayloads(rawPayload) {
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespaces)
                if text == "[DONE]" { return false }
                if text.isEmpty { continue }
                if Self.isStreamErrorPayload(data) {
                    throw AIChatClientError.invalidResponse
                }

                switch protocolKind {
                case .openAICompatible:
                    guard let chunk = try? JSONDecoder().decode(ChatCompletionStreamChunk.self, from: data),
                          let delta = chunk.choices.first?.delta else { continue }
                    if let r = delta.reasoning_content ?? delta.reasoning, !r.isEmpty {
                        emitReasoning(r)
                    }
                    if let c = delta.content, !c.isEmpty {
                        let parts = splitter.feed(c)
                        emitReasoning(parts.reasoning)
                        emitContent(parts.content)
                    }
                    if toolsEnabled, let toolDeltas = delta.tool_calls {
                        for item in toolDeltas {
                            var current = partialTools[item.index] ?? PartialToolCall()
                            if let id = item.id, !id.isEmpty { current.id = id }
                            if let name = item.function?.name, !name.isEmpty { current.name += name }
                            if let args = item.function?.arguments, !args.isEmpty { current.arguments += args }
                            partialTools[item.index] = current
                        }
                    }
                case .openAIResponses:
                    guard let event = try? JSONDecoder().decode(OpenAIResponsesStreamChunk.self, from: data) else { continue }
                    switch event.type {
                    case "response.reasoning_summary_text.delta", "response.reasoning_text.delta":
                        if let d = event.delta, !d.isEmpty { emitReasoning(d) }
                    case "response.output_text.delta":
                        if let d = event.delta, !d.isEmpty { emitContent(d) }
                    case "response.output_item.added", "response.output_item.done":
                        guard toolsEnabled, let idx = event.output_index, let item = event.item, item.type == "function_call" else { continue }
                        var current = partialTools[idx] ?? PartialToolCall()
                        if let id = item.call_id ?? item.id, !id.isEmpty { current.id = id }
                        if let name = item.name, !name.isEmpty { current.name = name }
                        if let args = item.arguments, !args.isEmpty { current.arguments = args }
                        partialTools[idx] = current
                    case "response.function_call_arguments.delta":
                        guard toolsEnabled, let idx = event.output_index, let d = event.delta, !d.isEmpty else { continue }
                        var current = partialTools[idx] ?? PartialToolCall()
                        current.arguments += d
                        partialTools[idx] = current
                    default:
                        continue
                    }
                case .anthropicMessages:
                    guard let event = try? JSONDecoder().decode(AnthropicStreamChunk.self, from: data) else { continue }
                    switch event.type {
                    case "content_block_start":
                        guard toolsEnabled, let idx = event.index, let block = event.content_block, block.type == "tool_use" else { continue }
                        partialTools[idx] = PartialToolCall(id: block.id ?? "", name: block.name ?? "", arguments: "")
                    case "content_block_delta":
                        guard let delta = event.delta else { continue }
                        if delta.type == "thinking_delta", let thinking = delta.thinking, !thinking.isEmpty {
                            emitReasoning(thinking)
                        } else if delta.type == "text_delta" || delta.type == nil, let text = delta.text, !text.isEmpty {
                            emitContent(text)
                        } else if toolsEnabled, delta.type == "input_json_delta", let idx = event.index, let part = delta.partial_json {
                            var current = partialTools[idx] ?? PartialToolCall()
                            current.arguments += part
                            partialTools[idx] = current
                        }
                    default:
                        continue
                    }
                case .geminiGenerateContent:
                    guard let chunk = try? JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data),
                          let parts = chunk.candidates.first?.content.parts else { continue }
                    for part in parts {
                        if part.thought == true, let text = part.text, !text.isEmpty {
                            emitReasoning(text)
                        } else if let text = part.visibleText, !text.isEmpty {
                            emitContent(text)
                        }
                        if toolsEnabled, let call = part.functionCall {
                            let validated = try AIChatTools.Call(
                                id: call.id ?? UUID().uuidString,
                                name: call.name,
                                arguments: call.args,
                                providerID: call.id,
                                signature: part.thoughtSignature
                            )
                            guard allowedTools.contains(validated.name) else { throw AIChatClientError.invalidResponse }
                            geminiCalls.append(validated)
                        }
                    }
                }
            }
            return true
        }

        let tail = splitter.finish()
        emitReasoning(tail.reasoning)
        emitContent(tail.content)

        var calls = geminiCalls
        for key in partialTools.keys.sorted() {
            guard let item = partialTools[key], !item.name.isEmpty else { continue }
            let rawArgs = item.arguments.trimmingCharacters(in: .whitespacesAndNewlines)
            let parsedArgs: [String: String]
            do {
                parsedArgs = try JSONDecoder().decode(
                    [String: String].self,
                    from: Data((rawArgs.isEmpty ? "{}" : rawArgs).utf8)
                )
            } catch {
                throw AIChatClientError.invalidResponse
            }
            let call = try AIChatTools.Call(
                id: item.id.isEmpty ? UUID().uuidString : item.id,
                name: item.name,
                arguments: parsedArgs
            )
            guard allowedTools.contains(call.name) else { throw AIChatClientError.invalidResponse }
            calls.append(call)
        }

        let trimmedContent = accumulatedContent.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReasoning = accumulatedReasoning.trimmingCharacters(in: .whitespacesAndNewlines)
        let reasoning = trimmedReasoning.isEmpty ? nil : trimmedReasoning

        if !calls.isEmpty {
            guard calls.count <= 4, Set(calls.map(\.id)).count == calls.count else {
                throw AIChatClientError.invalidResponse
            }
            return AIChatResponse(content: trimmedContent, toolCalls: calls, reasoning: reasoning)
        }
        guard !trimmedContent.isEmpty else { throw AIChatClientError.invalidResponse }
        return AIChatResponse(content: trimmedContent, reasoning: reasoning)
    }

    /// Separates inline `<think>...</think>` blocks from final visible text while merging any structured reasoning.
    public static func splitInlineThinking(content: String, existingReasoning: String? = nil) -> (content: String, reasoning: String?) {
        var splitter = InlineThinkingSplitter()
        let first = splitter.feed(content)
        let tail = splitter.finish()
        let visible = (first.content + tail.content).trimmingCharacters(in: .whitespacesAndNewlines)
        let inlineReasoning = (first.reasoning + tail.reasoning).trimmingCharacters(in: .whitespacesAndNewlines)
        let existing = existingReasoning?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let combined: String? = switch (existing.isEmpty, inlineReasoning.isEmpty) {
        case (true, true): nil
        case (false, true): existing
        case (true, false): inlineReasoning
        case (false, false): existing + "\n\n" + inlineReasoning
        }
        return (visible, combined)
    }

    /// Incrementally routes `<think>...</think>` tag spans into reasoning even when split across SSE chunk boundaries.
    struct InlineThinkingSplitter {
        private static let openTag = "<think>"
        private static let closeTag = "</think>"
        private var inThink = false
        private var buffer = ""

        mutating func feed(_ chunk: String) -> (reasoning: String, content: String) {
            buffer += chunk
            var reasoning = ""
            var content = ""
            while !buffer.isEmpty {
                let tag = inThink ? Self.closeTag : Self.openTag
                if let range = buffer.range(of: tag, options: .caseInsensitive) {
                    let prefix = String(buffer[..<range.lowerBound])
                    if inThink { reasoning += prefix } else { content += prefix }
                    buffer.removeSubrange(..<range.upperBound)
                    inThink.toggle()
                    continue
                }
                let hold = trailingPartialTagLength(in: buffer, tag: tag)
                let emitEnd = buffer.index(buffer.endIndex, offsetBy: -hold)
                if emitEnd > buffer.startIndex {
                    let prefix = String(buffer[..<emitEnd])
                    if inThink { reasoning += prefix } else { content += prefix }
                    buffer.removeSubrange(..<emitEnd)
                }
                break
            }
            return (reasoning, content)
        }

        mutating func finish() -> (reasoning: String, content: String) {
            let leftover = buffer
            buffer = ""
            if inThink {
                return (leftover, "")
            }
            return ("", leftover)
        }

        private func trailingPartialTagLength(in text: String, tag: String) -> Int {
            let lowerText = text.lowercased()
            let maxCheck = min(tag.count - 1, lowerText.count)
            guard maxCheck > 0 else { return 0 }
            for length in stride(from: maxCheck, through: 1, by: -1) {
                if lowerText.hasSuffix(tag.prefix(length)) {
                    return length
                }
            }
            return 0
        }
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
        if protocolKind == .anthropicMessages {
            request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        }
        let apiKey = apiKey?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !apiKey.isEmpty {
            switch protocolKind {
            case .openAICompatible, .openAIResponses:
                request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
            case .anthropicMessages:
                request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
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

    static func forEachSSEEvent(
        in bytes: URLSession.AsyncBytes,
        limit: Int,
        handle: (_ eventType: String?, _ payload: Data) throws -> Bool
    ) async throws {
        let dataPrefix = Data("data:".utf8)
        let eventPrefix = Data("event:".utf8)
        var totalBytes = 0
        var pendingLF = false
        var line = Data()
        var eventType: String?
        var eventData = Data()
        var hasData = false

        func dispatchEvent() throws -> Bool {
            defer {
                eventType = nil
                eventData.removeAll(keepingCapacity: true)
                hasData = false
            }
            guard hasData || eventType != nil else { return true }
            guard String(data: eventData, encoding: .utf8) != nil else {
                throw AIChatClientError.invalidResponse
            }
            return try handle(eventType, eventData)
        }

        func finishLine() throws -> Bool {
            defer { line.removeAll(keepingCapacity: true) }
            if line.isEmpty {
                return try dispatchEvent()
            }
            if line.first == UInt8(ascii: ":") {
                return true
            }
            if line.starts(with: dataPrefix) {
                var value = line.dropFirst(dataPrefix.count)
                if value.first == UInt8(ascii: " ") { value = value.dropFirst() }
                if hasData { eventData.append(UInt8(ascii: "\n")) }
                eventData.append(contentsOf: value)
                hasData = true
            } else if line.starts(with: eventPrefix) {
                var value = line.dropFirst(eventPrefix.count)
                if value.first == UInt8(ascii: " ") { value = value.dropFirst() }
                guard let decoded = String(data: Data(value), encoding: .utf8) else {
                    throw AIChatClientError.invalidResponse
                }
                eventType = decoded.trimmingCharacters(in: .whitespaces)
            }
            return true
        }

        for try await byte in bytes {
            if totalBytes & 4_095 == 0 {
                try Task.checkCancellation()
            }
            totalBytes += 1
            guard totalBytes <= limit else { throw AIChatClientError.invalidResponse }
            if pendingLF {
                pendingLF = false
                if byte == UInt8(ascii: "\n") {
                    continue
                }
            }
            if byte == UInt8(ascii: "\r") {
                if try !finishLine() { return }
                pendingLF = true
            } else if byte == UInt8(ascii: "\n") {
                if try !finishLine() { return }
            } else {
                line.append(byte)
            }
        }
        if !line.isEmpty, try !finishLine() {
            return
        }
        _ = try dispatchEvent()
    }

    // Preserve compatibility with legacy single-newline-delimited JSON SSE streams
    // when a frame is not valid as a single JSON value.
    private static func expandSSEPayloads(_ payload: Data) -> [Data] {
        guard payload.contains(UInt8(ascii: "\n")),
              (try? JSONSerialization.jsonObject(with: payload)) == nil else {
            return [payload]
        }
        let lines = payload
            .split(separator: UInt8(ascii: "\n"), omittingEmptySubsequences: true)
            .map { Data($0) }
        guard lines.count > 1,
              lines.allSatisfy({ line in
                  guard let text = String(data: line, encoding: .utf8)?.trimmingCharacters(in: .whitespaces) else {
                      return false
                  }
                  if text == "[DONE]" { return true }
                  return (try? JSONSerialization.jsonObject(with: line)) is [String: Any]
              }) else {
            return [payload]
        }
        return lines
    }

    private static func isStreamErrorEventType(_ eventType: String?) -> Bool {
        guard let normalized = eventType?.lowercased() else { return false }
        return normalized == "error" || normalized == "response.failed" || normalized == "response.incomplete"
    }

    private static func isStreamErrorPayload(_ data: Data) -> Bool {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return false
        }
        if let error = object["error"], !(error is NSNull) {
            return true
        }
        if let type = (object["type"] as? String)?.lowercased(),
           type == "error" || type == "response.failed" || type == "response.incomplete" {
            return true
        }
        return false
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
            guard let modelName = AIEndpointSecurity.validatedGeminiModelName(model) else {
                throw AIChatClientError.invalidEndpoint(model)
            }
            let parts = url.path.split(separator: "/").map { $0.lowercased() }
            if !parts.contains("v1beta"), !parts.contains("v1alpha") {
                url.appendPathComponent("v1beta", isDirectory: true)
            }
            if url.lastPathComponent != "models" { url.appendPathComponent("models", isDirectory: true) }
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
                let rawReasoning = (message.reasoning_content ?? message.reasoning)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let reasoning = (rawReasoning?.isEmpty == false) ? rawReasoning : nil
                return AIChatResponse(content: message.content ?? "", toolCalls: calls, reasoning: reasoning)
            case .openAIResponses:
                let response = try JSONDecoder().decode(OpenAIResponsesResponse.self, from: data)
                var textParts: [String] = []
                var reasoningParts: [String] = []
                var calls: [AIChatTools.Call] = []
                for item in response.output ?? [] {
                    switch item.type {
                    case "message":
                        for part in item.content ?? [] where part.type == "output_text" {
                            if let text = part.text, !text.isEmpty { textParts.append(text) }
                        }
                    case "reasoning":
                        for part in item.summary ?? [] {
                            if let text = part.text, !text.isEmpty { reasoningParts.append(text) }
                        }
                        for part in item.content ?? [] {
                            if let text = part.text, !text.isEmpty { reasoningParts.append(text) }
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
                let reasoning = reasoningParts.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
                return AIChatResponse(
                    content: textParts.joined(separator: "\n"),
                    toolCalls: calls,
                    reasoning: reasoning.isEmpty ? nil : reasoning
                )
            case .anthropicMessages:
                let blocks = try JSONDecoder().decode(AnthropicMessagesResponse.self, from: data).content
                let calls = try blocks.filter { toolsEnabled && $0.type == "tool_use" }.map { block in
                    guard let id = block.id, let name = block.name, let input = block.input else {
                        throw AIChatClientError.invalidResponse
                    }
                    return try validatedToolCall(id: id, name: name, arguments: input)
                }
                let reasoning = blocks
                    .filter { $0.type == "thinking" }
                    .compactMap(\.thinking)
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return AIChatResponse(
                    content: blocks.compactMap(\.text).joined(separator: "\n"),
                    toolCalls: calls,
                    reasoning: reasoning.isEmpty ? nil : reasoning
                )
            case .geminiGenerateContent:
                let parts = try JSONDecoder().decode(GeminiGenerateContentResponse.self, from: data).candidates.first?.content.parts ?? []
                let calls = try parts.compactMap { part -> AIChatTools.Call? in
                    guard toolsEnabled, let call = part.functionCall else { return nil }
                    return try validatedToolCall(id: call.id ?? UUID().uuidString, name: call.name, arguments: call.args,
                                                 providerID: call.id, signature: part.thoughtSignature)
                }
                let reasoning = parts
                    .filter { $0.thought == true }
                    .compactMap(\.text)
                    .joined(separator: "\n")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return AIChatResponse(
                    content: parts.compactMap(\.visibleText).joined(separator: "\n"),
                    toolCalls: calls,
                    reasoning: reasoning.isEmpty ? nil : reasoning
                )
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
        var reasoning_content: String?
        var reasoning: String?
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
    struct Item: Decodable {
        var id: String?
        var call_id: String?
        var type: String?
        var name: String?
        var arguments: String?
    }

    var type: String
    var delta: String?
    var output_index: Int?
    var item: Item?
}

private struct OpenAIResponsesResponse: Decodable {
    struct OutputItem: Decodable {
        var id: String?
        var call_id: String?
        var type: String
        var content: [ContentPart]?
        var summary: [ContentPart]?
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

    struct ToolCallDelta: Decodable {
        struct FunctionDelta: Decodable {
            var name: String?
            var arguments: String?
        }

        var index: Int
        var id: String?
        var function: FunctionDelta?
    }

    struct Delta: Decodable {
        var content: String?
        var reasoning_content: String?
        var reasoning: String?
        var tool_calls: [ToolCallDelta]?
    }

    var choices: [Choice]
}

private struct AnthropicStreamChunk: Decodable {
    struct ContentBlock: Decodable {
        var type: String?
        var id: String?
        var name: String?
    }

    struct Delta: Decodable {
        var type: String?
        var text: String?
        var thinking: String?
        var partial_json: String?
    }

    var type: String
    var index: Int?
    var content_block: ContentBlock?
    var delta: Delta?
}

private struct AnthropicMessagesResponse: Decodable {
    struct Block: Decodable {
        var text: String?
        var thinking: String?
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
