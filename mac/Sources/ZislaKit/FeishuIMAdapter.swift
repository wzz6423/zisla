import Foundation
import ZislaCore

public struct FeishuIMAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .feishu

    private static let allowedExactHosts: Set<String> = ["open.feishu.cn", "open.larksuite.com"]
    private static let allowedHostSuffixes = [".feishu.cn", ".larksuite.com"]
    private static let feishuOrigin = "https://open.feishu.cn"
    private static let larkOrigin = "https://open.larksuite.com"
    private static let tokenPath = "/open-apis/auth/v3/tenant_access_token/internal"
    private static let messagesPath = "/open-apis/im/v1/messages"
    private static let tokenExpiryMarginSeconds = 60
    private static let tokenExpiredCodes: Set<Int> = [99991661, 99991663, 99991668]

    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let chatIDs: @Sendable () -> [String]
    private let isEnabled: @Sendable () -> Bool
    private let now: @Sendable () -> Date
    private let tokenCache = TokenCache()

    public init(
        secretStore: any IMSecretStoring = KeychainIMSecretStore(),
        transport: any IMHTTPTransport = IMURLSessionTransport(),
        chatIDs: @escaping @Sendable () -> [String] = { [] },
        isEnabled: @escaping @Sendable () -> Bool,
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.secretStore = secretStore
        self.transport = transport
        self.chatIDs = chatIDs
        self.isEnabled = isEnabled
        self.now = now
    }

    public static func validateWebhookURL(_ raw: String) -> URL? {
        guard let url = IMHTTPSClient.validateHTTPSURL(
                  raw,
                  allowedExactHosts: allowedExactHosts,
                  allowedHostSuffixes: allowedHostSuffixes
              ),
              url.path.hasPrefix("/open-apis/bot/v2/hook/"),
              url.path.count > "/open-apis/bot/v2/hook/".count
        else { return nil }
        return url
    }

    static func apiOrigin(forWebhookURL rawWebhook: String?) -> String {
        guard let rawWebhook,
              let url = validateWebhookURL(rawWebhook),
              let host = url.host?.lowercased(),
              host == "larksuite.com" || host == "open.larksuite.com" || host.hasSuffix(".larksuite.com")
        else {
            return feishuOrigin
        }
        return larkOrigin
    }

    public func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        let webhook = try secretStore.secret(for: .feishuWebhookURL)
        let appID = try secretStore.secret(for: .feishuAppID)
        let appSecret = try secretStore.secret(for: .feishuAppSecret)

        if let appID, let appSecret, !appID.isEmpty, !appSecret.isEmpty {
            let chats = FeatureSettings.normalizedIMIdentifiers(chatIDs())
            guard !chats.isEmpty else { return [] }
            let origin = Self.apiOrigin(forWebhookURL: webhook)
            let pageSize = min(max(limit, 1), 25)
            var results: [IMNotificationMessage] = []
            for chatID in chats {
                let items = try await fetchChatMessages(
                    origin: origin,
                    appID: appID,
                    appSecret: appSecret,
                    chatID: chatID,
                    pageSize: pageSize,
                    allowTokenRetry: true
                )
                results.append(contentsOf: items)
            }
            return results
        }

        if let webhook, !webhook.isEmpty {
            guard Self.validateWebhookURL(webhook) != nil else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            // Webhook-only configuration supports outbound replies but cannot poll message history.
            return []
        }

        throw IMNotificationAdapterError.missingCredentials
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        let webhook = try secretStore.secret(for: .feishuWebhookURL)
        let appID = try secretStore.secret(for: .feishuAppID)
        let appSecret = try secretStore.secret(for: .feishuAppSecret)

        if let appID, let appSecret, !appID.isEmpty, !appSecret.isEmpty, !message.messageID.isEmpty {
            guard message.messageID.wholeMatch(of: /[A-Za-z0-9_-]{1,128}/) != nil else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            let origin = Self.apiOrigin(forWebhookURL: webhook)
            try await sendAppReply(
                origin: origin,
                appID: appID,
                appSecret: appSecret,
                messageID: message.messageID,
                text: text,
                allowTokenRetry: true
            )
            return
        }

        guard let rawWebhook = webhook, !rawWebhook.isEmpty else {
            throw IMNotificationAdapterError.missingCredentials
        }
        guard let webhookURL = Self.validateWebhookURL(rawWebhook) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var request = URLRequest(url: webhookURL)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "msg_type": "text",
            "content": ["text": text],
        ])
        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: now())
        guard let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              ((root["code"] as? Int) == 0) || ((root["StatusCode"] as? Int) == 0)
        else {
            throw IMNotificationAdapterError.replyFailed("webhook rejected")
        }
    }

    private func fetchChatMessages(
        origin: String,
        appID: String,
        appSecret: String,
        chatID: String,
        pageSize: Int,
        allowTokenRetry: Bool
    ) async throws -> [IMNotificationMessage] {
        let token = try await fetchTenantAccessToken(
            origin: origin,
            appID: appID,
            appSecret: appSecret,
            forceRefresh: !allowTokenRetry
        )
        guard var components = URLComponents(string: origin + Self.messagesPath) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        components.queryItems = [
            URLQueryItem(name: "container_id_type", value: "chat"),
            URLQueryItem(name: "container_id", value: chatID),
            URLQueryItem(name: "sort_type", value: "ByCreateTimeDesc"),
            URLQueryItem(name: "page_size", value: String(pageSize)),
        ]
        guard let rawURL = components.url?.absoluteString,
              let url = IMHTTPSClient.validateHTTPSURL(
                  rawURL,
                  allowedExactHosts: Self.allowedExactHosts,
                  allowedHostSuffixes: Self.allowedHostSuffixes
              )
        else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: now())
        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
           let code = root["code"] as? Int,
           Self.tokenExpiredCodes.contains(code) {
            await tokenCache.invalidate()
            if allowTokenRetry {
                return try await fetchChatMessages(
                    origin: origin,
                    appID: appID,
                    appSecret: appSecret,
                    chatID: chatID,
                    pageSize: pageSize,
                    allowTokenRetry: false
                )
            }
            throw IMNotificationAdapterError.apiError("token_expired")
        }
        return try Self.parseMessages(data: response.data, chatID: chatID)
    }

    private func sendAppReply(
        origin: String,
        appID: String,
        appSecret: String,
        messageID: String,
        text: String,
        allowTokenRetry: Bool
    ) async throws {
        guard let url = IMHTTPSClient.validateHTTPSURL(
            "\(origin)\(Self.messagesPath)/\(messageID)/reply",
            allowedExactHosts: Self.allowedExactHosts,
            allowedHostSuffixes: Self.allowedHostSuffixes
        ) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        let token = try await fetchTenantAccessToken(
            origin: origin,
            appID: appID,
            appSecret: appSecret,
            forceRefresh: !allowTokenRetry
        )
        let contentData = try JSONSerialization.data(withJSONObject: ["text": text])
        let contentJSON = String(data: contentData, encoding: .utf8) ?? "{}"
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "msg_type": "text",
            "content": contentJSON,
        ])
        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: now())
        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
           let code = root["code"] as? Int {
            if code == 0 {
                return
            }
            if Self.tokenExpiredCodes.contains(code) {
                await tokenCache.invalidate()
                if allowTokenRetry {
                    try await sendAppReply(
                        origin: origin,
                        appID: appID,
                        appSecret: appSecret,
                        messageID: messageID,
                        text: text,
                        allowTokenRetry: false
                    )
                    return
                }
            }
            let message = (root["msg"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "code \(code)"
            throw IMNotificationAdapterError.replyFailed(message)
        }
        throw IMNotificationAdapterError.replyFailed("feishu reply rejected")
    }

    private func fetchTenantAccessToken(
        origin: String,
        appID: String,
        appSecret: String,
        forceRefresh: Bool
    ) async throws -> String {
        let currentTime = now()
        if !forceRefresh,
           let cached = await tokenCache.token(origin: origin, appID: appID, appSecret: appSecret, now: currentTime) {
            return cached
        }
        guard let url = IMHTTPSClient.validateHTTPSURL(
            origin + Self.tokenPath,
            allowedExactHosts: Self.allowedExactHosts,
            allowedHostSuffixes: Self.allowedHostSuffixes
        ) else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json; charset=utf-8", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "app_id": appID,
            "app_secret": appSecret,
        ])
        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try IMHTTPSClient.validateStatus(response, now: currentTime)
        guard let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              (root["code"] as? Int) == 0,
              let token = root["tenant_access_token"] as? String,
              !token.isEmpty
        else {
            throw IMNotificationAdapterError.missingCredentials
        }
        let expireSeconds = (root["expire"] as? Int) ?? (root["expire"] as? Double).map(Int.init) ?? 0
        let ttl = max(0, expireSeconds - Self.tokenExpiryMarginSeconds)
        if ttl > 0 {
            await tokenCache.store(
                origin: origin,
                appID: appID,
                appSecret: appSecret,
                token: token,
                expiresAt: currentTime.addingTimeInterval(TimeInterval(ttl))
            )
        } else {
            await tokenCache.invalidate()
        }
        return token
    }

    private actor TokenCache {
        struct Entry {
            let origin: String
            let appID: String
            let appSecret: String
            let token: String
            let expiresAt: Date
        }

        private var entry: Entry?

        func token(origin: String, appID: String, appSecret: String, now: Date) -> String? {
            guard let entry,
                  entry.origin == origin,
                  entry.appID == appID,
                  entry.appSecret == appSecret,
                  now < entry.expiresAt
            else {
                return nil
            }
            return entry.token
        }

        func store(origin: String, appID: String, appSecret: String, token: String, expiresAt: Date) {
            entry = Entry(origin: origin, appID: appID, appSecret: appSecret, token: token, expiresAt: expiresAt)
        }

        func invalidate() {
            entry = nil
        }
    }

    static func parseMessages(data: Data, chatID: String) throws -> [IMNotificationMessage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["code"] as? Int) == 0,
              let payload = root["data"] as? [String: Any],
              let items = payload["items"] as? [[String: Any]]
        else {
            throw IMNotificationAdapterError.malformedResponse
        }
        return items.compactMap { item in
            guard let messageID = item["message_id"] as? String, !messageID.isEmpty,
                  let body = item["body"] as? [String: Any],
                  let rawContent = body["content"] as? String
            else { return nil }
            let preview: String = if let contentData = rawContent.data(using: .utf8),
                                     let contentJSON = try? JSONSerialization.jsonObject(with: contentData) as? [String: Any],
                                     let text = contentJSON["text"] as? String {
                text
            } else {
                rawContent
            }
            guard !preview.isEmpty else { return nil }
            let senderObj = item["sender"] as? [String: Any]
            let sender = (senderObj?["id"] as? String) ?? chatID
            let createTimeString = item["create_time"] as? String
            let createTimeMs = createTimeString.flatMap(Double.init) ?? (item["create_time"] as? Double) ?? 0
            let timestamp = Date(timeIntervalSince1970: createTimeMs / 1_000.0)
            return IMNotificationMessage(
                platform: .feishu,
                messageID: messageID,
                sender: sender,
                channelID: chatID,
                threadID: item["root_id"] as? String,
                previewText: preview,
                timestamp: timestamp,
                isRead: false,
                canReply: true,
                replyTarget: chatID
            )
        }
    }
}
