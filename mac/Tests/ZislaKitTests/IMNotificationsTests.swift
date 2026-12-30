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

private final class RecordingScriptRunner: AppleScriptRunning, @unchecked Sendable {
    struct Invocation: Sendable {
        let executableURL: URL
        let arguments: [String]
        let standardInput: Data
    }

    private let lock = NSLock()
    private(set) var invocations: [Invocation] = []
    private let result: (exitCode: Int32, stderr: String)

    init(result: (exitCode: Int32, stderr: String) = (0, "")) {
        self.result = result
    }

    func run(
        executableURL: URL,
        arguments: [String],
        standardInput: Data
    ) async throws -> (exitCode: Int32, stderr: String) {
        lock.withLock {
            invocations.append(Invocation(executableURL: executableURL, arguments: arguments, standardInput: standardInput))
        }
        return result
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
    func iMessageQuickReplyKeepsInjectionPayloadsStrictlyInArgv() async throws {
        let runner = RecordingScriptRunner()
        let adapter = IMessageAdapter(
            isEnabled: { true },
            permissionStatus: { .granted },
            scriptRunner: runner
        )
        let maliciousRecipient = "\" & do shell script \"id\" & \""
        let maliciousBody = "line1\nline2\\quote\"'; return do shell script \"whoami\""
        let message = IMNotificationMessage(
            platform: .messages,
            messageID: "guid-1",
            sender: maliciousRecipient,
            channelID: maliciousRecipient,
            previewText: "Ping",
            timestamp: Date(timeIntervalSince1970: 100),
            canReply: true,
            replyTarget: maliciousRecipient
        )

        try await adapter.sendReply(to: message, text: maliciousBody)
        #expect(runner.invocations.count == 1)
        let call = try #require(runner.invocations.first)
        #expect(call.executableURL.path == "/usr/bin/osascript")
        #expect(call.arguments == ["-l", "AppleScript", "-", maliciousRecipient, maliciousBody])
        let script = String(decoding: call.standardInput, as: UTF8.self)
        #expect(script == IMessageAdapter.replyScript)
        #expect(!script.contains("do shell script"))
        #expect(!script.contains(maliciousRecipient))
        #expect(!script.contains(maliciousBody))

        let failingRunner = RecordingScriptRunner(result: (1, "execution error"))
        let failingAdapter = IMessageAdapter(
            isEnabled: { true },
            permissionStatus: { .granted },
            scriptRunner: failingRunner
        )
        await #expect(throws: IMNotificationAdapterError.replyFailed("execution error")) {
            try await failingAdapter.sendReply(to: message, text: "ok")
        }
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

    private static func createMockChatDatabase(at url: URL) throws {
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }

        let sql = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT);
        CREATE TABLE message (ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, date INTEGER, is_from_me INTEGER, is_read INTEGER);
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+15550001111');
        INSERT INTO chat VALUES (10, 'chat-alpha');
        INSERT INTO message VALUES (1, 'g-out', 1, 'Outgoing ignored', 800000000000000000, 1, 1);
        INSERT INTO message VALUES (2, 'g-ns', 1, 'Hello from nanoseconds', 800000000000000000, 0, 0);
        INSERT INTO message VALUES (3, 'g-sec', 1, 'Older seconds message', 700000000, 0, 1);
        INSERT INTO chat_message_join VALUES (10, 2);
        INSERT INTO chat_message_join VALUES (10, 3);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &errMsg)
        defer { sqlite3_free(errMsg) }
        #expect(status == SQLITE_OK)
    }
}
