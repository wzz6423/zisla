import Foundation
import SQLite3
import Testing
@testable import ZislaCore

struct LiveActivityTests {
    private let baseDate = Date(timeIntervalSince1970: 1_800_000_000)

    @Test
    func decodesMinimalAndFullPayloadsWithSafeDefaults() throws {
        let minimal = Data("""
        {"schemaVersion":1,"id":"build-1","source":"ci","title":"Build","value":"72%"}
        """.utf8)
        let decoded = try LiveActivityPayload.decode(data: minimal)
        #expect(decoded.schemaVersion == 1)
        #expect(decoded.id == "build-1")
        #expect(decoded.source == "ci")
        #expect(decoded.title == "Build")
        #expect(decoded.value == "72%")
        #expect(decoded.tone == .info)
        #expect(decoded.priority == 0)
        #expect(decoded.showInCollapsed == false)
        #expect(decoded.progress == nil)
        #expect(decoded.actionURL == nil)

        let full = Data("""
        {
          "schemaVersion": 1,
          "id": "deploy.prod-2",
          "source": "github-actions",
          "title": "Deploy",
          "subtitle": "us-east-1",
          "value": "Rolling",
          "symbol": "shippingbox.fill",
          "progress": 0.45,
          "tone": "success",
          "ttlSeconds": 300,
          "priority": 10,
          "showInCollapsed": true,
          "actionURL": "zisla://dashboard"
        }
        """.utf8)
        let rich = try LiveActivityPayload.decode(data: full)
        #expect(rich.progress == 0.45)
        #expect(rich.tone == .success)
        #expect(rich.ttlSeconds == 300)
        #expect(rich.priority == 10)
        #expect(rich.showInCollapsed)
        #expect(rich.validatedActionURL?.scheme == "zisla")
    }

    @Test
    func rejectsOversizedMalformedAndUnsafePayloads() {
        let oversized = Data(repeating: 0x20, count: LiveActivityPayload.maximumPayloadBytes + 1)
        #expect(throws: LiveActivityValidationError.payloadTooLarge) {
            try LiveActivityPayload.decode(data: oversized)
        }
        #expect(throws: LiveActivityValidationError.invalidJSON) {
            try LiveActivityPayload.decode(data: Data("{".utf8))
        }

        let badVersion = Data(#"{"schemaVersion":2,"id":"a","source":"ci","title":"T","value":"V"}"#.utf8)
        #expect(throws: LiveActivityValidationError.unsupportedSchemaVersion(2)) {
            try LiveActivityPayload.decode(data: badVersion)
        }

        let invalidPayloads: [LiveActivityPayload] = [
            LiveActivityPayload(id: "../etc", source: "ci", title: "T", value: "V"),
            LiveActivityPayload(id: "bad id", source: "ci", title: "T", value: "V"),
            LiveActivityPayload(id: String(repeating: "a", count: 65), source: "ci", title: "T", value: "V"),
            LiveActivityPayload(id: "ok", source: "ci\nbad", title: "T", value: "V"),
            LiveActivityPayload(id: "ok", source: "ci", title: "T\u{202E}spoof", value: "V"),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", subtitle: "bad\u{0007}", value: "V"),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "   "),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", symbol: "../bad"),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", symbol: ".leading"),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", progress: -0.01),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", progress: 1.01),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", progress: .nan),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", progress: .infinity),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", ttlSeconds: 0),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", ttlSeconds: 604_801),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", priority: -1_001),
            LiveActivityPayload(id: "ok", source: "ci", title: "T", value: "V", priority: 1_001),
        ]
        for payload in invalidPayloads {
            #expect(throws: LiveActivityValidationError.self, "Expected rejection for \(payload.id)") {
                try payload.validate()
            }
        }
    }

    @Test
    func enforcesStrictActionURLAllowlist() {
        let allowed = [
            "https://github.com/example/repo/actions",
            "http://127.0.0.1:8080/status",
            "zisla://home",
            "zisla://dashboard",
            "zisla://settings/plugins",
        ]
        for raw in allowed {
            #expect(LiveActivityPayload.validatedActionURL(raw) != nil, "Expected allow for \(raw)")
        }

        let rejected = [
            "javascript:alert(1)",
            "file:///etc/passwd",
            "data:text/html,<script>alert(1)</script>",
            "ssh://host",
            "https://user:pass@example.com",
            "https://example.com\\evil",
            "https://example.com/a b",
            "https://example.com/%2e%2e/secret",
            "https://example.com:70000/",
            "zisla://exec/whoami",
            "zisla://home:80/test",
            "zisla://settings/../secrets",
            "https://example.com/\u{202E}spoof",
        ]
        for raw in rejected {
            #expect(LiveActivityPayload.validatedActionURL(raw) == nil, "Expected reject for \(raw)")
        }
    }

    @Test
    func fuzzesRequestDecoderWithSeededCorruptCorpusWithinBudget() {
        var seed: UInt64 = 0x5A15_1A01
        let samples = [
            #"{"command":"push","payload":{"schemaVersion":1,"id":"a","source":"s","title":"t","value":"v"}}"#,
            #"{"command":"push"}"#,
            #"{"command":"update","id":"other","payload":{"schemaVersion":1,"id":"a","source":"s","title":"t","value":"v"}}"#,
            #"{"command":"remove","id":"../bad"}"#,
            #"{"command":"remove"}"#,
            #"{"command":"exec","id":"ls"}"#,
        ]
        for raw in samples.dropFirst() {
            #expect(throws: LiveActivityValidationError.self) {
                try LiveActivityRequest.decode(data: Data(raw.utf8))
            }
        }
        let valid = try? LiveActivityRequest.decode(data: Data(samples[0].utf8))
        #expect(valid?.command == .push)

        let baseBytes = Array(samples[0].utf8)
        for _ in 0..<64 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            var mutated = baseBytes
            let index = Int(seed % UInt64(mutated.count))
            mutated[index] = UInt8(truncatingIfNeeded: seed >> 16)
            // Must terminate safely with either a valid request or a typed validation error.
            do {
                let request = try LiveActivityRequest.decode(data: Data(mutated))
                #expect(throws: Never.self) { try request.validate() }
            } catch let error as LiveActivityValidationError {
                #expect(!error.description.isEmpty)
            } catch {
                Issue.record("Unexpected error type: \(error)")
            }
        }
    }

    @Test
    func parsesLiveActivityCLICommandsAndRejectsUnsafeOptions() throws {
        let push = try CLIParser.parse(arguments: [
            "live-activity", "push",
            "--id", "ci-42",
            "--source", "github",
            "--title", "Build",
            "--subtitle", "macOS",
            "--value", "80%",
            "--symbol", "hammer.fill",
            "--progress", "0.8",
            "--tone", "warning",
            "--ttl", "120",
            "--priority", "5",
            "--show-in-collapsed",
            "--action-url", "https://github.com/example/repo",
        ])
        guard case let .liveActivity(.push(payload)) = push else {
            Issue.record("Expected live-activity push")
            return
        }
        #expect(payload.id == "ci-42")
        #expect(payload.progress == 0.8)
        #expect(payload.tone == .warning)
        #expect(payload.ttlSeconds == 120)
        #expect(payload.priority == 5)
        #expect(payload.showInCollapsed)

        guard case .liveActivity(.list) = try CLIParser.parse(arguments: ["live-activity", "list"]),
              case .liveActivity(.remove(id: "ci-42")) = try CLIParser.parse(arguments: ["live-activity", "remove", "--id", "ci-42"]),
              case .liveActivity(.update) = try CLIParser.parse(arguments: [
                  "live-activity", "update", "--id=ci-42", "--source=ci", "--title=Build", "--value=Done", "--show-in-collapsed=false",
              ])
        else {
            Issue.record("Expected list/remove/update live-activity commands")
            return
        }

        let invalidArgs: [[String]] = [
            ["live-activity"],
            ["live-activity", "bogus"],
            ["live-activity", "push", "--id=../x", "--source=ci", "--title=T", "--value=V"],
            ["live-activity", "push", "--id=ok", "--source=ci", "--title=T", "--value=V", "--progress=1.5"],
            ["live-activity", "push", "--id=ok", "--source=ci", "--title=T", "--value=V", "--tone=rainbow"],
            ["live-activity", "push", "--id=ok", "--source=ci", "--title=T", "--value=V", "--ttl=0"],
            ["live-activity", "push", "--id=ok", "--source=ci", "--title=T", "--value=V", "--priority=9999"],
            ["live-activity", "push", "--id=ok", "--source=ci", "--title=T", "--value=V", "--action-url=javascript:alert(1)"],
            ["live-activity", "list", "--id=extra"],
        ]
        for args in invalidArgs {
            #expect(throws: CLIParseError.self, "Expected CLI error for \(args)") {
                try CLIParser.parse(arguments: args)
            }
        }
    }

    @Test
    func persistsLiveActivitiesWithTTLCapacitySortingAndCorruptRowIsolation() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-la-repo-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let repository = AIStateRepository(directoryURL: dir)

        let low = LiveActivityPayload(id: "low", source: "ci", title: "Low", value: "1", priority: 1)
        let high = LiveActivityPayload(id: "high", source: "ci", title: "High", value: "2", ttlSeconds: 5, priority: 10)
        let missingUpdate = LiveActivityPayload(id: "missing", source: "ci", title: "Missing", value: "0")

        #expect(try repository.updateLiveActivity(missingUpdate, at: baseDate) == nil)
        _ = try repository.pushLiveActivity(low, at: baseDate)
        _ = try repository.pushLiveActivity(high, at: baseDate)
        #expect(try repository.loadLiveActivities(at: baseDate).map(\.id) == ["high", "low"])

        // Inject malformed and mismatched rows; healthy rows must remain readable.
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        try #require(sqlite3_open_v2(repository.databaseURL.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        let sql = """
        INSERT INTO live_activities(id, payload) VALUES
            ('bad-json', CAST('{' AS BLOB)),
            ('oversize', zeroblob(20000)),
            ('wrong-id', CAST('{"payload":{"schemaVersion":1,"id":"other","source":"ci","title":"T","value":"V"},"updatedAt":1}' AS BLOB));
        """
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        #expect(try repository.loadLiveActivities(at: baseDate).map(\.id) == ["high", "low"])

        // After TTL expiry, `high` disappears automatically.
        #expect(try repository.loadLiveActivities(at: baseDate.addingTimeInterval(5)).map(\.id) == ["low"])
        #expect(try repository.removeLiveActivity(id: "low"))
        #expect(try !repository.removeLiveActivity(id: "low"))
    }
}
