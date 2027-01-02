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
        case .messages: "im.platform.messages"
        case .slack: "Slack"
        case .feishu: "飞书"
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

public enum IMMessageEffect: String, Codable, Equatable, Sendable {
    // Bubble effects
    case slam
    case loud
    case gentle
    case invisibleInk
    // Screen effects
    case echo
    case spotlight
    case balloons
    case confetti
    case love
    case lasers
    case fireworks
    case shootingStar
    case celebration

    public var isScreenEffect: Bool {
        switch self {
        case .slam, .loud, .gentle, .invisibleInk:
            false
        case .echo, .spotlight, .balloons, .confetti, .love, .lasers, .fireworks, .shootingStar, .celebration:
            true
        }
    }

    public static func from(expressiveSendStyleID raw: String?) -> IMMessageEffect? {
        guard let trimmed = raw?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        switch trimmed {
        case "com.apple.MobileSMS.expressivesend.impact":
            return .slam
        case "com.apple.MobileSMS.expressivesend.loud":
            return .loud
        case "com.apple.MobileSMS.expressivesend.gentle":
            return .gentle
        case "com.apple.MobileSMS.expressivesend.invisibleink":
            return .invisibleInk
        case "com.apple.messages.effect.CKEchoEffect":
            return .echo
        case "com.apple.messages.effect.CKSpotlightEffect":
            return .spotlight
        case "com.apple.messages.effect.CKHappyBirthdayEffect":
            return .balloons
        case "com.apple.messages.effect.CKConfettiEffect":
            return .confetti
        case "com.apple.messages.effect.CKHeartEffect":
            return .love
        case "com.apple.messages.effect.CKLasersEffect":
            return .lasers
        case "com.apple.messages.effect.CKFireworksEffect":
            return .fireworks
        case "com.apple.messages.effect.CKShootingStarEffect":
            return .shootingStar
        case "com.apple.messages.effect.CKSparklesEffect":
            return .celebration
        default:
            return nil
        }
    }
}

public enum IMConversationCategory: String, CaseIterable, Hashable, Identifiable, Sendable {
    case all
    case knownSenders
    case unknownSenders
    case unread
    case recentlyDeleted

    public var id: String { rawValue }

    public var titleKey: String {
        switch self {
        case .all: "im.category.all"
        case .knownSenders: "im.category.known"
        case .unknownSenders: "im.category.unknown"
        case .unread: "im.category.unread"
        case .recentlyDeleted: "im.category.recently_deleted"
        }
    }

    public var symbol: String {
        switch self {
        case .all: "tray.full"
        case .knownSenders: "person.crop.circle.badge.checkmark"
        case .unknownSenders: "person.crop.circle.badge.questionmark"
        case .unread: "envelope.badge"
        case .recentlyDeleted: "trash"
        }
    }
}

public struct IMDeletedConversationRecord: Codable, Equatable, Identifiable, Sendable {
    public let conversationKey: String
    public let platform: IMPlatform
    public let channelID: String
    public let title: String
    public let previewText: String
    public let latestTimestamp: Date
    public let deletedAt: Date
    public let isGroup: Bool
    public let isKnownSender: Bool
    public var permanentlyHidden: Bool

    public var id: String { conversationKey }

    public init(
        conversationKey: String,
        platform: IMPlatform,
        channelID: String,
        title: String,
        previewText: String,
        latestTimestamp: Date,
        deletedAt: Date,
        isGroup: Bool,
        isKnownSender: Bool,
        permanentlyHidden: Bool = false
    ) {
        self.conversationKey = conversationKey
        self.platform = platform
        self.channelID = channelID
        self.title = title
        self.previewText = previewText
        self.latestTimestamp = latestTimestamp
        self.deletedAt = deletedAt
        self.isGroup = isGroup
        self.isKnownSender = isKnownSender
        self.permanentlyHidden = permanentlyHidden
    }
}

public struct IMAttachment: Codable, Equatable, Sendable, Identifiable {
    private static let imageExtensions: Set<String> = [
        "jpg", "jpeg", "png", "gif", "heic", "heif", "webp", "tiff", "tif", "bmp", "avif",
    ]
    private static let videoExtensions: Set<String> = ["mov", "mp4", "m4v", "webm"]
    private static let audioExtensions: Set<String> = ["caf", "m4a", "mp3", "wav", "aac", "opus"]

    public let id: String
    public let filename: String
    public let mimeType: String?
    public let uti: String?
    public let totalBytes: Int64?
    public let localFileURL: URL?
    public let isSticker: Bool

    public init(
        id: String,
        filename: String,
        mimeType: String? = nil,
        uti: String? = nil,
        totalBytes: Int64? = nil,
        localFileURL: URL? = nil,
        isSticker: Bool = false
    ) {
        self.id = id
        self.filename = filename
        self.mimeType = mimeType
        self.uti = uti
        self.totalBytes = totalBytes
        self.localFileURL = localFileURL
        self.isSticker = isSticker
    }

    public var isImage: Bool {
        if let mime = mimeType?.lowercased(), mime.hasPrefix("image/") {
            return true
        }
        if let uti = uti?.lowercased(),
           ["image", "jpeg", "png", "heic", "gif", "webp", "tiff"].contains(where: uti.contains) {
            return true
        }
        let ext = URL(fileURLWithPath: filename).pathExtension.lowercased()
        return Self.imageExtensions.contains(ext)
    }

    public var isVideo: Bool {
        if let mime = mimeType?.lowercased(), mime.hasPrefix("video/") {
            return true
        }
        if let uti = uti?.lowercased(),
           ["movie", "video", "mpeg-4", "quicktime"].contains(where: uti.contains) {
            return true
        }
        let ext = URL(fileURLWithPath: filename).pathExtension.lowercased()
        return Self.videoExtensions.contains(ext)
    }

    public var isAudio: Bool {
        if let mime = mimeType?.lowercased(), mime.hasPrefix("audio/") {
            return true
        }
        if let uti = uti?.lowercased(), uti.contains("audio") {
            return true
        }
        let ext = URL(fileURLWithPath: filename).pathExtension.lowercased()
        return Self.audioExtensions.contains(ext)
    }
}

public struct IMNotificationMessage: Identifiable, Equatable, Sendable {
    public let platform: IMPlatform
    public let messageID: String
    public let sender: String
    public let senderID: String?
    public let channelID: String
    public let threadID: String?
    public let previewText: String
    public let timestamp: Date
    public var isRead: Bool
    public let canReply: Bool
    public let replyTarget: String?
    public let chatGUID: String?
    public let isGroup: Bool
    public let isFromMe: Bool
    public let conversationTitle: String?
    public let isKnownSender: Bool
    public let expressiveEffect: IMMessageEffect?
    public let attachments: [IMAttachment]
    public let captionText: String?

    public init(
        platform: IMPlatform,
        messageID: String,
        sender: String,
        senderID: String? = nil,
        channelID: String,
        threadID: String? = nil,
        previewText: String,
        timestamp: Date,
        isRead: Bool = false,
        canReply: Bool = false,
        replyTarget: String? = nil,
        chatGUID: String? = nil,
        isGroup: Bool = false,
        isFromMe: Bool = false,
        conversationTitle: String? = nil,
        isKnownSender: Bool = true,
        expressiveEffect: IMMessageEffect? = nil,
        attachments: [IMAttachment] = [],
        captionText: String? = nil
    ) {
        self.platform = platform
        self.messageID = messageID
        self.sender = sender
        self.senderID = senderID
        self.channelID = channelID
        self.threadID = threadID
        self.previewText = previewText
        self.timestamp = timestamp
        self.isRead = isRead
        self.canReply = canReply
        self.replyTarget = replyTarget
        self.chatGUID = chatGUID
        self.isGroup = isGroup
        self.isFromMe = isFromMe
        self.conversationTitle = conversationTitle
        self.isKnownSender = isKnownSender
        self.expressiveEffect = expressiveEffect
        self.attachments = attachments
        self.captionText = captionText
    }

    public var id: String { "\(platform.rawValue):\(messageID)" }

    public var conversationKey: String {
        let trimmed = channelID.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? id : "\(platform.rawValue):\(trimmed)"
    }

    var deduplicationKey: IMDeduplicationKey {
        IMDeduplicationKey(platform: platform, messageID: messageID)
    }
}

public struct IMConversationSummary: Identifiable, Equatable, Sendable {
    public let id: String
    public let platform: IMPlatform
    public let channelID: String
    public let title: String
    public let latestMessage: IMNotificationMessage
    public let unreadCount: Int
    public let messageCount: Int
    public let replyTargetMessage: IMNotificationMessage?
    public let isGroup: Bool
    public let isKnownSender: Bool

    public init(
        id: String,
        platform: IMPlatform,
        channelID: String,
        title: String,
        latestMessage: IMNotificationMessage,
        unreadCount: Int,
        messageCount: Int,
        replyTargetMessage: IMNotificationMessage?,
        isGroup: Bool = false,
        isKnownSender: Bool = true
    ) {
        self.id = id
        self.platform = platform
        self.channelID = channelID
        self.title = title
        self.latestMessage = latestMessage
        self.unreadCount = unreadCount
        self.messageCount = messageCount
        self.replyTargetMessage = replyTargetMessage
        self.isGroup = isGroup
        self.isKnownSender = isKnownSender
    }

    public var canReply: Bool {
        replyTargetMessage != nil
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

public struct IMPlatformFetchResult: Sendable {
    public let messages: [IMNotificationMessage]
    public let partialError: IMNotificationAdapterError?

    public init(messages: [IMNotificationMessage], partialError: IMNotificationAdapterError? = nil) {
        self.messages = messages
        self.partialError = partialError
    }
}

public enum IMNotificationAdapterError: Error, Equatable, Sendable {
    case disabled
    case permissionRequired(OnboardingPermissionID)
    case missingCredentials
    case missingTargets
    case keychainUnavailable
    case invalidEndpoint
    case redirectBlocked
    case responseTooLarge
    case networkUnavailable
    case timeout
    case rateLimited(retryAfterSeconds: TimeInterval)
    case httpStatus(Int)
    case apiError(String)
    case databaseUnavailable
    case replyUnsupported
    case emptyReply
    case replyComposeFailed
    case webhookRejected
    case replyFailed(String)
    case malformedResponse
}

public protocol IMNotificationAdapter: Sendable {
    var platform: IMPlatform { get }
    func fetchMessages(limit: Int) async throws -> [IMNotificationMessage]
    func fetchMessagesResult(limit: Int) async throws -> IMPlatformFetchResult
    func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage]
    func sendReply(to message: IMNotificationMessage, text: String) async throws
}

public extension IMNotificationAdapter {
    func fetchMessagesResult(limit: Int) async throws -> IMPlatformFetchResult {
        IMPlatformFetchResult(messages: try await fetchMessages(limit: limit))
    }

    func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage] {
        let fetched = try await fetchMessages(limit: limit)
        let filtered = channelID.isEmpty ? fetched : fetched.filter { $0.channelID == channelID }
        return filtered.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }
    }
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
        do {
            guard let credential = try AISubscriptionCredentials.readKeychainCredentialWithoutPrompt(
                service: Self.serviceName,
                account: key.rawValue
            ) else {
                return nil
            }
            guard let decoded = String(data: credential.data, encoding: .utf8) else {
                throw IMSecretStoreError.invalidSecret
            }
            return decoded
        } catch let error as IMSecretStoreError {
            throw error
        } catch {
            throw IMSecretStoreError.keychainStatus(errSecInteractionNotAllowed)
        }
    }

    public func setSecret(_ secret: String, for key: IMSecretKey) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMSecretStoreError.invalidSecret
        }
        // Delete before adding so stale ACL entries from prior builds are not preserved by SecItemUpdate.
        let deleteStatus = SecItemDelete(baseQuery(for: key) as CFDictionary)
        guard deleteStatus == errSecSuccess || deleteStatus == errSecItemNotFound else {
            throw IMSecretStoreError.keychainStatus(deleteStatus)
        }
        var attributes = baseQuery(for: key)
        attributes[kSecValueData as String] = Data(trimmed.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let addStatus = SecItemAdd(attributes as CFDictionary, nil)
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

    static func mapError(_ error: any Error) -> IMNotificationAdapterError? {
        if error is CancellationError { return nil }
        if let adapterError = error as? IMNotificationAdapterError {
            return adapterError
        }
        if let secretError = error as? IMSecretStoreError {
            switch secretError {
            case .invalidSecret: return .missingCredentials
            case .keychainStatus: return .keychainUnavailable
            }
        }
        if let urlError = error as? URLError {
            if urlError.code == .cancelled { return nil }
            if urlError.code == .timedOut { return .timeout }
            return .networkUnavailable
        }
        return .malformedResponse
    }
}

public final class IMURLSessionTransport: IMHTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var session: URLSession
    private let streamDelegate = BoundedStreamDelegate()
    private let allowsLoopbackHTTPForTesting: Bool
    private var proxyURL: String
    private var proxyEnabled: Bool

    public convenience init(proxyURL: String = "", proxyEnabled: Bool = false) {
        self.init(proxyURL: proxyURL, proxyEnabled: proxyEnabled, allowsLoopbackHTTPForTesting: false)
    }

    init(
        proxyURL: String = "",
        proxyEnabled: Bool = false,
        allowsLoopbackHTTPForTesting: Bool
    ) {
        self.proxyURL = proxyURL
        self.proxyEnabled = proxyEnabled
        self.allowsLoopbackHTTPForTesting = allowsLoopbackHTTPForTesting
        session = Self.makeSession(
            delegate: streamDelegate,
            proxyURL: proxyURL,
            proxyEnabled: proxyEnabled
        )
    }

    deinit {
        session.invalidateAndCancel()
    }

    public func setNetworkProxy(url: String, enabled: Bool) {
        let oldSession: URLSession? = lock.withLock {
            guard proxyURL != url || proxyEnabled != enabled else { return nil }
            proxyURL = url
            proxyEnabled = enabled
            let previous = session
            session = Self.makeSession(delegate: streamDelegate, proxyURL: url, proxyEnabled: enabled)
            return previous
        }
        oldSession?.finishTasksAndInvalidate()
    }

    public func send(_ request: URLRequest, maxBytes: Int = IMHTTPSClient.defaultMaxResponseBytes) async throws -> IMHTTPResponse {
        guard let url = request.url, isAllowedURL(url) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        let limit = max(1, maxBytes)
        let activeSession = lock.withLock { session }
        let task = activeSession.dataTask(with: request)
        let delegate = streamDelegate

        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.register(task: task, maxBytes: limit, continuation: continuation)
                task.resume()
            }
        } onCancel: {
            task.cancel()
        }
    }

    private func isAllowedURL(_ url: URL) -> Bool {
        guard url.user == nil, url.password == nil else { return false }
        let scheme = url.scheme?.lowercased()
        if scheme == "https" { return true }
        if allowsLoopbackHTTPForTesting,
           scheme == "http",
           let host = url.host?.lowercased(),
           host == "127.0.0.1" || host == "localhost" || host == "::1" {
            return true
        }
        return false
    }

    private static func makeSession(
        delegate: URLSessionDataDelegate,
        proxyURL: String,
        proxyEnabled: Bool
    ) -> URLSession {
        let base = URLSessionConfiguration.ephemeral
        base.httpShouldSetCookies = false
        base.httpCookieAcceptPolicy = .never
        base.urlCache = nil
        base.requestCachePolicy = .reloadIgnoringLocalCacheData
        base.timeoutIntervalForRequest = 15
        base.timeoutIntervalForResource = 20
        let configuration = NetworkProxy.sessionConfiguration(
            from: proxyURL,
            enabled: proxyEnabled,
            base: base
        )
        return URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    private final class BoundedStreamDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
        private struct PendingTask {
            let maxBytes: Int
            let continuation: CheckedContinuation<IMHTTPResponse, any Error>
            var response: HTTPURLResponse?
            var data = Data()
            var exceededLimit = false
        }

        private let lock = NSLock()
        private var pending: [Int: PendingTask] = [:]

        func register(
            task: URLSessionDataTask,
            maxBytes: Int,
            continuation: CheckedContinuation<IMHTTPResponse, any Error>
        ) {
            lock.withLock {
                pending[task.taskIdentifier] = PendingTask(maxBytes: maxBytes, continuation: continuation)
            }
        }

        func urlSession(
            _ session: URLSession,
            task: URLSessionTask,
            willPerformHTTPRedirection response: HTTPURLResponse,
            newRequest request: URLRequest,
            completionHandler: @escaping @Sendable (URLRequest?) -> Void
        ) {
            completionHandler(nil)
        }

        func urlSession(
            _ session: URLSession,
            dataTask: URLSessionDataTask,
            didReceive response: URLResponse,
            completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
        ) {
            guard let http = response as? HTTPURLResponse else {
                let entry = lock.withLock { pending.removeValue(forKey: dataTask.taskIdentifier) }
                completionHandler(.cancel)
                entry?.continuation.resume(throwing: IMNotificationAdapterError.malformedResponse)
                return
            }
            if (300...399).contains(http.statusCode) {
                let entry = lock.withLock { pending.removeValue(forKey: dataTask.taskIdentifier) }
                completionHandler(.cancel)
                entry?.continuation.resume(throwing: IMNotificationAdapterError.redirectBlocked)
                return
            }
            let maxBytes: Int? = lock.withLock {
                guard var entry = pending[dataTask.taskIdentifier] else { return nil }
                entry.response = http
                pending[dataTask.taskIdentifier] = entry
                return entry.maxBytes
            }
            guard let maxBytes else {
                completionHandler(.cancel)
                return
            }
            if http.expectedContentLength > Int64(maxBytes) {
                let entry = lock.withLock { pending.removeValue(forKey: dataTask.taskIdentifier) }
                completionHandler(.cancel)
                entry?.continuation.resume(throwing: IMNotificationAdapterError.responseTooLarge)
                return
            }
            completionHandler(.allow)
        }

        func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive chunk: Data) {
            let exceeded = lock.withLock { () -> Bool in
                guard var entry = pending[dataTask.taskIdentifier] else { return false }
                if entry.data.count + chunk.count > entry.maxBytes {
                    entry.exceededLimit = true
                    pending[dataTask.taskIdentifier] = entry
                    return true
                }
                entry.data.append(chunk)
                pending[dataTask.taskIdentifier] = entry
                return false
            }
            if exceeded {
                dataTask.cancel()
            }
        }

        func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
            guard let entry = lock.withLock({ pending.removeValue(forKey: task.taskIdentifier) }) else {
                return
            }
            if entry.exceededLimit {
                entry.continuation.resume(throwing: IMNotificationAdapterError.responseTooLarge)
                return
            }
            if let error {
                if let urlError = error as? URLError {
                    if urlError.code == .cancelled {
                        entry.continuation.resume(throwing: CancellationError())
                    } else if urlError.code == .timedOut {
                        entry.continuation.resume(throwing: IMNotificationAdapterError.timeout)
                    } else {
                        entry.continuation.resume(throwing: IMNotificationAdapterError.networkUnavailable)
                    }
                } else {
                    entry.continuation.resume(throwing: error)
                }
                return
            }
            guard let http = entry.response else {
                entry.continuation.resume(throwing: IMNotificationAdapterError.malformedResponse)
                return
            }
            var normalizedHeaders: [String: String] = [:]
            for (key, value) in http.allHeaderFields {
                if let name = key as? String, let text = value as? String {
                    normalizedHeaders[name] = text
                }
            }
            entry.continuation.resume(
                returning: IMHTTPResponse(statusCode: http.statusCode, headers: normalizedHeaders, data: entry.data)
            )
        }
    }
}

@MainActor
public final class IMNotificationService: ObservableObject {
    public nonisolated static let maxMessagesPerPlatform = 50
    public nonisolated static let maxSeenKeysPerPlatform = 500
    public nonisolated static let maxPersistedReadIDs = 500
    public nonisolated static let maxPersistedDeletedConversations = 500
    public nonisolated static let noticeIDPrefix = "im-notification-"
    nonisolated static let readStateDefaultsKey = "im-notifications-read-ids-v1"
    nonisolated static let deletedConversationsDefaultsKey = "im-notifications-deleted-conversations-v1"

    @Published public private(set) var messages: [IMNotificationMessage] = []
    @Published public private(set) var deletedConversations: [IMDeletedConversationRecord] = []
    @Published public private(set) var platformErrors: [IMPlatform: IMNotificationAdapterError] = [:]
    @Published public private(set) var isRefreshing = false
    @Published public private(set) var lastUpdatedAt: Date?

    public var privacyMode: Bool {
        didSet {
            guard privacyMode != oldValue, privacyMode else { return }
            redactActiveNotices()
        }
    }

    public var isMuted: Bool {
        didSet {
            guard isMuted != oldValue, isMuted else { return }
            noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix)
        }
    }

    public nonisolated static let fixedPollIntervalSeconds = 30
    public let pollIntervalSeconds: Int

    public var unreadCount: Int {
        messages.reduce(0) { $0 + ($1.isRead ? 0 : 1) }
    }

    private let adapters: [IMPlatform: any IMNotificationAdapter]
    private weak var noticeQueue: SideNoticeQueue?
    private let readStateDefaults: UserDefaults?
    private let now: @Sendable () -> Date
    private let sleeper: @Sendable (Duration) async throws -> Void
    private let noticeLocale: () -> Locale

    private var enabledPlatforms: Set<IMPlatform> = []
    private var baselinedPlatforms: Set<IMPlatform> = []
    private var seenNoticeKeysByPlatform: [IMPlatform: [IMDeduplicationKey]] = [:]
    private var seenNoticeKeySetsByPlatform: [IMPlatform: Set<IMDeduplicationKey>] = [:]
    private var persistedReadOrder: [String] = []
    private var persistedReadSet: Set<String> = []
    private var deletedRecordsByKey: [String: IMDeletedConversationRecord] = [:]
    private var nextAllowedPollAt: [IMPlatform: Date] = [:]
    private var pollingTask: Task<Void, Never>?
    private var pendingForcedRefresh = false
    private var generation = 0

    public init(
        adapters: [IMPlatform: any IMNotificationAdapter],
        noticeQueue: SideNoticeQueue? = nil,
        privacyMode: Bool = true,
        isMuted: Bool = false,
        pollIntervalSeconds: Int = IMNotificationService.fixedPollIntervalSeconds,
        readStateDefaults: UserDefaults? = nil,
        noticeLocale: @escaping () -> Locale = { AppLocalization.currentLanguage.locale },
        now: @escaping @Sendable () -> Date = { Date() },
        sleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.adapters = adapters
        self.noticeQueue = noticeQueue
        self.privacyMode = privacyMode
        self.isMuted = isMuted
        self.pollIntervalSeconds = min(max(pollIntervalSeconds, 10), 300)
        self.readStateDefaults = readStateDefaults
        self.noticeLocale = noticeLocale
        self.now = now
        self.sleeper = sleeper
        loadPersistedReadIDs()
        loadDeletedConversations()
    }

    public func setEnabledPlatforms(_ platforms: Set<IMPlatform>) {
        let removed = enabledPlatforms.subtracting(platforms)
        enabledPlatforms = platforms
        for platform in removed {
            clearPlatformState(platform)
        }
        if platforms.isEmpty {
            stopPolling()
        }
    }

    public func clearPlatformState(_ platform: IMPlatform) {
        messages.removeAll { $0.platform == platform }
        seenNoticeKeysByPlatform.removeValue(forKey: platform)
        seenNoticeKeySetsByPlatform.removeValue(forKey: platform)
        baselinedPlatforms.remove(platform)
        platformErrors.removeValue(forKey: platform)
        nextAllowedPollAt.removeValue(forKey: platform)
        noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix + platform.rawValue + ":")
    }

    public func startPolling() {
        guard !enabledPlatforms.isEmpty, pollingTask == nil else { return }
        let currentGeneration = generation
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
            }
        }
    }

    public func restartPolling() {
        generation &+= 1
        pendingForcedRefresh = false
        stopPolling()
        startPolling()
    }

    public func stopPolling() {
        pollingTask?.cancel()
        pollingTask = nil
        isRefreshing = false
        pendingForcedRefresh = false
    }

    public func disable() {
        generation &+= 1
        stopPolling()
        enabledPlatforms.removeAll()
        baselinedPlatforms.removeAll()
        seenNoticeKeysByPlatform.removeAll()
        seenNoticeKeySetsByPlatform.removeAll()
        nextAllowedPollAt.removeAll()
        messages.removeAll()
        platformErrors.removeAll()
        lastUpdatedAt = nil
        noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix)
    }

    public func refreshNow(force: Bool = false) async {
        guard !enabledPlatforms.isEmpty else { return }
        if isRefreshing {
            if force {
                pendingForcedRefresh = true
            }
            return
        }
        let currentGeneration = generation
        isRefreshing = true
        defer {
            if generation == currentGeneration {
                isRefreshing = false
            }
        }

        var currentForce = force
        repeat {
            pendingForcedRefresh = false
            let targets = Array(enabledPlatforms).sorted { $0.rawValue < $1.rawValue }
            let timestamp = now()
            let eligible: [(IMPlatform, any IMNotificationAdapter)] = targets.compactMap { platform in
                if !currentForce, let nextAllowed = nextAllowedPollAt[platform], timestamp < nextAllowed {
                    return nil
                }
                guard let adapter = adapters[platform] else { return nil }
                return (platform, adapter)
            }

            let outcomes = await withTaskGroup(
                of: (IMPlatform, Result<IMPlatformFetchResult, IMNotificationAdapterError>?).self
            ) { group in
                for (platform, adapter) in eligible {
                    group.addTask {
                        do {
                            let result = try await adapter.fetchMessagesResult(limit: Self.maxMessagesPerPlatform)
                            return (platform, .success(result))
                        } catch {
                            guard let mapped = IMHTTPSClient.mapError(error) else {
                                return (platform, nil)
                            }
                            return (platform, .failure(mapped))
                        }
                    }
                }
                var collected: [(IMPlatform, Result<IMPlatformFetchResult, IMNotificationAdapterError>?)] = []
                for await item in group {
                    collected.append(item)
                }
                return collected
            }

            guard !Task.isCancelled, generation == currentGeneration else { return }
            var refreshedAny = false
            for (platform, outcome) in outcomes.sorted(by: { $0.0.rawValue < $1.0.rawValue }) {
                guard enabledPlatforms.contains(platform), let outcome else { continue }
                switch outcome {
                case let .success(result):
                    refreshedAny = true
                    if let partialError = result.partialError {
                        platformErrors[platform] = partialError
                        if case let .rateLimited(retryAfterSeconds) = partialError {
                            nextAllowedPollAt[platform] = timestamp.addingTimeInterval(min(max(retryAfterSeconds, 1), 3_600))
                        } else {
                            nextAllowedPollAt.removeValue(forKey: platform)
                        }
                    } else {
                        platformErrors.removeValue(forKey: platform)
                        nextAllowedPollAt.removeValue(forKey: platform)
                    }
                    ingest(result.messages, for: platform, at: timestamp)
                case let .failure(error):
                    platformErrors[platform] = error
                    if case let .rateLimited(retryAfterSeconds) = error {
                        nextAllowedPollAt[platform] = timestamp.addingTimeInterval(min(max(retryAfterSeconds, 1), 3_600))
                    }
                }
            }
            if refreshedAny {
                lastUpdatedAt = timestamp
            }
            currentForce = true
        } while pendingForcedRefresh && !Task.isCancelled && generation == currentGeneration && !enabledPlatforms.isEmpty
    }

    public static func groupConversations(from messages: [IMNotificationMessage]) -> [IMConversationSummary] {
        let grouped = Dictionary(grouping: messages, by: \.conversationKey)
        return grouped.compactMap { key, items in
            let sortedDesc = items.sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp { return lhs.timestamp > rhs.timestamp }
                return lhs.id > rhs.id
            }
            guard let latest = sortedDesc.first else { return nil }
            let unreadCount = sortedDesc.reduce(0) { $0 + (!$1.isRead && !$1.isFromMe ? 1 : 0) }
            let replyTarget = sortedDesc.first(where: \.canReply)
            let channelID = latest.channelID.trimmingCharacters(in: .whitespacesAndNewlines)
            let explicitTitle = sortedDesc
                .compactMap { $0.conversationTitle?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            let title: String
            if let explicitTitle {
                title = explicitTitle
            } else {
                switch latest.platform {
                case .messages:
                    let incomingSender = sortedDesc
                        .first { !$0.isFromMe && !$0.sender.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }?
                        .sender.trimmingCharacters(in: .whitespacesAndNewlines)
                    title = incomingSender ?? channelID
                case .slack:
                    title = channelID.isEmpty ? latest.sender : "#\(channelID)"
                case .feishu:
                    title = channelID.isEmpty ? latest.sender : channelID
                }
            }
            let isGroupConversation = sortedDesc.contains(where: \.isGroup) || latest.platform != .messages
            let isKnown = sortedDesc.contains(where: \.isKnownSender)
            return IMConversationSummary(
                id: key,
                platform: latest.platform,
                channelID: latest.channelID,
                title: title,
                latestMessage: latest,
                unreadCount: unreadCount,
                messageCount: sortedDesc.count,
                replyTargetMessage: replyTarget,
                isGroup: isGroupConversation,
                isKnownSender: isKnown
            )
        }
        .sorted { lhs, rhs in
            if lhs.latestMessage.timestamp != rhs.latestMessage.timestamp {
                return lhs.latestMessage.timestamp > rhs.latestMessage.timestamp
            }
            return lhs.id > rhs.id
        }
    }

    public static func filterConversations(
        _ conversations: [IMConversationSummary],
        category: IMConversationCategory
    ) -> [IMConversationSummary] {
        switch category {
        case .all:
            conversations
        case .knownSenders:
            conversations.filter(\.isKnownSender)
        case .unknownSenders:
            conversations.filter { !$0.isKnownSender }
        case .unread:
            conversations.filter { $0.unreadCount > 0 }
        case .recentlyDeleted:
            []
        }
    }

    public func deleteConversation(_ conversation: IMConversationSummary) {
        let key = conversation.id
        let cachedMax = messages
            .filter { $0.conversationKey == key }
            .map(\.timestamp)
            .max()
        let cutoff = max(conversation.latestMessage.timestamp, cachedMax ?? conversation.latestMessage.timestamp)
        let title = conversation.title.trimmingCharacters(in: .whitespacesAndNewlines)
        deletedRecordsByKey[key] = IMDeletedConversationRecord(
            conversationKey: key,
            platform: conversation.platform,
            channelID: conversation.channelID,
            title: title.isEmpty ? conversation.channelID : title,
            previewText: conversation.latestMessage.previewText,
            latestTimestamp: cutoff,
            deletedAt: now(),
            isGroup: conversation.isGroup,
            isKnownSender: conversation.isKnownSender,
            permanentlyHidden: false
        )
        let removedIDs = messages
            .filter { $0.conversationKey == key && $0.timestamp <= cutoff }
            .map(\.id)
        for id in removedIDs {
            noticeQueue?.remove(id: Self.noticeIDPrefix + id)
        }
        messages.removeAll { $0.conversationKey == key && $0.timestamp <= cutoff }
        pruneAndPersistDeletedConversations()
    }

    public func restoreDeletedConversation(key conversationKey: String) {
        guard deletedRecordsByKey.removeValue(forKey: conversationKey) != nil else { return }
        pruneAndPersistDeletedConversations()
    }

    public func permanentlyDeleteConversation(key conversationKey: String) {
        guard var record = deletedRecordsByKey[conversationKey] else { return }
        record.permanentlyHidden = true
        deletedRecordsByKey[conversationKey] = record
        pruneAndPersistDeletedConversations()
    }

    public func cachedConversationMessages(platform: IMPlatform, channelID: String) -> [IMNotificationMessage] {
        messages
            .filter { $0.platform == platform && $0.channelID == channelID }
            .sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
                return lhs.id < rhs.id
            }
    }

    public func fetchConversationHistory(
        platform: IMPlatform,
        channelID: String,
        limit: Int = 50
    ) async throws -> [IMNotificationMessage] {
        guard enabledPlatforms.contains(platform), let adapter = adapters[platform] else {
            throw IMNotificationAdapterError.disabled
        }
        let boundedLimit = min(max(limit, 1), 100)
        let fetched: [IMNotificationMessage]
        do {
            fetched = try await adapter.fetchConversationHistory(for: channelID, limit: boundedLimit)
        } catch {
            if let mapped = IMHTTPSClient.mapError(error) {
                throw mapped
            }
            throw CancellationError()
        }
        var seen: Set<String> = []
        var deduped: [IMNotificationMessage] = []
        deduped.reserveCapacity(fetched.count)
        for var message in fetched {
            guard seen.insert(message.id).inserted else { continue }
            if let deleted = deletedRecordsByKey[message.conversationKey],
               message.timestamp <= deleted.latestTimestamp {
                continue
            }
            if message.isFromMe || persistedReadSet.contains(message.id) {
                message.isRead = true
            }
            deduped.append(message)
        }
        return deduped.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }
    }

    public func markConversationAsRead(platform: IMPlatform, channelID: String) {
        var markedIDs: [String] = []
        for index in messages.indices where messages[index].platform == platform && messages[index].channelID == channelID {
            if !messages[index].isRead {
                messages[index].isRead = true
            }
            markedIDs.append(messages[index].id)
            noticeQueue?.remove(id: Self.noticeIDPrefix + messages[index].id)
        }
        recordPersistedReadIDs(markedIDs)
    }

    public func markAsRead(id: String) {
        guard let index = messages.firstIndex(where: { $0.id == id }) else { return }
        messages[index].isRead = true
        recordPersistedReadIDs([id])
        noticeQueue?.remove(id: Self.noticeIDPrefix + id)
    }

    public func markAllAsRead(platform: IMPlatform? = nil) {
        var markedIDs: [String] = []
        for index in messages.indices {
            if let platform, messages[index].platform != platform { continue }
            if !messages[index].isRead {
                messages[index].isRead = true
            }
            markedIDs.append(messages[index].id)
        }
        recordPersistedReadIDs(markedIDs)
        if let platform {
            noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix + platform.rawValue + ":")
        } else {
            noticeQueue?.removeAll(withIDPrefix: Self.noticeIDPrefix)
        }
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard enabledPlatforms.contains(message.platform) else {
            throw IMNotificationAdapterError.disabled
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMNotificationAdapterError.emptyReply
        }
        guard message.canReply, let adapter = adapters[message.platform] else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        do {
            try await adapter.sendReply(to: message, text: trimmed)
        } catch {
            if let mapped = IMHTTPSClient.mapError(error) {
                throw mapped
            }
            throw CancellationError()
        }
        markAsRead(id: message.id)
    }

    public static func makeCollapsedNotice(
        for message: IMNotificationMessage,
        privacyMode: Bool,
        locale: Locale = AppLocalization.currentLanguage.locale,
        createdAt: Date = Date()
    ) -> IslandNotice {
        let platformLabel = AppLocalization.string(message.platform.titleKey, locale: locale)
        let sender = message.sender.trimmingCharacters(in: .whitespacesAndNewlines)
        let title = sender.isEmpty
            ? platformLabel
            : "\(platformLabel) · \(sender)"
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
            appName: platformLabel,
            symbolName: message.platform.symbol,
            metadata: [
                "platform": message.platform.rawValue,
                "messageID": message.id,
            ]
        )
    }

    private func redactActiveNotices() {
        guard let noticeQueue else { return }
        let locale = noticeLocale()
        let activeNotices = (noticeQueue.left + noticeQueue.right).filter { $0.id.hasPrefix(Self.noticeIDPrefix) }
        for notice in activeNotices {
            let messageID = String(notice.id.dropFirst(Self.noticeIDPrefix.count))
            guard let message = messages.first(where: { $0.id == messageID }) else { continue }
            let redacted = Self.makeCollapsedNotice(
                for: message,
                privacyMode: true,
                locale: locale,
                createdAt: notice.createdAt
            )
            noticeQueue.updateIfPresent(redacted)
        }
    }

    private func ingest(_ incoming: [IMNotificationMessage], for platform: IMPlatform, at timestamp: Date) {
        var platformMessages: [IMDeduplicationKey: IMNotificationMessage] = [:]
        var otherMessages: [IMNotificationMessage] = []
        for existing in messages {
            if existing.platform == platform {
                platformMessages[existing.deduplicationKey] = existing
            } else {
                otherMessages.append(existing)
            }
        }

        let isBaseline = !baselinedPlatforms.contains(platform)
        var newlyArrivedUnread: [IMNotificationMessage] = []
        var externallyReadIDs: [String] = []

        var deletedChanged = false
        for incomingMessage in incoming where incomingMessage.platform == platform {
            let key = incomingMessage.deduplicationKey
            var message = incomingMessage
            if var deleted = deletedRecordsByKey[message.conversationKey] {
                if message.timestamp <= deleted.latestTimestamp {
                    continue
                }
                if !deleted.permanentlyHidden {
                    // Hide the trash entry once a newer message arrives while retaining the cutoff for older rows.
                    deleted.permanentlyHidden = true
                    deletedRecordsByKey[message.conversationKey] = deleted
                    deletedChanged = true
                }
            }
            if persistedReadSet.contains(message.id) {
                message.isRead = true
            }
            if let existing = platformMessages[key] {
                let becameReadExternally = !existing.isRead && message.isRead
                message.isRead = existing.isRead || message.isRead
                platformMessages[key] = message
                if becameReadExternally {
                    externallyReadIDs.append(message.id)
                    noticeQueue?.remove(id: Self.noticeIDPrefix + message.id)
                }
            } else {
                platformMessages[key] = message
                let inserted = recordSeenKey(key)
                if !isBaseline, !message.isRead, inserted {
                    newlyArrivedUnread.append(message)
                }
            }
        }
        baselinedPlatforms.insert(platform)

        if deletedChanged {
            pruneAndPersistDeletedConversations()
        }

        if !externallyReadIDs.isEmpty {
            recordPersistedReadIDs(externallyReadIDs)
        }

        let sortedPlatform = platformMessages.values.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp > rhs.timestamp }
            return lhs.id > rhs.id
        }
        let retainedPlatform = sortedPlatform.count > Self.maxMessagesPerPlatform
            ? Array(sortedPlatform.prefix(Self.maxMessagesPerPlatform))
            : sortedPlatform
        let retainedKeys = Set(retainedPlatform.map(\.deduplicationKey))

        messages = (otherMessages + retainedPlatform).sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp > rhs.timestamp }
            return lhs.id > rhs.id
        }

        guard !isMuted, let noticeQueue else { return }
        let retainedNewUnread = newlyArrivedUnread.filter { retainedKeys.contains($0.deduplicationKey) }
        if let newest = retainedNewUnread.max(by: { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }) {
            let notice = Self.makeCollapsedNotice(
                for: newest,
                privacyMode: privacyMode,
                locale: noticeLocale(),
                createdAt: timestamp
            )
            noticeQueue.enqueue(notice, expiresAfter: 6)
        }
    }

    private func recordSeenKey(_ key: IMDeduplicationKey) -> Bool {
        var set = seenNoticeKeySetsByPlatform[key.platform] ?? []
        guard set.insert(key).inserted else { return false }
        var order = seenNoticeKeysByPlatform[key.platform] ?? []
        order.append(key)
        while order.count > Self.maxSeenKeysPerPlatform {
            let evicted = order.removeFirst()
            set.remove(evicted)
        }
        seenNoticeKeySetsByPlatform[key.platform] = set
        seenNoticeKeysByPlatform[key.platform] = order
        return true
    }

    private func loadPersistedReadIDs() {
        guard let stored = readStateDefaults?.stringArray(forKey: Self.readStateDefaultsKey) else { return }
        var seen: Set<String> = []
        var order: [String] = []
        for id in stored where !id.isEmpty && seen.insert(id).inserted {
            order.append(id)
        }
        if order.count > Self.maxPersistedReadIDs {
            let trimmed = Array(order.suffix(Self.maxPersistedReadIDs))
            persistedReadOrder = trimmed
            persistedReadSet = Set(trimmed)
        } else {
            persistedReadOrder = order
            persistedReadSet = seen
        }
    }

    private func recordPersistedReadIDs(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        var changed = false
        for id in ids where !id.isEmpty {
            if persistedReadSet.insert(id).inserted {
                persistedReadOrder.append(id)
                changed = true
            }
        }
        while persistedReadOrder.count > Self.maxPersistedReadIDs {
            let evicted = persistedReadOrder.removeFirst()
            persistedReadSet.remove(evicted)
            changed = true
        }
        if changed {
            readStateDefaults?.set(persistedReadOrder, forKey: Self.readStateDefaultsKey)
        }
    }

    private func loadDeletedConversations() {
        guard let data = readStateDefaults?.data(forKey: Self.deletedConversationsDefaultsKey),
              let records = try? JSONDecoder().decode([IMDeletedConversationRecord].self, from: data)
        else { return }
        var map: [String: IMDeletedConversationRecord] = [:]
        for record in records where !record.conversationKey.isEmpty {
            map[record.conversationKey] = record
        }
        deletedRecordsByKey = map
        publishVisibleDeletedConversations()
    }

    private func pruneAndPersistDeletedConversations() {
        if deletedRecordsByKey.count > Self.maxPersistedDeletedConversations {
            let retained = deletedRecordsByKey.values
                .sorted { lhs, rhs in
                    if lhs.deletedAt != rhs.deletedAt { return lhs.deletedAt > rhs.deletedAt }
                    return lhs.conversationKey > rhs.conversationKey
                }
                .prefix(Self.maxPersistedDeletedConversations)
            deletedRecordsByKey = Dictionary(uniqueKeysWithValues: retained.map { ($0.conversationKey, $0) })
        }
        publishVisibleDeletedConversations()
        let encoded = try? JSONEncoder().encode(Array(deletedRecordsByKey.values))
        if let encoded {
            readStateDefaults?.set(encoded, forKey: Self.deletedConversationsDefaultsKey)
        }
    }

    private func publishVisibleDeletedConversations() {
        deletedConversations = deletedRecordsByKey.values
            .filter { !$0.permanentlyHidden }
            .sorted { lhs, rhs in
                if lhs.deletedAt != rhs.deletedAt { return lhs.deletedAt > rhs.deletedAt }
                return lhs.conversationKey > rhs.conversationKey
            }
    }
}
