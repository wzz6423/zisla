import Foundation
import ZislaCore

public struct FeishuIMAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .feishu

    private static let allowedExactHosts: Set<String> = ["open.feishu.cn", "open.larksuite.com"]
    private static let allowedHostSuffixes = [".feishu.cn", ".larksuite.com"]
    private static let tokenEndpoint = "https://open.feishu.cn/open-apis/auth/v3/tenant_access_token/internal"
    private static let messagesEndpoint = "https://open.feishu.cn/open-apis/im/v1/messages"

    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let chatIDs: @Sendable () -> [String]
    private let isEnabled: @Sendable () -> Bool
    private let now: @Sendable () -> Date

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
            let token = try await fetchTenantAccessToken(appID: appID, appSecret: appSecret)
            let pageSize = min(max(limit, 1), 25)
            var results: [IMNotificationMessage] = []
            for chatID in chats {
                guard var components = URLComponents(string: Self.messagesEndpoint) else {
                    throw IMNotificationAdapterError.invalidEndpoint
                }
                components.queryItems = [
                    URLQueryItem(name: "container_id_type", value: "chat"),
                    URLQueryItem(name: "container_id", value: chatID),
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
                results.append(contentsOf: try Self.parseMessages(data: response.data, chatID: chatID))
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
        let appID = try secretStore.secret(for: .feishuAppID)
        let appSecret = try secretStore.secret(for: .feishuAppSecret)

        if let appID, let appSecret, !appID.isEmpty, !appSecret.isEmpty, !message.messageID.isEmpty {
            guard message.messageID.wholeMatch(of: /[A-Za-z0-9_-]{1,128}/) != nil,
                  let url = IMHTTPSClient.validateHTTPSURL(
                      "\(Self.messagesEndpoint)/\(message.messageID)/reply",
                      allowedExactHosts: Self.allowedExactHosts,
                      allowedHostSuffixes: Self.allowedHostSuffixes
                  )
            else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            let token = try await fetchTenantAccessToken(appID: appID, appSecret: appSecret)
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
            guard let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
                  (root["code"] as? Int) == 0
            else {
                throw IMNotificationAdapterError.replyFailed("feishu reply rejected")
            }
            return
        }

        guard let rawWebhook = try secretStore.secret(for: .feishuWebhookURL), !rawWebhook.isEmpty else {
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

    private func fetchTenantAccessToken(appID: String, appSecret: String) async throws -> String {
        guard let url = IMHTTPSClient.validateHTTPSURL(
            Self.tokenEndpoint,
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
        try IMHTTPSClient.validateStatus(response, now: now())
        guard let root = try? JSONSerialization.jsonObject(with: response.data) as? [String: Any],
              (root["code"] as? Int) == 0,
              let token = root["tenant_access_token"] as? String,
              !token.isEmpty
        else {
            throw IMNotificationAdapterError.missingCredentials
        }
        return token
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
