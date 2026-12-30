import Combine
import Foundation
import Security
import ZislaCore

public enum IMPlatform: String, Codable, CaseIterable, Sendable, Identifiable {
    case messages
    case slack
    case feishu

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .messages: "信息"
        case .slack: "Slack"
        case .feishu: "飞书"
        }
    }

    public var badgeLabel: String {
        switch self {
        case .messages: "Messages"
        case .slack: "Slack"
        case .feishu: "Feishu"
        }
    }

    public var symbol: String {
        switch self {
        case .messages: "message.fill"
        case .slack: "number.square.fill"
        case .feishu: "paperplane.fill"
        }
    }
}

public struct IMNotificationMessage: Identifiable, Equatable, Sendable {
    public let platform: IMPlatform
    public let messageID: String
    public let sender: String
    public let channelID: String
    public let threadID: String?
    public let previewText: String
    public let timestamp: Date
    public var isRead: Bool
    public let canReply: Bool
    public let replyTarget: String?

    public init(
        platform: IMPlatform,
        messageID: String,
        sender: String,
        channelID: String,
        threadID: String? = nil,
        previewText: String,
        timestamp: Date,
        isRead: Bool = false,
        canReply: Bool = false,
        replyTarget: String? = nil
    ) {
        self.platform = platform
        self.messageID = messageID
        self.sender = sender
        self.channelID = channelID
        self.threadID = threadID
        self.previewText = previewText
        self.timestamp = timestamp
        self.isRead = isRead
        self.canReply = canReply
        self.replyTarget = replyTarget
    }

    public var id: String { "\(platform.rawValue):\(messageID)" }

    var deduplicationKey: IMDeduplicationKey {
        IMDeduplicationKey(platform: platform, messageID: messageID)
    }
}

public struct IMDeduplicationKey: Hashable, Sendable {
    public let platform: IMPlatform
    public let messageID: String

    public init(platform: IMPlatform, messageID: String) {
        self.platform = platform
        self.messageID = messageID
    }
}

public enum IMNotificationAdapterError: Error, Equatable, Sendable {
    case disabled
    case permissionRequired(OnboardingPermissionID)
    case missingCredentials
    case invalidEndpoint
    case redirectBlocked
    case responseTooLarge
    case rateLimited(retryAfterSeconds: TimeInterval)
    case httpStatus(Int)
    case apiError(String)
    case databaseUnavailable
    case replyUnsupported
    case replyFailed(String)
    case malformedResponse
}

public protocol IMNotificationAdapter: Sendable {
    var platform: IMPlatform { get }
    func fetchMessages(limit: Int) async throws -> [IMNotificationMessage]
    func sendReply(to message: IMNotificationMessage, text: String) async throws
}

public enum IMSecretKey: String, CaseIterable, Sendable {
    case slackBotToken = "slack.bot_token"
    case feishuWebhookURL = "feishu.webhook_url"
    case feishuAppID = "feishu.app_id"
    case feishuAppSecret = "feishu.app_secret"
}

public enum IMSecretStoreError: Error, Equatable, Sendable {
    case invalidSecret
    case keychainStatus(OSStatus)
}

public protocol IMSecretStoring: Sendable {
    func secret(for key: IMSecretKey) throws -> String?
    func hasSecret(for key: IMSecretKey) -> Bool
    func setSecret(_ secret: String, for key: IMSecretKey) throws
    func removeSecret(for key: IMSecretKey) throws
}

public extension IMSecretStoring {
    func hasSecret(for key: IMSecretKey) -> Bool {
        (try? secret(for: key)).flatMap { $0 }?.isEmpty == false
    }
}

public final class KeychainIMSecretStore: IMSecretStoring, Sendable {
    public static let serviceName = "dev.zisla.im-notifications"

    public init() {}

    public func hasSecret(for key: IMSecretKey) -> Bool {
        AISubscriptionCredentials.keychainGenericPasswordExistsWithoutPrompt(
            service: Self.serviceName,
            account: key.rawValue
        )
    }

    public func secret(for key: IMSecretKey) throws -> String? {
        var query = baseQuery(for: key)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound {
            return nil
        }
        guard status == errSecSuccess, let data = result as? Data else {
            throw IMSecretStoreError.keychainStatus(status)
        }
        return String(data: data, encoding: .utf8)
    }

    public func setSecret(_ secret: String, for key: IMSecretKey) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMSecretStoreError.invalidSecret
        }
        let encoded = Data(trimmed.utf8)
        var attributes = baseQuery(for: key)
        attributes[kSecValueData as String] = encoded
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
        if addStatus == errSecDuplicateItem {
            let updateStatus = SecItemUpdate(
                baseQuery(for: key) as CFDictionary,
                [kSecValueData as String: encoded] as CFDictionary
            )
            guard updateStatus == errSecSuccess else {
                throw IMSecretStoreError.keychainStatus(updateStatus)
            }
            return
        }
        guard addStatus == errSecSuccess else {
            throw IMSecretStoreError.keychainStatus(addStatus)
        }
    }

    public func removeSecret(for key: IMSecretKey) throws {
        let status = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw IMSecretStoreError.keychainStatus(status)
        }
    }

    private func baseQuery(for key: IMSecretKey) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.serviceName,
            kSecAttrAccount as String: key.rawValue,
        ]
    }
}

public struct IMHTTPResponse: Equatable, Sendable {
    public let statusCode: Int
    public let headers: [String: String]
    public let data: Data

    public init(statusCode: Int, headers: [String: String] = [:], data: Data) {
        self.statusCode = statusCode
        self.headers = headers
        self.data = data
    }

    public func headerValue(for name: String) -> String? {
        let lowered = name.lowercased()
        return headers.first { $0.key.lowercased() == lowered }?.value
    }
}

public protocol IMHTTPTransport: Sendable {
    func send(_ request: URLRequest, maxBytes: Int) async throws -> IMHTTPResponse
}

/// Blocks HTTP redirects so bearer tokens and webhook secrets are never forwarded across origins.
public final class IMRedirectBlockingDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    public override init() {}

    public func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest,
        completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

public enum IMHTTPSClient {
    public static let defaultMaxResponseBytes = 512 * 1024

    public static func validateHTTPSURL(
        _ raw: String,
        allowedExactHosts: Set<String>? = nil,
        allowedHostSuffixes: [String] = []
    ) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.unicodeScalars.contains(where: { CharacterSet.whitespacesAndNewlines.contains($0) || CharacterSet.controlCharacters.contains($0) }),
              let url = URL(string: trimmed),
              url.scheme?.lowercased() == "https",
              url.user == nil,
              url.password == nil,
              url.fragment == nil,
              url.port == nil || url.port == 443,
              let host = url.host?.lowercased(),
              !host.isEmpty
        else { return nil }

        if let allowedExactHosts {
            let matchesExact = allowedExactHosts.contains(host)
            let matchesSuffix = allowedHostSuffixes.contains { host.hasSuffix($0) && host.count > $0.count }
            guard matchesExact || matchesSuffix else { return nil }
        }
        return url
    }

    public static func parseRetryAfter(
        headers: [String: String],
        now: Date = Date(),
        defaultSeconds: TimeInterval = 30
    ) -> TimeInterval {
        let raw = headers.first { $0.key.lowercased() == "retry-after" }?.value
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let raw, !raw.isEmpty else { return defaultSeconds }
        if let seconds = TimeInterval(raw), seconds.isFinite {
            return min(max(seconds, 1), 3_600)
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        if let date = formatter.date(from: raw) {
            return min(max(date.timeIntervalSince(now), 1), 3_600)
        }
        return defaultSeconds
    }

    public static func validateStatus(_ response: IMHTTPResponse, now: Date) throws {
        if response.statusCode == 429 {
            throw IMNotificationAdapterError.rateLimited(
                retryAfterSeconds: parseRetryAfter(headers: response.headers, now: now)
            )
        }
        if (300...399).contains(response.statusCode) {
            throw IMNotificationAdapterError.redirectBlocked
        }
        guard (200...299).contains(response.statusCode) else {
            throw IMNotificationAdapterError.httpStatus(response.statusCode)
        }
    }
}

public final class IMURLSessionTransport: IMHTTPTransport, @unchecked Sendable {
    private let session: URLSession

    public init(delegate: URLSessionTaskDelegate = IMRedirectBlockingDelegate()) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCache = nil
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        configuration.timeoutIntervalForRequest = 15
        configuration.timeoutIntervalForResource = 20
        session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    public func send(_ request: URLRequest, maxBytes: Int = IMHTTPSClient.defaultMaxResponseBytes) async throws -> IMHTTPResponse {
        guard let url = request.url, url.scheme?.lowercased() == "https", url.user == nil, url.password == nil else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw IMNotificationAdapterError.malformedResponse
        }
        // URLSession returns the 3xx response when willPerformHTTPRedirection passes nil.
        if (300...399).contains(http.statusCode) {
            throw IMNotificationAdapterError.redirectBlocked
        }
        var data = Data()
        let limit = max(1, maxBytes)
        for try await byte in bytes {
            if data.count >= limit {
                throw IMNotificationAdapterError.responseTooLarge
            }
            data.append(byte)
        }
        var normalizedHeaders: [String: String] = [:]
        for (key, value) in http.allHeaderFields {
            if let name = key as? String, let text = value as? String {
                normalizedHeaders[name] = text
            }
        }
        return IMHTTPResponse(statusCode: http.statusCode, headers: normalizedHeaders, data: data)
    }
}

@MainActor
public final class IMNotificationService: ObservableObject {
    public nonisolated static let maxBufferCount = 100
    public nonisolated static let noticeIDPrefix = "im-notification-"

    @Published public private(set) var messages: [IMNotificationMessage] = []
    @Published public private(set) var platformErrors: [IMPlatform: IMNotificationAdapterError] = [:]
    @Published public private(set) var isRefreshing = false
    @Published public private(set) var lastUpdatedAt: Date?

    public var privacyMode: Bool
    public var isMuted: Bool
    public var pollIntervalSeconds: Int {
        didSet {
            let clamped = min(max(pollIntervalSeconds, 10), 300)
            if pollIntervalSeconds != clamped {
                pollIntervalSeconds = clamped
                return
            }
            if let activePollIntervalSeconds, activePollIntervalSeconds != clamped, pollingTask != nil {
                restartPolling()
            }
        }
    }

    public var unreadCount: Int {
        messages.reduce(0) { $0 + ($1.isRead ? 0 : 1) }
    }

    private let adapters: [IMPlatform: any IMNotificationAdapter]
    private weak var noticeQueue: SideNoticeQueue?
    private let now: @Sendable () -> Date
    private let sleeper: @Sendable (Duration) async throws -> Void

    private var enabledPlatforms: Set<IMPlatform> = []
    private var baselinedPlatforms: Set<IMPlatform> = []
    private var seenNoticeKeys: Set<IMDeduplicationKey> = []
    private var nextAllowedPollAt: [IMPlatform: Date] = [:]
    private var pollingTask: Task<Void, Never>?
    private var activePollIntervalSeconds: Int?
    private var generation = 0

    public init(
        adapters: [IMPlatform: any IMNotificationAdapter],
        noticeQueue: SideNoticeQueue? = nil,
        privacyMode: Bool = true,
        isMuted: Bool = false,
        pollIntervalSeconds: Int = 30,
        now: @escaping @Sendable () -> Date = { Date() },
        sleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.adapters = adapters
        self.noticeQueue = noticeQueue
        self.privacyMode = privacyMode
        self.isMuted = isMuted
        self.pollIntervalSeconds = min(max(pollIntervalSeconds, 10), 300)
        self.now = now
        self.sleeper = sleeper
    }

    public func setEnabledPlatforms(_ platforms: Set<IMPlatform>) {
        let removed = enabledPlatforms.subtracting(platforms)
        enabledPlatforms = platforms
        for platform in removed {
            clearPlatform(platform)
        }
        if platforms.isEmpty {
            stopPolling()
        }
    }

    public func startPolling() {
        guard !enabledPlatforms.isEmpty, pollingTask == nil else { return }
        let currentGeneration = generation
        activePollIntervalSeconds = pollIntervalSeconds
        pollingTask = Task { [weak self] in
            while let self, !Task.isCancelled, self.generation == currentGeneration, !self.enabledPlatforms.isEmpty {
                await self.refreshNow()
                guard !Task.isCancelled, self.generation == currentGeneration, !self.enabledPlatforms.isEmpty else {
                    break
                }
                do {
                    try await self.sleeper(.seconds(self.pollIntervalSeconds))
                } catch {
                    break
                }
            }
            if let self, self.generation == currentGeneration {
                self.pollingTask = nil
                self.activePollIntervalSeconds = nil
            }
        }
    }

    public func restartPolling() {
        generation &+= 1
        stopPolling()
        startPolling()
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        activePollIntervalSeconds = nil
        isRefreshing = false
    }

    public func disable() {
        generation &+= 1
        stopPolling()
        enabledPlatforms.removeAll()
        baselinedPlatforms.removeAll()
        seenNoticeKeys.removeAll()
        nextAllowedPollAt.removeAll()
        messages.removeAll()
        platformErrors.removeAll()
        lastUpdatedAt = nil
        noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix)
    }

    public func refreshNow(force: Bool = false) async {
        guard !enabledPlatforms.isEmpty, !isRefreshing else { return }
        let currentGeneration = generation
        let targets = Array(enabledPlatforms).sorted { $0.rawValue < $1.rawValue }
        let timestamp = now()
        isRefreshing = true
        defer {
            if generation == currentGeneration {
                isRefreshing = false
            }
        }

        for platform in targets {
            guard !Task.isCancelled, generation == currentGeneration, enabledPlatforms.contains(platform) else {
                return
            }
            if !force, let nextAllowed = nextAllowedPollAt[platform], timestamp < nextAllowed {
                continue
            }
            guard let adapter = adapters[platform] else { continue }
            do {
                let fetched = try await adapter.fetchMessages(limit: Self.maxBufferCount)
                guard !Task.isCancelled, generation == currentGeneration, enabledPlatforms.contains(platform) else {
                    return
                }
                platformErrors.removeValue(forKey: platform)
                nextAllowedPollAt.removeValue(forKey: platform)
                ingest(fetched, for: platform, at: timestamp)
                lastUpdatedAt = timestamp
            } catch is CancellationError {
                return
            } catch let error as IMNotificationAdapterError {
                guard generation == currentGeneration, enabledPlatforms.contains(platform) else { return }
                platformErrors[platform] = error
                if case let .rateLimited(retryAfterSeconds) = error {
                    nextAllowedPollAt[platform] = timestamp.addingTimeInterval(min(max(retryAfterSeconds, 1), 3_600))
                }
            } catch {
                guard generation == currentGeneration, enabledPlatforms.contains(platform) else { return }
                platformErrors[platform] = .malformedResponse
            }
        }
    }

    public func markAsRead(id: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].isRead = true
        noticeQueue?.remove(id: Self.noticeIDPrefix + id)
    }

    public func markAllAsRead() {
        for index in messages.indices {
            messages[index].isRead = true
        }
        noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix)
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard enabledPlatforms.contains(message.platform) else {
            throw IMNotificationAdapterError.disabled
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMNotificationAdapterError.replyFailed("回复内容不能为空")
        }
        guard message.canReply, let adapter = adapters[message.platform] else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        try await adapter.sendReply(to: message, text: trimmed)
        markAsRead(id: message.id)
    }

    public static func makeCollapsedNotice(
        for message: IMNotificationMessage,
        privacyMode: Bool,
        createdAt: Date = Date()
    ) -> IslandNotice {
        let sender = message.sender.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = sender.isEmpty
            ? message.platform.badgeLabel
            : "\(message.platform.badgeLabel) · \(sender)"
        let detail: String? = privacyMode
            ? nil
            : {
                let compact = message.previewText
                    .replacingOccurrences(of: "\n", with: " ")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return compact.isEmpty ? nil : String(compact.prefix(120))
            }()
        return IslandNotice(
            id: noticeIDPrefix + message.id,
            title: title,
            detail: detail,
            kind: .info,
            side: .right,
            createdAt: createdAt,
            style: .standard,
            appName: message.platform.badgeLabel,
            symbolName: message.platform.symbol
        )
    }

    private func clearPlatform(_ platform: IMPlatform) {
        messages.removeAll { $0.platform == platform }
        seenNoticeKeys = seenNoticeKeys.filter { $0.platform != platform }
        baselinedPlatforms.remove(platform)
        platformErrors.removeValue(forKey: platform)
        nextAllowedPollAt.removeValue(forKey: platform)
        noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix + platform.rawValue + ":")
    }

    private func ingest(_ incoming: [IMNotificationMessage], for platform: IMPlatform, at timestamp: Date) {
        var byKey: [IMDeduplicationKey: IMNotificationMessage] = [:]
        for existing in messages {
            byKey[existing.deduplicationKey] = existing
        }

        let isBaseline = !baselinedPlatforms.contains(platform)
        var newlyArrivedUnread: [IMNotificationMessage] = []

        for message in incoming where message.platform == platform {
            let key = message.deduplicationKey
            if let existing = byKey[key] {
                var merged = message
                merged.isRead = existing.isRead || message.isRead
                byKey[key] = merged
            } else {
                byKey[key] = message
                if !isBaseline, !message.isRead, seenNoticeKeys.insert(key).inserted {
                    newlyArrivedUnread.append(message)
                } else {
                    seenNoticeKeys.insert(key)
                }
            }
        }
        baselinedPlatforms.insert(platform)

        let sorted = byKey.values.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp > rhs.timestamp }
            return lhs.id > rhs.id
        }
        if sorted.count > Self.maxBufferCount {
            messages = Array(sorted.prefix(Self.maxBufferCount))
        } else {
            messages = sorted
        }
        let retainedKeys = Set(messages.map(\.deduplicationKey))
        seenNoticeKeys.formIntersection(retainedKeys)

        guard !isMuted, let noticeQueue else { return }
        if let newest = newlyArrivedUnread.max(by: { $0.timestamp < $1.timestamp }) {
            let notice = Self.makeCollapsedNotice(for: newest, privacyMode: privacyMode, createdAt: timestamp)
            noticeQueue.enqueue(notice, expiresAfter: 6)
        }
    }
}
