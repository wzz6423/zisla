import Foundation
import SQLite3
import Testing
import ZislaCore
@testable import ZislaKit

private final class MockSecretStore: IMSecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [IMSecretKey: String] = [:]

    func secret(for key: IMSecretKey) throws -> String? {
        lock.withLock { storage[key] }
    }

    func setSecret(_ secret: String, for key: IMSecretKey) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMSecretStoreError.invalidSecret
        }
        lock.withLock { storage[key] = trimmed }
    }

    func removeSecret(for key: IMSecretKey) throws {
        lock.withLock { storage.removeValue(forKey: key) }
    }
}

private final class MockHTTPTransport: IMHTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    private var responses: [IMHTTPResponse]
    private(set) var requests: [URLRequest] = []

    init(responses: [IMHTTPResponse]) {
        self.responses = responses
    }

    func send(_ request: URLRequest, maxBytes: Int) async throws -> IMHTTPResponse {
        lock.withLock {
            requests.append(request)
            let response = responses.isEmpty
                ? IMHTTPResponse(statusCode: 500, data: Data())
                : responses.removeFirst()
            return response
        }
    }
}

private final class RecordingIMessageComposer: IMessageComposing, @unchecked Sendable {
    struct Call: Sendable, Equatable {
        let recipient: String
        let body: String
    }

    private let lock = NSLock()
    private(set) var calls: [Call] = []
    private let shouldSucceed: Bool

    init(shouldSucceed: Bool = true) {
        self.shouldSucceed = shouldSucceed
    }

    @MainActor func composeMessage(to recipient: String, body: String) -> Bool {
        lock.withLock {
            calls.append(Call(recipient: recipient, body: body))
        }
        return shouldSucceed
    }
}

private final class StubIMAdapter: IMNotificationAdapter, @unchecked Sendable {
    let platform: IMPlatform
    private let lock = NSLock()
    private var handler: @Sendable (Int) async throws -> [IMNotificationMessage]
    private(set) var fetchCount = 0
    private(set) var sentReplies: [(IMNotificationMessage, String)] = []

    init(
        platform: IMPlatform,
        handler: @escaping @Sendable (Int) async throws -> [IMNotificationMessage]
    ) {
        self.platform = platform
        self.handler = handler
    }

    func setHandler(_ handler: @escaping @Sendable (Int) async throws -> [IMNotificationMessage]) {
        lock.withLock { self.handler = handler }
    }

    func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        let current = lock.withLock {
            fetchCount += 1
            return handler
        }
        return try await current(limit)
    }

    func sendReply(to message: IMNotificationMessage, text: String) async throws {
        lock.withLock { sentReplies.append((message, text)) }
    }
}

struct IMNotificationsTests {
    @Test
    func featureSettingsDefaultsAndLegacyDecodeKeepAllIMFlagsOffAndPrivacyOn() throws {
        let defaults = FeatureSettings()
        #expect(!defaults.imNotificationsEnabled)
        #expect(!defaults.imNotificationsMessagesEnabled)
        #expect(!defaults.imNotificationsSlackEnabled)
        #expect(!defaults.imNotificationsFeishuEnabled)
        #expect(defaults.imNotificationsPrivacyMode)
        #expect(!defaults.imNotificationsMuted)
        #expect(defaults.imNotificationsPollIntervalSeconds == 30)
        #expect(defaults.imNotificationsSlackChannelIDs.isEmpty)
        #expect(defaults.imNotificationsFeishuChatIDs.isEmpty)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!decoded.imNotificationsEnabled)
        #expect(!decoded.imNotificationsMessagesEnabled)
        #expect(!decoded.imNotificationsSlackEnabled)
        #expect(!decoded.imNotificationsFeishuEnabled)
        #expect(decoded.imNotificationsPrivacyMode)
        #expect(decoded.imNotificationsPollIntervalSeconds == 30)

        let clampedJSON = Data(#"{"imNotificationsPollIntervalSeconds": 2, "imNotificationsSlackChannelIDs": [" C123 ", "", "C123", "bad\u0007id"]}"#.utf8)
        let clamped = try JSONDecoder().decode(FeatureSettings.self, from: clampedJSON)
        #expect(clamped.imNotificationsPollIntervalSeconds == 10)
        #expect(clamped.imNotificationsSlackChannelIDs == ["C123"])
    }

    @Test
    func featureSettingsSerializationNeverContainsSecrets() throws {
        let secretStore = MockSecretStore()
        try secretStore.setSecret("xoxb-super-secret-token", for: .slackBotToken)
        try secretStore.setSecret("https://open.feishu.cn/open-apis/bot/v2/hook/secret-hook", for: .feishuWebhookURL)
        try secretStore.setSecret("cli_secret_app_id", for: .feishuAppID)
        try secretStore.setSecret("super-secret-app-secret", for: .feishuAppSecret)

        let settings = FeatureSettings(
            imNotificationsEnabled: true,
            imNotificationsSlackEnabled: true,
            imNotificationsFeishuEnabled: true,
            imNotificationsSlackChannelIDs: ["C01ABC"],
            imNotificationsFeishuChatIDs: ["oc_123"]
        )
        let json = try String(decoding: JSONEncoder().encode(settings), as: UTF8.self)
        #expect(!json.contains("xoxb-super-secret-token"))
        #expect(!json.contains("secret-hook"))
        #expect(!json.contains("cli_secret_app_id"))
        #expect(!json.contains("super-secret-app-secret"))
    }

    @Test
    func iMessageAdapterReadsTempSQLiteOnlyWhenEnabledAndAuthorizedAndRejectsSymlinks() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        try Self.createMockChatDatabase(at: dbURL)

        let disabled = IMessageAdapter(databaseURL: dbURL, isEnabled: { false }, permissionStatus: { .granted })
        await #expect(throws: IMNotificationAdapterError.disabled) {
            try await disabled.fetchMessages(limit: 10)
        }

        let denied = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .denied })
        await #expect(throws: IMNotificationAdapterError.permissionRequired(.fullDiskAccess)) {
            try await denied.fetchMessages(limit: 10)
        }

        let allowed = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .granted })
        let messages = try await allowed.fetchMessages(limit: 10)
        #expect(messages.count == 2)
        #expect(messages[0].platform == .messages)
        #expect(messages[0].sender == "+15550001111")
        #expect(messages[0].previewText == "Hello from nanoseconds")
        #expect(messages[0].canReply)
        #expect(messages[0].replyTarget == "chat-alpha")
        #expect(!messages[0].isRead)
        #expect(messages[1].previewText == "Older seconds message")
        #expect(messages[1].isRead)

        let symlinkURL = tempDir.appendingPathComponent("symlink-chat.db")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: dbURL)
        let symlinkAdapter = IMessageAdapter(databaseURL: symlinkURL, isEnabled: { true }, permissionStatus: { .granted })
        await #expect(throws: IMNotificationAdapterError.databaseUnavailable) {
            try await symlinkAdapter.fetchMessages(limit: 10)
        }
    }

    @Test
    func iMessageQuickReplyUsesNativeComposeSeamWithoutAppleScript() async throws {
        let composer = RecordingIMessageComposer()
        let adapter = IMessageAdapter(
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: composer
        )
        let recipient = "+15550002222"
        let body = "line1\nline2\\quote\"'; ok"
        let message = IMNotificationMessage(
            platform: .messages,
            messageID: "guid-1",
            sender: recipient,
            channelID: recipient,
            previewText: "Ping",
            timestamp: Date(timeIntervalSince1970: 100),
            canReply: true,
            replyTarget: recipient
        )

        try await adapter.sendReply(to: message, text: "  \(body)  ")
        #expect(composer.calls == [RecordingIMessageComposer.Call(recipient: recipient, body: body)])

        let phoneURL = try #require(NativeIMessageComposer.fallbackComposeURL(recipient: "+15550002222", body: "Hi there"))
        #expect(phoneURL.scheme == "imessage")
        #expect(URLComponents(url: phoneURL, resolvingAgainstBaseURL: false)?.path == "+15550002222")
        #expect(URLComponents(url: phoneURL, resolvingAgainstBaseURL: false)?.queryItems?.first?.value == "Hi there")
        let emailURL = try #require(NativeIMessageComposer.fallbackComposeURL(recipient: "alice@example.com", body: "Hello"))
        #expect(emailURL.scheme == "imessage")
        #expect(URLComponents(url: emailURL, resolvingAgainstBaseURL: false)?.path == "alice@example.com")
        #expect(NativeIMessageComposer.fallbackComposeURL(recipient: "bad\0handle", body: "Hello") == nil)

        let failingAdapter = IMessageAdapter(
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: RecordingIMessageComposer(shouldSucceed: false)
        )
        await #expect(throws: IMNotificationAdapterError.replyFailed("Unable to open Messages compose sheet")) {
            try await failingAdapter.sendReply(to: message, text: "ok")
        }
    }

    @Test
    func iMessageAdapterDecodesAttributedBodyTypedStreamAndSQLiteNullText() async throws {
        let shortBlob = Self.makeTypedStreamFixture(text: "Hello typedstream")
        #expect(IMessageAdapter.decodeAttributedBody(shortBlob) == "Hello typedstream")

        let utf8Blob = Self.makeTypedStreamFixture(text: "你好 world 🚀", mutable: true)
        #expect(IMessageAdapter.decodeAttributedBody(utf8Blob) == "你好 world 🚀")

        let mediumText = String(repeating: "m", count: 200)
        #expect(IMessageAdapter.decodeAttributedBody(Self.makeTypedStreamFixture(text: mediumText)) == mediumText)

        let largeText = String(repeating: "L", count: 70_000)
        #expect(IMessageAdapter.decodeAttributedBody(Self.makeTypedStreamFixture(text: largeText)) == largeText)

        // Negative cases fail closed instead of returning garbage or crashing.
        #expect(IMessageAdapter.decodeAttributedBody(Data("not a stream".utf8)) == nil)
        #expect(IMessageAdapter.decodeAttributedBody(Data([0x04, 0x0B]) + Data("streamtyped".utf8)) == nil)
        let truncated = Data(shortBlob.dropLast(5))
        #expect(IMessageAdapter.decodeAttributedBody(truncated) == nil)
        var invalidUTF8 = Self.makeTypedStreamFixture(text: "ab")
        if let plusIdx = invalidUTF8.lastIndex(of: 0x2B) {
            invalidUTF8[plusIdx + 2] = 0xFF
            invalidUTF8[plusIdx + 3] = 0xFE
        }
        #expect(IMessageAdapter.decodeAttributedBody(invalidUTF8) == nil)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-attr-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        try Self.createMockChatDatabase(at: dbURL, attributedBodyRows: [
            (guid: "g-attr-ok", blob: utf8Blob, date: 810_000_000_000_000_000),
            (guid: "g-attr-bad", blob: Data([0x01, 0x02, 0x03]), date: 820_000_000_000_000_000),
        ])
        let adapter = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .granted })
        let messages = try await adapter.fetchMessages(limit: 10)
        #expect(messages.count == 3)
        #expect(messages[0].messageID == "g-attr-ok")
        #expect(messages[0].previewText == "你好 world 🚀")
        #expect(messages[1].messageID == "g-ns")
        #expect(messages[2].messageID == "g-sec")
    }

    @Test
    func iMessageAdapterRetriesWithImmutableURIOnCantOpen() throws {
        let uri = try #require(IMessageAdapter.immutableReadOnlyURI(for: "/tmp/a b?c#d%e/个人/chat.db"))
        #expect(uri == "file:///tmp/a%20b%3Fc%23d%25e/%E4%B8%AA%E4%BA%BA/chat.db?mode=ro&immutable=1")
        #expect(IMessageAdapter.immutableReadOnlyURI(for: "relative/chat.db") == nil)

        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-uri-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }
        let dbURL = tempDir.appendingPathComponent("chat.db")
        try Self.createMockChatDatabase(at: dbURL)

        var attempts: [(String, Int32)] = []
        let db = IMessageAdapter.openReadOnlyDatabase(at: dbURL.path) { target, handle, flags in
            attempts.append((target, flags))
            if attempts.count == 1 {
                return SQLITE_CANTOPEN
            }
            return sqlite3_open_v2(target, handle, flags, nil)
        }
        defer { sqlite3_close(db) }
        #expect(db != nil)
        #expect(attempts.count == 2)
        #expect((attempts[0].1 & SQLITE_OPEN_URI) == 0)
        #expect((attempts[0].1 & SQLITE_OPEN_NOFOLLOW) != 0)
        #expect((attempts[1].1 & SQLITE_OPEN_URI) != 0)
        #expect((attempts[1].1 & SQLITE_OPEN_READONLY) != 0)
        #expect((attempts[1].1 & SQLITE_OPEN_NOMUTEX) != 0)
        #expect((attempts[1].1 & SQLITE_OPEN_NOFOLLOW) == 0)
        #expect(attempts[1].0.hasSuffix("?mode=ro&immutable=1"))

        var nonRetryAttempts = 0
        let failed = IMessageAdapter.openReadOnlyDatabase(at: dbURL.path) { _, _, _ in
            nonRetryAttempts += 1
            return SQLITE_CORRUPT
        }
        #expect(failed == nil)
        #expect(nonRetryAttempts == 1)

        // Ensure a symlink swapped in before the URI fallback is still rejected.
        let symlinkURL = tempDir.appendingPathComponent("swapped.db")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: dbURL)
        var symlinkAttempts = 0
        let symlinkDB = IMessageAdapter.openReadOnlyDatabase(at: symlinkURL.path) { _, _, _ in
            symlinkAttempts += 1
            return SQLITE_CANTOPEN
        }
        #expect(symlinkDB == nil)
        #expect(symlinkAttempts == 1)
    }

    @Test
    func slackAdapterParsesHistoryRespectsRetryAfterAndBlocksRedirects() async throws {
        let secrets = MockSecretStore()
        try secrets.setSecret("xoxb-fake-token", for: .slackBotToken)
        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)

        let historyJSON = """
        {"ok":true,"messages":[{"ts":"1700000010.000100","user":"U1","text":"Build green","thread_ts":"1700000005.0"}]}
        """
        let transport = MockHTTPTransport(responses: [
            IMHTTPResponse(statusCode: 200, data: Data(historyJSON.utf8)),
            IMHTTPResponse(statusCode: 429, headers: ["Retry-After": "45"], data: Data()),
            IMHTTPResponse(statusCode: 302, headers: ["Location": "https://evil.example/steal"], data: Data()),
        ])
        let adapter = SlackIMAdapter(
            secretStore: secrets,
            transport: transport,
            channelIDs: { ["C01GENERAL"] },
            isEnabled: { true },
            now: { fixedNow }
        )

        let messages = try await adapter.fetchMessages(limit: 10)
        #expect(messages.count == 1)
        #expect(messages[0].platform == .slack)
        #expect(messages[0].messageID == "C01GENERAL:1700000010.000100")
        #expect(messages[0].sender == "U1")
        #expect(messages[0].previewText == "Build green")
        #expect(messages[0].threadID == "1700000005.0")
        let authHeader = transport.requests.first?.value(forHTTPHeaderField: "Authorization")
        #expect(authHeader == "Bearer xoxb-fake-token")
        #expect(transport.requests.first?.url?.scheme == "https")
        #expect(transport.requests.first?.url?.absoluteString.contains("xoxb-fake-token") == false)

        await #expect(throws: IMNotificationAdapterError.rateLimited(retryAfterSeconds: 45)) {
            try await adapter.fetchMessages(limit: 10)
        }
        await #expect(throws: IMNotificationAdapterError.redirectBlocked) {
            try await adapter.fetchMessages(limit: 10)
        }
    }

    @Test
    func slackAdapterFiltersBotMessagesAndSurfacesAPIErrors() throws {
        let payload = """
        {"ok":true,"messages":[
            {"ts":"1700000010.000100","user":"U1","text":"Human message","bot_id":null},
            {"ts":"1700000011.000100","user":"U2","text":"Echoed bot reply","bot_id":"B123"},
            {"ts":"1700000012.000100","username":"zisla","text":"Subtype echo","subtype":"bot_message"}
        ]}
        """
        let messages = try SlackIMAdapter.parseHistory(data: Data(payload.utf8), channelID: "C01")
        #expect(messages.count == 1)
        #expect(messages[0].previewText == "Human message")

        for errorCode in ["invalid_auth", "not_in_channel", "missing_scope"] {
            let errorJSON = #"{"ok":false,"error":"\#(errorCode)"}"#
            #expect(throws: IMNotificationAdapterError.apiError(errorCode)) {
                try SlackIMAdapter.parseHistory(data: Data(errorJSON.utf8), channelID: "C01")
            }
        }
        #expect(throws: IMNotificationAdapterError.malformedResponse) {
            try SlackIMAdapter.parseHistory(data: Data(#"{"ok":false}"#.utf8), channelID: "C01")
        }
    }

    @Test
    func redirectBlockingDelegateAlwaysPassesNilRequest() async throws {
        let delegate = IMRedirectBlockingDelegate()
        let url = try #require(URL(string: "https://slack.com/api/conversations.history"))
        let redirectTarget = try #require(URL(string: "https://attacker.example/collect"))
        let response = try #require(HTTPURLResponse(url: url, statusCode: 302, httpVersion: nil, headerFields: nil))
        let task = URLSession.shared.dataTask(with: url)

        let forwardedRequest: URLRequest? = await withCheckedContinuation { continuation in
            delegate.urlSession(
                .shared,
                task: task,
                willPerformHTTPRedirection: response,
                newRequest: URLRequest(url: redirectTarget)
            ) { request in
                continuation.resume(returning: request)
            }
        }
        task.cancel()
        #expect(forwardedRequest == nil)
    }

    @Test
    func feishuAdapterValidatesWebhookAndRejectsTraversalMessageIDs() async throws {
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.feishu.cn/open-apis/bot/v2/hook/abc123") != nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.larksuite.com/open-apis/bot/v2/hook/abc123") != nil)
        #expect(FeishuIMAdapter.validateWebhookURL("http://open.feishu.cn/open-apis/bot/v2/hook/abc123") == nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://user:pass@open.feishu.cn/open-apis/bot/v2/hook/abc123") == nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.feishu.cn:8443/open-apis/bot/v2/hook/abc123") == nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://evil.example/open-apis/bot/v2/hook/abc123") == nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.feishu.cn/open-apis/bot/v2/hook/") == nil)

        let secrets = MockSecretStore()
        try secrets.setSecret("https://open.feishu.cn/open-apis/bot/v2/hook/abc123", for: .feishuWebhookURL)
        let webhookOnly = FeishuIMAdapter(secretStore: secrets, transport: MockHTTPTransport(responses: []), isEnabled: { true })
        #expect(try await webhookOnly.fetchMessages(limit: 10).isEmpty)

        try secrets.setSecret("cli_app_id", for: .feishuAppID)
        try secrets.setSecret("cli_app_secret", for: .feishuAppSecret)
        let traversalAdapter = FeishuIMAdapter(secretStore: secrets, transport: MockHTTPTransport(responses: []), isEnabled: { true })
        let traversalMessage = IMNotificationMessage(
            platform: .feishu,
            messageID: "../other-endpoint",
            sender: "Alice",
            channelID: "oc_1",
            previewText: "Test",
            timestamp: Date(timeIntervalSince1970: 10),
            canReply: true,
            replyTarget: "oc_1"
        )
        await #expect(throws: IMNotificationAdapterError.invalidEndpoint) {
            try await traversalAdapter.sendReply(to: traversalMessage, text: "hi")
        }

        // Reject spoofed domain suffix and URL fragment.
        #expect(FeishuIMAdapter.validateWebhookURL("https://evilfeishu.cn/open-apis/bot/v2/hook/abc123") == nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.feishu.cn/open-apis/bot/v2/hook/abc123#frag") == nil)

        let feishuPayload = """
        {"code":0,"data":{"items":[{"message_id":"om_1","root_id":"om_0","sender":{"id":"ou_alice"},"create_time":"1700000000000","body":{"content":"{\\"text\\":\\"Ship it\\"}"}}]}}
        """
        let parsed = try FeishuIMAdapter.parseMessages(data: Data(feishuPayload.utf8), chatID: "oc_chat1")
        #expect(parsed.count == 1)
        #expect(parsed[0].platform == .feishu)
        #expect(parsed[0].messageID == "om_1")
        #expect(parsed[0].threadID == "om_0")
        #expect(parsed[0].sender == "ou_alice")
        #expect(parsed[0].previewText == "Ship it")
        #expect(parsed[0].canReply)
    }

    @Test
    func feishuAdapterUsesByCreateTimeDescLarkHostAndTokenCache() async throws {
        final class Clock: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1_700_000_000)
        }
        let clock = Clock()
        let secrets = MockSecretStore()
        try secrets.setSecret("https://open.larksuite.com/open-apis/bot/v2/hook/larkhook", for: .feishuWebhookURL)
        try secrets.setSecret("cli_lark_1", for: .feishuAppID)
        try secrets.setSecret("sec_lark_1", for: .feishuAppSecret)

        #expect(FeishuIMAdapter.apiOrigin(forWebhookURL: "https://open.larksuite.com/open-apis/bot/v2/hook/x") == "https://open.larksuite.com")
        #expect(FeishuIMAdapter.apiOrigin(forWebhookURL: "https://open.feishu.cn/open-apis/bot/v2/hook/x") == "https://open.feishu.cn")
        #expect(FeishuIMAdapter.apiOrigin(forWebhookURL: nil) == "https://open.feishu.cn")

        let tokenJSON = { (value: String, expire: Int) in
            Data(#"{"code":0,"tenant_access_token":"\#(value)","expire":\#(expire)}"#.utf8)
        }
        let okMessages = Data("""
        {"code":0,"data":{"items":[{"message_id":"om_1","sender":{"id":"ou_1"},"create_time":"1700000000000","body":{"content":"{\\"text\\":\\"Latest\\"}"}}]}}
        """.utf8)
        let expiredResponse = Data(#"{"code":99991663,"msg":"token expired"}"#.utf8)
        let webhookOK = Data(#"{"code":0}"#.utf8)

        let transport = MockHTTPTransport(responses: [
            IMHTTPResponse(statusCode: 200, data: tokenJSON("tok-1", 120)),
            IMHTTPResponse(statusCode: 200, data: okMessages),
            // Second fetch within TTL (60s = 120 - 60) reuses tok-1 without calling token endpoint.
            IMHTTPResponse(statusCode: 200, data: okMessages),
            // Third fetch after expiry fetches tok-2.
            IMHTTPResponse(statusCode: 200, data: tokenJSON("tok-2", 120)),
            IMHTTPResponse(statusCode: 200, data: okMessages),
            // Fourth fetch with changed credentials fetches tok-3.
            IMHTTPResponse(statusCode: 200, data: tokenJSON("tok-3", 120)),
            IMHTTPResponse(statusCode: 200, data: okMessages),
            // Fifth fetch hits token-expired error, invalidates cache, refreshes tok-4, and retries once.
            IMHTTPResponse(statusCode: 200, data: expiredResponse),
            IMHTTPResponse(statusCode: 200, data: tokenJSON("tok-4", 120)),
            IMHTTPResponse(statusCode: 200, data: okMessages),
            // Empty messageID forces Webhook path even with App ID/Secret present.
            IMHTTPResponse(statusCode: 200, data: webhookOK),
        ])
        let adapter = FeishuIMAdapter(
            secretStore: secrets,
            transport: transport,
            chatIDs: { ["oc_chat"] },
            isEnabled: { true },
            now: { clock.now }
        )

        #expect(try await adapter.fetchMessages(limit: 10).count == 1)
        clock.now = clock.now.addingTimeInterval(30)
        #expect(try await adapter.fetchMessages(limit: 10).count == 1)
        clock.now = clock.now.addingTimeInterval(31)
        #expect(try await adapter.fetchMessages(limit: 10).count == 1)
        try secrets.setSecret("cli_lark_2", for: .feishuAppID)
        #expect(try await adapter.fetchMessages(limit: 10).count == 1)
        #expect(try await adapter.fetchMessages(limit: 10).count == 1)

        let webhookTarget = IMNotificationMessage(
            platform: .feishu,
            messageID: "",
            sender: "Webhook",
            channelID: "webhook",
            previewText: "",
            timestamp: clock.now,
            canReply: true,
            replyTarget: "webhook"
        )
        try await adapter.sendReply(to: webhookTarget, text: "Ping webhook")

        let requests = transport.requests
        #expect(requests.count == 11)
        #expect(requests[0].url?.absoluteString == "https://open.larksuite.com/open-apis/auth/v3/tenant_access_token/internal")
        let queryItems = URLComponents(url: try #require(requests[1].url), resolvingAgainstBaseURL: false)?.queryItems ?? []
        #expect(queryItems.contains(URLQueryItem(name: "sort_type", value: "ByCreateTimeDesc")))
        #expect(requests[1].url?.host == "open.larksuite.com")
        #expect(requests[1].value(forHTTPHeaderField: "Authorization") == "Bearer tok-1")
        #expect(requests[2].value(forHTTPHeaderField: "Authorization") == "Bearer tok-1")
        #expect(requests[4].value(forHTTPHeaderField: "Authorization") == "Bearer tok-2")
        #expect(requests[6].value(forHTTPHeaderField: "Authorization") == "Bearer tok-3")
        #expect(requests[9].value(forHTTPHeaderField: "Authorization") == "Bearer tok-4")
        #expect(requests[10].url?.absoluteString == "https://open.larksuite.com/open-apis/bot/v2/hook/larkhook")
    }

    @Test
    func slackAdapterSendsThreadedReplyAndServiceValidatesReplyGuards() async throws {
        let secrets = MockSecretStore()
        try secrets.setSecret("xoxb-reply-token", for: .slackBotToken)
        let transport = MockHTTPTransport(responses: [
            IMHTTPResponse(statusCode: 200, data: Data(#"{"ok":true}"#.utf8)),
        ])
        let adapter = SlackIMAdapter(
            secretStore: secrets,
            transport: transport,
            channelIDs: { ["C01"] },
            isEnabled: { true }
        )
        let replyTarget = IMNotificationMessage(
            platform: .slack,
            messageID: "C01:100.0",
            sender: "U1",
            channelID: "C01",
            threadID: "99.0",
            previewText: "Ping",
            timestamp: Date(timeIntervalSince1970: 100),
            canReply: true,
            replyTarget: "C01"
        )
        try await adapter.sendReply(to: replyTarget, text: "Pong")
        let req = try #require(transport.requests.first)
        #expect(req.httpMethod == "POST")
        #expect(req.url?.absoluteString == "https://slack.com/api/chat.postMessage")
        #expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer xoxb-reply-token")
        let rawBody = try #require(req.httpBody)
        let body = try #require(try JSONSerialization.jsonObject(with: rawBody) as? [String: String])
        #expect(body["channel"] == "C01")
        #expect(body["thread_ts"] == "99.0")
        #expect(body["text"] == "Pong")

        let stub = StubIMAdapter(platform: .slack) { _ in [replyTarget] }
        let service = await MainActor.run { IMNotificationService(adapters: [.slack: stub], privacyMode: true) }
        await #expect(throws: IMNotificationAdapterError.disabled) {
            try await service.sendReply(to: replyTarget, text: "hi")
        }
        await MainActor.run { service.setEnabledPlatforms([.slack]) }
        await service.refreshNow()
        await #expect(throws: IMNotificationAdapterError.replyFailed("回复内容不能为空")) {
            try await service.sendReply(to: replyTarget, text: "   ")
        }
        await #expect(throws: IMNotificationAdapterError.replyFailed("回复内容不能为空")) {
            try await service.sendReply(to: replyTarget, text: "bad\0text")
        }
        let readOnlyMessage = IMNotificationMessage(
            platform: .slack,
            messageID: "ro-1",
            sender: "U2",
            channelID: "C01",
            previewText: "No reply",
            timestamp: Date(timeIntervalSince1970: 101),
            canReply: false
        )
        await #expect(throws: IMNotificationAdapterError.replyUnsupported) {
            try await service.sendReply(to: readOnlyMessage, text: "hi")
        }
        try await service.sendReply(to: replyTarget, text: "  Ack  ")
        #expect(await MainActor.run { service.messages.first?.isRead == true })
        #expect(stub.sentReplies.first?.1 == "Ack")
    }

    @Test
    func retryAfterParsesDeltaSecondsAndHTTPDate() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(IMHTTPSClient.parseRetryAfter(headers: ["retry-after": "12"], now: now) == 12)
        #expect(IMHTTPSClient.parseRetryAfter(headers: ["Retry-After": "99999"], now: now) == 3_600)
        #expect(IMHTTPSClient.parseRetryAfter(headers: [:], now: now, defaultSeconds: 25) == 25)

        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        let headerDate = formatter.string(from: now.addingTimeInterval(60))
        let parsed = IMHTTPSClient.parseRetryAfter(headers: ["Retry-After": headerDate], now: now)
        #expect(abs(parsed - 60) < 1)
    }

    @Test @MainActor
    func serviceDeduplicatesEvictsMarksReadRedactsPrivacyRespectsBackoffAndClearsOnDisable() async throws {
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }

        final class Clock: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1_700_000_000)
        }
        let clock = Clock()

        let batch = (1...105).map { index in
            IMNotificationMessage(
                platform: .slack,
                messageID: "m\(index)",
                sender: "Alice",
                channelID: "C1",
                previewText: "Secret body \(index)",
                timestamp: Date(timeIntervalSince1970: Double(index))
            )
        }
        let slackStub = StubIMAdapter(platform: .slack) { _ in batch }
        let service = IMNotificationService(
            adapters: [.slack: slackStub],
            noticeQueue: queue,
            privacyMode: true,
            isMuted: false,
            pollIntervalSeconds: 30,
            now: { clock.now }
        )
        service.setEnabledPlatforms([.slack])

        // First poll establishes baseline: bounded to newest 100 items without flooding notices.
        await service.refreshNow()
        #expect(service.messages.count == IMNotificationService.maxBufferCount)
        #expect(service.messages.first?.messageID == "m105")
        #expect(service.messages.last?.messageID == "m6")
        #expect(queue.right.isEmpty)

        // Mark one message read and confirm re-polling preserves local read state without duplicates.
        service.markAsRead(id: "slack:m105")
        #expect(service.unreadCount == 99)
        await service.refreshNow()
        #expect(service.messages.count == 100)
        #expect(service.messages.first?.isRead == true)

        // Second wave introduces a new unread message; Privacy Mode hides its body in collapsed notice.
        let newUnread = IMNotificationMessage(
            platform: .slack,
            messageID: "m106",
            sender: "Bob",
            channelID: "C1",
            previewText: "Top secret launch code",
            timestamp: Date(timeIntervalSince1970: 200)
        )
        slackStub.setHandler { _ in [newUnread] + batch }
        await service.refreshNow()
        let notice = try #require(queue.right.first { $0.id == "im-notification-slack:m106" })
        #expect(notice.title == "Slack · Bob")
        #expect(notice.detail == nil)
        let presentation = try #require(SideNoticeLayoutEngine.transientCompactPresentation(for: [notice]))
        #expect(!presentation.text.contains("Top secret launch code"))

        // With Privacy Mode off, preview text is included.
        let publicNotice = IMNotificationService.makeCollapsedNotice(for: newUnread, privacyMode: false, createdAt: clock.now)
        #expect(publicNotice.detail == "Top secret launch code")

        // Muting suppresses newly arrived collapsed notices.
        service.isMuted = true
        let mutedUnread = IMNotificationMessage(
            platform: .slack,
            messageID: "m107",
            sender: "Carol",
            channelID: "C1",
            previewText: "Muted message",
            timestamp: Date(timeIntervalSince1970: 201)
        )
        slackStub.setHandler { _ in [mutedUnread, newUnread] }
        await service.refreshNow()
        #expect(queue.right.contains { $0.id == "im-notification-slack:m107" } == false)

        // Rate-limited platform backs off until Retry-After expires.
        slackStub.setHandler { _ in throw IMNotificationAdapterError.rateLimited(retryAfterSeconds: 60) }
        await service.refreshNow()
        let countAfterRateLimit = slackStub.fetchCount
        clock.now = clock.now.addingTimeInterval(30)
        await service.refreshNow()
        #expect(slackStub.fetchCount == countAfterRateLimit)
        clock.now = clock.now.addingTimeInterval(31)
        slackStub.setHandler { _ in [] }
        await service.refreshNow()
        #expect(slackStub.fetchCount == countAfterRateLimit + 1)

        // markAllAsRead and disable clear state and notices cleanly.
        service.markAllAsRead()
        #expect(service.unreadCount == 0)
        #expect(queue.right.isEmpty)
        service.disable()
        #expect(service.messages.isEmpty)
        #expect(service.platformErrors.isEmpty)
        #expect(service.lastUpdatedAt == nil)
    }

    @Test @MainActor
    func serviceRestartsPollingWhenIntervalChanges() async throws {
        final class SleepRecorder: @unchecked Sendable {
            private let lock = NSLock()
            private var durations: [Duration] = []
            private var waiters: [UUID: CheckedContinuation<Void, any Error>] = [:]
            private var cancelledIDs: Set<UUID> = []

            func record(id: UUID, _ duration: Duration, continuation: CheckedContinuation<Void, any Error>) {
                let shouldCancel = lock.withLock {
                    durations.append(duration)
                    if cancelledIDs.remove(id) != nil { return true }
                    waiters[id] = continuation
                    return false
                }
                if shouldCancel {
                    continuation.resume(throwing: CancellationError())
                }
            }

            var recordedDurations: [Duration] {
                lock.withLock { durations }
            }

            func cancel(id: UUID) {
                let waiter: CheckedContinuation<Void, any Error>? = lock.withLock {
                    if let existing = waiters.removeValue(forKey: id) { return existing }
                    cancelledIDs.insert(id)
                    return nil
                }
                waiter?.resume(throwing: CancellationError())
            }
        }
        let recorder = SleepRecorder()
        let stub = StubIMAdapter(platform: .slack) { _ in [] }
        let service = IMNotificationService(
            adapters: [.slack: stub],
            pollIntervalSeconds: 30,
            sleeper: { duration in
                let sleepID = UUID()
                try await withTaskCancellationHandler {
                    try await withCheckedThrowingContinuation { continuation in
                        recorder.record(id: sleepID, duration, continuation: continuation)
                    }
                } onCancel: {
                    recorder.cancel(id: sleepID)
                }
            }
        )
        service.setEnabledPlatforms([.slack])
        service.startPolling()

        for _ in 0..<200 where recorder.recordedDurations.isEmpty {
            await Task.yield()
        }
        #expect(recorder.recordedDurations == [.seconds(30)])

        service.pollIntervalSeconds = 15
        for _ in 0..<200 where recorder.recordedDurations.count < 2 {
            await Task.yield()
        }
        #expect(recorder.recordedDurations == [.seconds(30), .seconds(15)])
        service.disable()
    }

    private static func makeTypedStreamFixture(text: String, mutable: Bool = false) -> Data {
        var bytes: [UInt8] = [0x04, 0x0B] + Array("streamtyped".utf8)
        bytes.append(contentsOf: [0x81, 0xE8, 0x03, 0x84, 0x01, 0x40, 0x84, 0x84, 0x84])
        if mutable {
            bytes.append(0x0F)
            bytes.append(contentsOf: Array("NSMutableString".utf8))
            bytes.append(contentsOf: [0x01, 0x84, 0x84])
        }
        bytes.append(0x08)
        bytes.append(contentsOf: Array("NSString".utf8))
        bytes.append(contentsOf: [0x01, mutable ? 0x95 : 0x94, 0x84, 0x01, 0x2B])
        let utf8 = Array(text.utf8)
        if utf8.count < 0x80 {
            bytes.append(UInt8(utf8.count))
        } else if utf8.count <= 0xFFFF {
            bytes.append(0x81)
            bytes.append(UInt8(utf8.count & 0xFF))
            bytes.append(UInt8((utf8.count >> 8) & 0xFF))
        } else {
            bytes.append(0x82)
            bytes.append(UInt8(utf8.count & 0xFF))
            bytes.append(UInt8((utf8.count >> 8) & 0xFF))
            bytes.append(UInt8((utf8.count >> 16) & 0xFF))
            bytes.append(UInt8((utf8.count >> 24) & 0xFF))
        }
        bytes.append(contentsOf: utf8)
        bytes.append(0x86)
        return Data(bytes)
    }

    private static func createMockChatDatabase(
        at url: URL,
        attributedBodyRows: [(guid: String, blob: Data, date: Int64)] = []
    ) throws {
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }

        let sql = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT);
        CREATE TABLE message (ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, attributedBody BLOB, date INTEGER, is_from_me INTEGER, is_read INTEGER);
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+15550001111');
        INSERT INTO chat VALUES (10, 'chat-alpha');
        INSERT INTO message VALUES (1, 'g-out', 1, 'Outgoing ignored', NULL, 800000000000000000, 1, 1);
        INSERT INTO message VALUES (2, 'g-ns', 1, 'Hello from nanoseconds', NULL, 800000000000000000, 0, 0);
        INSERT INTO message VALUES (3, 'g-sec', 1, 'Older seconds message', NULL, 700000000, 0, 1);
        INSERT INTO chat_message_join VALUES (10, 2);
        INSERT INTO chat_message_join VALUES (10, 3);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &errMsg)
        defer { sqlite3_free(errMsg) }
        #expect(status == SQLITE_OK)

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, row) in attributedBodyRows.enumerated() {
            let rowID = Int32(4 + offset)
            var stmt: OpaquePointer?
            #expect(sqlite3_prepare_v2(db, "INSERT INTO message VALUES (?, ?, 1, NULL, ?, ?, 0, 0)", -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, rowID)
            sqlite3_bind_text(stmt, 2, row.guid, -1, transient)
            row.blob.withUnsafeBytes { raw in
                sqlite3_bind_blob(stmt, 3, raw.baseAddress, Int32(raw.count), transient)
            }
            sqlite3_bind_int64(stmt, 4, row.date)
            #expect(sqlite3_step(stmt) == SQLITE_DONE)
            var joinStmt: OpaquePointer?
            #expect(sqlite3_prepare_v2(db, "INSERT INTO chat_message_join VALUES (10, ?)", -1, &joinStmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(joinStmt) }
            sqlite3_bind_int(joinStmt, 1, rowID)
            #expect(sqlite3_step(joinStmt) == SQLITE_DONE)
        }
    }
}
