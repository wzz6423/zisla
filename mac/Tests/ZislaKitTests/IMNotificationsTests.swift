import Darwin
import Foundation
import SQLite3
import Testing
import ZislaCore
@testable import ZislaKit

private final class MockSecretStore: IMSecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [IMSecretKey: String] = [:]
    var forcedError: IMSecretStoreError?

    func secret(for key: IMSecretKey) throws -> String? {
        try lock.withLock {
            if let forcedError { throw forcedError }
            return storage[key]
        }
    }

    func setSecret(_ secret: String, for key: IMSecretKey) throws {
        let trimmed = secret.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMSecretStoreError.invalidSecret
        }
        lock.withLock { storage[key] = trimmed }
    }

    func removeSecret(for key: IMSecretKey) throws {
        _ = lock.withLock { storage.removeValue(forKey: key) }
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
            return responses.isEmpty
                ? IMHTTPResponse(statusCode: 500, data: Data())
                : responses.removeFirst()
        }
    }
}

private final class RecordingIMessageComposer: IMessageComposing, @unchecked Sendable {
    struct Call: Sendable, Equatable {
        let recipient: String
        let body: String
    }

    struct DirectCall: Sendable, Equatable {
        let chatGUID: String
        let body: String
    }

    private let lock = NSLock()
    private(set) var calls: [Call] = []
    private(set) var directCalls: [DirectCall] = []
    private let shouldSucceed: Bool
    private let directResult: IMessageSendResult

    init(shouldSucceed: Bool = true, directResult: IMessageSendResult = .failed) {
        self.shouldSucceed = shouldSucceed
        self.directResult = directResult
    }

    @MainActor func composeMessage(to recipient: String, body: String) async -> Bool {
        lock.withLock {
            calls.append(Call(recipient: recipient, body: body))
        }
        return shouldSucceed
    }

    @MainActor func sendMessage(toChatGUID chatGUID: String, body: String) async -> IMessageSendResult {
        lock.withLock {
            directCalls.append(DirectCall(chatGUID: chatGUID, body: body))
        }
        return directResult
    }
}

private final class StubIMContactResolver: IMContactResolving, @unchecked Sendable {
    private let index: IMContactIndex
    private let status: IMContactAccessStatus

    init(entries: [IMContactEntry] = [], status: IMContactAccessStatus = .authorized) {
        index = IMContactIndex(entries: entries)
        self.status = status
    }

    func authorizationStatus() -> IMContactAccessStatus { status }
    func requestAccessIfNeeded() async -> Bool { status == .authorized }
    func resolve(handle: String) -> IMResolvedContact? {
        status == .authorized ? index.resolve(handle: handle) : nil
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

/// Minimal IPv4 loopback HTTP/1.1 server for exercising real IMURLSessionTransport without network access.
private final class LoopbackHTTPServer: @unchecked Sendable {
    struct Request {
        let method: String
        let target: String
        let headers: [String: String]
        let body: Data
    }

    struct Response {
        let statusCode: Int
        let headers: [String: String]
        let body: Data

        static func json(_ status: Int, _ json: String, headers: [String: String] = [:]) -> Response {
            var merged = headers
            merged["Content-Type"] = "application/json; charset=utf-8"
            return Response(statusCode: status, headers: merged, body: Data(json.utf8))
        }
    }

    let port: UInt16
    var origin: String { "http://127.0.0.1:\(port)" }

    private let listenFD: Int32
    private let handler: @Sendable (Request) -> Response
    private let lock = NSLock()
    private var stopped = false
    private var recordedRequests: [Request] = []
    private let thread: Thread

    var requests: [Request] {
        lock.withLock { recordedRequests }
    }

    init(handler: @escaping @Sendable (Request) -> Response) throws {
        self.handler = handler
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw POSIXError(.EIO) }
        var reuse: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))

        var addr = sockaddr_in()
        addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        addr.sin_family = sa_family_t(AF_INET)
        addr.sin_port = 0
        addr.sin_addr.s_addr = inet_addr("127.0.0.1")

        let bindStatus = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindStatus == 0, listen(fd, 16) == 0 else {
            close(fd)
            throw POSIXError(.EADDRINUSE)
        }

        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        withUnsafeMutablePointer(to: &bound) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                _ = getsockname(fd, $0, &length)
            }
        }
        port = UInt16(bigEndian: bound.sin_port)
        listenFD = fd

        var spawned: Thread?
        let box = ServerBox()
        let runner = Thread { [box] in
            box.server?.serveLoop()
        }
        runner.name = "zisla-loopback-http"
        thread = runner
        spawned = runner
        box.server = self
        spawned?.start()
    }

    private final class ServerBox: @unchecked Sendable {
        weak var server: LoopbackHTTPServer?
    }

    func stop() {
        let shouldClose = lock.withLock { () -> Bool in
            guard !stopped else { return false }
            stopped = true
            return true
        }
        if shouldClose {
            shutdown(listenFD, SHUT_RDWR)
            close(listenFD)
        }
    }

    deinit {
        stop()
    }

    private func serveLoop() {
        while true {
            var clientAddr = sockaddr_in()
            var clientLen = socklen_t(MemoryLayout<sockaddr_in>.size)
            let clientFD = withUnsafeMutablePointer(to: &clientAddr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    accept(listenFD, $0, &clientLen)
                }
            }
            if clientFD < 0 {
                let isStopped = lock.withLock { stopped }
                if isStopped { return }
                continue
            }
            handleClient(clientFD)
            close(clientFD)
        }
    }

    private func handleClient(_ fd: Int32) {
        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 4096)
        let separator = Data("\r\n\r\n".utf8)
        var headerEnd: Range<Data.Index>?
        var contentLength = 0

        while true {
            let count = recv(fd, &chunk, chunk.count, 0)
            if count <= 0 { break }
            buffer.append(contentsOf: chunk[0..<count])
            if headerEnd == nil, let found = buffer.range(of: separator) {
                headerEnd = found
                let headerText = String(decoding: buffer[..<found.lowerBound], as: UTF8.self)
                for line in headerText.components(separatedBy: "\r\n").dropFirst() {
                    let parts = line.split(separator: ":", maxSplits: 1)
                    if parts.count == 2, parts[0].trimmingCharacters(in: .whitespaces).lowercased() == "content-length" {
                        contentLength = Int(parts[1].trimmingCharacters(in: .whitespaces)) ?? 0
                    }
                }
            }
            if let end = headerEnd, buffer.count >= end.upperBound + contentLength {
                break
            }
        }
        guard let end = headerEnd else { return }
        let headerText = String(decoding: buffer[..<end.lowerBound], as: UTF8.self)
        let lines = headerText.components(separatedBy: "\r\n")
        guard let requestLine = lines.first?.split(separator: " "), requestLine.count >= 2 else { return }
        var headers: [String: String] = [:]
        for line in lines.dropFirst() {
            let parts = line.split(separator: ":", maxSplits: 1)
            if parts.count == 2 {
                headers[parts[0].trimmingCharacters(in: .whitespaces).lowercased()] = parts[1].trimmingCharacters(in: .whitespaces)
            }
        }
        let bodyStart = end.upperBound
        let bodyEnd = min(bodyStart + contentLength, buffer.count)
        let body = bodyStart <= bodyEnd ? Data(buffer[bodyStart..<bodyEnd]) : Data()
        let request = Request(
            method: String(requestLine[0]),
            target: String(requestLine[1]),
            headers: headers,
            body: body
        )
        lock.withLock { recordedRequests.append(request) }
        let response = handler(request)

        var raw = "HTTP/1.1 \(response.statusCode) Status\r\n"
        raw += "Content-Length: \(response.body.count)\r\n"
        raw += "Connection: close\r\n"
        for (key, value) in response.headers where key.lowercased() != "content-length" && key.lowercased() != "connection" {
            raw += "\(key): \(value)\r\n"
        }
        raw += "\r\n"
        var payload = Data(raw.utf8)
        payload.append(response.body)
        payload.withUnsafeBytes { ptr in
            guard let base = ptr.baseAddress else { return }
            var sent = 0
            while sent < payload.count {
                let wrote = send(fd, base.advanced(by: sent), payload.count - sent, 0)
                if wrote <= 0 { break }
                sent += wrote
            }
        }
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
        #expect(IMNotificationService.fixedPollIntervalSeconds == 30)
        #expect(defaults.imNotificationsSlackChannelIDs.isEmpty)
        #expect(defaults.imNotificationsFeishuChatIDs.isEmpty)
        #expect(defaults.imNotificationsFeishuRegion == .feishu)

        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!decoded.imNotificationsEnabled)
        #expect(!decoded.imNotificationsMessagesEnabled)
        #expect(!decoded.imNotificationsSlackEnabled)
        #expect(!decoded.imNotificationsFeishuEnabled)
        #expect(decoded.imNotificationsPrivacyMode)
        #expect(decoded.imNotificationsFeishuRegion == .feishu)

        let legacyJSON = Data(#"{"imNotificationsPollIntervalSeconds": 2, "imNotificationsSlackChannelIDs": [" C123 ", "", "C123", "bad\u0007id"], "imNotificationsFeishuRegion": "lark"}"#.utf8)
        let legacyDecoded = try JSONDecoder().decode(FeatureSettings.self, from: legacyJSON)
        #expect(legacyDecoded.imNotificationsSlackChannelIDs == ["C123"])
        #expect(legacyDecoded.imNotificationsFeishuRegion == .lark)
    }

    @Test
    func credentialAutoImporterParsesEnvironmentJSONDotEnvRawSnippetsAndRejectsUnsafeInputs() throws {
        // Environment parsing for Slack and Feishu/Lark.
        let slackEnv = IMCredentialAutoImporter.parseEnvironment(
            ["SLACK_BOT_TOKEN": "xoxb-1234567890-abcdef", "SLACK_CHANNEL_IDS": "C01AAA, C02BBB"],
            for: .slack
        )
        #expect(slackEnv?.source == .environment)
        #expect(slackEnv?.slackToken == "xoxb-1234567890-abcdef")
        #expect(slackEnv?.slackChannelIDs == ["C01AAA", "C02BBB"])

        // Reject invalid Slack token prefix and whitespace.
        #expect(IMCredentialAutoImporter.parseEnvironment(["SLACK_BOT_TOKEN": "not-a-slack-token"], for: .slack) == nil)
        #expect(IMCredentialAutoImporter.parseEnvironment(["SLACK_BOT_TOKEN": "xoxb-bad token"], for: .slack) == nil)

        // Lark App ID + Secret environment auto-detects Lark region; half-credentials are rejected.
        let larkEnv = IMCredentialAutoImporter.parseEnvironment(
            ["LARK_APP_ID": "cli_a1b2c3d4e5f6", "LARK_APP_SECRET": "secret_1234567890abcdef", "LARK_CHAT_IDS": "oc_111 oc_222"],
            for: .feishu
        )
        #expect(larkEnv?.feishuAppID == "cli_a1b2c3d4e5f6")
        #expect(larkEnv?.feishuAppSecret == "secret_1234567890abcdef")
        #expect(larkEnv?.feishuRegion == .lark)
        #expect(larkEnv?.feishuChatIDs == ["oc_111", "oc_222"])
        #expect(IMCredentialAutoImporter.parseEnvironment(["FEISHU_APP_ID": "cli_only_no_secret"], for: .feishu) == nil)

        // Reject non-HTTPS and untrusted webhook hosts.
        #expect(IMCredentialAutoImporter.parseEnvironment(["FEISHU_WEBHOOK_URL": "http://open.feishu.cn/open-apis/bot/v2/hook/abc"], for: .feishu) == nil)
        #expect(IMCredentialAutoImporter.parseEnvironment(["FEISHU_WEBHOOK_URL": "https://evil.example.com/open-apis/bot/v2/hook/abc"], for: .feishu) == nil)

        // Nested JSON parsing.
        let jsonSnippet = """
        {
          "feishu": {
            "app_id": "cli_json12345678",
            "app_secret": "sec_json_1234567890",
            "webhook_url": "https://open.larkoffice.com/open-apis/bot/v2/hook/hook-xyz",
            "chat_ids": ["oc_json1", "oc_json2"]
          }
        }
        """
        let jsonParsed = IMCredentialAutoImporter.parseText(jsonSnippet, for: .feishu, source: .clipboard)
        #expect(jsonParsed?.source == .clipboard)
        #expect(jsonParsed?.feishuAppID == "cli_json12345678")
        #expect(jsonParsed?.feishuAppSecret == "sec_json_1234567890")
        #expect(jsonParsed?.feishuWebhookURL == "https://open.larkoffice.com/open-apis/bot/v2/hook/hook-xyz")
        #expect(jsonParsed?.feishuRegion == .lark)
        #expect(jsonParsed?.feishuChatIDs == ["oc_json1", "oc_json2"])

        // .env snippet parsing with export and quotes.
        let dotenv = """
        # comment
        export SLACK_USER_TOKEN="xoxp-999988887777-token"
        SLACK_CHANNELS='C999, C888'
        """
        let dotenvParsed = IMCredentialAutoImporter.parseText(dotenv, for: .slack, source: .clipboard)
        #expect(dotenvParsed?.slackToken == "xoxp-999988887777-token")
        #expect(dotenvParsed?.slackChannelIDs == ["C999", "C888"])

        // Unstructured raw text: bare token, bare webhook, and 2-line Feishu console copy.
        #expect(IMCredentialAutoImporter.parseText("Copied token: xoxb-raw1234567890", for: .slack, source: .clipboard)?.slackToken == "xoxb-raw1234567890")
        let rawFeishu = IMCredentialAutoImporter.parseText("cli_console12345\nsecretValueFromConsole123456", for: .feishu, source: .clipboard)
        #expect(rawFeishu?.feishuAppID == "cli_console12345")
        #expect(rawFeishu?.feishuAppSecret == "secretValueFromConsole123456")
        #expect(IMCredentialAutoImporter.parseText("just normal prose without credentials", for: .slack, source: .clipboard) == nil)
        #expect(IMCredentialAutoImporter.parseText("just normal prose without credentials", for: .feishu, source: .clipboard) == nil)

        // Oversized input rejected.
        let oversized = String(repeating: "a", count: IMCredentialAutoImporter.maxInputBytes + 16)
        #expect(IMCredentialAutoImporter.parseText(oversized, for: .slack, source: .clipboard) == nil)

        // File import: regular file succeeds, symlink & oversized file are rejected.
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-import-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let envFile = tempDir.appendingPathComponent(".env")
        try "FEISHU_WEBHOOK_URL=https://open.feishu.cn/open-apis/bot/v2/hook/file-hook\n".write(to: envFile, atomically: true, encoding: .utf8)
        let fromFile = IMCredentialAutoImporter.parseFile(at: envFile, for: .feishu)
        #expect(fromFile?.source == .file)
        #expect(fromFile?.feishuWebhookURL == "https://open.feishu.cn/open-apis/bot/v2/hook/file-hook")
        #expect(fromFile?.feishuRegion == .feishu)

        let symlinkFile = tempDir.appendingPathComponent("link.env")
        try FileManager.default.createSymbolicLink(at: symlinkFile, withDestinationURL: envFile)
        #expect(IMCredentialAutoImporter.parseFile(at: symlinkFile, for: .feishu) == nil)

        let bigFile = tempDir.appendingPathComponent("huge.env")
        try Data(repeating: UInt8(ascii: "A"), count: IMCredentialAutoImporter.maxInputBytes + 64).write(to: bigFile)
        #expect(IMCredentialAutoImporter.parseFile(at: bigFile, for: .feishu) == nil)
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
            imNotificationsFeishuChatIDs: ["oc_123"],
            imNotificationsFeishuRegion: .lark
        )
        let json = try String(decoding: JSONEncoder().encode(settings), as: UTF8.self)
        #expect(!json.contains("xoxb-super-secret-token"))
        #expect(!json.contains("secret-hook"))
        #expect(!json.contains("cli_secret_app_id"))
        #expect(!json.contains("super-secret-app-secret"))
    }

    @Test
    func iMessageAdapterReadsWALSQLiteFiltersNoiseHandlesGroupChatsAndRejectsSymlinks() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        try Self.createMockChatDatabase(at: dbURL, walMode: true, includeExtendedCases: true)

        let disabled = IMessageAdapter(databaseURL: dbURL, isEnabled: { false }, permissionStatus: { .granted })
        await #expect(throws: IMNotificationAdapterError.disabled) {
            try await disabled.fetchMessages(limit: 10)
        }

        let denied = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .denied })
        await #expect(throws: IMNotificationAdapterError.permissionRequired(.fullDiskAccess)) {
            try await denied.fetchMessages(limit: 10)
        }

        let allowed = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            locale: { Locale(identifier: "en") }
        )
        let messages = try await allowed.fetchMessages(limit: 20)
        // Tapback, system item_type, and retracted message are filtered out.
        #expect(messages.count == 6)

        let byID = Dictionary(uniqueKeysWithValues: messages.map { ($0.messageID, $0) })
        let dm = try #require(byID["g-ns"])
        #expect(dm.sender == "+15550001111")
        #expect(dm.previewText == "Hello from nanoseconds")
        #expect(dm.canReply)
        #expect(dm.replyTarget == "chat-alpha")
        #expect(!dm.isRead)

        let older = try #require(byID["g-sec"])
        #expect(older.previewText == "Older seconds message")
        #expect(older.isRead)

        let group = try #require(byID["g-group"])
        #expect(!group.canReply)
        #expect(group.replyTarget == nil)

        let unknownHandle = try #require(byID["g-empty-handle"])
        #expect(unknownHandle.sender == "")

        let mixedAttachment = try #require(byID["g-attach-mixed"])
        #expect(mixedAttachment.previewText == "Check this photo")

        let onlyAttachment = try #require(byID["g-attach-only"])
        #expect(onlyAttachment.previewText == "[Attachment]")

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
        await #expect(throws: IMNotificationAdapterError.replyComposeFailed) {
            try await failingAdapter.sendReply(to: message, text: "ok")
        }

        let groupMessage = IMNotificationMessage(
            platform: .messages,
            messageID: "guid-group",
            sender: "Team",
            channelID: "chat-group",
            previewText: "Hi",
            timestamp: Date(timeIntervalSince1970: 100),
            canReply: false,
            replyTarget: nil
        )
        await #expect(throws: IMNotificationAdapterError.replyUnsupported) {
            try await adapter.sendReply(to: groupMessage, text: "ok")
        }
    }

    @Test
    func iMessageAdapterDecodesAttributedBodyWithExtendedSuperclassHeader() async throws {
        let shortBlob = Self.makeTypedStreamFixture(text: "Hello typedstream")
        #expect(IMessageAdapter.decodeAttributedBody(shortBlob) == "Hello typedstream")

        let extendedHeaderBlob = Self.makeTypedStreamFixture(text: "After 28-byte header", mutable: true, extraHeaderBytes: 28)
        #expect(IMessageAdapter.decodeAttributedBody(extendedHeaderBlob) == "After 28-byte header")

        let utf8Blob = Self.makeTypedStreamFixture(text: "你好 world 🚀", mutable: true)
        #expect(IMessageAdapter.decodeAttributedBody(utf8Blob) == "你好 world 🚀")

        let mediumText = String(repeating: "m", count: 200)
        #expect(IMessageAdapter.decodeAttributedBody(Self.makeTypedStreamFixture(text: mediumText)) == mediumText)

        let largeText = String(repeating: "L", count: 70_000)
        #expect(IMessageAdapter.decodeAttributedBody(Self.makeTypedStreamFixture(text: largeText)) == largeText)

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
            (guid: "g-attr-ok", blob: extendedHeaderBlob, date: 810_000_000_000_000_000),
            (guid: "g-attr-bad", blob: Data([0x01, 0x02, 0x03]), date: 820_000_000_000_000_000),
        ])
        let adapter = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .granted })
        let messages = try await adapter.fetchMessages(limit: 10)
        #expect(messages.count == 3)
        #expect(messages[0].messageID == "g-attr-ok")
        #expect(messages[0].previewText == "After 28-byte header")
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
        #expect((attempts[1].1 & SQLITE_OPEN_NOFOLLOW) == 0)
        #expect(attempts[1].0.hasSuffix("?mode=ro&immutable=1"))

        var nonRetryAttempts = 0
        let failed = IMessageAdapter.openReadOnlyDatabase(at: dbURL.path) { _, _, _ in
            nonRetryAttempts += 1
            return SQLITE_CORRUPT
        }
        #expect(failed == nil)
        #expect(nonRetryAttempts == 1)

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
    func loopbackTransportEnforcesExactSizeCapBlocksRedirectsAndMapsNetworkErrors() async throws {
        let exactBody = Data(repeating: 0x41, count: 64)
        let server = try LoopbackHTTPServer { request in
            switch request.target {
            case "/exact":
                return .init(statusCode: 200, headers: [:], body: exactBody)
            case "/too-large":
                return .init(statusCode: 200, headers: [:], body: Data(repeating: 0x42, count: 65))
            case "/redirect":
                return .init(statusCode: 302, headers: ["Location": "http://127.0.0.1/other"], body: Data())
            default:
                return .json(404, "{}")
            }
        }
        defer { server.stop() }

        let strictTransport = IMURLSessionTransport()
        await #expect(throws: IMNotificationAdapterError.invalidEndpoint) {
            try await strictTransport.send(URLRequest(url: try #require(URL(string: server.origin + "/exact"))))
        }

        let transport = IMURLSessionTransport(allowsLoopbackHTTPForTesting: true)
        let ok = try await transport.send(URLRequest(url: try #require(URL(string: server.origin + "/exact"))), maxBytes: 64)
        #expect(ok.statusCode == 200)
        #expect(ok.data == exactBody)

        await #expect(throws: IMNotificationAdapterError.responseTooLarge) {
            try await transport.send(URLRequest(url: try #require(URL(string: server.origin + "/too-large"))), maxBytes: 64)
        }
        await #expect(throws: IMNotificationAdapterError.redirectBlocked) {
            try await transport.send(URLRequest(url: try #require(URL(string: server.origin + "/redirect"))), maxBytes: 64)
        }

        let closedPort = server.port
        server.stop()
        await #expect(throws: IMNotificationAdapterError.networkUnavailable) {
            try await transport.send(URLRequest(url: try #require(URL(string: "http://127.0.0.1:\(closedPort)/exact"))), maxBytes: 64)
        }
    }

    @Test
    func slackLoopbackEndToEndCoversAuthTestPartialFailureBotsMrkdwnThreadsAndRateLimit() async throws {
        let fixedNow = Date(timeIntervalSince1970: 1_700_000_000)
        final class Mode: @unchecked Sendable {
            var rateLimitHTTP200 = false
        }
        let mode = Mode()

        let server = try LoopbackHTTPServer { request in
            if request.target.hasPrefix("/api/auth.test") {
                return .json(200, #"{"ok":true,"user_id":"U_SELF","bot_id":"B_SELF"}"#)
            }
            if request.target.hasPrefix("/api/users.info") {
                if request.target.contains("user=U01ALICE") {
                    return .json(200, #"{"ok":true,"user":{"id":"U01ALICE","profile":{"display_name":"Alice Dev"}}}"#)
                }
                return .json(200, #"{"ok":false,"error":"missing_scope"}"#)
            }
            if request.target.hasPrefix("/api/conversations.history") {
                if mode.rateLimitHTTP200 {
                    return .json(200, #"{"ok":false,"error":"ratelimited"}"#, headers: ["Retry-After": "18"])
                }
                if request.target.contains("channel=C_GOOD") {
                    return .json(200, """
                    {"ok":true,"messages":[
                        {"ts":"1700000010.0","user":"U_SELF","text":"Own echo ignored"},
                        {"ts":"1700000011.0","bot_id":"B_SELF","text":"Own bot echo ignored"},
                        {"ts":"1700000012.0","bot_id":"B_GITHUB","username":"GitHub","text":"PR green in <#C123|eng> &amp; ready"},
                        {"ts":"1700000013.0","user":"U01ALICE","text":"Ping <@U01ALICE> see <https://example.com|docs>"}
                    ]}
                    """)
                }
                return .json(200, #"{"ok":false,"error":"not_in_channel"}"#)
            }
            if request.target.hasPrefix("/api/chat.postMessage") {
                return .json(200, #"{"ok":true}"#)
            }
            return .json(404, #"{"ok":false,"error":"unknown"}"#)
        }
        defer { server.stop() }

        let secrets = MockSecretStore()
        try secrets.setSecret("xoxb-loopback-token", for: .slackBotToken)
        let transport = IMURLSessionTransport(allowsLoopbackHTTPForTesting: true)
        let adapter = SlackIMAdapter(
            secretStore: secrets,
            transport: transport,
            channelIDs: { ["C_GOOD", "C_BAD"] },
            isEnabled: { true },
            now: { fixedNow },
            loopbackOriginOverride: server.origin
        )

        let result = try await adapter.fetchMessagesResult(limit: 10)
        #expect(result.partialError == .apiError("C_BAD: not_in_channel"))
        #expect(result.messages.count == 2)
        let byID = Dictionary(uniqueKeysWithValues: result.messages.map { ($0.messageID, $0) })

        let botMsg = try #require(byID["C_GOOD:1700000012.0"])
        #expect(botMsg.sender == "GitHub")
        #expect(botMsg.previewText == "PR green in #eng & ready")
        #expect(botMsg.threadID == "1700000012.0")

        let aliceMsg = try #require(byID["C_GOOD:1700000013.0"])
        #expect(aliceMsg.sender == "Alice Dev")
        #expect(aliceMsg.previewText == "Ping @Alice Dev see docs")
        #expect(aliceMsg.threadID == "1700000013.0")

        // Cached users.info should not refetch U_ALICE on second poll.
        _ = try await adapter.fetchMessagesResult(limit: 10)
        let userInfoCallsForAlice = server.requests.filter { $0.target == "/api/users.info?user=U01ALICE" }.count
        #expect(userInfoCallsForAlice == 1)

        try await adapter.sendReply(to: aliceMsg, text: "Threaded ack")
        let replyReq = try #require(server.requests.first { $0.target == "/api/chat.postMessage" })
        let replyBody = try #require(try JSONSerialization.jsonObject(with: replyReq.body) as? [String: String])
        #expect(replyBody["channel"] == "C_GOOD")
        #expect(replyBody["thread_ts"] == "1700000013.0")
        #expect(replyBody["text"] == "Threaded ack")

        mode.rateLimitHTTP200 = true
        await #expect(throws: IMNotificationAdapterError.rateLimited(retryAfterSeconds: 18)) {
            try await adapter.fetchMessagesResult(limit: 10)
        }

        let emptyTargets = SlackIMAdapter(
            secretStore: secrets,
            transport: transport,
            channelIDs: { [] },
            isEnabled: { true },
            now: { fixedNow },
            loopbackOriginOverride: server.origin
        )
        await #expect(throws: IMNotificationAdapterError.missingTargets) {
            try await emptyTargets.fetchMessagesResult(limit: 10)
        }
    }

    @Test
    func feishuLoopbackEndToEndHandlesHTTP400TokenRefreshRichPreviewsEmptyChatWebhookErrorAndLarkOffice() async throws {
        #expect(FeishuIMAdapter.validateWebhookURL("https://open.larkoffice.com/open-apis/bot/v2/hook/abc123") != nil)
        #expect(FeishuIMAdapter.validateWebhookURL("https://tenant.larkoffice.com/open-apis/bot/v2/hook/abc123") != nil)
        #expect(FeishuIMAdapter.detectedRegion(forWebhookURL: "https://open.larkoffice.com/open-apis/bot/v2/hook/abc123") == .lark)
        #expect(FeishuIMAdapter.apiOrigin(forWebhookURL: "https://open.larkoffice.com/open-apis/bot/v2/hook/abc123", region: .feishu) == "https://open.larkoffice.com")
        #expect(FeishuIMAdapter.apiOrigin(forWebhookURL: nil, region: .lark) == "https://open.larksuite.com")

        final class State: @unchecked Sendable {
            var tokenCount = 0
            var expiredOnce = false
            var emptyChat = false
        }
        let state = State()

        let server = try LoopbackHTTPServer { request in
            if request.target == "/open-apis/auth/v3/tenant_access_token/internal" {
                state.tokenCount += 1
                return .json(200, #"{"code":0,"tenant_access_token":"tok-\#(state.tokenCount)","expire":120}"#)
            }
            if request.target.hasPrefix("/open-apis/im/v1/messages?") {
                if !state.expiredOnce {
                    state.expiredOnce = true
                    return .json(400, #"{"code":99991663,"msg":"token expired"}"#)
                }
                if state.emptyChat {
                    return .json(200, #"{"code":0,"data":{"has_more":false}}"#)
                }
                return .json(200, """
                {"code":0,"data":{"items":[
                    {"message_id":"om_deleted","deleted":true,"msg_type":"text","sender":{"id":"ou_1","sender_type":"user"},"create_time":"1700000001000","body":{"content":"{\\"text\\":\\"recalled\\"}"}},
                    {"message_id":"om_self","msg_type":"text","sender":{"id":"cli_app","sender_type":"app"},"create_time":"1700000002000","body":{"content":"{\\"text\\":\\"app echo\\"}"}},
                    {"message_id":"om_text","msg_type":"text","sender":{"id":"ou_alice","sender_type":"user"},"mentions":[{"key":"@_user_1","name":"Bob"}],"create_time":"1700000003000","body":{"content":"{\\"text\\":\\"Hi @_user_1\\"}"}},
                    {"message_id":"om_post","msg_type":"post","sender":{"id":"ou_alice","sender_type":"user"},"create_time":"1700000004000","body":{"content":"{\\"title\\":\\"Weekly\\",\\"content\\":[[{\\"tag\\":\\"text\\",\\"text\\":\\"All green\\"}]]}"}},
                    {"message_id":"om_img","msg_type":"image","sender":{"id":"ou_alice","sender_type":"user"},"create_time":"1700000005000","body":{"content":"{\\"image_key\\":\\"img_v2\\"}"}},
                    {"message_id":"om_card","msg_type":"interactive","sender":{"id":"ou_alice","sender_type":"user"},"create_time":"1700000006000","body":{"content":"{\\"header\\":{\\"title\\":{\\"content\\":\\"Deploy Alert\\"}}}"}}
                ]}}
                """)
            }
            if request.target == "/open-apis/bot/v2/hook/test-hook" {
                return .json(200, #"{"code":19024,"msg":"Key Words Not Found"}"#)
            }
            return .json(404, #"{"code":404,"msg":"not found"}"#)
        }
        defer { server.stop() }

        let secrets = MockSecretStore()
        try secrets.setSecret("cli_app", for: .feishuAppID)
        try secrets.setSecret("sec_app", for: .feishuAppSecret)
        let transport = IMURLSessionTransport(allowsLoopbackHTTPForTesting: true)
        let adapter = FeishuIMAdapter(
            secretStore: secrets,
            transport: transport,
            chatIDs: { ["oc_chat"] },
            region: { .lark },
            isEnabled: { true },
            locale: { Locale(identifier: "en") },
            loopbackOriginOverride: server.origin
        )

        let messages = try await adapter.fetchMessages(limit: 10)
        #expect(state.tokenCount == 2)
        #expect(messages.count == 4)
        let byID = Dictionary(uniqueKeysWithValues: messages.map { ($0.messageID, $0) })
        #expect(byID["om_text"]?.previewText == "Hi @Bob")
        #expect(byID["om_post"]?.previewText == "Weekly All green")
        #expect(byID["om_img"]?.previewText == "[Image]")
        #expect(byID["om_card"]?.previewText == "Deploy Alert")

        state.emptyChat = true
        #expect(try await adapter.fetchMessages(limit: 10).isEmpty)

        try secrets.setSecret("\(server.origin)/open-apis/bot/v2/hook/test-hook", for: .feishuWebhookURL)
        let webhookTarget = IMNotificationMessage(
            platform: .feishu,
            messageID: "",
            sender: "Webhook",
            channelID: "webhook",
            previewText: "",
            timestamp: Date(),
            canReply: true,
            replyTarget: "webhook"
        )
        await #expect(throws: IMNotificationAdapterError.replyFailed("19024: Key Words Not Found")) {
            try await adapter.sendReply(to: webhookTarget, text: "Ping")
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

    @Test @MainActor
    func serviceIsolatesPerPlatformBuffersPersistsReadStateHandlesMutePrivacyExternalReadAndQueuesForcedRefresh() async throws {
        let queue = SideNoticeQueue()
        defer { queue.removeAll() }

        let suiteName = "zisla-im-read-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        final class Clock: @unchecked Sendable {
            var now = Date(timeIntervalSince1970: 1_700_000_000)
        }
        let clock = Clock()

        let hundredMessages = (1...100).map { index in
            IMNotificationMessage(
                platform: .messages,
                messageID: "msg-\(index)",
                sender: "+15550001111",
                channelID: "chat-1",
                previewText: "iMessage \(index)",
                timestamp: Date(timeIntervalSince1970: Double(100 + index))
            )
        }
        let twoOlderSlack = [
            IMNotificationMessage(
                platform: .slack,
                messageID: "sl-1",
                sender: "Alice",
                channelID: "C1",
                previewText: "Older Slack 1",
                timestamp: Date(timeIntervalSince1970: 10)
            ),
            IMNotificationMessage(
                platform: .slack,
                messageID: "sl-2",
                sender: "Bob",
                channelID: "C1",
                previewText: "Older Slack 2",
                timestamp: Date(timeIntervalSince1970: 20)
            ),
        ]

        let messagesStub = StubIMAdapter(platform: .messages) { _ in hundredMessages }
        let slackStub = StubIMAdapter(platform: .slack) { _ in twoOlderSlack }

        let service = IMNotificationService(
            adapters: [.messages: messagesStub, .slack: slackStub],
            noticeQueue: queue,
            privacyMode: false,
            isMuted: false,
            pollIntervalSeconds: 30,
            readStateDefaults: defaults,
            noticeLocale: { Locale(identifier: "en") },
            now: { clock.now }
        )
        service.setEnabledPlatforms([.messages, .slack])

        // 3 polls keep 50 Messages + 2 older Slack messages with zero eviction and zero baseline spam.
        await service.refreshNow()
        await service.refreshNow()
        await service.refreshNow()
        #expect(service.messages.filter { $0.platform == .messages }.count == IMNotificationService.maxMessagesPerPlatform)
        #expect(service.messages.filter { $0.platform == .slack }.count == 2)
        #expect(queue.right.isEmpty)

        // New unread message triggers a localized collapsed notice with body while privacyMode == false.
        let newUnread = IMNotificationMessage(
            platform: .messages,
            messageID: "msg-101",
            sender: "Carol",
            channelID: "chat-1",
            previewText: "Sensitive launch note",
            timestamp: Date(timeIntervalSince1970: 300)
        )
        messagesStub.setHandler { _ in [newUnread] + hundredMessages }
        await service.refreshNow()
        let notice = try #require(queue.right.first { $0.id == "im-notification-messages:msg-101" })
        #expect(notice.title == "Messages · Carol")
        #expect(notice.detail == "Sensitive launch note")

        // Turning privacyMode on immediately redacts the active notice.
        service.privacyMode = true
        let redacted = try #require(queue.right.first { $0.id == "im-notification-messages:msg-101" })
        #expect(redacted.detail == nil)

        // Muting immediately clears active IM notices.
        service.isMuted = true
        #expect(queue.right.isEmpty)
        service.isMuted = false

        // External read in chat.db removes the active notice.
        let unreadTwo = IMNotificationMessage(
            platform: .messages,
            messageID: "msg-102",
            sender: "Dave",
            channelID: "chat-1",
            previewText: "External read check",
            timestamp: Date(timeIntervalSince1970: 301)
        )
        messagesStub.setHandler { _ in [unreadTwo, newUnread] }
        await service.refreshNow()
        #expect(queue.right.contains { $0.id == "im-notification-messages:msg-102" })
        let readTwo = IMNotificationMessage(
            platform: .messages,
            messageID: "msg-102",
            sender: "Dave",
            channelID: "chat-1",
            previewText: "External read check",
            timestamp: Date(timeIntervalSince1970: 301),
            isRead: true
        )
        messagesStub.setHandler { _ in [readTwo, newUnread] }
        await service.refreshNow()
        #expect(!queue.right.contains { $0.id == "im-notification-messages:msg-102" })

        // Mark Slack message read and confirm persisted read state survives service restart.
        service.markAsRead(id: "slack:sl-1")
        service.disable()

        let restarted = IMNotificationService(
            adapters: [.slack: slackStub],
            readStateDefaults: defaults,
            noticeLocale: { Locale(identifier: "en") },
            now: { clock.now }
        )
        restarted.setEnabledPlatforms([.slack])
        await restarted.refreshNow()
        let sl1 = try #require(restarted.messages.first { $0.id == "slack:sl-1" })
        #expect(sl1.isRead)
        let sl2 = try #require(restarted.messages.first { $0.id == "slack:sl-2" })
        #expect(!sl2.isRead)

        // URLError and IMSecretStoreError map accurately instead of becoming malformedResponse.
        slackStub.setHandler { _ in throw URLError(.timedOut) }
        await restarted.refreshNow()
        #expect(restarted.platformErrors[.slack] == .timeout)

        slackStub.setHandler { _ in throw IMSecretStoreError.keychainStatus(errSecInteractionNotAllowed) }
        await restarted.refreshNow()
        #expect(restarted.platformErrors[.slack] == .keychainUnavailable)

        // Forced refresh queued during an active poll executes one follow-up pass.
        let gate = AsyncGate()
        slackStub.setHandler { _ in
            await gate.waitIfFirst()
            return twoOlderSlack
        }
        async let firstPoll: Void = restarted.refreshNow(force: true)
        await gate.waitUntilEntered()
        await restarted.refreshNow(force: true)
        await gate.release()
        await firstPoll
        #expect(await gate.callCount == 2)
    }

    @Test @MainActor
    func conversationGroupingBuildsSummariesAndUnreadCounts() {
        let older = IMNotificationMessage(
            platform: .messages,
            messageID: "m1",
            sender: "+15550001111",
            channelID: "chat-1",
            previewText: "First",
            timestamp: Date(timeIntervalSince1970: 10),
            isRead: false,
            canReply: true,
            replyTarget: "chat-1"
        )
        let selfReply = IMNotificationMessage(
            platform: .messages,
            messageID: "m2",
            sender: "",
            channelID: "chat-1",
            previewText: "My reply",
            timestamp: Date(timeIntervalSince1970: 20),
            isRead: true,
            canReply: true,
            replyTarget: "chat-1",
            isFromMe: true
        )
        let unreadIncoming = IMNotificationMessage(
            platform: .messages,
            messageID: "m3",
            sender: "+15550001111",
            channelID: "chat-1",
            previewText: "Latest from friend",
            timestamp: Date(timeIntervalSince1970: 30),
            isRead: false,
            canReply: true,
            replyTarget: "chat-1"
        )
        let groupMsg = IMNotificationMessage(
            platform: .messages,
            messageID: "g1",
            sender: "Alice",
            channelID: "chat-grp",
            previewText: "Team update",
            timestamp: Date(timeIntervalSince1970: 40),
            isRead: false,
            canReply: false,
            conversationTitle: "Engineering"
        )
        let slackMsg = IMNotificationMessage(
            platform: .slack,
            messageID: "s1",
            sender: "Bob",
            channelID: "C01DEV",
            previewText: "Build green",
            timestamp: Date(timeIntervalSince1970: 15),
            isRead: true,
            canReply: true,
            replyTarget: "C01DEV"
        )

        let groups = IMNotificationService.groupConversations(from: [older, selfReply, unreadIncoming, groupMsg, slackMsg])
        #expect(groups.map(\.id) == ["messages:chat-grp", "messages:chat-1", "slack:C01DEV"])

        let groupConv = groups[0]
        #expect(groupConv.title == "Engineering")
        #expect(groupConv.unreadCount == 1)
        #expect(!groupConv.canReply)

        let dmConv = groups[1]
        #expect(dmConv.title == "+15550001111")
        #expect(dmConv.latestMessage.messageID == "m3")
        #expect(dmConv.unreadCount == 2)
        #expect(dmConv.messageCount == 3)
        #expect(dmConv.replyTargetMessage?.messageID == "m3")

        let slackConv = groups[2]
        #expect(slackConv.title == "#C01DEV")
        #expect(slackConv.unreadCount == 0)
    }

    @Test
    func iMessageFetchConversationHistoryIncludesOutgoingAndIncomingInChronologicalOrderAndBindsChannelSafely() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-history-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        try Self.createMockChatDatabase(at: dbURL, walMode: true, includeExtendedCases: true)

        var db: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        let extraSQL = "INSERT INTO chat_message_join VALUES (10, 1);"
        var errMsg: UnsafeMutablePointer<CChar>?
        #expect(sqlite3_exec(db, extraSQL, nil, nil, &errMsg) == SQLITE_OK)
        sqlite3_free(errMsg)
        sqlite3_close(db)

        let adapter = IMessageAdapter(databaseURL: dbURL, isEnabled: { true }, permissionStatus: { .granted })
        let history = try await adapter.fetchConversationHistory(for: "chat-alpha", limit: 50)
        #expect(history.map(\.messageID) == ["g-sec", "g-ns", "g-out", "g-empty-handle", "g-attach-mixed", "g-attach-only"])

        let outgoing = try #require(history.first { $0.messageID == "g-out" })
        #expect(outgoing.isFromMe)
        #expect(outgoing.isRead)
        #expect(outgoing.previewText == "Outgoing ignored")

        let incoming = try #require(history.first { $0.messageID == "g-ns" })
        #expect(!incoming.isFromMe)
        #expect(!incoming.isRead)

        // Bound parameter rejects SQL injection attempt without leaking rows.
        let injected = try await adapter.fetchConversationHistory(for: "' OR 1=1 --", limit: 50)
        #expect(injected.isEmpty)

        // Symlink DB is still rejected on conversation history reads.
        let symlinkURL = tempDir.appendingPathComponent("chat-link.db")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: dbURL)
        let symlinkAdapter = IMessageAdapter(databaseURL: symlinkURL, isEnabled: { true }, permissionStatus: { .granted })
        await #expect(throws: IMNotificationAdapterError.databaseUnavailable) {
            try await symlinkAdapter.fetchConversationHistory(for: "chat-alpha", limit: 50)
        }
    }

    @Test
    func iMessageAdapterLoadsAttachmentsRendersTypedPreviewsAndRejectsEscapingSymlinks() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-attach-\(UUID().uuidString)")
        let attachmentsDir = tempDir.appendingPathComponent("Attachments/ab", isDirectory: true)
        try FileManager.default.createDirectory(at: attachmentsDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        // Minimal valid 1x1 PNG.
        let pngBytes = Data(base64Encoded: "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==") ?? Data()
        let photoURL = attachmentsDir.appendingPathComponent("photo.png")
        try pngBytes.write(to: photoURL)

        let pdfURL = attachmentsDir.appendingPathComponent("report.pdf")
        try Data("%PDF-1.4\n".utf8).write(to: pdfURL)

        let outsideURL = tempDir.appendingPathComponent("outside.png")
        try pngBytes.write(to: outsideURL)
        let symlinkURL = attachmentsDir.appendingPathComponent("evil.png")
        try FileManager.default.createSymbolicLink(at: symlinkURL, withDestinationURL: outsideURL)
        let innerSymlinkURL = attachmentsDir.appendingPathComponent("inner-link.png")
        try FileManager.default.createSymbolicLink(at: innerSymlinkURL, withDestinationURL: photoURL)

        let dbURL = tempDir.appendingPathComponent("chat.db")
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, guid TEXT, chat_identifier TEXT, style INTEGER, display_name TEXT);
        CREATE TABLE message (
            ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, attributedBody BLOB,
            date INTEGER, is_from_me INTEGER, is_read INTEGER, associated_message_type INTEGER, item_type INTEGER, date_retracted INTEGER
        );
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        CREATE TABLE attachment (
            ROWID INTEGER PRIMARY KEY, guid TEXT, filename TEXT, transfer_name TEXT, uti TEXT, mime_type TEXT, total_bytes INTEGER, is_sticker INTEGER
        );
        CREATE TABLE message_attachment_join (message_id INTEGER, attachment_id INTEGER);
        INSERT INTO handle VALUES (1, '+8613800001111');
        INSERT INTO chat VALUES (10, 'iMessage;-;+8613800001111', '+8613800001111', 45, '');
        INSERT INTO message VALUES (1, 'm-img', 1, '\u{FFFC}', NULL, 800000000000000000, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (2, 'm-mixed', 1, '\u{FFFC}Look at this', NULL, 800000000000000100, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (3, 'm-pdf', 1, NULL, NULL, 800000000000000200, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (4, 'm-sym', 1, '\u{FFFC}', NULL, 800000000000000300, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (5, 'm-innersym', 1, '\u{FFFC}', NULL, 800000000000000400, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (6, 'm-traversal', 1, '\u{FFFC}', NULL, 800000000000000500, 0, 0, 0, 0, 0);
        INSERT INTO chat_message_join VALUES (10, 1);
        INSERT INTO chat_message_join VALUES (10, 2);
        INSERT INTO chat_message_join VALUES (10, 3);
        INSERT INTO chat_message_join VALUES (10, 4);
        INSERT INTO chat_message_join VALUES (10, 5);
        INSERT INTO chat_message_join VALUES (10, 6);
        INSERT INTO attachment VALUES (101, 'a-img', '~/Library/Messages/Attachments/ab/photo.png', 'photo.png', 'public.png', 'image/png', \(pngBytes.count), 0);
        INSERT INTO attachment VALUES (102, 'a-pdf', '~/Library/Messages/Attachments/ab/report.pdf', 'report.pdf', 'com.adobe.pdf', 'application/pdf', 9, 0);
        INSERT INTO attachment VALUES (103, 'a-sym', '~/Library/Messages/Attachments/ab/evil.png', 'evil.png', 'public.png', 'image/png', \(pngBytes.count), 0);
        INSERT INTO attachment VALUES (104, 'a-innersym', '~/Library/Messages/Attachments/ab/inner-link.png', 'inner-link.png', 'public.png', 'image/png', \(pngBytes.count), 0);
        INSERT INTO attachment VALUES (105, 'a-traversal', '~/Library/Messages/Attachments/ab/../../outside.png', 'outside.png', 'public.png', 'image/png', \(pngBytes.count), 0);
        INSERT INTO message_attachment_join VALUES (1, 101);
        INSERT INTO message_attachment_join VALUES (2, 101);
        INSERT INTO message_attachment_join VALUES (3, 102);
        INSERT INTO message_attachment_join VALUES (4, 103);
        INSERT INTO message_attachment_join VALUES (5, 104);
        INSERT INTO message_attachment_join VALUES (6, 105);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        #expect(sqlite3_exec(db, sql, nil, nil, &errMsg) == SQLITE_OK)
        sqlite3_free(errMsg)

        let adapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            locale: { Locale(identifier: "zh-Hans") }
        )
        let history = try await adapter.fetchConversationHistory(for: "+8613800001111", limit: 20)
        #expect(history.map(\.messageID) == ["m-img", "m-mixed", "m-pdf", "m-sym", "m-innersym", "m-traversal"])

        let imgMsg = try #require(history.first { $0.messageID == "m-img" })
        #expect(imgMsg.attachments.count == 1)
        #expect(imgMsg.attachments[0].isImage)
        #expect(imgMsg.attachments[0].localFileURL != nil)
        #expect(imgMsg.captionText == nil)
        #expect(imgMsg.previewText == "[图片]")

        let mixedMsg = try #require(history.first { $0.messageID == "m-mixed" })
        #expect(mixedMsg.attachments.count == 1)
        #expect(mixedMsg.captionText == "Look at this")
        #expect(mixedMsg.previewText == "Look at this")

        let pdfMsg = try #require(history.first { $0.messageID == "m-pdf" })
        #expect(pdfMsg.attachments.count == 1)
        #expect(!pdfMsg.attachments[0].isImage)
        #expect(pdfMsg.attachments[0].localFileURL != nil)
        #expect(pdfMsg.captionText == nil)
        #expect(pdfMsg.previewText == "[文件] report.pdf")

        let symMsg = try #require(history.first { $0.messageID == "m-sym" })
        #expect(symMsg.attachments.count == 1)
        #expect(symMsg.attachments[0].localFileURL == nil)

        let innerSymMsg = try #require(history.first { $0.messageID == "m-innersym" })
        #expect(innerSymMsg.attachments.count == 1)
        #expect(innerSymMsg.attachments[0].localFileURL == nil)

        let traversalMsg = try #require(history.first { $0.messageID == "m-traversal" })
        #expect(traversalMsg.attachments.count == 1)
        #expect(traversalMsg.attachments[0].localFileURL == nil)
    }

    @Test
    func slackAndFeishuFetchConversationHistoryIncludeSelfMessagesChronologically() async throws {
        // Slack loopback server
        let slackServer = try LoopbackHTTPServer { request in
            if request.target == "/api/auth.test" {
                return .json(200, #"{"ok":true,"user_id":"U_SELF","bot_id":"B_SELF"}"#)
            }
            if request.target.hasPrefix("/api/conversations.history") {
                return .json(200, #"""
                {
                  "ok": true,
                  "messages": [
                    {"ts":"1700000020.000000","user":"U_SELF","text":"My reply"},
                    {"ts":"1700000010.000000","user":"U_ALICE","text":"Hello"}
                  ]
                }
                """#)
            }
            if request.target.hasPrefix("/api/users.info") {
                return .json(200, #"{"ok":true,"user":{"profile":{"display_name":"Alice"}}}"#)
            }
            return .json(404, #"{"ok":false,"error":"not_found"}"#)
        }
        defer { slackServer.stop() }
        let slackSecrets = MockSecretStore()
        try slackSecrets.setSecret("xoxb-history-token", for: .slackBotToken)
        let slackAdapter = SlackIMAdapter(
            secretStore: slackSecrets,
            transport: IMURLSessionTransport(allowsLoopbackHTTPForTesting: true),
            channelIDs: { ["C_HIST"] },
            isEnabled: { true },
            loopbackOriginOverride: slackServer.origin
        )
        let slackHistory = try await slackAdapter.fetchConversationHistory(for: "C_HIST", limit: 50)
        #expect(slackHistory.map(\.previewText) == ["Hello", "My reply"])
        #expect(slackHistory[0].isFromMe == false)
        #expect(slackHistory[0].sender == "Alice")
        #expect(slackHistory[1].isFromMe == true)
        #expect(slackHistory[1].isRead == true)

        // Feishu loopback server
        let feishuServer = try LoopbackHTTPServer { request in
            if request.target == "/open-apis/auth/v3/tenant_access_token/internal" {
                return .json(200, #"{"code":0,"tenant_access_token":"t-hist","expire":7200}"#)
            }
            if request.target.hasPrefix("/open-apis/im/v1/messages") {
                return .json(200, #"""
                {
                  "code": 0,
                  "data": {
                    "items": [
                      {
                        "message_id": "om_self",
                        "msg_type": "text",
                        "create_time": "1700000020000",
                        "sender": {"id": "cli_hist", "sender_type": "app"},
                        "body": {"content": "{\"text\":\"App reply\"}"}
                      },
                      {
                        "message_id": "om_user",
                        "msg_type": "text",
                        "create_time": "1700000010000",
                        "sender": {"id": "ou_bob", "sender_type": "user"},
                        "body": {"content": "{\"text\":\"Need help\"}"}
                      }
                    ]
                  }
                }
                """#)
            }
            return .json(404, #"{"code":404}"#)
        }
        defer { feishuServer.stop() }
        let feishuSecrets = MockSecretStore()
        try feishuSecrets.setSecret("cli_hist", for: .feishuAppID)
        try feishuSecrets.setSecret("sec_hist", for: .feishuAppSecret)
        let feishuAdapter = FeishuIMAdapter(
            secretStore: feishuSecrets,
            transport: IMURLSessionTransport(allowsLoopbackHTTPForTesting: true),
            chatIDs: { ["oc_hist"] },
            isEnabled: { true },
            loopbackOriginOverride: feishuServer.origin
        )
        let feishuHistory = try await feishuAdapter.fetchConversationHistory(for: "oc_hist", limit: 50)
        #expect(feishuHistory.map(\.previewText) == ["Need help", "App reply"])
        #expect(feishuHistory[0].isFromMe == false)
        #expect(feishuHistory[1].isFromMe == true)
        #expect(feishuHistory[1].isRead == true)

        // Webhook-only Feishu returns empty conversation history safely.
        let webhookOnlySecrets = MockSecretStore()
        try webhookOnlySecrets.setSecret("\(feishuServer.origin)/open-apis/bot/v2/hook/abc", for: .feishuWebhookURL)
        let webhookOnly = FeishuIMAdapter(
            secretStore: webhookOnlySecrets,
            transport: IMURLSessionTransport(allowsLoopbackHTTPForTesting: true),
            isEnabled: { true },
            loopbackOriginOverride: feishuServer.origin
        )
        #expect(try await webhookOnly.fetchConversationHistory(for: "oc_hist", limit: 50).isEmpty)
    }

    @Test @MainActor
    func serviceConversationHistoryAppliesPersistedReadStateAndMarksConversationRead() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let queue = SideNoticeQueue()
        let m1 = IMNotificationMessage(
            platform: .messages,
            messageID: "m1",
            sender: "Alice",
            channelID: "chat-a",
            previewText: "One",
            timestamp: Date(timeIntervalSince1970: 100),
            isRead: false
        )
        let m2 = IMNotificationMessage(
            platform: .messages,
            messageID: "m2",
            sender: "Alice",
            channelID: "chat-a",
            previewText: "Two",
            timestamp: Date(timeIntervalSince1970: 200),
            isRead: false
        )
        let other = IMNotificationMessage(
            platform: .messages,
            messageID: "m3",
            sender: "Bob",
            channelID: "chat-b",
            previewText: "Other",
            timestamp: Date(timeIntervalSince1970: 150),
            isRead: false
        )
        let stub = StubIMAdapter(platform: .messages) { _ in [m2, other, m1] }
        let service = IMNotificationService(
            adapters: [.messages: stub],
            noticeQueue: queue,
            readStateDefaults: defaults
        )
        service.setEnabledPlatforms([.messages])
        await service.refreshNow()

        let cached = service.cachedConversationMessages(platform: .messages, channelID: "chat-a")
        #expect(cached.map(\.messageID) == ["m1", "m2"])

        queue.enqueue(IMNotificationService.makeCollapsedNotice(for: m2, privacyMode: true), expiresAfter: nil)
        queue.enqueue(IMNotificationService.makeCollapsedNotice(for: other, privacyMode: true), expiresAfter: nil)
        service.markConversationAsRead(platform: .messages, channelID: "chat-a")
        #expect(!queue.right.contains { $0.id == "im-notification-messages:m2" })
        #expect(queue.right.contains { $0.id == "im-notification-messages:m3" })

        let history = try await service.fetchConversationHistory(platform: .messages, channelID: "chat-a", limit: 50)
        #expect(history.map(\.messageID) == ["m1", "m2"])
        #expect(history.allSatisfy { $0.isRead })
    }

    private actor AsyncGate {
        private var entered = false
        private(set) var callCount = 0
        private var enteredWaiter: CheckedContinuation<Void, Never>?
        private var releaseWaiter: CheckedContinuation<Void, Never>?

        func waitIfFirst() async {
            callCount += 1
            if callCount == 1 {
                entered = true
                enteredWaiter?.resume()
                enteredWaiter = nil
                await withCheckedContinuation { releaseWaiter = $0 }
            }
        }

        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { enteredWaiter = $0 }
        }

        func release() {
            releaseWaiter?.resume()
            releaseWaiter = nil
        }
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

    @Test
    func contactIndexResolvesPhonesEmailsHandlesAmbiguityAndSkipsShortCodes() {
        let avatar = Data([0x89, 0x50, 0x4E, 0x47])
        let index = IMContactIndex(entries: [
            IMContactEntry(
                displayName: "杜易宸",
                phoneNumbers: ["+86 173-8697-1400"],
                emailAddresses: ["Du.YiChen@Example.com"],
                avatarData: avatar
            ),
            IMContactEntry(
                displayName: "Alice US",
                phoneNumbers: ["(555) 123-4567"]
            ),
            IMContactEntry(
                displayName: "Conflict One",
                phoneNumbers: ["+8613800001111"]
            ),
            IMContactEntry(
                displayName: "Conflict Two",
                phoneNumbers: ["13800001111"]
            ),
        ])

        let cnMatch = index.resolve(handle: "17386971400")
        #expect(cnMatch?.displayName == "杜易宸")
        #expect(cnMatch?.avatarData == avatar)
        #expect(index.resolve(handle: "008617386971400")?.displayName == "杜易宸")
        #expect(index.resolve(handle: "tel:+86 173 8697 1400")?.displayName == "杜易宸")
        #expect(index.resolve(handle: "mailto:du.yichen@example.com")?.displayName == "杜易宸")

        #expect(index.resolve(handle: "+15551234567")?.displayName == "Alice US")
        #expect(index.resolve(handle: "95599") == nil)
        #expect(index.resolve(handle: "106933816812720") == nil)
        // Exact phone match takes priority over national suffix; ambiguous identical entries resolve to nil.
        #expect(index.resolve(handle: "13800001111")?.displayName == "Conflict Two")
        #expect(index.resolve(handle: "+8613800001111")?.displayName == "Conflict One")
        let twoAmbiguous = IMContactIndex(entries: [
            IMContactEntry(displayName: "First", phoneNumbers: ["+8613900002222"]),
            IMContactEntry(displayName: "Second", phoneNumbers: ["+8613900002222"]),
        ])
        #expect(twoAmbiguous.resolve(handle: "13900002222") == nil)
    }

    @Test
    func iMessageAdapterResolvesContactsAndSendsDirectRepliesForGroupAndDM() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-guid-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        let schema = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, guid TEXT, chat_identifier TEXT, style INTEGER, display_name TEXT);
        CREATE TABLE message (
            ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, attributedBody BLOB,
            date INTEGER, is_from_me INTEGER, is_read INTEGER, associated_message_type INTEGER, item_type INTEGER, date_retracted INTEGER
        );
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+8617386971400');
        INSERT INTO chat VALUES (10, 'iMessage;-;+8617386971400', '+8617386971400', 45, '');
        INSERT INTO chat VALUES (20, 'iMessage;+;chat999', 'chat999', 43, '群群的聊');
        INSERT INTO message VALUES (1, 'dm-1', 1, '新年快乐', NULL, 800000000000000000, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (2, 'grp-1', 1, '才醒', NULL, 800000000000000100, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (3, 'grp-out', 0, '我刚到', NULL, 800000000000000200, 1, 1, 0, 0, 0);
        INSERT INTO chat_message_join VALUES (10, 1);
        INSERT INTO chat_message_join VALUES (20, 2);
        INSERT INTO chat_message_join VALUES (20, 3);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        #expect(sqlite3_exec(db, schema, nil, nil, &errMsg) == SQLITE_OK)
        sqlite3_free(errMsg)
        sqlite3_close(db)

        let contacts = StubIMContactResolver(entries: [
            IMContactEntry(displayName: "杜易宸", phoneNumbers: ["17386971400"]),
        ])
        let directComposer = RecordingIMessageComposer(shouldSucceed: false, directResult: .sent)
        let adapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: directComposer,
            contactResolver: contacts
        )

        let messages = try await adapter.fetchMessages(limit: 10)
        let dm = try #require(messages.first { $0.messageID == "dm-1" })
        #expect(dm.sender == "杜易宸")
        #expect(dm.senderID == "+8617386971400")
        #expect(dm.conversationTitle == "杜易宸")
        #expect(dm.chatGUID == "iMessage;-;+8617386971400")
        #expect(dm.canReply)
        #expect(!dm.isGroup)

        let groupHistory = try await adapter.fetchConversationHistory(for: "chat999", limit: 20)
        #expect(groupHistory.map(\.messageID) == ["grp-1", "grp-out"])
        #expect(groupHistory[0].sender == "杜易宸")
        #expect(groupHistory[0].isGroup)
        #expect(groupHistory[0].chatGUID == "iMessage;+;chat999")
        #expect(groupHistory[0].canReply)
        #expect(groupHistory[1].isFromMe)
        #expect(groupHistory[1].sender.isEmpty)

        // Direct send succeeds for both group and 1:1 without opening the compose sheet.
        try await adapter.sendReply(to: groupHistory[0], text: "  大家好  ")
        try await adapter.sendReply(to: dm, text: "收到")
        #expect(directComposer.directCalls == [
            .init(chatGUID: "iMessage;+;chat999", body: "大家好"),
            .init(chatGUID: "iMessage;-;+8617386971400", body: "收到"),
        ])
        #expect(directComposer.calls.isEmpty)

        // Automation denial maps explicitly to .permissionRequired(.automation).
        let deniedAdapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: RecordingIMessageComposer(shouldSucceed: true, directResult: .automationDenied),
            contactResolver: contacts
        )
        await #expect(throws: IMNotificationAdapterError.permissionRequired(.automation)) {
            try await deniedAdapter.sendReply(to: groupHistory[0], text: "ping")
        }

        // Group send failure never falls back to a 1:1 compose sheet.
        let failedGroupComposer = RecordingIMessageComposer(shouldSucceed: true, directResult: .failed)
        let failedGroupAdapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: failedGroupComposer,
            contactResolver: contacts
        )
        await #expect(throws: IMNotificationAdapterError.replyComposeFailed) {
            try await failedGroupAdapter.sendReply(to: groupHistory[0], text: "ping")
        }
        #expect(failedGroupComposer.calls.isEmpty)

        // DM direct send failure falls back to the native compose sheet.
        let fallbackDMComposer = RecordingIMessageComposer(shouldSucceed: true, directResult: .failed)
        let fallbackDMAdapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            composer: fallbackDMComposer,
            contactResolver: contacts
        )
        try await fallbackDMAdapter.sendReply(to: dm, text: "hi")
        #expect(fallbackDMComposer.calls == [.init(recipient: "+8617386971400", body: "hi")])
    }

    @Test
    func appleEventOpenApplicationPassesTwoArgumentsWithoutInterpolation() throws {
        let localScript = """
        on run argv
            return (item 1 of argv) & "|" & (item 2 of argv)
        end run
        """
        let script = try #require(NSAppleScript(source: localScript))
        let args = NSAppleEventDescriptor.list()
        args.insert(NSAppleEventDescriptor(string: "iMessage;+;chat-1"), at: 1)
        args.insert(NSAppleEventDescriptor(string: "quote \" \\ line1\nline2"), at: 2)
        let event = NSAppleEventDescriptor(
            eventClass: AEEventClass(kCoreEventClass),
            eventID: AEEventID(kAEOpenApplication),
            targetDescriptor: nil,
            returnID: AEReturnID(kAutoGenerateReturnID),
            transactionID: AETransactionID(kAnyTransactionID)
        )
        event.setParam(args, forKeyword: AEKeyword(keyDirectObject))
        var error: NSDictionary?
        let output = script.executeAppleEvent(event, error: &error)
        #expect(error == nil)
        #expect(output.stringValue == "iMessage;+;chat-1|quote \" \\ line1\nline2")
        #expect(NativeIMessageComposer.sendMessageScriptSource.contains("tell application id \"com.apple.MobileSMS\""))
        #expect(NativeIMessageComposer.sendMessageScriptSource.contains("ends with (\";\" & chatSuffix)"))
        #expect(NativeIMessageComposer.sendMessageScriptSource.contains("set AppleScript's text item delimiters to previousDelimiters"))
    }

    @Test
    func iMessageAdapterSynthesizesUnnamedGroupTitleFromParticipants() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-grptitle-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        let schema = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, guid TEXT, chat_identifier TEXT, style INTEGER, display_name TEXT);
        CREATE TABLE chat_handle_join (chat_id INTEGER, handle_id INTEGER);
        CREATE TABLE message (
            ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, attributedBody BLOB,
            date INTEGER, is_from_me INTEGER, is_read INTEGER, associated_message_type INTEGER, item_type INTEGER, date_retracted INTEGER
        );
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+8617386971400');
        INSERT INTO handle VALUES (2, '+8618209242544');
        INSERT INTO chat VALUES (30, 'iMessage;+;chat-unnamed', 'chat-unnamed', 43, '');
        INSERT INTO chat_handle_join VALUES (30, 1);
        INSERT INTO chat_handle_join VALUES (30, 2);
        INSERT INTO message VALUES (1, 'ug-1', 1, 'Hi team', NULL, 800000000000000000, 0, 0, 0, 0, 0);
        INSERT INTO chat_message_join VALUES (30, 1);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        #expect(sqlite3_exec(db, schema, nil, nil, &errMsg) == SQLITE_OK)
        sqlite3_free(errMsg)
        sqlite3_close(db)

        let contacts = StubIMContactResolver(entries: [
            IMContactEntry(displayName: "杜易宸", phoneNumbers: ["17386971400"]),
            IMContactEntry(displayName: "张天睿", phoneNumbers: ["18209242544"]),
        ])
        let adapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            contactResolver: contacts,
            locale: { Locale(identifier: "zh-Hans") }
        )

        let formatter = ListFormatter()
        formatter.locale = Locale(identifier: "zh-Hans")
        let expected = formatter.string(from: ["杜易宸", "张天睿"])
        let messages = try await adapter.fetchMessages(limit: 10)
        let msg = try #require(messages.first { $0.messageID == "ug-1" })
        #expect(msg.conversationTitle == expected)
        #expect(msg.conversationTitle?.contains("杜易宸") == true)
        #expect(msg.conversationTitle?.contains("张天睿") == true)
    }

    @Test
    func iMessageExpressiveEffectParserMapsAllKnownBubbleAndScreenEffects() {
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.MobileSMS.expressivesend.impact") == .slam)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.MobileSMS.expressivesend.loud") == .loud)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.MobileSMS.expressivesend.gentle") == .gentle)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.MobileSMS.expressivesend.invisibleink") == .invisibleInk)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKEchoEffect") == .echo)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKSpotlightEffect") == .spotlight)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKHappyBirthdayEffect") == .balloons)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKConfettiEffect") == .confetti)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKHeartEffect") == .love)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKLasersEffect") == .lasers)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKFireworksEffect") == .fireworks)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKShootingStarEffect") == .shootingStar)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "com.apple.messages.effect.CKSparklesEffect") == .celebration)
        #expect(IMMessageEffect.from(expressiveSendStyleID: nil) == nil)
        #expect(IMMessageEffect.from(expressiveSendStyleID: "unknown.effect") == nil)
        #expect(!IMMessageEffect.invisibleInk.isScreenEffect)
        #expect(!IMMessageEffect.slam.isScreenEffect)
        #expect(IMMessageEffect.fireworks.isScreenEffect)
        #expect(IMMessageEffect.confetti.isScreenEffect)
    }

    @Test
    func iMessageAdapterParsesExpressiveEffectsAndComputesKnownSenderFromContactsAndReplies() async throws {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-im-fx-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let dbURL = tempDir.appendingPathComponent("chat.db")
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(dbURL.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        let schema = """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, guid TEXT, chat_identifier TEXT, style INTEGER, display_name TEXT);
        CREATE TABLE message (
            ROWID INTEGER PRIMARY KEY, guid TEXT, handle_id INTEGER, text TEXT, attributedBody BLOB,
            date INTEGER, is_from_me INTEGER, is_read INTEGER, associated_message_type INTEGER, item_type INTEGER,
            date_retracted INTEGER, expressive_send_style_id TEXT
        );
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+8617386971400');
        INSERT INTO handle VALUES (2, '95599');
        INSERT INTO handle VALUES (3, '+8613911112222');
        INSERT INTO chat VALUES (10, 'iMessage;-;+8617386971400', '+8617386971400', 45, '');
        INSERT INTO chat VALUES (20, 'SMS;-;95599', '95599', 45, '');
        INSERT INTO chat VALUES (30, 'iMessage;-;+8613911112222', '+8613911112222', 45, '');
        INSERT INTO message VALUES (1, 'fx-contact', 1, '新年快乐', NULL, 800000000000000000, 0, 0, 0, 0, 0, 'com.apple.messages.effect.CKFireworksEffect');
        INSERT INTO message VALUES (2, 'fx-unknown', 2, '验证码 1234', NULL, 800000000000000100, 0, 0, 0, 0, 0, '');
        INSERT INTO message VALUES (3, 'fx-replied-in', 3, '在吗', NULL, 800000000000000200, 0, 0, 0, 0, 0, 'com.apple.MobileSMS.expressivesend.invisibleink');
        INSERT INTO message VALUES (4, 'fx-replied-out', 0, '在的', NULL, 800000000000000300, 1, 1, 0, 0, 0, NULL);
        INSERT INTO chat_message_join VALUES (10, 1);
        INSERT INTO chat_message_join VALUES (20, 2);
        INSERT INTO chat_message_join VALUES (30, 3);
        INSERT INTO chat_message_join VALUES (30, 4);
        """
        var errMsg: UnsafeMutablePointer<CChar>?
        #expect(sqlite3_exec(db, schema, nil, nil, &errMsg) == SQLITE_OK)
        sqlite3_free(errMsg)
        sqlite3_close(db)

        let contacts = StubIMContactResolver(entries: [
            IMContactEntry(displayName: "杜易宸", phoneNumbers: ["17386971400"]),
        ])
        let adapter = IMessageAdapter(
            databaseURL: dbURL,
            isEnabled: { true },
            permissionStatus: { .granted },
            contactResolver: contacts
        )
        let fetched = try await adapter.fetchMessages(limit: 20)
        let byID = Dictionary(uniqueKeysWithValues: fetched.map { ($0.messageID, $0) })

        #expect(byID["fx-contact"]?.isKnownSender == true)
        #expect(byID["fx-contact"]?.expressiveEffect == .fireworks)
        #expect(byID["fx-unknown"]?.isKnownSender == false)
        #expect(byID["fx-unknown"]?.expressiveEffect == nil)
        #expect(byID["fx-replied-in"]?.isKnownSender == true)
        #expect(byID["fx-replied-in"]?.expressiveEffect == .invisibleInk)
    }

    @Test @MainActor
    func serviceFiltersConversationsByCategoryAndPersistsDeleteRestoreAndNewMessageReappearance() async throws {
        let suite = UUID().uuidString
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let knownUnread = IMNotificationMessage(
            platform: .messages,
            messageID: "k1",
            sender: "杜易宸",
            channelID: "chat-known",
            previewText: "Hello",
            timestamp: Date(timeIntervalSince1970: 100),
            isRead: false,
            isKnownSender: true
        )
        let unknownRead = IMNotificationMessage(
            platform: .messages,
            messageID: "u1",
            sender: "95599",
            channelID: "chat-unknown",
            previewText: "Bank notice",
            timestamp: Date(timeIntervalSince1970: 200),
            isRead: true,
            isKnownSender: false
        )
        let stub = StubIMAdapter(platform: .messages) { _ in [knownUnread, unknownRead] }
        let service = IMNotificationService(
            adapters: [.messages: stub],
            readStateDefaults: defaults,
            now: { Date(timeIntervalSince1970: 500) }
        )
        service.setEnabledPlatforms([.messages])
        await service.refreshNow(force: true)

        let grouped = IMNotificationService.groupConversations(from: service.messages)
        #expect(IMNotificationService.filterConversations(grouped, category: .all).count == 2)
        #expect(IMNotificationService.filterConversations(grouped, category: .knownSenders).map(\.channelID) == ["chat-known"])
        #expect(IMNotificationService.filterConversations(grouped, category: .unknownSenders).map(\.channelID) == ["chat-unknown"])
        #expect(IMNotificationService.filterConversations(grouped, category: .unread).map(\.channelID) == ["chat-known"])
        #expect(IMNotificationService.filterConversations(grouped, category: .recentlyDeleted).isEmpty)

        // Delete unknown conversation; verify it moves to recently deleted and survives restart.
        let target = try #require(grouped.first { $0.channelID == "chat-unknown" })
        service.deleteConversation(target)
        #expect(service.messages.map(\.channelID) == ["chat-known"])
        #expect(service.deletedConversations.map(\.channelID) == ["chat-unknown"])

        let restarted = IMNotificationService(
            adapters: [.messages: stub],
            readStateDefaults: defaults,
            now: { Date(timeIntervalSince1970: 600) }
        )
        restarted.setEnabledPlatforms([.messages])
        await restarted.refreshNow(force: true)
        #expect(restarted.messages.map(\.channelID) == ["chat-known"])
        #expect(restarted.deletedConversations.map(\.channelID) == ["chat-unknown"])

        // A newer message in the deleted conversation resurfaces while older messages remain hidden.
        let newerUnknown = IMNotificationMessage(
            platform: .messages,
            messageID: "u2",
            sender: "95599",
            channelID: "chat-unknown",
            previewText: "New bank notice",
            timestamp: Date(timeIntervalSince1970: 250),
            isRead: false,
            isKnownSender: false
        )
        let newerStub = StubIMAdapter(platform: .messages) { _ in [knownUnread, unknownRead, newerUnknown] }
        let resurfacedService = IMNotificationService(
            adapters: [.messages: newerStub],
            readStateDefaults: defaults,
            now: { Date(timeIntervalSince1970: 700) }
        )
        resurfacedService.setEnabledPlatforms([.messages])
        await resurfacedService.refreshNow(force: true)
        #expect(resurfacedService.messages.filter { $0.channelID == "chat-unknown" }.map(\.messageID) == ["u2"])
        #expect(resurfacedService.deletedConversations.isEmpty)

        // Restore brings back older messages when cutoff is removed.
        let knownTarget = try #require(IMNotificationService.groupConversations(from: resurfacedService.messages).first { $0.channelID == "chat-known" })
        resurfacedService.deleteConversation(knownTarget)
        #expect(resurfacedService.deletedConversations.map(\.channelID) == ["chat-known"])
        resurfacedService.restoreDeletedConversation(key: knownTarget.id)
        await resurfacedService.refreshNow(force: true)
        #expect(resurfacedService.deletedConversations.isEmpty)
        #expect(resurfacedService.messages.contains { $0.messageID == "k1" })

        // Permanent deletion hides from Recently Deleted while keeping cutoff active.
        resurfacedService.deleteConversation(knownTarget)
        resurfacedService.permanentlyDeleteConversation(key: knownTarget.id)
        #expect(resurfacedService.deletedConversations.isEmpty)
        await resurfacedService.refreshNow(force: true)
        #expect(!resurfacedService.messages.contains { $0.messageID == "k1" })
    }

    private static func makeTypedStreamFixture(text: String, mutable: Bool = false, extraHeaderBytes: Int = 0) -> Data {
        var bytes: [UInt8] = [0x04, 0x0B] + Array("streamtyped".utf8)
        bytes.append(contentsOf: [0x81, 0xE8, 0x03, 0x84, 0x01, 0x40, 0x84, 0x84, 0x84])
        if mutable {
            bytes.append(0x0F)
            bytes.append(contentsOf: Array("NSMutableString".utf8))
            bytes.append(contentsOf: [0x01, 0x84, 0x84])
        }
        bytes.append(0x08)
        bytes.append(contentsOf: Array("NSString".utf8))
        if extraHeaderBytes > 0 {
            bytes.append(contentsOf: Array(repeating: 0x84, count: extraHeaderBytes))
        }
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
        walMode: Bool = false,
        includeExtendedCases: Bool = false,
        attributedBodyRows: [(guid: String, blob: Data, date: Int64)] = []
    ) throws {
        var db: OpaquePointer?
        #expect(sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK)
        defer { sqlite3_close(db) }

        var sql = ""
        if walMode {
            sql += "PRAGMA journal_mode=WAL;\n"
        }
        sql += """
        CREATE TABLE handle (ROWID INTEGER PRIMARY KEY, id TEXT);
        CREATE TABLE chat (ROWID INTEGER PRIMARY KEY, chat_identifier TEXT, style INTEGER, display_name TEXT);
        CREATE TABLE message (
            ROWID INTEGER PRIMARY KEY,
            guid TEXT,
            handle_id INTEGER,
            text TEXT,
            attributedBody BLOB,
            date INTEGER,
            is_from_me INTEGER,
            is_read INTEGER,
            associated_message_type INTEGER,
            item_type INTEGER,
            date_retracted INTEGER
        );
        CREATE TABLE chat_message_join (chat_id INTEGER, message_id INTEGER);
        INSERT INTO handle VALUES (1, '+15550001111');
        INSERT INTO chat VALUES (10, 'chat-alpha', 45, '');
        INSERT INTO chat VALUES (20, 'chat-group', 43, 'Engineering');
        INSERT INTO message VALUES (1, 'g-out', 1, 'Outgoing ignored', NULL, 800000000000000000, 1, 1, 0, 0, 0);
        INSERT INTO message VALUES (2, 'g-ns', 1, 'Hello from nanoseconds', NULL, 800000000000000000, 0, 0, 0, 0, 0);
        INSERT INTO message VALUES (3, 'g-sec', 1, 'Older seconds message', NULL, 700000000, 0, 1, 0, 0, 0);
        INSERT INTO chat_message_join VALUES (10, 2);
        INSERT INTO chat_message_join VALUES (10, 3);
        """
        if includeExtendedCases {
            sql += """
            INSERT INTO message VALUES (4, 'g-tapback', 1, 'Liked your message', NULL, 800000000000000100, 0, 0, 2000, 0, 0);
            INSERT INTO message VALUES (5, 'g-system', 1, 'Renamed group', NULL, 800000000000000200, 0, 0, 0, 1, 0);
            INSERT INTO message VALUES (6, 'g-retracted', 1, 'Unsent text', NULL, 800000000000000300, 0, 0, 0, 0, 800000000000000301);
            INSERT INTO message VALUES (7, 'g-group', 1, 'Group message', NULL, 800000000000000400, 0, 0, 0, 0, 0);
            INSERT INTO message VALUES (8, 'g-empty-handle', 0, 'No handle sender', NULL, 800000000000000500, 0, 0, 0, 0, 0);
            INSERT INTO message VALUES (9, 'g-attach-mixed', 1, '\u{FFFC}Check this photo', NULL, 800000000000000600, 0, 0, 0, 0, 0);
            INSERT INTO message VALUES (10, 'g-attach-only', 1, '\u{FFFC}', NULL, 800000000000000700, 0, 0, 0, 0, 0);
            INSERT INTO chat_message_join VALUES (20, 7);
            INSERT INTO chat_message_join VALUES (10, 8);
            INSERT INTO chat_message_join VALUES (10, 9);
            INSERT INTO chat_message_join VALUES (10, 10);
            """
        }
        var errMsg: UnsafeMutablePointer<CChar>?
        let status = sqlite3_exec(db, sql, nil, nil, &errMsg)
        defer { sqlite3_free(errMsg) }
        #expect(status == SQLITE_OK)

        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        for (offset, row) in attributedBodyRows.enumerated() {
            let rowID = Int32(20 + offset)
            var stmt: OpaquePointer?
            #expect(sqlite3_prepare_v2(db, "INSERT INTO message VALUES (?, ?, 1, NULL, ?, ?, 0, 0, 0, 0, 0)", -1, &stmt, nil) == SQLITE_OK)
            defer { sqlite3_finalize(stmt) }
            sqlite3_bind_int(stmt, 1, rowID)
            sqlite3_bind_text(stmt, 2, row.guid, -1, transient)
            _ = row.blob.withUnsafeBytes { raw in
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
