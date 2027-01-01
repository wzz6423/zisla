import Foundation
import Testing
@testable import ZislaKit

/// The clipboard assistant must always convert at the live rate, so every request goes to the
/// network with cache reading disabled and falls back through independent sources on failure.
/// Serialized: the stub protocol answers from a shared response queue.
@Suite(.serialized)
struct ExchangeRateServiceTests {
    @Test
    func fetchesRateFromLiveSourceWithoutCaching() async throws {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"result":"success","base":"USD","source":"live","rates":{"CNY":6.70735}}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let quote = try await service.fetchRate("USD", "CNY")

        #expect(quote.rate == 6.70735)
        #expect(quote.sourceCurrencyCode == "USD")
        #expect(quote.targetCurrencyCode == "CNY")
        let request = try #require(ExchangeRateStubURLProtocol.lastRequest)
        #expect(request.url?.host == "api.exchangerate.dev")
        #expect(request.url?.path == "/v1/latest/USD")
        #expect(request.url?.query == "symbols=CNY")
        #expect(request.cachePolicy == .reloadIgnoringLocalCacheData)
    }

    @Test
    func fallsBackToFrankfurterWhenLiveSourceFails() async throws {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 500, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"date":"2026-09-17","base":"USD","quote":"CNY","rate":6.7072}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let quote = try await service.fetchRate("usd", "cny")

        #expect(quote.rate == 6.7072)
        #expect(quote.sourceCurrencyCode == "USD")
        let request = try #require(ExchangeRateStubURLProtocol.lastRequest)
        #expect(request.url?.host == "api.frankfurter.dev")
        #expect(request.url?.path == "/v2/rate/USD/CNY")
        #expect(ExchangeRateStubURLProtocol.requests.map(\.url?.host) == [
            "api.exchangerate.dev", "api.frankfurter.dev",
        ])
    }

    @Test
    func fallsBackToOpenExchangeRateAPIWhenEarlierSourcesFail() async throws {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"result":"success","base_code":"USD","rates":{"CNY":6.71}}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let quote = try await service.fetchRate("USD", "CNY")

        #expect(quote.rate == 6.71)
        #expect(ExchangeRateStubURLProtocol.requests.map(\.url?.host) == [
            "api.exchangerate.dev", "api.frankfurter.dev", "open.er-api.com",
        ])
        #expect(ExchangeRateStubURLProtocol.lastRequest?.url?.path == "/v6/latest/USD")
    }

    @Test
    func surfacesFailureWhenAllSourcesFail() async {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        await #expect(throws: ExchangeRateError.self) {
            try await service.fetchRate("USD", "CNY")
        }
    }

    @Test
    func rejectsMalformedLivePayloadInsteadOfGuessingARate() async {
        ExchangeRateStubURLProtocol.reset()
        // The primary payload lacks the target rate; the stub's default empty response then
        // makes the remaining fallbacks fail too, so no quote may surface at all.
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"result":"success","base":"USD","rates":{"EUR":0.9}}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        do {
            _ = try await service.fetchRate("USD", "CNY")
            Issue.record("a payload missing the target rate must not yield a quote")
        } catch {
            #expect(!"\(error)".contains("0.9"))
        }
    }

    @Test(arguments: [
        #"{"result":"success","base":"EUR","rates":{"CNY":7.23}}"#,
        #"{"result":"success","rates":{"CNY":7.23}}"#,
        #"{"result":"success","base":"USD","rates":{"CNY":0}}"#,
        #"{"result":"success","base":"USD","rates":{"CNY":-7.23}}"#,
    ])
    func rejectsInvalidLiveQuoteAndUsesValidFallback(body: String) async throws {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 200, body: body)
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"date":"2026-09-17","base":"USD","quote":"CNY","rate":7.2}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let quote = try await service.fetchRate("USD", "CNY")

        #expect(quote.rate == 7.2)
        #expect(ExchangeRateStubURLProtocol.lastRequest?.url?.host == "api.frankfurter.dev")
    }

    @Test(arguments: [0.0, -7.2])
    func rejectsNonpositiveFrankfurterRatesAndUsesOpenExchangeRateAPI(rate: Double) async throws {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: "{\"base\":\"USD\",\"quote\":\"CNY\",\"rate\":\(rate)}"
        )
        ExchangeRateStubURLProtocol.enqueue(
            status: 200,
            body: #"{"result":"success","base_code":"USD","rates":{"CNY":7.2}}"#
        )
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let quote = try await service.fetchRate("USD", "CNY")

        #expect(quote.rate == 7.2)
        #expect(ExchangeRateStubURLProtocol.lastRequest?.url?.host == "open.er-api.com")
    }

    @Test
    func stopsBeforeRequestWhenTaskIsAlreadyCancelled() async {
        ExchangeRateStubURLProtocol.reset()
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await service.fetchRate("USD", "CNY")
        }

        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(ExchangeRateStubURLProtocol.requests.isEmpty)
    }

    @Test
    func rethrowIfCancelledRethrowsNonURLErrorWhenTaskIsCancelled() async {
        // URLSession translates in-flight task cancellation into URLError(.cancelled),
        // so exercise the post-response cancellation window directly against the helper.
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            try rethrowIfCancelled(ExchangeRateError.httpStatus(500))
        }

        await #expect(throws: ExchangeRateError.httpStatus(500)) {
            try await task.value
        }
    }

    @Test
    func stopsFallbackChainWhenPrimaryThrowsURLErrorCancelled() async {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(error: URLError(.cancelled))
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        do {
            _ = try await service.fetchRate("USD", "CNY")
            Issue.record("a URL-cancelled primary lookup must not fall back or return a quote")
        } catch let error as URLError {
            #expect(error.code == .cancelled)
        } catch {
            Issue.record("expected URLError(.cancelled), got \(error)")
        }
        #expect(ExchangeRateStubURLProtocol.requests.map(\.url?.host) == ["api.exchangerate.dev"])
    }

    @Test
    func stopsFallbackChainWhenPrimaryFailsAfterTaskCancellation() async {
        ExchangeRateStubURLProtocol.reset()
        let service = ExchangeRateService.live(session: Self.stubbedSession())
        let (readyStream, readyContinuation) = AsyncStream<Void>.makeStream()
        let canceller = TaskCanceller()
        ExchangeRateStubURLProtocol.enqueue(status: 500, body: "{}") {
            canceller.cancel()
        }

        let task = Task {
            for await _ in readyStream {
                break
            }
            return try await service.fetchRate("USD", "CNY")
        }
        canceller.store(task)
        readyContinuation.yield()
        readyContinuation.finish()

        do {
            _ = try await task.value
            Issue.record("a primary HTTP failure after task cancellation must not fall back")
        } catch let error as URLError {
            // URLSession cancels the underlying task when cancelled during startLoading().
            #expect(error.code == .cancelled)
        } catch ExchangeRateError.httpStatus(500) {
            // When HTTP 500 arrives before URLSession aborts the task, rethrowIfCancelled rethrows it.
        } catch {
            Issue.record("expected URLError(.cancelled) or ExchangeRateError.httpStatus(500), got \(error)")
        }
        #expect(ExchangeRateStubURLProtocol.requests.map(\.url?.host) == ["api.exchangerate.dev"])
    }

    @Test
    func stopsFallbackChainWhenFrankfurterThrowsURLErrorCancelled() async {
        ExchangeRateStubURLProtocol.reset()
        ExchangeRateStubURLProtocol.enqueue(status: 503, body: "{}")
        ExchangeRateStubURLProtocol.enqueue(error: URLError(.cancelled))
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        do {
            _ = try await service.fetchRate("USD", "CNY")
            Issue.record("a URL-cancelled Frankfurter lookup must not fall back to open.er-api.com")
        } catch let error as URLError {
            #expect(error.code == .cancelled)
        } catch {
            Issue.record("expected URLError(.cancelled), got \(error)")
        }
        #expect(ExchangeRateStubURLProtocol.requests.map(\.url?.host) == [
            "api.exchangerate.dev", "api.frankfurter.dev",
        ])
    }

    @Test(arguments: [
        "", "US", "USDT", "../USD", "USD/CNY", "US$", "USD?x=1", "123", "UＳD",
    ])
    func rejectsInvalidSourceCurrencyCodeWithoutNetworkRequest(code: String) async {
        ExchangeRateStubURLProtocol.reset()
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        await #expect(
            throws: ExchangeRateError.rateUnavailable(
                sourceCurrencyCode: code.uppercased(),
                targetCurrencyCode: "CNY"
            )
        ) {
            try await service.fetchRate(code, "CNY")
        }
        #expect(ExchangeRateStubURLProtocol.requests.isEmpty)
    }

    @Test(arguments: [
        "", "CN", "USDT", "../CNY", "CNY/USD", "CN$", "CNY?x=1", "123", "CＮY",
    ])
    func rejectsInvalidTargetCurrencyCodeWithoutNetworkRequest(code: String) async {
        ExchangeRateStubURLProtocol.reset()
        let service = ExchangeRateService.live(session: Self.stubbedSession())

        await #expect(
            throws: ExchangeRateError.rateUnavailable(
                sourceCurrencyCode: "USD",
                targetCurrencyCode: code.uppercased()
            )
        ) {
            try await service.fetchRate("USD", code)
        }
        #expect(ExchangeRateStubURLProtocol.requests.isEmpty)
    }

    private static func stubbedSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ExchangeRateStubURLProtocol.self]
        return URLSession(configuration: configuration)
    }
}

private final class TaskCanceller: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<ExchangeRateQuote, any Error>?

    func store(_ task: Task<ExchangeRateQuote, any Error>) {
        lock.withLock { self.task = task }
    }

    func cancel() {
        lock.withLock { task }?.cancel()
    }
}

private final class ExchangeRateStubURLProtocol: URLProtocol, @unchecked Sendable {
    private enum StubResponse: @unchecked Sendable {
        case http(status: Int, body: String, onRequest: (@Sendable () -> Void)?)
        case failure(any Error)
    }

    nonisolated(unsafe) private static var queue: [StubResponse] = []
    nonisolated(unsafe) static var lastRequest: URLRequest?
    nonisolated(unsafe) static var requests: [URLRequest] = []

    nonisolated static func reset() {
        queue = []
        lastRequest = nil
        requests = []
    }

    nonisolated static func enqueue(status: Int, body: String, onRequest: (@Sendable () -> Void)? = nil) {
        queue.append(.http(status: status, body: body, onRequest: onRequest))
    }

    nonisolated static func enqueue(error: any Error) {
        queue.append(.failure(error))
    }

    nonisolated static override func canInit(with request: URLRequest) -> Bool { true }

    nonisolated static override func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.lastRequest = request
        Self.requests.append(request)
        let next: StubResponse = Self.queue.isEmpty
            ? .http(status: 200, body: "{}", onRequest: nil)
            : Self.queue.removeFirst()
        switch next {
        case .failure(let error):
            client?.urlProtocol(self, didFailWithError: error)
        case .http(let status, let body, let onRequest):
            onRequest?()
            let response = HTTPURLResponse(
                url: request.url!,
                statusCode: status,
                httpVersion: nil,
                headerFields: ["Content-Type": "application/json"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        }
    }

    override func stopLoading() {}
}
