import Foundation
import os
import Testing

@testable import ZislaCore
@testable import ZislaKit

struct AIChatStreamingAndDetectorTests {
    @Test(arguments: [
        (AgentChannelProtocol.anthropicMessages, "event: error\ndata: {\"type\":\"error\",\"error\":{\"type\":\"overloaded_error\",\"message\":\"Overloaded\"}}\n\n"),
        (.anthropicMessages, "event: error\ndata: overloaded\n\n"),
        (.openAIResponses, "event: response.failed\ndata: {\"type\":\"response.failed\",\"response\":{\"status\":\"failed\"}}\n\n"),
        (.openAIResponses, "event: error\ndata: {\"type\":\"error\",\"error\":{\"message\":\"Boom\"}}\n\n"),
        (.openAIResponses, "event: response.incomplete\ndata: {\"type\":\"response.incomplete\",\"response\":{\"status\":\"incomplete\"}}\n\n"),
        (.openAICompatible, "data: {\"error\":{\"message\":\"Upstream failed\"}}\n\n"),
        (.geminiGenerateContent, "data: {\"error\":{\"code\":500,\"message\":\"Internal error\"}}\n\n"),
    ])
    func midStreamErrorsThrowInvalidResponseAfterPartialDelta(kind: AgentChannelProtocol, errorEvent: String) async throws {
        let partialChunk = switch kind {
        case .anthropicMessages:
            "event: content_block_delta\ndata: {\"type\":\"content_block_delta\",\"index\":0,\"delta\":{\"type\":\"text_delta\",\"text\":\"partial\"}}\n\n"
        case .openAIResponses:
            "event: response.output_text.delta\ndata: {\"type\":\"response.output_text.delta\",\"delta\":\"partial\"}\n\n"
        case .openAICompatible:
            "data: {\"choices\":[{\"delta\":{\"content\":\"partial\"}}]}\n\n"
        case .geminiGenerateContent:
            "data: {\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"partial\"}]}}]}\n\n"
        }
        let body = Data((partialChunk + errorEvent).utf8)
        let fixture = ScopedHTTPFixture { _, client, proto in
            let response = HTTPURLResponse(
                url: proto.request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: body)
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }
        let client = AIChatClient(session: fixture.session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: fixture.baseURL)

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.completeStreaming(
                endpoint: endpoint,
                protocolKind: kind,
                model: "gemini-2.5-pro",
                systemPrompt: "",
                messages: [.init(role: .user, content: "hi")]
            )
        }
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.stream(
                endpoint: endpoint,
                protocolKind: kind,
                model: "gemini-2.5-pro",
                systemPrompt: "",
                messages: [.init(role: .user, content: "hi")],
                onDelta: { _ in }
            )
        }
    }

    @Test
    func ssePreservesUnicodeLineSeparatorAndJoinsMultilineDataEvents() async throws {
        let streamText = [
            "data: {\"choices\":[{\"delta\":",
            "data: {\"content\":\"hello\u{2028}world\"}}]}",
            "",
            "data: [DONE]",
            "",
        ].joined(separator: "\r\n")
        let fixture = ScopedHTTPFixture { _, client, proto in
            let response = HTTPURLResponse(
                url: proto.request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: Data(streamText.utf8))
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }
        let client = AIChatClient(session: fixture.session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: fixture.baseURL)

        let collectedStream = LockedText()
        let streamResult = try await client.stream(
            endpoint: endpoint,
            protocolKind: .openAICompatible,
            model: "m",
            systemPrompt: "",
            messages: [.init(role: .user, content: "hi")],
            onDelta: { collectedStream.append($0) }
        )
        #expect(streamResult.content == "hello\u{2028}world")
        #expect(collectedStream.value == "hello\u{2028}world")

        let collectedComplete = LockedText()
        let completeResult = try await client.completeStreaming(
            endpoint: endpoint,
            protocolKind: .openAICompatible,
            model: "m",
            systemPrompt: "",
            messages: [.init(role: .user, content: "hi")],
            onContentDelta: { collectedComplete.append($0) }
        )
        #expect(completeResult.content == "hello\u{2028}world")
        #expect(collectedComplete.value == "hello\u{2028}world")

        // Verify raw SSE framing splits on CR, LF, and CRLF and joins multi-line data with "\n".
        let rawEvents = OSAllocatedUnfairLock(initialState: [(String?, String)]())
        let rawFixture = ScopedHTTPFixture { request, client, proto in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            let payload = "event: note\r\ndata: line1\rdata: line2\ndata: line3\r\n\r\ndata: trailing"
            client.urlProtocol(proto, didLoad: Data(payload.utf8))
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { rawFixture.tearDown() }
        let (bytes, _) = try await rawFixture.session.bytes(for: URLRequest(url: URL(string: rawFixture.baseURL)!))
        try await AIChatClient.forEachSSEEvent(in: bytes, limit: 1_024) { eventType, data in
            rawEvents.withLock { $0.append((eventType, String(decoding: data, as: UTF8.self))) }
            return true
        }
        let parsed = rawEvents.withLock { $0 }
        #expect(parsed.count == 2)
        #expect(parsed[0].0 == "note")
        #expect(parsed[0].1 == "line1\nline2\nline3")
        #expect(parsed[1].0 == nil)
        #expect(parsed[1].1 == "trailing")
    }

    @Test(.timeLimit(.minutes(1)))
    func sseRejectsOversizedNewlineFreeStreamBeforeEOF() async throws {
        let limit = 8 * 1_024 * 1_024
        let chunkSize = 256 * 1_024
        let chunk = Data(repeating: UInt8(ascii: "x"), count: chunkSize)
        let prefix = Data("data: ".utf8)

        let fixture = ScopedHTTPFixture(streaming: true) { request, client, proto, isStopped in
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: prefix)
            var sent = prefix.count
            // Send slightly past the 8 MB limit with no newline and deliberately keep the stream open (no EOF).
            while sent <= limit + chunkSize, !isStopped() {
                client.urlProtocol(proto, didLoad: chunk)
                sent += chunk.count
            }
        }
        defer { fixture.tearDown() }
        let client = AIChatClient(session: fixture.session)
        let endpoint = AIEndpoint(name: "Fixture", baseURL: fixture.baseURL)

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.completeStreaming(
                endpoint: endpoint,
                protocolKind: .openAICompatible,
                model: "m",
                systemPrompt: "",
                messages: [.init(role: .user, content: "hi")]
            )
        }
        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.stream(
                endpoint: endpoint,
                protocolKind: .openAICompatible,
                model: "m",
                systemPrompt: "",
                messages: [.init(role: .user, content: "hi")],
                onDelta: { _ in }
            )
        }
    }

    @Test
    func malformedStreamedToolArgumentsThrowInvalidResponse() async throws {
        let body = Data(
            "data: {\"choices\":[{\"delta\":{\"tool_calls\":[{\"index\":0,\"id\":\"c1\",\"function\":{\"name\":\"current_time\",\"arguments\":\"{broken\"}}]}}]}\n\ndata: [DONE]\n\n"
                .utf8
        )
        let fixture = ScopedHTTPFixture { _, client, proto in
            let response = HTTPURLResponse(
                url: proto.request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "text/event-stream"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: body)
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }
        let client = AIChatClient(session: fixture.session)

        await #expect(throws: AIChatClientError.invalidResponse) {
            try await client.completeStreaming(
                endpoint: AIEndpoint(name: "Fixture", baseURL: fixture.baseURL),
                protocolKind: .openAICompatible,
                model: "m",
                systemPrompt: "",
                messages: [.init(role: .user, content: "time?")],
                tools: AIChatTools()
            )
        }
    }

    @Test(arguments: ["../../admin", "google/gemini-2.5-pro", "models/models/gemini-2.5-pro", "gemini-2.5-pro?key=x", "gemini-2.5-pro#frag", "gemini\\admin", "gemini-2.5-pro\n", ""])
    func rejectsUnsafeGeminiModelNamesWithoutNetworkRequests(model: String) async throws {
        let requestCount = OSAllocatedUnfairLock(initialState: 0)
        let fixture = ScopedHTTPFixture { _, client, proto in
            requestCount.withLock { $0 += 1 }
            let response = HTTPURLResponse(url: proto.request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }

        let client = AIChatClient(session: fixture.session)
        do {
            _ = try await client.complete(
                endpoint: AIEndpoint(name: "Gemini", baseURL: fixture.baseURL),
                protocolKind: .geminiGenerateContent,
                model: model,
                systemPrompt: "",
                messages: [.init(role: .user, content: "hi")]
            )
            Issue.record("Expected invalidEndpoint for model: \(model)")
        } catch let error as AIChatClientError {
            guard case .invalidEndpoint = error else {
                Issue.record("Expected invalidEndpoint, got \(error)")
                return
            }
        }
        #expect(requestCount.withLock { $0 } == 0)

        let detector = AIAgentProtocolDetector(session: fixture.session)
        let probeRequest = try detector.buildProbeRequest(
            .geminiGenerateContent,
            normalizedBaseURL: fixture.baseURL,
            apiKey: "",
            model: model,
            disableReasoning: false
        )
        #expect(probeRequest == nil)
    }

    @Test
    func preservesV1AlphaInGeminiChatAndModelCatalogURLs() async throws {
        let capturedURLs = OSAllocatedUnfairLock(initialState: [String]())
        let fixture = ScopedHTTPFixture { request, client, proto in
            if let url = request.url?.absoluteString {
                capturedURLs.withLock { $0.append(url) }
            }
            let payload = if request.url?.path.hasSuffix("/models") == true {
                #"{"models":[{"name":"models/gemini-2.5-pro"}]}"#
            } else {
                #"{"candidates":[{"content":{"parts":[{"text":"ok"}]}}]}"#
            }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: Data(payload.utf8))
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }

        let alphaBase = "\(fixture.baseURL)/v1alpha"
        _ = try await AIChatClient(session: fixture.session).complete(
            endpoint: AIEndpoint(name: "Gemini", baseURL: alphaBase),
            protocolKind: .geminiGenerateContent,
            model: "models/gemini-2.5-pro",
            systemPrompt: "",
            messages: [.init(role: .user, content: "hi")]
        )
        let route = AgentRoute(
            channelID: UUID(),
            endpointGroupID: UUID(),
            accountID: UUID(),
            baseURL: alphaBase,
            protocolKind: .geminiGenerateContent,
            model: "gemini-2.5-pro"
        )
        let catalog = await AIAgentModelCatalogService(session: fixture.session).fetch(route: route, apiKey: "")
        #expect(catalog.models == ["gemini-2.5-pro"])

        let urls = capturedURLs.withLock { $0 }
        #expect(urls == [
            "\(alphaBase)/models/gemini-2.5-pro:generateContent",
            "\(alphaBase)/models",
        ])
    }

    @Test
    func keylessAnthropicRequestsIncludeAnthropicVersionHeader() async throws {
        let capturedHeaders = OSAllocatedUnfairLock(initialState: [String?]())
        let fixture = ScopedHTTPFixture { request, client, proto in
            capturedHeaders.withLock { $0.append(request.value(forHTTPHeaderField: "anthropic-version")) }
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: 200,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
            client.urlProtocol(proto, didLoad: Data(#"{"content":[{"type":"text","text":"ok"}]}"#.utf8))
            client.urlProtocolDidFinishLoading(proto)
        }
        defer { fixture.tearDown() }

        _ = try await AIChatClient(session: fixture.session).complete(
            endpoint: AIEndpoint(name: "Anthropic", baseURL: fixture.baseURL),
            protocolKind: .anthropicMessages,
            model: "claude-sonnet-4",
            systemPrompt: "",
            messages: [.init(role: .user, content: "hi")],
            apiKey: ""
        )
        let detector = AIAgentProtocolDetector(session: fixture.session)
        let probeRequest = try #require(try detector.buildProbeRequest(
            .anthropicMessages,
            normalizedBaseURL: fixture.baseURL,
            apiKey: "",
            model: "claude-sonnet-4",
            disableReasoning: false
        ))
        #expect(probeRequest.value(forHTTPHeaderField: "anthropic-version") == "2023-06-01")
        #expect(capturedHeaders.withLock { $0 } == ["2023-06-01"])
    }

    @Test
    func detectorReusesDefaultSessionAndCapsModelTestConcurrency() async {
        #expect(AIAgentProtocolDetector().effectiveSession === AIAgentProtocolDetector().effectiveSession)

        let queue = DispatchQueue(label: "zisla.tests.detector-concurrency")
        let counters = OSAllocatedUnfairLock(initialState: (inFlight: 0, maxInFlight: 0))
        let fixture = ScopedHTTPFixture(streaming: true) { request, client, proto, isStopped in
            counters.withLock { state in
                state.inFlight += 1
                state.maxInFlight = max(state.maxInFlight, state.inFlight)
            }
            let target = UncheckedSendableBox((client, proto))
            queue.asyncAfter(deadline: .now() + .milliseconds(50)) {
                defer { counters.withLock { $0.inFlight -= 1 } }
                guard !isStopped() else { return }
                let (client, proto) = target.value
                let response = HTTPURLResponse(
                    url: request.url!,
                    statusCode: 200,
                    httpVersion: nil,
                    headerFields: ["Content-Type": "application/json"]
                )!
                client.urlProtocol(proto, didReceive: response, cacheStoragePolicy: .notAllowed)
                client.urlProtocol(proto, didLoad: Data(#"{"choices":[{"message":{"content":"ok"}}]}"#.utf8))
                client.urlProtocolDidFinishLoading(proto)
            }
        }
        defer { fixture.tearDown() }

        let models = (0..<12).map { "model-\($0)" }
        let results = await AIAgentProtocolDetector(session: fixture.session).testModels(
            baseURL: fixture.baseURL,
            protocolKind: .openAICompatible,
            apiKey: "",
            models: models
        )
        #expect(results.map(\.model) == models)
        #expect(results.allSatisfy { $0.succeeded })
        let maxInFlight = counters.withLock { $0.maxInFlight }
        #expect(maxInFlight <= 6)
    }
}

private final class UncheckedSendableBox<Value>: @unchecked Sendable {
    let value: Value
    init(_ value: Value) { self.value = value }
}

private final class LockedText: @unchecked Sendable {
    private let lock = OSAllocatedUnfairLock(initialState: "")
    func append(_ text: String) { lock.withLock { $0 += text } }
    var value: String { lock.withLock { $0 } }
}

private final class ScopedHTTPFixture: @unchecked Sendable {
    typealias Handler = @Sendable (URLRequest, URLProtocolClient, URLProtocol, @escaping @Sendable () -> Bool) -> Void

    let host: String
    let baseURL: String
    let session: URLSession

    convenience init(
        handler: @escaping @Sendable (URLRequest, URLProtocolClient, URLProtocol) -> Void
    ) {
        self.init(streaming: false) { request, client, proto, _ in
            handler(request, client, proto)
        }
    }

    init(streaming: Bool, handler: @escaping Handler) {
        _ = streaming
        let host = "\(UUID().uuidString.lowercased()).fixture.test"
        self.host = host
        baseURL = "https://\(host)"
        ScopedURLProtocol.register(host: host, handler: handler)
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ScopedURLProtocol.self]
        session = URLSession(configuration: configuration)
    }

    func tearDown() {
        session.invalidateAndCancel()
        ScopedURLProtocol.unregister(host: host)
    }
}

private final class ScopedURLProtocol: URLProtocol, @unchecked Sendable {
    private static let handlers = OSAllocatedUnfairLock(initialState: [String: ScopedHTTPFixture.Handler]())
    private let stopped = OSAllocatedUnfairLock(initialState: false)
    private let workQueue = DispatchQueue(label: "zisla.tests.scoped-url-protocol", attributes: .concurrent)

    static func register(host: String, handler: @escaping ScopedHTTPFixture.Handler) {
        handlers.withLock { $0[host] = handler }
    }

    static func unregister(host: String) {
        _ = handlers.withLock { $0.removeValue(forKey: host) }
    }

    override class func canInit(with request: URLRequest) -> Bool {
        guard let host = request.url?.host else { return false }
        return handlers.withLock { $0[host] != nil }
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let host = request.url?.host,
              let handler = Self.handlers.withLock({ $0[host] }),
              let client else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        let stoppedFlag = stopped
        workQueue.async {
            handler(self.request, client, self) {
                stoppedFlag.withLock { $0 }
            }
        }
    }

    override func stopLoading() {
        stopped.withLock { $0 = true }
    }
}
