import CoreFoundation
import Foundation
import ZislaCore

public struct AISubscriptionUsageRefresh: Sendable {
    public var usageSamples: [AIUsageSample]
    public var failedUsageProviders: Set<AIProvider>
    var persistenceID: UUID?

    public init(usageSamples: [AIUsageSample] = [], failedUsageProviders: Set<AIProvider> = []) {
        self.usageSamples = usageSamples
        self.failedUsageProviders = failedUsageProviders
        self.persistenceID = nil
    }
}

public protocol AISubscriptionUsageDetecting: Sendable {
    func subscriptionUsage() async -> AISubscriptionUsageRefresh
    func usageDidPersist(_ refresh: AISubscriptionUsageRefresh) async
}

extension AISubscriptionUsageDetecting {
    public func usageDidPersist(_ refresh: AISubscriptionUsageRefresh) async {}
}

enum AISubscriptionUsageError: Error, Equatable {
    case invalidCredentials
    case invalidResponse
    case httpStatus(Int)
    case historyLimitExceeded
}

/// Native adaptation of CodexBar's Cursor usage fetcher (MIT).
public actor AISubscriptionUsageService: AISubscriptionUsageDetecting {
    private struct Checkpoint: Codable {
        var accountHash: String
        var timestamp: Date
    }

    private struct PendingCheckpoint {
        var id: UUID
        var value: Checkpoint
    }

    private let cursorCookie: @Sendable () throws -> String?
    private let session: URLSession
    private let now: @Sendable () -> Date
    private let maximumHistoryPages: Int
    private let pageSize: Int
    private let maximumHistoryDuration: Duration
    private let checkpointURL: URL?
    private var checkpoint: Checkpoint?
    private var pendingCheckpoint: PendingCheckpoint?

    public init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        configuration: URLSessionConfiguration = .ephemeral,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        let credentials = AISubscriptionCredentials(home: home)
        self.init(
            cursorCookie: { try credentials.cursorCookie(now: now()) },
            configuration: configuration,
            checkpointURL: AppPaths.applicationSupport.appendingPathComponent("cursor-usage-checkpoint.json"), now: now
        )
    }

    init(
        cursorCookie: @escaping @Sendable () throws -> String?,
        configuration: URLSessionConfiguration = .ephemeral,
        maximumHistoryPages: Int = 200,
        pageSize: Int = 1_000,
        maximumHistoryDuration: Duration = .seconds(60),
        checkpointURL: URL? = nil,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.cursorCookie = cursorCookie
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCache = nil
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 15
        session = URLSession(configuration: configuration, delegate: SubscriptionRedirectBlocker(), delegateQueue: nil)
        self.maximumHistoryPages = max(1, maximumHistoryPages)
        self.pageSize = max(1, pageSize)
        self.maximumHistoryDuration = maximumHistoryDuration
        self.now = now
        self.checkpointURL = checkpointURL
        if let checkpointURL,
           let size = try? checkpointURL.resourceValues(forKeys: [.fileSizeKey]).fileSize, size <= 4_096,
           let data = try? Data(contentsOf: checkpointURL) {
            checkpoint = try? JSONDecoder().decode(Checkpoint.self, from: data)
        }
    }

    deinit { session.invalidateAndCancel() }

    public func subscriptionUsage() async -> AISubscriptionUsageRefresh {
        do {
            guard let cookie = try cursorCookie() else { return .init() }
            let accountID = cookie.components(separatedBy: "%3A%3A")[0]
            let accountHash = DesktopAIStorage.identity([accountID])
            let previous = checkpoint.flatMap { value in
                value.accountHash == accountHash && value.timestamp.timeIntervalSince1970.isFinite
                    && value.timestamp <= now() ? value.timestamp : nil
            }
            let samples = try await cursorHistory(cookie: cookie, accountID: accountID, checkpoint: previous)
            try Task.checkCancellation()
            var refresh = AISubscriptionUsageRefresh(usageSamples: samples)
            if let timestamp = samples.map(\.timestamp).max() {
                let id = UUID()
                pendingCheckpoint = PendingCheckpoint(id: id, value: Checkpoint(accountHash: accountHash, timestamp: max(timestamp, previous ?? .distantPast)))
                refresh.persistenceID = id
            }
            return refresh
        } catch { return .init(failedUsageProviders: [.cursor]) }
    }

    public func usageDidPersist(_ refresh: AISubscriptionUsageRefresh) async {
        guard !Task.isCancelled, let pendingCheckpoint, refresh.persistenceID == pendingCheckpoint.id else { return }
        if let checkpointURL {
            do {
                try FileManager.default.createDirectory(at: checkpointURL.deletingLastPathComponent(), withIntermediateDirectories: true)
                try JSONEncoder().encode(pendingCheckpoint.value).write(to: checkpointURL, options: .atomic)
            } catch { return }
        }
        checkpoint = pendingCheckpoint.value
        self.pendingCheckpoint = nil
    }

    func request(_ endpoint: String, cookie: String, body: [String: Any]) async throws -> Data {
        try Task.checkCancellation()
        var request = URLRequest(url: URL(string: endpoint)!)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue(cookie, forHTTPHeaderField: "Cookie")
        request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
        request.setValue("https://cursor.com/dashboard", forHTTPHeaderField: "Referer")
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let limit = 8 * 1_024 * 1_024
        let delegate = BoundedSubscriptionResponseDelegate(expectedURL: request.url, limit: limit)
        let task = session.dataTask(with: request)
        task.delegate = delegate
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.start(task: task, continuation: continuation)
            }
        } onCancel: {
            task.cancel()
        }
    }

    private func cursorHistory(cookie: String, accountID: String, checkpoint: Date?) async throws -> [AIUsageSample] {
        let end = now()
        let oldest = end.addingTimeInterval(-168 * 86_400)
        let start = max(oldest, checkpoint.map { $0.addingTimeInterval(-86_400) } ?? oldest)
        let deadline = ContinuousClock.now.advanced(by: maximumHistoryDuration)
        var samples: [String: AIUsageSample] = [:]
        var previousFingerprints: [Data] = []
        var overlaps: [(sample: AIUsageSample?, count: Int)] = []
        var recordCount = 0
        var expectedCount: Int?
        for page in 1...maximumHistoryPages {
            guard ContinuousClock.now < deadline else { throw AISubscriptionUsageError.historyLimitExceeded }
            let data = try await request("https://cursor.com/api/dashboard/get-filtered-usage-events", cookie: cookie, body: [
                "startDate": String(Int64(start.timeIntervalSince1970 * 1_000)),
                "endDate": String(Int64(end.timeIntervalSince1970 * 1_000)), "page": page, "pageSize": pageSize,
            ])
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                throw AISubscriptionUsageError.invalidResponse
            }
            let count = Self.integer(root["totalUsageEventsCount"])
            guard root["totalUsageEventsCount"] == nil || count != nil else {
                throw AISubscriptionUsageError.invalidResponse
            }
            if let count {
                guard expectedCount == nil || expectedCount == count else { throw AISubscriptionUsageError.invalidResponse }
                expectedCount = count
            }
            let rows: [[String: Any]]
            if let values = root["usageEventsDisplay"] as? [[String: Any]] { rows = values }
            else if root.isEmpty || (root.count == 1 && count != nil) { rows = [] }
            else { throw AISubscriptionUsageError.invalidResponse }
            let fingerprints = try rows.map { try JSONSerialization.data(withJSONObject: $0, options: [.sortedKeys]) }
            let limit = min(previousFingerprints.count, fingerprints.count)
            let overlap = limit > 0 ? stride(from: limit, through: 1, by: -1).first { count in
                previousFingerprints.suffix(count).elementsEqual(fingerprints.prefix(count))
            } ?? 0 : 0
            for (index, row) in rows.enumerated() {
                let values = try Self.cursorSamples([row], startingAt: start, endingAt: end, accountID: accountID)
                if index < overlap {
                    if !overlaps.isEmpty, overlaps.last?.sample == values.first { overlaps[overlaps.count - 1].count += 1 }
                    else { overlaps.append((values.first, 1)) }
                }
                guard let sample = values.first, let key = sample.sourceID else { continue }
                if var existing = samples[key] {
                    let input = existing.inputTokens.addingReportingOverflow(sample.inputTokens)
                    let output = existing.outputTokens.addingReportingOverflow(sample.outputTokens)
                    guard !input.overflow, !output.overflow else { throw AISubscriptionUsageError.invalidResponse }
                    existing.inputTokens = input.partialValue
                    existing.outputTokens = output.partialValue
                    samples[key] = existing
                } else { samples[key] = sample }
            }
            recordCount += rows.count
            previousFingerprints = fingerprints
            if rows.count < pageSize {
                if let expectedCount {
                    guard recordCount >= expectedCount else { throw AISubscriptionUsageError.invalidResponse }
                    var excess = recordCount - expectedCount
                    for overlap in overlaps where excess > 0 {
                        let count = min(overlap.count, excess)
                        if let duplicate = overlap.sample, let key = duplicate.sourceID, var sample = samples[key] {
                            sample.inputTokens -= duplicate.inputTokens * count
                            sample.outputTokens -= duplicate.outputTokens * count
                            samples[key] = sample
                        }
                        excess -= count
                    }
                    guard excess == 0 else { throw AISubscriptionUsageError.invalidResponse }
                }
                return samples.values.sorted { ($0.sourceID ?? "") < ($1.sourceID ?? "") }
            }
        }
        throw AISubscriptionUsageError.historyLimitExceeded
    }

    nonisolated static func cursorSamples(_ rows: [[String: Any]], startingAt start: Date, endingAt end: Date,
                                          accountID: String = "") throws -> [AIUsageSample] {
        var samples: [String: AIUsageSample] = [:]
        for row in rows {
            guard let timestamp = integer(row["timestamp"]), timestamp > 0, timestamp < 253_402_300_800_000,
                  let usage = row["tokenUsage"] as? [String: Any],
                  let input = integer(usage["inputTokens"]), let output = integer(usage["outputTokens"]),
                  let read = usage["cacheReadTokens"] == nil ? 0 : integer(usage["cacheReadTokens"]),
                  let write = usage["cacheWriteTokens"] == nil ? 0 : integer(usage["cacheWriteTokens"]) else {
                throw AISubscriptionUsageError.invalidResponse
            }
            let inputWithRead = input.addingReportingOverflow(read)
            let inputWithCache = inputWithRead.partialValue.addingReportingOverflow(write)
            let total = inputWithCache.partialValue.addingReportingOverflow(output)
            guard !inputWithRead.overflow, !inputWithCache.overflow, !total.overflow else { throw AISubscriptionUsageError.invalidResponse }
            let date = Date(timeIntervalSince1970: Double(timestamp) / 1_000)
            guard date >= start, date <= end else { continue }
            let model = row["model"] as? String
            let key = "cursor-usage-" + DesktopAIStorage.identity([accountID, String(timestamp), model ?? ""])
            if var sample = samples[key] {
                sample.inputTokens = AIUsageTokenMath.adding(sample.inputTokens, inputWithCache.partialValue)
                sample.outputTokens = AIUsageTokenMath.adding(sample.outputTokens, output)
                samples[key] = sample
            } else {
                samples[key] = AIUsageSample(sourceID: key, provider: .cursor,
                                             timestamp: date,
                                             inputTokens: inputWithCache.partialValue, outputTokens: output, model: model)
            }
        }
        return samples.values.sorted { ($0.sourceID ?? "") < ($1.sourceID ?? "") }
    }

    private nonisolated static func number(_ value: Any?) -> Double? {
        if let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() {
            return number.doubleValue.isFinite && number.doubleValue >= 0 ? number.doubleValue : nil
        }
        if let value = value as? String, let number = Double(value), number.isFinite, number >= 0 { return number }
        return nil
    }

    private nonisolated static func integer(_ value: Any?) -> Int? {
        number(value).flatMap { $0 < Double(Int.max) ? Int(exactly: $0) : nil }
    }
}

final class SubscriptionRedirectBlocker: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

/// Buffers bounded response chunks and keeps redirect blocking because a task delegate overrides the session delegate.
private final class BoundedSubscriptionResponseDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let expectedURL: URL?
    private let limit: Int
    private let lock = NSLock()
    private var buffer = Data()
    private var continuation: CheckedContinuation<Data, Error>?
    private var finished = false

    init(expectedURL: URL?, limit: Int) {
        self.expectedURL = expectedURL
        self.limit = limit
    }

    func start(task: URLSessionDataTask, continuation: CheckedContinuation<Data, Error>) {
        lock.withLock { self.continuation = continuation }
        task.resume()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
                    completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse, http.url == expectedURL else {
            finish(error: AISubscriptionUsageError.invalidResponse)
            completionHandler(.cancel)
            return
        }
        guard http.statusCode == 200 else {
            finish(error: AISubscriptionUsageError.httpStatus(http.statusCode))
            completionHandler(.cancel)
            return
        }
        guard http.expectedContentLength <= limit else {
            finish(error: AISubscriptionUsageError.invalidResponse)
            completionHandler(.cancel)
            return
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        let overflowContinuation: CheckedContinuation<Data, Error>? = lock.withLock {
            guard !finished else { return nil }
            guard data.count <= limit - buffer.count else {
                finished = true
                buffer.removeAll(keepingCapacity: false)
                let pending = continuation
                continuation = nil
                return pending
            }
            buffer.append(data)
            return nil
        }
        if let overflowContinuation {
            dataTask.cancel()
            overflowContinuation.resume(throwing: AISubscriptionUsageError.invalidResponse)
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        let outcome: (CheckedContinuation<Data, Error>, Result<Data, Error>)? = lock.withLock {
            guard !finished else { return nil }
            finished = true
            let pending = continuation
            continuation = nil
            let payload = buffer
            buffer.removeAll(keepingCapacity: false)
            guard let pending else { return nil }
            return (pending, error.map { .failure($0) } ?? .success(payload))
        }
        if let outcome { outcome.0.resume(with: outcome.1) }
    }

    private func finish(error: Error) {
        let pending: CheckedContinuation<Data, Error>? = lock.withLock {
            guard !finished else { return nil }
            finished = true
            buffer.removeAll(keepingCapacity: false)
            let cont = continuation
            continuation = nil
            return cont
        }
        pending?.resume(throwing: error)
    }
}
