import Foundation
import ZislaCore

public struct FeishuIMAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .feishu

    private static let allowedExactHosts: Set<String> = [
        "open.feishu.cn",
        "open.larksuite.com",
        "open.larkoffice.com",
    ]
    private static let allowedHostSuffixes = [
        ".feishu.cn",
        ".larksuite.com",
        ".larkoffice.com",
    ]
    private static let feishuOrigin = "https://open.feishu.cn"
    private static let larkSuiteOrigin = "https://open.larksuite.com"
    private static let larkOfficeOrigin = "https://open.larkoffice.com"
    private static let tokenPath = "/open-apis/auth/v3/tenant_access_token/internal"
    private static let messagesPath = "/open-apis/im/v1/messages"
    private static let tokenExpiryMarginSeconds = 60
    private static let tokenExpiredCodes: Set<Int> = [99991661, 99991663, 99991668]

    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let chatIDs: @Sendable () -> [String]
    private let region: @Sendable () -> IMFeishuRegion
    private let isEnabled: @Sendable () -> Bool
    private let locale: @Sendable () -> Locale
    private let now: @Sendable () -> Date
    private let loopbackOriginOverride: String?
    private let tokenCache = TokenCache()

    public init(
        secretStore: any IMSecretStoring = KeychainIMSecretStore(),
        transport: any IMHTTPTransport = IMURLSessionTransport(),
        chatIDs: @escaping @Sendable () -> [String] = { [] },
        region: @escaping @Sendable () -> IMFeishuRegion = { .feishu },
        isEnabled: @escaping @Sendable () -> Bool,
        locale: @escaping @Sendable () -> Locale = { AppLocalization.currentLanguage.locale },
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.secretStore = secretStore
        self.transport = transport
        self.chatIDs = chatIDs
        self.region = region
        self.isEnabled = isEnabled
        self.locale = locale
        self.now = now
        loopbackOriginOverride = nil
    }

    init(
        secretStore: any IMSecretStoring,
        transport: any IMHTTPTransport,
        chatIDs: @escaping @Sendable () -> [String] = { [] },
        region: @escaping @Sendable () -> IMFeishuRegion = { .feishu },
        isEnabled: @escaping @Sendable () -> Bool,
        locale: @escaping @Sendable () -> Locale = { AppLocalization.currentLanguage.locale },
        now: @escaping @Sendable () -> Date = { Date() },
        loopbackOriginOverride: String
    ) {
        self.secretStore = secretStore
        self.transport = transport
        self.chatIDs = chatIDs
        self.region = region
        self.isEnabled = isEnabled
        self.locale = locale
        self.now = now
        self.loopbackOriginOverride = loopbackOriginOverride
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

    public static func detectedRegion(forWebhookURL rawWebhook: String) -> IMFeishuRegion? {
        guard let url = validateWebhookURL(rawWebhook),
              let host = url.host?.lowercased()
        else { return nil }
        if host == "larksuite.com" || host.hasSuffix(".larksuite.com")
            || host == "larkoffice.com" || host.hasSuffix(".larkoffice.com") {
            return .lark
        }
        if host == "feishu.cn" || host.hasSuffix(".feishu.cn") {
            return .feishu
        }
        return nil
    }

    static func apiOrigin(forWebhookURL rawWebhook: String?, region: IMFeishuRegion = .feishu) -> String {
        if let rawWebhook,
           let url = validateWebhookURL(rawWebhook),
           let host = url.host?.lowercased() {
            if host == "larkoffice.com" || host.hasSuffix(".larkoffice.com") {
                return larkOfficeOrigin
            }
            if host == "larksuite.com" || host.hasSuffix(".larksuite.com") {
                return larkSuiteOrigin
            }
            if host == "feishu.cn" || host.hasSuffix(".feishu.cn") {
                return feishuOrigin
            }
        }
        return region.apiOrigin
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
            guard !chats.isEmpty else {
                if let webhook, !webhook.isEmpty, Self.validateWebhookURL(webhook) != nil || isLoopbackWebhook(webhook) {
                    return []
                }
                throw IMNotificationAdapterError.missingTargets
            }
            let origin = resolvedOrigin(forWebhookURL: webhook)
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
            guard Self.validateWebhookURL(webhook) != nil || isLoopbackWebhook(webhook) else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            // Webhook-only configuration supports outbound replies but cannot poll message history.
            return []
        }

        throw IMNotificationAdapterError.missingCredentials
    }

    public func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        let webhook = try secretStore.secret(for: .feishuWebhookURL)
        let appID = try secretStore.secret(for: .feishuAppID)
        let appSecret = try secretStore.secret(for: .feishuAppSecret)

        if let appID, let appSecret, !appID.isEmpty, !appSecret.isEmpty {
            guard let chatID = FeatureSettings.normalizedIMIdentifiers([channelID]).first else {
                return []
            }
            let origin = resolvedOrigin(forWebhookURL: webhook)
            let pageSize = min(max(limit, 1), 50)
            let items = try await fetchChatMessages(
                origin: origin,
                appID: appID,
                appSecret: appSecret,
                chatID: chatID,
                pageSize: pageSize,
                includeSelfMessages: true,
                allowTokenRetry: true
            )
            return items.sorted { lhs, rhs in
                if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
                return lhs.id < rhs.id
            }
        }

        if let webhook, !webhook.isEmpty {
            guard Self.validateWebhookURL(webhook) != nil || isLoopbackWebhook(webhook) else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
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
            let origin = resolvedOrigin(forWebhookURL: webhook)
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
        let webhookURL: URL
        if let valid = Self.validateWebhookURL(rawWebhook) {
            webhookURL = valid
        } else if isLoopbackWebhook(rawWebhook), let url = URL(string: rawWebhook) {
            webhookURL = url
        } else {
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
        try Self.checkRateLimitOrRedirect(response, now: now())
        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any] {
            let code = (root["code"] as? Int) ?? (root["StatusCode"] as? Int)
            if (200...299).contains(response.statusCode), code == 0 {
                return
            }
            let msg = Self.extractErrorMessage(from: root)
            if let msg {
                throw IMNotificationAdapterError.replyFailed(code.map { "\($0): \(msg)" } ?? msg)
            }
            if let code, code != 0 {
                throw IMNotificationAdapterError.replyFailed("code \(code)")
            }
        }
        if !(200...299).contains(response.statusCode) {
            throw IMNotificationAdapterError.httpStatus(response.statusCode)
        }
        throw IMNotificationAdapterError.webhookRejected
    }

    private func fetchChatMessages(
        origin: String,
        appID: String,
        appSecret: String,
        chatID: String,
        pageSize: Int,
        includeSelfMessages: Bool = false,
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
              let url = validatedAPIURL(rawURL)
        else {
            throw IMNotificationAdapterError.invalidEndpoint
        }
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
        try Self.checkRateLimitOrRedirect(response, now: now())

        // Parse JSON code/msg before rejecting HTTP 4xx so Feishu HTTP 400 token-expiry codes trigger refresh.
        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
           let code = root["code"] as? Int,
           code != 0 {
            if Self.tokenExpiredCodes.contains(code) {
                await tokenCache.invalidate()
                if allowTokenRetry {
                    return try await fetchChatMessages(
                        origin: origin,
                        appID: appID,
                        appSecret: appSecret,
                        chatID: chatID,
                        pageSize: pageSize,
                        includeSelfMessages: includeSelfMessages,
                        allowTokenRetry: false
                    )
                }
                throw IMNotificationAdapterError.apiError("token_expired")
            }
            let detail = Self.extractErrorMessage(from: root)
            throw IMNotificationAdapterError.apiError(detail.map { "\(code): \($0)" } ?? "code \(code)")
        }

        guard (200...299).contains(response.statusCode) else {
            throw IMNotificationAdapterError.httpStatus(response.statusCode)
        }
        return try Self.parseMessages(
            data: response.data,
            chatID: chatID,
            appID: appID,
            locale: locale(),
            includeSelfMessages: includeSelfMessages
        )
    }

    private func sendAppReply(
        origin: String,
        appID: String,
        appSecret: String,
        messageID: String,
        text: String,
        allowTokenRetry: Bool
    ) async throws {
        guard let url = validatedAPIURL("\(origin)\(Self.messagesPath)/\(messageID)/reply") else {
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
        try Self.checkRateLimitOrRedirect(response, now: now())

        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
           let code = root["code"] as? Int {
            if code == 0, (200...299).contains(response.statusCode) {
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
            let detail = Self.extractErrorMessage(from: root)
            throw IMNotificationAdapterError.replyFailed(detail.map { "\(code): \($0)" } ?? "code \(code)")
        }
        guard (200...299).contains(response.statusCode) else {
            throw IMNotificationAdapterError.httpStatus(response.statusCode)
        }
        throw IMNotificationAdapterError.webhookRejected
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
        guard let url = validatedAPIURL(origin + Self.tokenPath) else {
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
        try Self.checkRateLimitOrRedirect(response, now: currentTime)
        if let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
           let code = root["code"] as? Int,
           code != 0 {
            let detail = Self.extractErrorMessage(from: root)
            throw IMNotificationAdapterError.apiError(detail.map { "\(code): \($0)" } ?? "code \(code)")
        }
        guard (200...299).contains(response.statusCode) else {
            throw IMNotificationAdapterError.httpStatus(response.statusCode)
        }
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

    private func resolvedOrigin(forWebhookURL webhook: String?) -> String {
        if let loopbackOriginOverride {
            return loopbackOriginOverride
        }
        return Self.apiOrigin(forWebhookURL: webhook, region: region())
    }

    private func validatedAPIURL(_ raw: String) -> URL? {
        if let loopbackOriginOverride,
           raw.hasPrefix(loopbackOriginOverride),
           let url = URL(string: raw) {
            return url
        }
        return IMHTTPSClient.validateHTTPSURL(
            raw,
            allowedExactHosts: Self.allowedExactHosts,
            allowedHostSuffixes: Self.allowedHostSuffixes
        )
    }

    private func isLoopbackWebhook(_ raw: String) -> Bool {
        guard let loopbackOriginOverride,
              raw.hasPrefix(loopbackOriginOverride),
              let url = URL(string: raw)
        else { return false }
        return url.path.hasPrefix("/open-apis/bot/v2/hook/")
            && url.path.count > "/open-apis/bot/v2/hook/".count
    }

    private static func checkRateLimitOrRedirect(_ response: IMHTTPResponse, now: Date) throws {
        if response.statusCode == 429 {
            throw IMNotificationAdapterError.rateLimited(
                retryAfterSeconds: IMHTTPSClient.parseRetryAfter(headers: response.headers, now: now)
            )
        }
        if (300...399).contains(response.statusCode) {
            throw IMNotificationAdapterError.redirectBlocked
        }
    }

    private static func extractErrorMessage(from root: [String: Any]) -> String? {
        for key in ["msg", "StatusMessage", "message"] {
            if let value = root[key] as? String {
                let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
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

    static func parseMessages(
        data: Data,
        chatID: String,
        appID: String? = nil,
        locale: Locale = AppLocalization.currentLanguage.locale,
        includeSelfMessages: Bool = false
    ) throws -> [IMNotificationMessage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (root["code"] as? Int) == 0,
              let payload = root["data"] as? [String: Any]
        else {
            throw IMNotificationAdapterError.malformedResponse
        }
        let items: [[String: Any]]
        if let rawItems = payload["items"] {
            if rawItems is NSNull {
                return []
            }
            guard let parsed = rawItems as? [[String: Any]] else {
                throw IMNotificationAdapterError.malformedResponse
            }
            items = parsed
        } else {
            return []
        }

        return items.compactMap { item in
            if (item["deleted"] as? Bool) == true { return nil }
            let senderObj = item["sender"] as? [String: Any]
            let senderType = (senderObj?["sender_type"] as? String)?.lowercased()
            let senderID = senderObj?["id"] as? String
            let isSelf = senderType == "app" || (appID.map { !$0.isEmpty && senderID == $0 } ?? false)
            if isSelf, !includeSelfMessages { return nil }

            guard let messageID = item["message_id"] as? String, !messageID.isEmpty,
                  let body = item["body"] as? [String: Any],
                  let rawContent = body["content"] as? String
            else { return nil }

            let msgType = (item["msg_type"] as? String)?.lowercased() ?? "text"
            var preview = formatPreview(msgType: msgType, rawContent: rawContent, locale: locale)
            if let mentions = item["mentions"] as? [[String: Any]] {
                preview = resolveMentions(in: preview, mentions: mentions)
            }
            preview = preview.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !preview.isEmpty else { return nil }

            let sender = senderID.flatMap { $0.isEmpty ? nil : $0 } ?? chatID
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
                isRead: isSelf,
                canReply: true,
                replyTarget: chatID,
                isFromMe: isSelf
            )
        }
    }

    private static func formatPreview(msgType: String, rawContent: String, locale: Locale) -> String {
        let json = rawContent.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        switch msgType {
        case "text":
            if let text = json?["text"] as? String { return text }
            return json == nil ? rawContent : AppLocalization.string("im.preview.message", locale: locale)
        case "post":
            return extractPostPreview(from: json, locale: locale)
        case "image":
            return AppLocalization.string("im.preview.image", locale: locale)
        case "file":
            if let name = (json?["file_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return "\(AppLocalization.string("im.preview.file", locale: locale)) \(name)"
            }
            return AppLocalization.string("im.preview.file", locale: locale)
        case "interactive":
            return extractInteractivePreview(from: json, locale: locale)
        case "audio":
            return AppLocalization.string("im.preview.audio", locale: locale)
        case "sticker":
            return AppLocalization.string("im.preview.sticker", locale: locale)
        case "media":
            if let name = (json?["file_name"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !name.isEmpty {
                return "\(AppLocalization.string("im.preview.media", locale: locale)) \(name)"
            }
            return AppLocalization.string("im.preview.media", locale: locale)
        case "share_chat":
            if let chatID = (json?["share_chat_id"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !chatID.isEmpty {
                return "\(AppLocalization.string("im.preview.share_chat", locale: locale)) \(chatID)"
            }
            return AppLocalization.string("im.preview.share_chat", locale: locale)
        case "system":
            if let template = json?["template"] as? String, !template.isEmpty {
                var rendered = template
                if let fromUsers = json?["from_user"] as? [String] {
                    rendered = rendered.replacingOccurrences(of: "{from_user}", with: fromUsers.joined(separator: ", "))
                }
                if let toChatters = json?["to_chatters"] as? [String] {
                    rendered = rendered.replacingOccurrences(of: "{to_chatters}", with: toChatters.joined(separator: ", "))
                }
                return rendered
            }
            return AppLocalization.string("im.preview.system", locale: locale)
        default:
            return json == nil ? rawContent : AppLocalization.string("im.preview.message", locale: locale)
        }
    }

    private static func extractPostPreview(from json: [String: Any]?, locale: Locale) -> String {
        guard let json else { return AppLocalization.string("im.preview.message", locale: locale) }
        var postBody = json
        if let localized = json.values.first(where: { ($0 as? [String: Any])?["content"] != nil }) as? [String: Any],
           json["content"] == nil {
            postBody = localized
        }
        var segments: [String] = []
        if let title = (postBody["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            segments.append(title)
        }
        if let paragraphs = postBody["content"] as? [[[String: Any]]] {
            for paragraph in paragraphs {
                var lineParts: [String] = []
                for element in paragraph {
                    let tag = (element["tag"] as? String)?.lowercased()
                    if let text = element["text"] as? String, !text.isEmpty {
                        lineParts.append(text)
                    } else if tag == "at", let name = element["user_name"] as? String, !name.isEmpty {
                        lineParts.append("@\(name)")
                    }
                }
                let line = lineParts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
                if !line.isEmpty {
                    segments.append(line)
                }
            }
        }
        let joined = segments.joined(separator: " ")
        return joined.isEmpty ? AppLocalization.string("im.preview.message", locale: locale) : joined
    }

    private static func extractInteractivePreview(from json: [String: Any]?, locale: Locale) -> String {
        guard let json else { return AppLocalization.string("im.preview.card", locale: locale) }
        if let title = (json["title"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !title.isEmpty {
            return title
        }
        if let header = json["header"] as? [String: Any],
           let titleObj = header["title"] as? [String: Any],
           let content = (titleObj["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
           !content.isEmpty {
            return content
        }
        if let elements = json["elements"] as? [[String: Any]] {
            var texts: [String] = []
            for element in elements {
                if let textObj = element["text"] as? [String: Any],
                   let content = (textObj["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines),
                   !content.isEmpty {
                    texts.append(content)
                } else if let nested = element["elements"] as? [[String: Any]] {
                    for sub in nested {
                        if let content = (sub["content"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !content.isEmpty {
                            texts.append(content)
                        } else if let text = (sub["text"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
                            texts.append(text)
                        }
                    }
                }
            }
            if !texts.isEmpty {
                return texts.joined(separator: " ")
            }
        }
        return AppLocalization.string("im.preview.card", locale: locale)
    }

    private static func resolveMentions(in text: String, mentions: [[String: Any]]) -> String {
        var resolved = text
        for mention in mentions {
            guard let key = mention["key"] as? String, !key.isEmpty,
                  let name = mention["name"] as? String, !name.isEmpty
            else { continue }
            resolved = resolved.replacingOccurrences(of: key, with: "@\(name)")
        }
        return resolved
    }
}
