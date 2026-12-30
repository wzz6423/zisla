import Foundation
import ZislaCore

public struct SlackIMAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .slack

    private static let allowedHosts: Set<String> = ["slack.com"]
    private static let historyEndpoint = "https://slack.com/api/conversations.history"
    private static let postMessageEndpoint = "https://slack.com/api/chat.postMessage"

    private let secretStore: any IMSecretStoring
    private let transport: any IMHTTPTransport
    private let channelIDs: @Sendable () -> [String]
    private let isEnabled: @Sendable () -> Bool
    private let now: @Sendable () -> Date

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
    }

    public func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard let token = try secretStore.secret(for: .slackBotToken), !token.isEmpty else {
            throw IMNotificationAdapterError.missingCredentials
        }
        let channels = FeatureSettings.normalizedIMIdentifiers(channelIDs())
        guard !channels.isEmpty else { return [] }

        let perChannelLimit = min(max(limit, 1), 25)
        var collected: [IMNotificationMessage] = []
        for channel in channels {
            guard var components = URLComponents(string: Self.historyEndpoint) else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            components.queryItems = [
                URLQueryItem(name: "channel", value: channel),
                URLQueryItem(name: "limit", value: String(perChannelLimit)),
            ]
            guard let rawURL = components.url?.absoluteString,
                  let url = IMHTTPSClient.validateHTTPSURL(rawURL, allowedExactHosts: Self.allowedHosts)
            else {
                throw IMNotificationAdapterError.invalidEndpoint
            }
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

            let response = try await transport.send(request, maxBytes: IMHTTPSClient.defaultMaxResponseBytes)
            try IMHTTPSClient.validateStatus(response, now: now())
            collected.append(contentsOf: try Self.parseHistory(data: response.data, channelID: channel))
        }
        return collected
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
        guard let url = IMHTTPSClient.validateHTTPSURL(Self.postMessageEndpoint, allowedExactHosts: Self.allowedHosts) else {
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

    static func parseHistory(data: Data, channelID: String) throws -> [IMNotificationMessage] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let ok = root["ok"] as? Bool
        else {
            throw IMNotificationAdapterError.malformedResponse
        }
        guard ok else {
            if let errorCode = (root["error"] as? String), !errorCode.isEmpty {
                if errorCode == "ratelimited" {
                    throw IMNotificationAdapterError.rateLimited(retryAfterSeconds: 30)
                }
                throw IMNotificationAdapterError.apiError(errorCode)
            }
            throw IMNotificationAdapterError.malformedResponse
        }
        guard let items = root["messages"] as? [[String: Any]] else {
            throw IMNotificationAdapterError.malformedResponse
        }
        return items.compactMap { item in
            if let botID = item["bot_id"], !(botID is NSNull) {
                return nil
            }
            if (item["subtype"] as? String) == "bot_message" {
                return nil
            }
            guard let ts = item["ts"] as? String, !ts.isEmpty,
                  let text = item["text"] as? String, !text.isEmpty
            else { return nil }
            let sender = (item["user"] as? String) ?? (item["username"] as? String) ?? channelID
            let threadID = item["thread_ts"] as? String
            let timestamp = TimeInterval(ts).map(Date.init(timeIntervalSince1970:)) ?? Date(timeIntervalSince1970: 0)
            return IMNotificationMessage(
                platform: .slack,
                messageID: "\(channelID):\(ts)",
                sender: sender,
                channelID: channelID,
                threadID: threadID,
                previewText: text,
                timestamp: timestamp,
                isRead: false,
                canReply: true,
                replyTarget: channelID
            )
        }
    }
}
