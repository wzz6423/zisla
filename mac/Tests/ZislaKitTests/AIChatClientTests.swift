import Foundation
import Network
import os
import Testing

@testable import ZislaCore
@testable import ZislaKit

@MainActor
@Suite(.serialized)
struct AIChatClientTests {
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
            model: "google/gemma-4-e4b", systemPrompt: "", messages: [], effort: .high,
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
            #expect(error.localizedDescription == "模型请求失败（HTTP 401）")
            #expect(!error.localizedDescription.contains("secret-provider-body"))
            #expect(!error.localizedDescription.contains("secret-api-key"))
        }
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
        case .openAICompatible: "authorization: bearer \(apiKey)"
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
        StubURLProtocol.responseURL = try #require(URL(string: "https://other.example/v1/chat/completions"))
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
    nonisolated(unsafe) static var nextResponseBody: String?
    nonisolated(unsafe) static var responseURL: URL?
    nonisolated(unsafe) static var statusCode = 200

    nonisolated static override func canInit(with request: URLRequest) -> Bool { true }

    nonisolated static override func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        let response = HTTPURLResponse(
            url: Self.responseURL ?? request.url!,
            statusCode: Self.statusCode,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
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
        nextResponseBody = nil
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
