import Foundation
import ZislaCore

public struct SlackIMAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .slack

    private static let allowedHosts: Set<String> = ["slack.com"]
    private static let defaultOrigin = "https://slack.com"
    private static let authTestPath = "/api/auth.test"
    private static let usersInfoPath = "/api/users.info"
    private static let historyPath = "/api/conversations.history"
    private static let postMessagePath = "/api/chat.postMessage"
    private static let maxCachedUsers = 200

    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let channelIDs: @Sendable () -> [String]
    private let isEnabled: @Sendable () -> Bool
    private let now: @Sendable () -> Date
    private let loopbackOriginOverride: String?
    private let identityCache = IdentityCache()
    private let userNameCache = UserNameCache()

    public init(
        secretStore: any IMSecretStoring = KeychainIMSecretStore(),
        transport: any IMHTTPTransport = IMURLSessionTransport(),
        channelIDs: @escaping @Sendable () -> [String],
        isEnabled: @escaping @Sendable () -> Bool,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.secretStore = secretStore
        self.transport = transport
        self.channelIDs = channelIDs
        self.isEnabled = isEnabled
        self.now = now
        loopbackOriginOverride = nil
    }

    init(
        secretStore: any IMSecretStoring,
        transport: any IMHTTPTransport,
        channelIDs: @escaping @Sendable () -> [String],
        isEnabled: @escaping @Sendable () -> Bool,
        now: @escaping @Sendable () -> Date = { Date() },
        loopbackOriginOverride: String
    ) {
        self.secretStore = secretStore
        self.transport = transport
        self.channelIDs = channelIDs
        self.isEnabled = isEnabled
        self.now = now
        self.loopbackOriginOverride = loopbackOriginOverride
    }

    public func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        let result = try await fetchMessagesResult(limit: limit)
        if result.messages.isEmpty, let partialError = result.partialError {
            throw partialError
        }
        return result.messages
    }

    public func fetchMessagesResult(limit: Int) async throws -> IMPlatformFetchResult {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard let token = try secretStore.secret(for: .slackBotToken), !token.isEmpty else {
            throw IMNotificationAdapterError.missingCredentials
        }
        let channels = FeatureSettings.normalizedIMIdentifiers(channelIDs())
        guard !channels.isEmpty else {
            throw IMNotificationAdapterError.missingTargets
        }

        let selfIdentity = await resolveSelfIdentity(token: token)
        let perChannelLimit = min(max(limit, 1), 25)
        var collected: [IMNotificationMessage] = []
        var firstError: IMNotificationAdapterError?
        var succeededChannelCount = 0

        for channel in channels {
            do {
                let rawMessages = try await fetchChannelHistory(
                    token: token,
                    channel: channel,
                    limit: perChannelLimit,
                    selfIdentity: selfIdentity
                )
                succeededChannelCount += 1
                var resolvedMessages: [IMNotificationMessage] = []
                resolvedMessages.reserveCapacity(rawMessages.count)
                for message in rawMessages {
                    let displaySender = await resolveUserDisplayName(id: message.sender, token: token) ?? message.sender
                    let cleanedText = await resolveMentions(in: message.previewText, token: token)
                    resolvedMessages.append(IMNotificationMessage(
                        platform: message.platform,
                        messageID: message.messageID,
                        sender: displaySender,
                        channelID: message.channelID,
                        threadID: message.threadID,
                        previewText: cleanedText,
                        timestamp: message.timestamp,
                        isRead: message.isRead,
                        canReply: message.canReply,
                        replyTarget: message.replyTarget
                    ))
                }
                collected.append(contentsOf: resolvedMessages)
            } catch is CancellationError {
                throw CancellationError()
            } catch let error as IMNotificationAdapterError {
                if case .rateLimited = error {
                    if succeededChannelCount == 0 {
                        throw error
                    }
                    firstError = firstError ?? error
                    break
                }
                let decorated: IMNotificationAdapterError = if case let .apiError(code) = error {
                    .apiError("\(channel): \(code)")
                } else {
                    error
                }
                firstError = firstError ?? decorated
            } catch {
                guard let mapped = IMHTTPSClient.mapError(error) else {
                    throw CancellationError()
                }
                firstError = firstError ?? mapped
            }
        }

        if succeededChannelCount == 0, let firstError {
            throw firstError
        }
        return IMPlatformFetchResult(messages: collected, partialError: firstError)
    }

    public func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard let token = try secretStore.secret(for: .slackBotToken), !token.isEmpty else {
            throw IMNotificationAdapterError.missingCredentials
        }
        guard let channel = FeatureSettings.normalizedIMIdentifiers([channelID]).first else {
            return []
        }
        let selfIdentity = await resolveSelfIdentity(token: token)
        let boundedLimit = min(max(limit, 1), 50)
        let rawMessages = try await fetchChannelHistory(
            token: token,
            channel: channel,
            limit: boundedLimit,
            selfIdentity: selfIdentity,
            includeSelfMessages: true
        )
        var resolved: [IMNotificationMessage] = []
        resolved.reserveCapacity(rawMessages.count)
        for message in rawMessages {
            let displaySender = message.isFromMe
                ? message.sender
                : (await resolveUserDisplayName(id: message.sender, token: token) ?? message.sender)
            let cleanedText = await resolveMentions(in: message.previewText, token: token)
            resolved.append(IMNotificationMessage(
                platform: message.platform,
                messageID: message.messageID,
                sender: displaySender,
                channelID: message.channelID,
                threadID: message.threadID,
                previewText: cleanedText,
                timestamp: message.timestamp,
                isRead: message.isRead,
                canReply: message.canReply,
                replyTarget: message.replyTarget,
                isFromMe: message.isFromMe,
                conversationTitle: message.conversationTitle
            ))
        }
        return resolved.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard let token = try secretStore.secret(for: .slackBotToken), !token.isEmpty else {
            throw IMNotificationAdapterError.missingCredentials
        }
        guard let channel = message.replyTarget, !channel.isEmpty else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        guard let url = validatedURL(origin + Self.postMessagePath) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var payload: [String: String] = [
            "channel": channel,
            "text": text,
        ]
        if let threadID = message.threadID, !threadID.isEmpty {
            payload["thread_ts"] = threadID
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: now())
        guard let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              let ok = root["ok"] as? Bool
        else {
            throw IMNotificationAdapterError.malformedResponse
        }
        guard ok else {
            let reason = (root["error"] as? String) ?? "unknown"
            if reason == "ratelimited" {
                throw IMNotificationAdapterError.rateLimited(
                    retryAfterSeconds: IMHTTPSClient.parseRetryAfter(headers: response.headers, now: now())
                )
            }
            throw IMNotificationAdapterError.replyFailed(reason)
        }
    }

    private func fetchChannelHistory(
        token: String,
        channel: String,
        limit: Int,
        selfIdentity: SelfIdentity?,
        includeSelfMessages: Bool = false
    ) async throws -> [IMNotificationMessage] {
        guard var components = URLComponents(string: origin + Self.historyPath) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        components.queryItems = [
            URLQueryItem(name: "channel", value: channel),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        guard let rawURL = components.url?.absoluteString,
              let url = validatedURL(rawURL)
        else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: now())
        return try Self.parseHistory(
            data: response.data,
            channelID: channel,
            headers: response.headers,
            now: now(),
            selfUserID: selfIdentity?.userID,
            selfBotID: selfIdentity?.botID,
            includeSelfMessages: includeSelfMessages
        )
    }

    private func resolveSelfIdentity(token: String) async -> SelfIdentity? {
        if let cached = await identityCache.identity(for: token) {
            return cached
        }
        guard let url = validatedURL(origin + Self.authTestPath) else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
            guard (200...299).contains(response.statusCode),
                  let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
                  (root["ok"] as? Bool) == true
            else {
                return nil
            }
            let identity = SelfIdentity(
                userID: (root["user_id"] as? String).flatMap { $0.isEmpty ? nil : $0 },
                botID: (root["bot_id"] as? String).flatMap { $0.isEmpty ? nil : $0 }
            )
            await identityCache.store(identity, for: token)
            return identity
        } catch {
            return nil
        }
    }

    private func resolveUserDisplayName(id userID: String, token: String) async -> String? {
        guard userID.hasPrefix("U") || userID.hasPrefix("W") else { return nil }
        if let cached = await userNameCache.lookup(userID: userID, token: token) {
            return cached.value
        }
        guard var components = URLComponents(string: origin + Self.usersInfoPath) else { return nil }
        components.queryItems = [URLQueryItem(name: "user", value: userID)]
        guard let rawURL = components.url?.absoluteString,
              let url = validatedURL(rawURL)
        else { return nil }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        do {
            let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
            guard (200...299).contains(response.statusCode),
                  let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any]
            else {
                return nil
            }
            guard (root["ok"] as? Bool) == true,
                  let user = root["user"] as? [String: Any]
            else {
                // Cache negative lookup so missing users:read scope does not spam users.info every poll.
                await userNameCache.store(nil, userID: userID, token: token, maxEntries: Self.maxCachedUsers)
                return nil
            }
            let profile = user["profile"] as? [String: Any]
            let candidates = [
                profile?["display_name"] as? String,
                profile?["real_name"] as? String,
                user["real_name"] as? String,
                user["name"] as? String,
            ]
            let resolved = candidates
                .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .first { !$0.isEmpty }
            await userNameCache.store(resolved, userID: userID, token: token, maxEntries: Self.maxCachedUsers)
            return resolved
        } catch {
            return nil
        }
    }

    private func resolveMentions(in text: String, token: String) async -> String {
        guard text.contains("<@") else { return text }
        var resolved = text
        let pattern = /<@([UW][A-Z0-9]+)>/
        for match in resolved.matches(of: pattern) {
            let id = String(match.1)
            let name = await resolveUserDisplayName(id: id, token: token) ?? id
            resolved = resolved.replacingOccurrences(of: String(match.0), with: "@\(name)")
        }
        return resolved
    }

    private var origin: String {
        loopbackOriginOverride ?? Self.defaultOrigin
    }

    private func validatedURL(_ raw: String) -> URL? {
        if let loopbackOriginOverride,
           raw.hasPrefix(loopbackOriginOverride),
           let url = URL(string: raw) {
            return url
        }
        return IMHTTPSClient.validateHTTPSURL(raw, allowedExactHosts: Self.allowedHosts)
    }

    static func parseHistory(
        data: Data,
        channelID: String,
        headers: [String: String] = [:],
        now: Date = Date(),
        selfUserID: String? = nil,
        selfBotID: String? = nil,
        includeSelfMessages: Bool = false
    ) throws -> [IMNotificationMessage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ok = root["ok"] as? Bool
        else {
            throw IMNotificationAdapterError.malformedResponse
        }
        guard ok else {
            if let errorCode = (root["error"] as? String), !errorCode.isEmpty {
                if errorCode == "ratelimited" {
                    throw IMNotificationAdapterError.rateLimited(
                        retryAfterSeconds: IMHTTPSClient.parseRetryAfter(headers: headers, now: now)
                    )
                }
                throw IMNotificationAdapterError.apiError(errorCode)
            }
            throw IMNotificationAdapterError.malformedResponse
        }
        guard let items = root["messages"] as? [[String: Any]] else {
            throw IMNotificationAdapterError.malformedResponse
        }
        return items.compactMap { item in
            let itemBotID = item["bot_id"] as? String
            let itemUserID = item["user"] as? String
            // Filter only self user/bot echoes during polling so alerts from third-party CI/monitoring bots remain visible.
            let isSelfBot = selfBotID.map { !$0.isEmpty && itemBotID == $0 } ?? false
            let isSelfUser = selfUserID.map { !$0.isEmpty && itemUserID == $0 } ?? false
            let isSelf = isSelfBot || isSelfUser
            if isSelf, !includeSelfMessages {
                return nil
            }
            guard let ts = item["ts"] as? String, !ts.isEmpty,
                  let rawText = item["text"] as? String, !rawText.isEmpty
            else { return nil }
            let preview = cleanMrkdwnPreservingBareUserTokens(rawText)
            guard !preview.isEmpty else { return nil }
            let sender = itemUserID.flatMap { $0.isEmpty ? nil : $0 }
                ?? (item["username"] as? String).flatMap { $0.isEmpty ? nil : $0 }
                ?? channelID
            let threadID = (item["thread_ts"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? ts
            let timestamp = TimeInterval(ts).map(Date.init(timeIntervalSince1970:)) ?? Date(timeIntervalSince1970: 0)
            return IMNotificationMessage(
                platform: .slack,
                messageID: "\(channelID):\(ts)",
                sender: sender,
                channelID: channelID,
                threadID: threadID,
                previewText: preview,
                timestamp: timestamp,
                isRead: isSelf,
                canReply: true,
                replyTarget: channelID,
                isFromMe: isSelf
            )
        }
    }

    static func cleanMrkdwn(_ raw: String) -> String {
        var text = cleanMrkdwnPreservingBareUserTokens(raw)
        text = text.replacing(/<@([UW][A-Z0-9]+)>/) { match in "@\(match.1)" }
        return text
    }

    private static func cleanMrkdwnPreservingBareUserTokens(_ raw: String) -> String {
        var text = raw
        text = text.replacing(/<@([UW][A-Z0-9]+)\|([^>]+)>/) { match in "@\(match.2)" }
        text = text.replacing(/<#[A-Z0-9]+\|([^>]+)>/) { match in "#\(match.1)" }
        text = text.replacing(/<#([A-Z0-9]+)>/) { match in "#\(match.1)" }
        text = text.replacing(/<!(here|channel|everyone)(?:\|[^>]+)?>/) { match in "@\(match.1)" }
        text = text.replacing(/<(https?:\/\/[^|>]+)\|([^>]+)>/) { match in String(match.2) }
        text = text.replacing(/<(https?:\/\/[^>]+)>/) { match in String(match.1) }
        text = text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private struct SelfIdentity: Sendable {
        let userID: String?
        let botID: String?
    }

    private actor IdentityCache {
        private var token: String?
        private var identity: SelfIdentity?

        func identity(for token: String) -> SelfIdentity? {
            guard self.token == token else { return nil }
            return identity
        }

        func store(_ identity: SelfIdentity, for token: String) {
            self.token = token
            self.identity = identity
        }
    }

    private struct CachedName {
        let value: String?
    }

    private actor UserNameCache {
        private var token: String?
        private var entries: [String: CachedName] = [:]
        private var order: [String] = []

        func lookup(userID: String, token: String) -> CachedName? {
            guard self.token == token else { return nil }
            return entries[userID]
        }

        func store(_ value: String?, userID: String, token: String, maxEntries: Int) {
            if self.token != token {
                self.token = token
                entries.removeAll()
                order.removeAll()
            }
            if entries[userID] == nil {
                order.append(userID)
            }
            entries[userID] = CachedName(value: value)
            while order.count > maxEntries {
                let evicted = order.removeFirst()
                entries.removeValue(forKey: evicted)
            }
        }
    }
}
