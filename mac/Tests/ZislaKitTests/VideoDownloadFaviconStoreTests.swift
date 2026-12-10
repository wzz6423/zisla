import Foundation
import Testing
@testable import ZislaKit

private actor RecordingFetcher: VideoDownloadFaviconFetching {
    private let responses: [String: Data]
    private(set) var requestedURLs: [String] = []

    init(responses: [String: Data]) {
        self.responses = responses
    }

    func data(from url: URL) async throws -> Data {
        requestedURLs.append(url.absoluteString)
        guard let data = responses[url.absoluteString] else {
            throw VideoDownloadFaviconError.notFound
        }
        return data
    }

    func urls() -> [String] { requestedURLs }
}

private actor SuspendedFaviconFetcher: VideoDownloadFaviconFetching {
    private let responses: [String: Data]
    private var blockedHosts: Set<String>
    private var continuations: [CheckedContinuation<Void, Never>] = []
    private var requestedURLs: [String] = []

    init(responses: [String: Data], blockedHosts: Set<String> = ["example.com"]) {
        self.responses = responses
        self.blockedHosts = blockedHosts
    }

    func data(from url: URL) async throws -> Data {
        requestedURLs.append(url.absoluteString)
        if blockedHosts.contains(url.host ?? "") {
            await withCheckedContinuation { continuations.append($0) }
        }
        guard let data = responses[url.absoluteString] else {
            throw VideoDownloadFaviconError.notFound
        }
        return data
    }

    func resume() {
        blockedHosts.removeAll()
        let pending = continuations
        continuations.removeAll()
        for continuation in pending { continuation.resume() }
    }

    func urls() -> [String] { requestedURLs }
}

@available(macOS 26.0, *)
private func startIconLookups(
    hosts: [String],
    store: isolated VideoDownloadFaviconStore
) -> [Task<Data?, Never>] {
    // Enter every lookup before releasing the fetcher, without relying on executor timing.
    hosts.map { host in Task.immediate { await store.icon(forHost: host) } }
}

private func makeTemporaryDirectory() -> URL {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("favicon-tests-\(UUID().uuidString)", isDirectory: true)
    try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

/// The magic bytes must be genuine, otherwise looksLikeImage would reject them.
private let pngData = Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + [UInt8](repeating: 0, count: 8))
private let icoData = Data([0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x20, 0x20] + [UInt8](repeating: 0, count: 8))

struct VideoDownloadFaviconStoreTests {
    @Test(arguments: ["declared-limit", "stream-limit", "http-error", "valid"])
    func networkFetcherBoundsBothDeclaredAndStreamedResponses(path: String) async throws {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [FaviconBoundaryURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let fetcher = VideoDownloadFaviconURLSessionFetcher(session: session)
        let url = try #require(URL(string: "https://fixture.test/\(path)"))
        if path == "valid" {
            #expect(try await fetcher.data(from: url) == pngData)
        } else {
            await #expect(throws: path == "http-error" ? VideoDownloadFaviconError.badResponse : .tooLarge) {
                try await fetcher.data(from: url)
            }
        }
    }

    @Test
    func boundedMemoryAndDiskCachesEvictOldHostsAndKeepRecentHits() async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [
            "https://a.example/apple-touch-icon.png": pngData,
            "https://b.example/apple-touch-icon.png": icoData,
            "https://c.example/apple-touch-icon.png": pngData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory,
                                              maximumMemoryEntries: 1, maximumDiskEntries: 2)
        _ = await store.icon(forHost: "a.example")
        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1)],
                                               ofItemAtPath: directory.appendingPathComponent("a.example.icon").path)
        _ = await store.icon(forHost: "b.example")
        _ = await store.icon(forHost: "c.example")
        #expect(try FileManager.default.contentsOfDirectory(atPath: directory.path).count == 2)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("a.example.icon").path))
        #expect(await store.icon(forHost: "a.example") == pngData)
        #expect(await fetcher.urls().filter { $0.contains("a.example") }.count == 2)
    }

    @Test
    func negativeCacheExpiresAndRetainsOnlyItsConfiguredCapacity() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let clock = FaviconTestClock()
        let fetcher = RecordingFetcher(responses: [:])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory,
                                              maximumMemoryEntries: 1, missLifetime: 300, now: { clock.now() })
        _ = await store.icon(forHost: "a.example")
        _ = await store.icon(forHost: "a.example")
        #expect(await fetcher.urls().count == 3)
        clock.advance(301)
        _ = await store.icon(forHost: "a.example")
        #expect(await fetcher.urls().count == 6)
        clock.advance(1)
        _ = await store.icon(forHost: "b.example")
        clock.advance(1)
        _ = await store.icon(forHost: "a.example")
        #expect(await fetcher.urls().count == 12)
    }

    @Test(arguments: [false, true])
    func invalidAndOversizedDiskIconsAreRefetched(oversized: Bool) async throws {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let invalid = oversized ? pngData + Data(repeating: 0, count: 512 * 1_024) : Data("invalid".utf8)
        try invalid.write(to: directory.appendingPathComponent("example.com.icon"))
        let fetcher = RecordingFetcher(responses: ["https://example.com/apple-touch-icon.png": pngData])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)
        #expect(await store.icon(forHost: "example.com") == pngData)
        #expect(await fetcher.urls().count == 1)
    }

    @Test
    @available(macOS 26.0, *)
    func concurrentLookupsShareOneRequestForTheNormalizedHost() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = SuspendedFaviconFetcher(responses: [
            "https://example.com/apple-touch-icon.png": pngData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)
        let tasks = await startIconLookups(
            hosts: (0..<32).map { $0.isMultiple(of: 2) ? "example.com" : "EXAMPLE.COM" },
            store: store
        )
        await fetcher.resume()

        for task in tasks { #expect(await task.value == pngData) }
        let requests = await fetcher.urls()
        #expect(requests == ["https://example.com/apple-touch-icon.png"])
        #expect(await store.pendingRequests.isEmpty)
        #expect(await store.icon(forHost: "example.com") == pngData)
        #expect(await fetcher.urls().count == 1)
    }

    @Test
    @available(macOS 26.0, *)
    func concurrentFailuresShareFallbackRequestsAndNegativeCache() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = SuspendedFaviconFetcher(responses: [:])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)
        let tasks = await startIconLookups(hosts: Array(repeating: "example.com", count: 32), store: store)
        await fetcher.resume()

        for task in tasks { #expect(await task.value == nil) }
        let requests = await fetcher.urls()
        #expect(requests == VideoDownloadFaviconStore.candidatePaths.map { "https://example.com\($0)" })
        #expect(await store.pendingRequests.isEmpty)
        #expect(await store.icon(forHost: "example.com") == nil)
        #expect(await fetcher.urls().count == 3)
        #expect((try? FileManager.default.contentsOfDirectory(atPath: directory.path))?.isEmpty == true)
    }

    @Test
    @available(macOS 26.0, *)
    func anotherHostCanFinishWhileTheFirstHostIsWaiting() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = SuspendedFaviconFetcher(responses: [
            "https://example.com/apple-touch-icon.png": pngData,
            "https://other.example/apple-touch-icon.png": icoData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)
        let tasks = await startIconLookups(hosts: ["example.com", "other.example"], store: store)

        #expect(await tasks[1].value == icoData)
        await fetcher.resume()
        #expect(await tasks[0].value == pngData)
        #expect(Set(await fetcher.urls()) == [
            "https://example.com/apple-touch-icon.png",
            "https://other.example/apple-touch-icon.png",
        ])
    }

    @Test
    @available(macOS 26.0, *)
    func cancellingOneCallerKeepsTheSharedRequestAvailableToOtherCallers() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = SuspendedFaviconFetcher(responses: [
            "https://example.com/apple-touch-icon.png": pngData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)
        let tasks = await startIconLookups(hosts: ["example.com", "example.com"], store: store)
        tasks[0].cancel()
        await fetcher.resume()

        #expect(await tasks[1].value == pngData)
        #expect(await tasks[0].value == pngData)
        #expect(await fetcher.urls().count == 1)
        #expect(await store.pendingRequests.isEmpty)
    }

    @Test
    func prefersAppleTouchIconOverFavicon() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let expected = pngData
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/apple-touch-icon.png": expected,
            "https://example.com/favicon.ico": icoData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        let data = await store.icon(forHost: "example.com")

        #expect(data == expected)
        #expect(await fetcher.urls() == ["https://example.com/apple-touch-icon.png"])
    }

    @Test
    func fallsThroughToFaviconWhenHighResolutionMissing() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let expected = icoData
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/favicon.ico": expected
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "example.com") == expected)
        #expect(await fetcher.urls().count == VideoDownloadFaviconStore.candidatePaths.count)
    }

    /// A memory-cache hit must not produce any further network requests.
    @Test
    func secondLookupIsServedFromCacheWithoutRefetching() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/apple-touch-icon.png": pngData
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        _ = await store.icon(forHost: "example.com")
        _ = await store.icon(forHost: "example.com")

        #expect(await fetcher.urls().count == 1)
    }

    @Test
    func iconPersistsToDiskAndSurvivesNewStoreInstance() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let expected = pngData
        let first = VideoDownloadFaviconStore(
            fetcher: RecordingFetcher(responses: [
                "https://example.com/apple-touch-icon.png": expected
            ]),
            directory: directory
        )
        _ = await first.icon(forHost: "example.com")

        // New instance with an empty fetcher: data is only available if disk persistence worked.
        let offline = RecordingFetcher(responses: [:])
        let second = VideoDownloadFaviconStore(fetcher: offline, directory: directory)

        #expect(await second.icon(forHost: "example.com") == expected)
        #expect(await offline.urls().isEmpty)
    }

    /// Unreachable hosts enter negative cache; a second lookup must not repeat the three failed requests.
    @Test
    func failedHostIsNotRetried() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [:])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "example.com") == nil)
        let afterFirst = await fetcher.urls().count
        #expect(await store.icon(forHost: "example.com") == nil)

        #expect(await fetcher.urls().count == afterFirst)
    }

    @Test
    func emptyHostIsRejectedWithoutNetworkAccess() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [:])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "") == nil)
        #expect(await fetcher.urls().isEmpty)
    }

    @Test
    func oversizedResponseIsRejected() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        // Include a valid PNG header so the rejection is due to size rather than the magic-number check.
        let huge = pngData + Data(repeating: 0, count: 513 * 1024)
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/apple-touch-icon.png": huge,
            "https://example.com/apple-touch-icon-precomposed.png": huge,
            "https://example.com/favicon.ico": huge,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "example.com") == nil)
    }

    /// Observed Douyin behavior: /apple-touch-icon.png returns 200 but the content is JSON.
    /// It must be skipped so the remaining candidates are tried, and the JSON must not be cached as an icon.
    @Test
    func jsonErrorBodyIsRejectedAndFallsThroughToRealIcon() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/apple-touch-icon.png": Data(#"{"status":"error"}"#.utf8),
            "https://example.com/favicon.ico": icoData,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "example.com") == icoData)
    }

    /// Non-image content is never written to disk, otherwise a disk hit would pollute the domain permanently.
    @Test
    func nonImageResponseIsNotPersisted() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let html = Data("<!DOCTYPE html><html>404</html>".utf8)
        let fetcher = RecordingFetcher(responses: [
            "https://example.com/apple-touch-icon.png": html,
            "https://example.com/apple-touch-icon-precomposed.png": html,
            "https://example.com/favicon.ico": html,
        ])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        #expect(await store.icon(forHost: "example.com") == nil)
        let cached = try? FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(cached?.isEmpty != false)
    }

    @Test(arguments: [
        ([UInt8]([0x89, 0x50, 0x4E, 0x47]), true),
        ([UInt8]([0x00, 0x00, 0x01, 0x00]), true),
        ([UInt8]([0x47, 0x49, 0x46, 0x38]), true),
        ([UInt8]([0xFF, 0xD8, 0xFF, 0xE0]), true),
        ([UInt8]([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x45, 0x42, 0x50]), true),
        // A RIFF container that is not WEBP (e.g. wav) must be rejected.
        ([UInt8]([0x52, 0x49, 0x46, 0x46, 0, 0, 0, 0, 0x57, 0x41, 0x56, 0x45]), false),
        ([UInt8]([0x7B, 0x22, 0x61, 0x22]), false), // {"a"
        ([UInt8]([0x3C, 0x21, 0x44, 0x4F]), false), // <!DO
        ([UInt8]([0x89, 0x50]), false), // truncated, fewer than 4 bytes
    ])
    func recognizesImageMagicBytes(bytes: [UInt8], expected: Bool) {
        #expect(VideoDownloadFaviconStore.looksLikeImage(Data(bytes)) == expected)
    }

    /// Hosts containing path separators must not escape the cache directory.
    @Test
    func hostWithPathSeparatorsStaysInsideCacheDirectory() async {
        let directory = makeTemporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fetcher = RecordingFetcher(responses: [:])
        let store = VideoDownloadFaviconStore(fetcher: fetcher, directory: directory)

        _ = await store.icon(forHost: "../../escape")

        let escaped = directory.deletingLastPathComponent()
            .appendingPathComponent("escape.icon")
        #expect(!FileManager.default.fileExists(atPath: escaped.path))
    }
}

private final class FaviconTestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var date = Date(timeIntervalSince1970: 1_900_000_000)
    func now() -> Date { lock.withLock { date } }
    func advance(_ interval: TimeInterval) { lock.withLock { date.addTimeInterval(interval) } }
}

private final class FaviconBoundaryURLProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.lastPathComponent
        let response = HTTPURLResponse(url: request.url!, statusCode: path == "http-error" ? 503 : 200,
                                       httpVersion: nil,
                                       headerFields: path == "declared-limit" ? ["Content-Length": "524289"] : [:])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: path == "stream-limit" ? Data(repeating: 0, count: 512 * 1_024 + 1) : pngData)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}
