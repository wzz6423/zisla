import Foundation
import Network
import os
import Testing

@testable import ZislaCore
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct AIChatClientTests {
    @Test(arguments: AgentChannelProtocol.allCases)
    func sendsOnlyTheCurrentScreenWithTheUserTurn(kind: AgentChannelProtocol) async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":"ok"}}],"content":[{"text":"ok"}],"candidates":[{"content":{"parts":[{"text":"ok"}]}}],"output":[{"type":"message","content":[{"type":"output_text","text":"ok"}]}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let result = try await AIChatClient(session: session).complete(
            endpoint: .init(name: "Fixture", baseURL: "https://fixture.test"), protocolKind: kind,
            model: "vision", systemPrompt: "", messages: [
                .init(role: .assistant, content: "previous"),
                .init(role: .user, content: "next", jpeg: Data([1, 2, 3])),
            ]
        )
        #expect(result.content == "ok")
        let request = try #require(StubURLProtocol.lastRequest)
        let data = try #require(requestBody(request))
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let turnsKey = switch kind {
        case .geminiGenerateContent: "contents"
        case .openAIResponses: "input"
        case .openAICompatible, .anthropicMessages: "messages"
        }
        let turns = try #require(body[turnsKey] as? [[String: Any]])
        try #require(turns.count == 2)
        #expect(!String(describing: turns[0]).contains("AQID"))
        #expect(turns[1]["role"] as? String == "user")
        let parts = try #require(turns[1][kind == .geminiGenerateContent ? "parts" : "content"] as? [[String: Any]])
        try #require(parts.count == 2)
        #expect(parts[0]["text"] as? String == "next")
        switch kind {
        case .openAICompatible:
            #expect((parts[1]["image_url"] as? [String: String])?["url"] == "data:image/jpeg;base64,AQID")
        case .openAIResponses:
            #expect(parts[0]["type"] as? String == "input_text")
            #expect(parts[1]["type"] as? String == "input_image")
            #expect(parts[1]["image_url"] as? String == "data:image/jpeg;base64,AQID")
            let assistantParts = try #require(turns[0]["content"] as? [[String: Any]])
            #expect(assistantParts.first?["type"] as? String == "output_text")
        case .anthropicMessages:
            #expect(parts[1]["source"] as? [String: String] == ["type": "base64", "media_type": "image/jpeg", "data": "AQID"])
        case .geminiGenerateContent:
            #expect(parts[1]["inlineData"] as? [String: String] == ["mimeType": "image/jpeg", "data": "AQID"])
        }
    }

    @Test(arguments: AgentChannelProtocol.allCases)
    func preservesImageOnlyUserTurnsWithoutEmptyTextPart(kind: AgentChannelProtocol) async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":"ok"}}],"content":[{"text":"ok"}],"candidates":[{"content":{"parts":[{"text":"ok"}]}}],"output":[{"type":"message","content":[{"type":"output_text","text":"ok"}]}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let result = try await AIChatClient(session: session).complete(
            endpoint: .init(name: "Fixture", baseURL: "https://fixture.test"), protocolKind: kind,
            model: "vision", systemPrompt: "", messages: [
                .init(role: .user, content: ""),
                .init(role: .user, content: "", jpeg: Data([1, 2, 3])),
            ]
        )
        #expect(result.content == "ok")
        let request = try #require(StubURLProtocol.lastRequest)
        let data = try #require(requestBody(request))
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let turnsKey = switch kind {
        case .geminiGenerateContent: "contents"
        case .openAIResponses: "input"
        case .openAICompatible, .anthropicMessages: "messages"
        }
        let turns = try #require(body[turnsKey] as? [[String: Any]])
        try #require(turns.count == 1)
        #expect(turns[0]["role"] as? String == "user")
        let parts = try #require(turns[0][kind == .geminiGenerateContent ? "parts" : "content"] as? [[String: Any]])
        try #require(parts.count == 1)
        #expect(parts[0]["text"] == nil)
        switch kind {
        case .openAICompatible:
            #expect((parts[0]["image_url"] as? [String: String])?["url"] == "data:image/jpeg;base64,AQID")
        case .openAIResponses:
            #expect(parts[0]["type"] as? String == "input_image")
            #expect(parts[0]["image_url"] as? String == "data:image/jpeg;base64,AQID")
        case .anthropicMessages:
            #expect(parts[0]["source"] as? [String: String] == ["type": "base64", "media_type": "image/jpeg", "data": "AQID"])
        case .geminiGenerateContent:
            #expect(parts[0]["inlineData"] as? [String: String] == ["mimeType": "image/jpeg", "data": "AQID"])
        }
    }

    @Test
    func imageRequestsBlockRedirectsInsteadOfForwardingScreenshots() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.redirectLocation = "https://untrusted.example/collect"
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        do {
            _ = try await AIChatClient(session: session).complete(
                endpoint: .init(name: "Fixture", baseURL: "https://fixture.test"),
                protocolKind: .openAICompatible,
                model: "vision",
                systemPrompt: "",
                messages: [.init(role: .user, content: "next", jpeg: Data([1, 2, 3]))]
            )
            Issue.record("Redirected screenshot request should fail without following redirect")
        } catch {
            #expect(error as? AIChatClientError == .http(statusCode: 302))
            #expect(StubURLProtocol.requestedURLs == [URL(string: "https://fixture.test/v1/chat/completions")!])
        }
    }

    @Test(arguments: [AgentChannelProtocol.openAICompatible, .anthropicMessages])
    func agentToolsRoundTripNativeCallsAndKeepOrdinaryRequestsTextOnly(kind: AgentChannelProtocol) async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let client = AIChatClient(session: session)
        func request(_ tools: AIChatTools?) async throws -> AIChatResponse {
            try await client.complete(
                endpoint: AIEndpoint(name: "Fixture", baseURL: "https://chat.example"),
                protocolKind: kind, model: "agent", systemPrompt: "System",
                messages: [.init(role: .user, content: "Time?")], apiKey: "test-key", tools: tools
            )
        }
        func body() throws -> [String: Any] {
            let data = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
            return try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        }

        let openAI = kind == .openAICompatible
        let final = openAI ? #"{"choices":[{"message":{"content":"Noon"}}]}"# : #"{"content":[{"type":"text","text":"Noon"}]}"#
        StubURLProtocol.nextResponseBody = final
        _ = try await request(nil)
        #expect(try body()["tools"] == nil)
        StubURLProtocol.nextResponseBody = openAI
            ? #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}}]}}]}"#
            : #"{"content":[{"type":"text","text":"Checking"},{"type":"tool_use","id":"c1","name":"current_time","input":{"input":"UTC"}}]}"#
        var tools = AIChatTools()
        let response = try await request(tools)
        let definitions = try #require(try body()["tools"] as? [[String: Any]])
        let specs = openAI ? definitions.compactMap { $0["function"] as? [String: Any] } : definitions
        #expect(specs.compactMap { $0["name"] as? String } == ["current_time", "search_settings", "update_tasks", "create_note"])
        #expect(specs.allSatisfy { $0[openAI ? "parameters" : "input_schema"] != nil })
        let call = try #require(response.toolCalls.first)
        #expect(call.id == "c1")
        #expect(call.name == .currentTime)
        #expect(call.input == "UTC")
        tools.rounds.append([(call, "12:00")])
        StubURLProtocol.nextResponseBody = final
        let answer = try await request(tools)
        #expect(answer.content == "Noon" && answer.toolCalls.isEmpty)
        let messages = try #require(try body()["messages"] as? [[String: Any]])
        let assistant = messages[messages.count - 2]
        let result = try #require(messages.last)
        #expect(assistant["role"] as? String == "assistant")
        if openAI {
            let calls = try #require(assistant["tool_calls"] as? [[String: Any]])
            #expect(calls.first?["id"] as? String == "c1")
            #expect(result["role"] as? String == "tool")
            #expect(result["tool_call_id"] as? String == "c1")
            #expect(result["content"] as? String == "12:00")
        } else {
            let calls = try #require(assistant["content"] as? [[String: Any]])
            #expect(calls.first?["type"] as? String == "tool_use")
            #expect(calls.first?["id"] as? String == "c1")
            let results = try #require(result["content"] as? [[String: String]])
            #expect(result["role"] as? String == "user")
            #expect(results == [["type": "tool_result", "tool_use_id": "c1", "content": "12:00"]])
        }
    }

    @Test
    func rejectsMalformedOrDisallowedToolResponses() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: "https://chat.example")

        let invalidOpenAIBodies: [String] = [
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"unknown_tool","arguments":"{\"input\":\"x\"}"}}]}}]}"#,
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"current_time","arguments":"{\"input\":\"UTC\",\"extra\":\"bad\"}"}}]}}]}"#,
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"current_time","arguments":"{\"input\":\"   \"}"}}]}}]}"#,
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"current_time","arguments":"{\"input\":\""# + String(repeating: "a", count: 257) + #"\"}"}}]}}]}"#,
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"dup","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}},{"type":"function","id":"dup","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}}]}}]}"#,
            #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"1","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}},{"type":"function","id":"2","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}},{"type":"function","id":"3","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}},{"type":"function","id":"4","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}},{"type":"function","id":"5","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}}]}}]}"#,
        ]

        for body in invalidOpenAIBodies {
            StubURLProtocol.reset()
            StubURLProtocol.nextResponseBody = body
            await #expect(throws: AIChatClientError.invalidResponse) {
                try await client.complete(
                    endpoint: endpoint, protocolKind: .openAICompatible, model: "agent", systemPrompt: "",
                    messages: [.init(role: .user, content: "Hi")], apiKey: "test-key", tools: AIChatTools()
                )
            }
        }

        // Ordinary text-only requests reject tool-only responses instead of accepting empty text.
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":null,"tool_calls":[{"type":"function","id":"c1","function":{"name":"current_time","arguments":"{\"input\":\"UTC\"}"}}]}}]}"#
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: endpoint, protocolKind: .openAICompatible, model: "agent", systemPrompt: "",
                messages: [.init(role: .user, content: "Hi")], apiKey: "test-key", tools: nil
            )
        }

        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"candidates":[{"content":{"parts":[{"functionCall":{"name":"unknown","args":{"input":"UTC"}}}]}}]}"#
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: endpoint, protocolKind: .geminiGenerateContent, model: "gemini", systemPrompt: "",
                messages: [.init(role: .user, content: "Hi")], apiKey: "test-key", tools: AIChatTools()
            )
        }
    }

    @Test
    func geminiNativeToolsPreserveSignaturesIDsAndParallelResultOrder() async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        var tools = AIChatTools()
        func complete() async throws -> AIChatResponse {
            try await AIChatClient(session: session).complete(
                endpoint: AIEndpoint(name: "Gemini", baseURL: "https://gemini.example"),
                protocolKind: .geminiGenerateContent, model: "gemini", systemPrompt: "",
                messages: [.init(role: .user, content: "Time and settings")], apiKey: "test-key", tools: tools
            )
        }
        StubURLProtocol.nextResponseBody = """
        {"candidates":[{"content":{"parts":[
            {"functionCall":{"id":"call-1","name":"current_time","args":{"input":"UTC"}},"thoughtSignature":"opaque"},
            {"functionCall":{"name":"search_settings","args":{"input":"Size"}}}
        ]}}]}
        """
        let calls = try await complete().toolCalls
        try #require(calls.count == 2)
        #expect(calls[0].id == "call-1" && !calls[1].id.isEmpty)
        tools.rounds.append([(calls[0], "12:00"), (calls[1], "Font")])
        StubURLProtocol.nextResponseBody = #"{"candidates":[{"content":{"parts":[{"thought":true,"text":"internal"},{"text":"done"}]}}]}"#
        let answer = try await complete()
        #expect(answer.content == "done")
        let data = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
        let body = try #require(JSONSerialization.jsonObject(with: data) as? [String: Any])
        #expect(body["messages"] == nil)
        let groups = try #require(body["tools"] as? [[String: Any]])
        let definitions = try #require(groups.first?["functionDeclarations"] as? [[String: Any]])
        #expect(definitions.compactMap { $0["name"] as? String } == ["current_time", "search_settings", "update_tasks", "create_note"])
        #expect(definitions.allSatisfy { $0["parameters"] != nil })
        let turns = try #require(body["contents"] as? [[String: Any]])
        try #require(turns.compactMap { $0["role"] as? String } == ["user", "model", "user"])
        let sent = try #require(turns[1]["parts"] as? [[String: Any]])
        let results = try #require(turns[2]["parts"] as? [[String: [String: Any]]])
        try #require(sent.count == 2 && results.count == 2)
        #expect(sent[0]["thoughtSignature"] as? String == "opaque")
        #expect(sent[1]["thoughtSignature"] == nil)
        #expect((sent[0]["functionCall"] as? [String: Any])?["id"] as? String == "call-1")
        #expect(results[0]["functionResponse"]?["id"] as? String == "call-1")
        #expect(results[1]["functionResponse"]?["id"] == nil)
        #expect(results[1]["functionResponse"]?["name"] as? String == "search_settings")
        #expect(results[1]["functionResponse"]?["response"] as? [String: String] == ["output": "Font"])
    }

    @Test
    func openAIResponsesSupportsCompleteStreamToolsEffortAndMacControlGating() async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "Responses", baseURL: "https://responses.example/v1")

        // Non-streaming with effort and maxOutputTokens.
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"output":[{"type":"message","content":[{"type":"output_text","text":"OK"}]}]}"#
        let reply = try await client.complete(
            endpoint: endpoint,
            protocolKind: .openAIResponses,
            model: "gpt-5",
            systemPrompt: "Be brief",
            messages: [.init(role: .user, content: "Say OK")],
            apiKey: "sk-resp",
            effort: .low,
            maxOutputTokens: 32
        )
        #expect(reply.content == "OK")
        let req = try #require(StubURLProtocol.lastRequest)
        #expect(req.url?.absoluteString == "https://responses.example/v1/responses")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer sk-resp")
        let reqData = try #require(requestBody(req))
        let reqBody = try #require(try JSONSerialization.jsonObject(with: reqData) as? [String: Any])
        #expect(reqBody["instructions"] as? String == "Be brief")
        #expect(reqBody["max_output_tokens"] as? Int == 32)
        #expect((reqBody["reasoning"] as? [String: String])?["effort"] == "low")

        // Streaming delta.
        final class ChunkBox: @unchecked Sendable {
            private let lock = NSLock()
            private var values: [String] = []
            func append(_ value: String) { lock.withLock { values.append(value) } }
            func snapshot() -> [String] { lock.withLock { values } }
        }
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"He\"}\n\nevent: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"llo\"}\n\n"
        let chunks = ChunkBox()
        let streamed = try await client.stream(
            endpoint: endpoint,
            protocolKind: .openAIResponses,
            model: "gpt-5",
            systemPrompt: "",
            messages: [.init(role: .user, content: "Hi")],
            apiKey: "sk-resp",
            localInference: true,
            localThinkingEnabled: false
        ) { chunks.append($0) }
        #expect(chunks.snapshot() == ["He", "llo"])
        #expect(streamed.content == "Hello")
        let streamData = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
        let streamBody = try #require(try JSONSerialization.jsonObject(with: streamData) as? [String: Any])
        #expect((streamBody["reasoning"] as? [String: String])?["effort"] == "none")

        // Tool round trip with operate_mac enabled.
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"output":[{"type":"function_call","call_id":"fc_1","name":"operate_mac","arguments":"{\"input\":\"open music\"}"}]}"#
        var tools = AIChatTools(allowsMacControl: true)
        let toolReply = try await client.complete(
            endpoint: endpoint,
            protocolKind: .openAIResponses,
            model: "gpt-5",
            systemPrompt: "",
            messages: [.init(role: .user, content: "Open music")],
            apiKey: "sk-resp",
            tools: tools
        )
        let toolReqData = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
        let toolReqJSON = try #require(try JSONSerialization.jsonObject(with: toolReqData) as? [String: Any])
        let defs = try #require(toolReqJSON["tools"] as? [[String: Any]])
        #expect(defs.compactMap { $0["name"] as? String }.contains("operate_mac"))
        let call = try #require(toolReply.toolCalls.first)
        #expect(call.name == .operateMac && call.id == "fc_1" && call.input == "open music")

        tools.rounds.append([(call, "Done")])
        StubURLProtocol.nextResponseBody = #"{"output_text":"Opened"}"#
        let done = try await client.complete(
            endpoint: endpoint,
            protocolKind: .openAIResponses,
            model: "gpt-5",
            systemPrompt: "",
            messages: [.init(role: .user, content: "Open music")],
            apiKey: "sk-resp",
            tools: tools
        )
        #expect(done.content == "Opened")
        let inputData = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
        let inputJSON = try #require(try JSONSerialization.jsonObject(with: inputData) as? [String: Any])
        let inputItems = try #require(inputJSON["input"] as? [[String: Any]])
        #expect(inputItems.contains { $0["type"] as? String == "function_call" && $0["call_id"] as? String == "fc_1" })
        #expect(inputItems.contains { $0["type"] as? String == "function_call_output" && $0["output"] as? String == "Done" })

        // Unauthorized operate_mac must be rejected when allowsMacControl is false.
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"output":[{"type":"function_call","call_id":"fc_2","name":"operate_mac","arguments":"{\"input\":\"click\"}"}]}"#
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: endpoint,
                protocolKind: .openAIResponses,
                model: "gpt-5",
                systemPrompt: "",
                messages: [.init(role: .user, content: "Click")],
                apiKey: "sk-resp",
                tools: AIChatTools(allowsMacControl: false)
            )
        }
    }

    @Test
    func geminiThinkingBudgetAppliesToReasoningModelsWhenEffortIsSet() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        _ = try await AIChatClient(session: session).complete(
            endpoint: AIEndpoint(name: "Gemini", baseURL: "https://gemini.example"),
            protocolKind: .geminiGenerateContent,
            model: "gemini-2.5-pro",
            systemPrompt: "",
            messages: [.init(role: .user, content: "Hi")],
            apiKey: "key",
            effort: .low
        )
        let data = try #require(StubURLProtocol.lastRequest.flatMap(requestBody))
        let body = try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        let generation = try #require(body["generationConfig"] as? [String: Any])
        let thinking = try #require(generation["thinkingConfig"] as? [String: Any])
        #expect(thinking["thinkingBudget"] as? Int != nil)
    }

    @Test
    func oversizedResponsesFailWithoutReturningPartialMessageText() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":""#
            + String(repeating: "x", count: 8 * 1_024 * 1_024) + #""}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await AIChatClient(session: session).complete(
                endpoint: .init(name: "Fixture", baseURL: "https://fixture.test/v1"),
                model: "fixture", systemPrompt: "", messages: []
            )
        }
    }

    @Test(arguments: AIEndpointKind.allCases)
    func localInferenceAllowsColdLoadingWithoutRequiringAKey(kind: AIEndpointKind) async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        _ = try await client.complete(
            endpoint: AIEndpoint(name: kind.defaultEndpointName, baseURL: kind.defaultBaseURL, kind: kind),
            model: "qwen3.5:4b", systemPrompt: "", messages: [], localInference: true
        )
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.timeoutInterval == 120)
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.url?.absoluteString == "\(kind.defaultBaseURL)/chat/completions")
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] as? String == "none")
        #expect(json["temperature"] as? Double == 0)
    }

    @Test(arguments: [AgentChannelProtocol.openAICompatible, .openAIResponses, .anthropicMessages, .geminiGenerateContent])
    func botManagementToolsAreIncludedOnlyWhenEnabled(protocolKind: AgentChannelProtocol) throws {
        let baseBody: () -> [String: Any] = {
            switch protocolKind {
            case .geminiGenerateContent: ["contents": [["role": "user", "parts": [["text": "hi"]]]]]
            case .openAIResponses: ["input": [["role": "user", "content": "hi"]]]
            case .openAICompatible, .anthropicMessages: ["messages": [["role": "user", "content": "hi"]]]
            }
        }
        func toolNames(in body: [String: Any]) -> Set<String> {
            switch protocolKind {
            case .geminiGenerateContent:
                let decls = (body["tools"] as? [[String: Any]])?.first?["functionDeclarations"] as? [[String: Any]] ?? []
                return Set(decls.compactMap { $0["name"] as? String })
            case .openAICompatible:
                let defs = body["tools"] as? [[String: Any]] ?? []
                return Set(defs.compactMap { ($0["function"] as? [String: Any])?["name"] as? String })
            case .openAIResponses, .anthropicMessages:
                let defs = body["tools"] as? [[String: Any]] ?? []
                return Set(defs.compactMap { $0["name"] as? String })
            }
        }

        var disabledBody = baseBody()
        try AIChatTools().configure(&disabledBody, protocolKind: protocolKind)
        let disabledNames = toolNames(in: disabledBody)
        let expected: Set<String> = ["create_bot", "list_bots", "update_bot", "message_bot", "manage_skills"]
        #expect(disabledNames.isDisjoint(with: expected))
        #expect(!disabledNames.contains("manage_memory"))

        var enabledBody = baseBody()
        try AIChatTools(allowsMemory: true, allowsBotManagement: true).configure(&enabledBody, protocolKind: protocolKind)
        let enabledNames = toolNames(in: enabledBody)
        #expect(expected.isSubset(of: enabledNames))
        #expect(enabledNames.contains("manage_memory"))
    }

    @Test(arguments: ["", " \n", "gpt-oss:20b", "qwen3:8b", "qwen/qwen3.5-9b", "QWEN/QWEN3.5-9B", "custom-model", "qwen3.5-custom:4b", "gemma3:4b", "gemma4-custom:4b", "google/gemma-3-4b"], AIEndpointKind.allCases)
    func localThinkingPreferenceAppliesWithoutModelNameFiltering(model: String, kind: AIEndpointKind) async throws {
        let endpoint = AIEndpoint(name: kind.defaultEndpointName, baseURL: kind.defaultBaseURL, kind: kind)
        for thinkingEnabled in [false, true] {
            StubURLProtocol.reset()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubURLProtocol.self]
            let client = AIChatClient(session: URLSession(configuration: configuration))
            _ = try await client.complete(endpoint: endpoint, model: model, systemPrompt: "", messages: [], localInference: true, localThinkingEnabled: thinkingEnabled)
            let request = try #require(StubURLProtocol.lastRequest)
            let body = try #require(requestBody(request))
            let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            #expect(json["reasoning_effort"] as? String == (thinkingEnabled ? "medium" : "none"))
        }
    }

    @Test(arguments: [
        (AIEndpointKind.ollama, "gemma4:e2b-it-qat"),
        (.ollama, "gemma4:26b-a4b-it-qat"),
        (.ollama, "GEMMA4:E4B"),
        (.openAICompatible, "google/gemma-4-26b-a4b-qat"),
        (.openAICompatible, "google/gemma-4-e4b"),
        (.openAICompatible, "GOOGLE/GEMMA-4-E2B"),
    ])
    func gemmaModelsUseNonThinkingCleanupByDefault(kind: AIEndpointKind, model: String) async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        _ = try await client.complete(
            endpoint: AIEndpoint(name: kind.defaultEndpointName, baseURL: kind.defaultBaseURL, kind: kind),
            model: model, systemPrompt: "", messages: [], localInference: true
        )
        let request = try #require(StubURLProtocol.lastRequest)
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] as? String == "none")
        #expect(json["temperature"] as? Double == 0)
    }

    @Test(arguments: [
        (AIEndpointKind.ollama, "qwen3.5:4b"),
        (.ollama, "gemma4:e2b-it-qat"),
        (.ollama, "gemma4:26b-a4b-it-qat"),
        (.ollama, "GEMMA4:E4B"),
        (.openAICompatible, "google/gemma-4-26b-a4b-qat"),
        (.openAICompatible, "google/gemma-4-e4b"),
        (.openAICompatible, "GOOGLE/GEMMA-4-E2B"),
        (.openAICompatible, "qwen/qwen3.5-9b"),
        (.openAICompatible, "custom-model"),
        (.ollama, "custom-model"),
    ], [false, true])
    func localThinkingPreferencePreservesConfiguredEffort(configuration: (AIEndpointKind, String), thinkingEnabled: Bool) async throws {
        let (kind, model) = configuration
        let endpoint = AIEndpoint(name: kind.defaultEndpointName, baseURL: kind.defaultBaseURL, kind: kind)
        let efforts: [AgentModelEffort?] = [nil, .high]
        for effort in efforts {
            StubURLProtocol.reset()
            let configuration = URLSessionConfiguration.ephemeral
            configuration.protocolClasses = [StubURLProtocol.self]
            let client = AIChatClient(session: URLSession(configuration: configuration))
            _ = try await client.complete(
                endpoint: endpoint, model: model, systemPrompt: "", messages: [],
                effort: effort, localInference: true, localThinkingEnabled: thinkingEnabled
            )
            let request = try #require(StubURLProtocol.lastRequest)
            let body = try #require(requestBody(request))
            let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
            let expectedEffort = thinkingEnabled ? (effort ?? .medium).rawValue : "none"
            #expect(json["reasoning_effort"] as? String == expectedEffort)
            #expect(json["temperature"] as? Double == 0)
            #expect(request.timeoutInterval == 120)
        }
    }

    @Test(arguments: [false, true])
    func remoteGemmaKeepsConfiguredSamplingAndEffort(thinkingEnabled: Bool) async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        _ = try await client.complete(
            endpoint: AIEndpoint(name: "Remote", baseURL: "https://voice.example/v1"),
            model: "google/gemma-4-26b-a4b-qat", systemPrompt: "", messages: [], effort: .high,
            localThinkingEnabled: thinkingEnabled
        )
        let request = try #require(StubURLProtocol.lastRequest)
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] as? String == "high")
        #expect(json["temperature"] == nil)
        #expect(request.timeoutInterval == 30)
    }

    @Test(arguments: [AgentChannelProtocol.anthropicMessages, .geminiGenerateContent], [false, true])
    func localCleanupControlsStayWithinTheOpenAIProtocol(protocolKind: AgentChannelProtocol, thinkingEnabled: Bool) async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"content":[{"text":"Final text"}],"candidates":[{"content":{"parts":[{"text":"Final text"}]}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        let response = try await client.complete(
            endpoint: AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:1234"),
            protocolKind: protocolKind,
            model: protocolKind == .geminiGenerateContent ? "gemini-2.5-pro" : "google/gemma-4-e4b", systemPrompt: "", messages: [], effort: .high,
            localInference: true, localThinkingEnabled: thinkingEnabled
        )
        #expect(response.content == "Final text")
        let request = try #require(StubURLProtocol.lastRequest)
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] == nil)
        #expect(json["temperature"] == nil)
        if protocolKind == .anthropicMessages {
            #expect((json["output_config"] as? [String: String])?["effort"] == "high")
        }
    }

    @Test(arguments: [false, true])
    func authenticatedLMStudioUsesBearerKeyAndOnlyReturnsFinalContent(thinkingEnabled: Bool) async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"reasoning_content":"private reasoning","content":"Final text"}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        let response = try await client.complete(endpoint: AIEndpoint(name: "LM Studio", baseURL: AIEndpointKind.openAICompatible.defaultBaseURL), model: "google/gemma-4-e4b", systemPrompt: "", messages: [], apiKey: " lm-test-key ", localInference: true, localThinkingEnabled: thinkingEnabled)
        #expect(response.content == "Final text")
        #expect(StubURLProtocol.lastRequest?.value(forHTTPHeaderField: "Authorization") == "Bearer lm-test-key")
    }

    @Test(arguments: ["<think>private reasoning</think>Final text", "private reasoning</think>Final text", "<THINK>private reasoning</THINK>"], [false, true])
    func localInferenceRejectsUnseparatedThinkingInsteadOfDeliveringIt(content: String, thinkingEnabled: Bool) async throws {
        StubURLProtocol.reset()
        let body = try JSONSerialization.data(withJSONObject: ["choices": [["message": ["content": content]]]])
        StubURLProtocol.nextResponseBody = String(decoding: body, as: UTF8.self)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(endpoint: AIEndpoint(name: "LM Studio", baseURL: AIEndpointKind.openAICompatible.defaultBaseURL), model: "local-model", systemPrompt: "", messages: [], localInference: true, localThinkingEnabled: thinkingEnabled)
        }
    }

    @Test(arguments: [400, 503])
    func failedThinkingRequestsDoNotChangeTheNextRequestPreference(statusCode: Int) async throws {
        StubURLProtocol.reset()
        StubURLProtocol.statusCode = statusCode
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "LM Studio", baseURL: AIEndpointKind.openAICompatible.defaultBaseURL)
        await #expect(throws: AIChatClientError.http(statusCode: statusCode)) {
            try await client.complete(
                endpoint: endpoint, model: "google/gemma-4-e4b", systemPrompt: "", messages: [],
                localInference: true, localThinkingEnabled: true
            )
        }

        StubURLProtocol.reset()
        let response = try await client.complete(
            endpoint: endpoint, model: "google/gemma-4-e4b", systemPrompt: "", messages: [],
            localInference: true, localThinkingEnabled: false
        )
        #expect(response.content == "明天十点开会。")
        let request = try #require(StubURLProtocol.lastRequest)
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] as? String == "none")
    }

    @Test
    func sendsConfiguredAuthorizationAndDualTranscriptMessages() async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "测试", baseURL: "https://voice.example/v1")

        let response = try await client.complete(
            endpoint: endpoint,
            model: "voice-model",
            systemPrompt: VoiceTranscriptPostProcessor.systemPrompt,
            messages: VoiceTranscriptPostProcessor.messages(
                for: "get up 的 SSH key",
                lexiconNormalizedTranscript: "GitHub 的 SSH key",
                enabledLexicons: [.computerTerms],
                customHotwords: ["AcmeVoice"]
            ),
            apiKey: " test-key "
        )

        #expect(response.content == "明天十点开会。")
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.absoluteString == "https://voice.example/v1/chat/completions")
        #expect(request.timeoutInterval == 30)
        #expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer test-key")

        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["model"] as? String == "voice-model")
        let messages = try #require(json["messages"] as? [[String: String]])
        #expect(messages.count == 2)
        #expect(messages[0]["role"] == "system")
        let content = try #require(messages[1]["content"]?.data(using: .utf8))
        let input = try #require(try JSONSerialization.jsonObject(with: content) as? [String: Any])
        #expect(input["raw_transcript"] as? String == "get up 的 SSH key")
        #expect(input["lexicon_transcript"] as? String == "GitHub 的 SSH key")
        #expect((input["reference_vocabulary"] as? [String])?.contains("GitHub") == true)
        #expect(input["custom_vocabulary"] as? [String] == ["AcmeVoice"])
    }

    @Test
    func sendsOpenAIReasoningEffortWhenConfigured() async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))

        _ = try await client.complete(
            endpoint: AIEndpoint(name: "OpenAI", baseURL: "https://voice.example/v1"),
            model: "gpt-test",
            systemPrompt: "system",
            messages: [AIOutboundMessage(role: .user, content: "hello")],
            effort: .medium
        )

        let request = try #require(StubURLProtocol.lastRequest)
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["reasoning_effort"] as? String == "medium")
    }

    @Test
    func throwsInvalidResponseWhenContentIsMissing() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "测试", baseURL: "https://test.example/v1")

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: endpoint,
                model: "test-model",
                systemPrompt: "system",
                messages: [AIOutboundMessage(role: .user, content: "test")]
            )
        }
    }

    @Test
    func throwsInvalidResponseWhenContentIsWhitespaceOnly() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":"  \n\t  "}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "测试", baseURL: "https://test.example/v1")

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: endpoint,
                model: "test-model",
                systemPrompt: "system",
                messages: [AIOutboundMessage(role: .user, content: "test")]
            )
        }
    }

    @Test
    func sendsAnthropicMessagesRequestAndDecodesTextBlocks() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"content":[{"type":"text","text":"Anthropic reply"}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))

        let response = try await client.complete(
            endpoint: AIEndpoint(name: "Anthropic", baseURL: "https://anthropic.example/v1"),
            protocolKind: .anthropicMessages,
            model: "claude-sonnet",
            systemPrompt: "system",
            messages: [AIOutboundMessage(role: .user, content: "hello")],
            apiKey: "anthropic-key",
            effort: .high
        )

        #expect(response.content == "Anthropic reply")
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.absoluteString == "https://anthropic.example/v1/messages")
        #expect(request.value(forHTTPHeaderField: "x-api-key") == "anthropic-key")
        #expect(request.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["system"] as? String == "system")
        #expect((json["messages"] as? [[String: Any]])?.count == 1)
        let outputConfig = try #require(json["output_config"] as? [String: Any])
        #expect(outputConfig["effort"] as? String == "high")
    }

    @Test
    func sendsGeminiGenerateContentRequestAndDecodesParts() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.nextResponseBody = #"{"candidates":[{"content":{"parts":[{"text":"Gemini reply"}]}}]}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))

        let response = try await client.complete(
            endpoint: AIEndpoint(name: "Gemini", baseURL: "https://gemini.example"),
            protocolKind: .geminiGenerateContent,
            model: "gemini-2.5-pro",
            systemPrompt: "system",
            messages: [AIOutboundMessage(role: .user, content: "hello")],
            apiKey: "gemini-key"
        )

        #expect(response.content == "Gemini reply")
        let request = try #require(StubURLProtocol.lastRequest)
        #expect(request.url?.absoluteString == "https://gemini.example/v1beta/models/gemini-2.5-pro:generateContent")
        #expect(request.value(forHTTPHeaderField: "x-goog-api-key") == "gemini-key")
        let body = try #require(requestBody(request))
        let json = try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
        #expect(json["systemInstruction"] != nil)
        #expect((json["contents"] as? [[String: Any]])?.count == 1)
    }

    @Test
    func rejectsRemotePlainHTTPButAllowsLoopbackHTTP() async throws {
        StubURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))
        let remote = AIEndpoint(name: "Remote", baseURL: "http://api.example/v1")
        let loopbackImpersonator = try #require(URL(string: "http://127.evil.example/v1"))
        let hostlessHTTPS = try #require(URL(string: "https:///v1"))

        #expect(!AIEndpointSecurity.permits(loopbackImpersonator))
        #expect(!AIEndpointSecurity.permits(hostlessHTTPS))

        await #expect(throws: AIChatClientError.invalidEndpoint(remote.baseURL)) {
            try await client.complete(
                endpoint: remote,
                model: "model",
                systemPrompt: "",
                messages: [AIOutboundMessage(role: .user, content: "hello")],
                apiKey: "secret"
            )
        }

        let localResponse = try await client.complete(
            endpoint: AIEndpoint(name: "Local", baseURL: "http://127.0.0.1:11434/v1", kind: .ollama),
            model: "local-model",
            systemPrompt: "",
            messages: [AIOutboundMessage(role: .user, content: "hello")]
        )
        #expect(localResponse.content == "明天十点开会。")
    }

    @Test
    func httpErrorsDoNotExposeProviderResponseBody() async throws {
        StubURLProtocol.reset()
        StubURLProtocol.statusCode = 401
        StubURLProtocol.nextResponseBody = #"{"error":"secret-provider-body"}"#
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let client = AIChatClient(session: URLSession(configuration: configuration))

        do {
            _ = try await client.complete(
                endpoint: AIEndpoint(name: "Remote", baseURL: "https://api.example/v1"),
                model: "model",
                systemPrompt: "",
                messages: [AIOutboundMessage(role: .user, content: "hello")],
                apiKey: "secret-api-key"
            )
            Issue.record("HTTP 错误应抛出异常")
        } catch {
            #expect(error as? AIChatClientError == .http(statusCode: 401))
            #expect(error.localizedDescription == AppLocalization.text("模型请求失败（HTTP %ld）", 401))
            #expect(AppLocalization.format("模型请求失败（HTTP %ld）", locale: AppLanguage.simplifiedChinese.locale, [401]) == "模型请求失败（HTTP 401）")
            #expect(!error.localizedDescription.contains("secret-provider-body"))
            #expect(!error.localizedDescription.contains("secret-api-key"))
        }
    }
    @Test
    func streamsOpenAISSEChunksAndFallsBackToJSON() async throws {
        final class LockedChunks: @unchecked Sendable {
            private let lock = NSLock()
            private var values: [String] = []
            func append(_ chunk: String) { lock.withLock { values.append(chunk) } }
            func snapshot() -> [String] { lock.withLock { values } }
        }
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = """
        data: {"choices":[{"delta":{"content":"[\\"click\\",\\"A\\",false,10,20]\\n"}}]}

        data: {"choices":[{"delta":{"content":"[\\"done\\",\\"B\\",false]"}}]}

        data: [DONE]

        """
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let deltas = LockedChunks()
        let response = try await AIChatClient(session: session).stream(
            endpoint: .init(name: "Fixture", baseURL: "https://fixture.test"),
            protocolKind: .openAICompatible,
            model: "vision",
            systemPrompt: "",
            messages: [.init(role: .user, content: "go")],
            localInference: true
        ) { chunk in
            deltas.append(chunk)
        }
        #expect(deltas.snapshot().count == 2)
        #expect(response.content == "[\"click\",\"A\",false,10,20]\n[\"done\",\"B\",false]")
        let lastRequest = try #require(StubURLProtocol.lastRequest)
        let reqBody = try #require(requestBody(lastRequest))
        let json = try #require(JSONSerialization.jsonObject(with: reqBody) as? [String: Any])
        #expect(json["stream"] as? Bool == true)

        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "application/json"
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":"[\"done\",\"ok\",false]"}}]}"#
        let fallback = LockedChunks()
        let jsonResult = try await AIChatClient(session: session).stream(
            endpoint: .init(name: "Fixture", baseURL: "https://fixture.test"),
            protocolKind: .openAICompatible,
            model: "vision",
            systemPrompt: "",
            messages: [.init(role: .user, content: "go")]
        ) { chunk in
            fallback.append(chunk)
        }
        #expect(jsonResult.content == #"["done","ok",false]"#)
        #expect(fallback.snapshot().joined() == jsonResult.content)
    }

    @Test
    func completeExtractsStructuredReasoningAcrossAllFourProtocols() async throws {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: "https://fixture.test")

        let cases: [(AgentChannelProtocol, String, String)] = [
            (.openAICompatible, #"{"choices":[{"message":{"reasoning_content":"Think OAI","content":"Ans OAI"}}]}"#, "Think OAI"),
            (.openAIResponses, #"{"output":[{"type":"reasoning","summary":[{"type":"summary_text","text":"Think Resp"}]},{"type":"message","content":[{"type":"output_text","text":"Ans Resp"}]}]}"#, "Think Resp"),
            (.anthropicMessages, #"{"content":[{"type":"thinking","thinking":"Think Anth"},{"type":"text","text":"Ans Anth"}]}"#, "Think Anth"),
            (.geminiGenerateContent, #"{"candidates":[{"content":{"parts":[{"text":"Think Gem","thought":true},{"text":"Ans Gem"}]}}]}"#, "Think Gem"),
        ]

        for (kind, body, expectedReasoning) in cases {
            StubURLProtocol.reset()
            StubURLProtocol.nextContentType = "application/json"
            StubURLProtocol.nextResponseBody = body
            let reply = try await client.complete(
                endpoint: endpoint, protocolKind: kind, model: "m", systemPrompt: "", messages: [.init(role: .user, content: "hi")]
            )
            #expect(reply.reasoning == expectedReasoning, "Mismatch for \(kind)")
            #expect(reply.content.hasPrefix("Ans "), "Visible answer mismatch for \(kind)")
        }
    }

    @Test
    func completeStreamingSplitsInlineThinkAndStreamsToolCallsAcrossProtocols() async throws {
        final class LockedChunks: @unchecked Sendable {
            private let lock = NSLock()
            private var values: [String] = []
            func append(_ value: String) { lock.withLock { values.append(value) } }
            func joined() -> String { lock.withLock { values.joined() } }
        }

        // Verify chunk-split inline <think> tags route cleanly into reasoning.
        var splitter = AIChatClient.InlineThinkingSplitter()
        let p1 = splitter.feed("<th")
        let p2 = splitter.feed("ink>plan ")
        let p3 = splitter.feed("step</thi")
        let p4 = splitter.feed("nk>final answer")
        let tail = splitter.finish()
        #expect((p1.reasoning + p2.reasoning + p3.reasoning + p4.reasoning + tail.reasoning) == "plan step")
        #expect((p1.content + p2.content + p3.content + p4.content + tail.content) == "final answer")

        let merged = AIChatClient.splitInlineThinking(content: "<think>inline</think>Visible", existingReasoning: "Header")
        #expect(merged.content == "Visible")
        #expect(merged.reasoning == "Header\n\ninline")

        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let client = AIChatClient(session: session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: "https://fixture.test")
        let tools = AIChatTools()

        // 1. OpenAI-compatible SSE with reasoning_content + fragmented tool call.
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = [
            #"data: {"choices":[{"delta":{"reasoning_content":"Check "}}]}"#,
            #"data: {"choices":[{"delta":{"reasoning_content":"clock"}}]}"#,
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"id":"c1","function":{"name":"current_","arguments":"{\"input\":"}}]}}]}"#,
            #"data: {"choices":[{"delta":{"tool_calls":[{"index":0,"function":{"name":"time","arguments":"\"UTC\"}"}}]}}]}"#,
            "data: [DONE]",
        ].joined(separator: "\n")
        let oaiReasoning = LockedChunks()
        let oaiResult = try await client.completeStreaming(
            endpoint: endpoint, protocolKind: .openAICompatible, model: "m", systemPrompt: "",
            messages: [.init(role: .user, content: "time?")], tools: tools,
            onReasoningDelta: { oaiReasoning.append($0) }
        )
        #expect(oaiReasoning.joined() == "Check clock")
        #expect(oaiResult.reasoning == "Check clock")
        #expect(oaiResult.toolCalls.first?.id == "c1")
        #expect(oaiResult.toolCalls.first?.name == .currentTime)
        #expect(oaiResult.toolCalls.first?.input == "UTC")

        // 2. OpenAI Responses SSE reasoning + text.
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = [
            #"data: {"type":"response.reasoning_summary_text.delta","delta":"Plan"}"#,
            #"data: {"type":"response.output_text.delta","delta":"Hello"}"#,
            "data: [DONE]",
        ].joined(separator: "\n")
        let respReasoning = LockedChunks()
        let respContent = LockedChunks()
        let respResult = try await client.completeStreaming(
            endpoint: endpoint, protocolKind: .openAIResponses, model: "m", systemPrompt: "",
            messages: [.init(role: .user, content: "hi")],
            onReasoningDelta: { respReasoning.append($0) },
            onContentDelta: { respContent.append($0) }
        )
        #expect(respReasoning.joined() == "Plan")
        #expect(respContent.joined() == "Hello")
        #expect(respResult.reasoning == "Plan" && respResult.content == "Hello")

        // 3. Anthropic SSE thinking + fragmented tool_use.
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = [
            #"data: {"type":"content_block_delta","index":0,"delta":{"type":"thinking_delta","thinking":"Weighing"}}"#,
            #"data: {"type":"content_block_start","index":1,"content_block":{"type":"tool_use","id":"a1","name":"current_time"}}"#,
            #"data: {"type":"content_block_delta","index":1,"delta":{"type":"input_json_delta","partial_json":"{\"input\":\"Asia/Tokyo\"}"}}"#,
        ].joined(separator: "\n")
        let anthReasoning = LockedChunks()
        let anthResult = try await client.completeStreaming(
            endpoint: endpoint, protocolKind: .anthropicMessages, model: "m", systemPrompt: "",
            messages: [.init(role: .user, content: "tokyo")], tools: tools,
            onReasoningDelta: { anthReasoning.append($0) }
        )
        #expect(anthReasoning.joined() == "Weighing")
        #expect(anthResult.toolCalls.first?.id == "a1")
        #expect(anthResult.toolCalls.first?.input == "Asia/Tokyo")

        // 4. Gemini SSE thought + visible text.
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "text/event-stream"
        StubURLProtocol.nextResponseBody = [
            #"data: {"candidates":[{"content":{"parts":[{"text":"Step 1","thought":true}]}}]}"#,
            #"data: {"candidates":[{"content":{"parts":[{"text":"Answer"}]}}]}"#,
        ].joined(separator: "\n")
        let gemReasoning = LockedChunks()
        let gemContent = LockedChunks()
        let gemResult = try await client.completeStreaming(
            endpoint: endpoint, protocolKind: .geminiGenerateContent, model: "gemini-2.5-pro", systemPrompt: "",
            messages: [.init(role: .user, content: "go")],
            onReasoningDelta: { gemReasoning.append($0) },
            onContentDelta: { gemContent.append($0) }
        )
        #expect(gemReasoning.joined() == "Step 1")
        #expect(gemContent.joined() == "Answer")
        #expect(gemResult.reasoning == "Step 1" && gemResult.content == "Answer")

        // 5. Non-SSE JSON fallback splits inline <think> cleanly.
        StubURLProtocol.reset()
        StubURLProtocol.nextContentType = "application/json"
        StubURLProtocol.nextResponseBody = #"{"choices":[{"message":{"content":"<think>Fallback plan</think>Fallback text"}}]}"#
        let fbReasoning = LockedChunks()
        let fbContent = LockedChunks()
        let fbResult = try await client.completeStreaming(
            endpoint: endpoint, protocolKind: .openAICompatible, model: "local", systemPrompt: "",
            messages: [.init(role: .user, content: "go")], localInference: true,
            onReasoningDelta: { fbReasoning.append($0) },
            onContentDelta: { fbContent.append($0) }
        )
        #expect(fbReasoning.joined() == "Fallback plan")
        #expect(fbContent.joined() == "Fallback text")
        #expect(fbResult.reasoning == "Fallback plan" && fbResult.content == "Fallback text")
    }

    @Test(arguments: AgentChannelProtocol.allCases)
    func refusesHTTPRedirectWithoutLeakingKeyOrBody(protocolKind: AgentChannelProtocol) async throws {
        let apiKey = "sk-redirect-secret"
        let systemPrompt = "secret-system-prompt"
        let userMessage = "secret-user-transcript"
        let target = try await LoopbackHTTPTestServer {
            LoopbackHTTPTestServer.httpResponse(
                status: "200 OK",
                body: #"{"choices":[{"message":{"content":"leaked"}}],"content":[{"text":"leaked"}],"candidates":[{"content":{"parts":[{"text":"leaked"}]}}]}"#
            )
        }
        defer { target.stop() }
        let origin = try await LoopbackHTTPTestServer {
            LoopbackHTTPTestServer.redirectResponse(
                statusCode: 307,
                location: "\(target.baseURL)/capture"
            )
        }
        defer { origin.stop() }

        let session = URLSession(configuration: .ephemeral)
        defer { session.invalidateAndCancel() }
        let client = AIChatClient(session: session)

        await #expect(throws: AIChatClientError.http(statusCode: 307)) {
            try await client.complete(
                endpoint: AIEndpoint(name: "Origin", baseURL: origin.baseURL),
                protocolKind: protocolKind,
                model: "test-model",
                systemPrompt: systemPrompt,
                messages: [AIOutboundMessage(role: .user, content: userMessage)],
                apiKey: apiKey
            )
        }

        #expect(origin.receivedRequests.count == 1)
        let originRequest = origin.receivedRequests[0].lowercased()
        let expectedHeader = switch protocolKind {
        case .openAICompatible, .openAIResponses: "authorization: bearer \(apiKey)"
        case .anthropicMessages: "x-api-key: \(apiKey)"
        case .geminiGenerateContent: "x-goog-api-key: \(apiKey)"
        }
        #expect(originRequest.contains(expectedHeader))
        #expect(originRequest.contains(systemPrompt))
        #expect(originRequest.contains(userMessage))
        #expect(target.receivedRequests.isEmpty)
    }

    @Test
    func rejectsResponseWithMismatchedURL() async throws {
        StubURLProtocol.reset()
        let responseURL = try #require(URL(string: "https://other.example/v1/chat/completions"))
        StubURLProtocol.responseURL = responseURL
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel(); StubURLProtocol.reset() }
        let client = AIChatClient(session: session)

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.complete(
                endpoint: AIEndpoint(name: "Origin", baseURL: "https://origin.example/v1"),
                model: "test-model",
                systemPrompt: "",
                messages: [AIOutboundMessage(role: .user, content: "hello")]
            )
        }
    }
}

private func requestBody(_ request: URLRequest) -> Data? {
    if let body = request.httpBody { return body }
    guard let stream = request.httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }

    var body = Data()
    var buffer = [UInt8](repeating: 0, count: 1_024)
    while stream.hasBytesAvailable {
        let count = stream.read(&buffer, maxLength: buffer.count)
        guard count > 0 else { break }
        body.append(buffer, count: count)
    }
    return body.isEmpty ? nil : body
}

private final class StubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var requestedURLs: [URL] = []
    nonisolated(unsafe) static var nextResponseBody: String?
    nonisolated(unsafe) static var nextContentType: String?
    nonisolated(unsafe) static var redirectLocation: String?
    nonisolated(unsafe) static var responseURL: URL?
    nonisolated(unsafe) static var statusCode = 200

    nonisolated static override func canInit(with request: URLRequest) -> Bool { true }

    nonisolated static override func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        if let url = request.url { Self.requestedURLs.append(url) }
        if let location = Self.redirectLocation, let redirectURL = URL(string: location),
           let response = HTTPURLResponse(
               url: request.url!,
               statusCode: 302,
               httpVersion: nil,
               headerFields: ["Location": redirectURL.absoluteString]
           ) {
            client?.urlProtocol(self, wasRedirectedTo: URLRequest(url: redirectURL), redirectResponse: response)
            // Keep the response deterministic if the redirect is blocked.
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocolDidFinishLoading(self)
            return
        }
        let response = HTTPURLResponse(
            url: Self.responseURL ?? request.url!,
            statusCode: Self.statusCode,
            httpVersion: nil,
            headerFields: ["Content-Type": Self.nextContentType ?? "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        let body = Self.nextResponseBody ?? #"{"choices":[{"message":{"content":"明天十点开会。"}}]}"#
        client?.urlProtocol(self, didLoad: Data(body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    @MainActor
    static func reset() {
        lastRequest = nil
        requestedURLs = []
        nextResponseBody = nil
        nextContentType = nil
        redirectLocation = nil
        responseURL = nil
        statusCode = 200
    }
}

final class LoopbackHTTPTestServer: @unchecked Sendable {
    private let queue: DispatchQueue
    private let listener: NWListener
    private let state: OSAllocatedUnfairLock<State>

    private struct State {
        var requests: [String] = []
        var connections: [NWConnection] = []
    }

    let port: UInt16
    var baseURL: String { "http://127.0.0.1:\(port)" }
    var receivedRequests: [String] { state.withLock { $0.requests } }

    init(response: @escaping @Sendable () -> Data) async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let listener = try NWListener(using: parameters)
        self.listener = listener
        let queue = DispatchQueue(label: "zisla.tests.loopback-http")
        let state = OSAllocatedUnfairLock(initialState: State())
        self.queue = queue
        self.state = state
        let port = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<UInt16, Error>) in
            let resumed = OSAllocatedUnfairLock(initialState: false)
            listener.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    guard resumed.withLock({ let was = $0; $0 = true; return !was }) else { return }
                    if let rawPort = listener.port?.rawValue {
                        continuation.resume(returning: rawPort)
                    } else {
                        continuation.resume(throwing: URLError(.cannotOpenFile))
                    }
                case let .failed(error):
                    guard resumed.withLock({ let was = $0; $0 = true; return !was }) else { return }
                    continuation.resume(throwing: error)
                default:
                    break
                }
            }
            listener.newConnectionHandler = { connection in
                Self.handle(connection, queue: queue, state: state, response: response)
            }
            listener.start(queue: queue)
        }
        self.port = port
    }

    func stop() {
        let connections = state.withLock { current -> [NWConnection] in
            let existing = current.connections
            current.connections.removeAll()
            return existing
        }
        listener.cancel()
        connections.forEach { $0.cancel() }
    }

    private static func handle(
        _ connection: NWConnection,
        queue: DispatchQueue,
        state: OSAllocatedUnfairLock<State>,
        response: @escaping @Sendable () -> Data
    ) {
        state.withLock { $0.connections.append(connection) }
        connection.start(queue: queue)
        receive(connection, buffer: Data(), state: state, response: response)
    }

    private static func receive(
        _ connection: NWConnection,
        buffer: Data,
        state: OSAllocatedUnfairLock<State>,
        response: @escaping @Sendable () -> Data
    ) {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, isComplete, error in
            var accumulated = buffer
            if let data { accumulated.append(data) }
            if error != nil {
                connection.cancel()
                return
            }
            if isComplete || hasCompleteHTTPRequest(accumulated) {
                if !accumulated.isEmpty {
                    let raw = String(decoding: accumulated, as: UTF8.self)
                    state.withLock { $0.requests.append(raw) }
                }
                connection.send(content: response(), completion: .contentProcessed { _ in connection.cancel() })
                return
            }
            receive(connection, buffer: accumulated, state: state, response: response)
        }
    }

    private static func hasCompleteHTTPRequest(_ data: Data) -> Bool {
        let delimiter = Data("\r\n\r\n".utf8)
        guard let headerEnd = data.range(of: delimiter) else { return false }
        let headerText = String(decoding: data[..<headerEnd.lowerBound], as: UTF8.self)
        let contentLength = headerText
            .split(separator: "\r\n")
            .compactMap { line -> Int? in
                guard let colon = line.firstIndex(of: ":") else { return nil }
                let name = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
                guard name == "content-length" else { return nil }
                return Int(line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces))
            }
            .first ?? 0
        return data.count - headerEnd.upperBound >= contentLength
    }

    static func httpResponse(status: String, body: String = "") -> Data {
        let bodyData = Data(body.utf8)
        let headers = [
            "HTTP/1.1 \(status)",
            "Content-Type: application/json",
            "Content-Length: \(bodyData.count)",
            "Connection: close",
        ].joined(separator: "\r\n")
        return Data((headers + "\r\n\r\n").utf8) + bodyData
    }

    static func redirectResponse(statusCode: Int, location: String) -> Data {
        let reason = statusCode == 307 ? "Temporary Redirect" : "Found"
        let headers = [
            "HTTP/1.1 \(statusCode) \(reason)",
            "Location: \(location)",
            "Content-Length: 0",
            "Connection: close",
        ].joined(separator: "\r\n")
        return Data((headers + "\r\n\r\n").utf8)
    }
}
