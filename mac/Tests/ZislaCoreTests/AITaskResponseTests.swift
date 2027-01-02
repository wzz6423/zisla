import Foundation
import SQLite3
import Testing
@testable import ZislaCore

struct AITaskResponseTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test
    func settingsDefaultToOffAndRoundTripExplicitChoices() throws {
        let legacy = try JSONDecoder().decode(FeatureSettings.self, from: Data("{}".utf8))
        #expect(!legacy.aiTaskInlineInteractionEnabled)

        var enabled = FeatureSettings.default
        enabled.aiTaskInlineInteractionEnabled = true
        let decodedEnabled = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(enabled))
        #expect(decodedEnabled.aiTaskInlineInteractionEnabled)

        enabled.aiTaskInlineInteractionEnabled = false
        let decodedDisabled = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(enabled))
        #expect(!decodedDisabled.aiTaskInlineInteractionEnabled)
    }

    @Test
    func validatesDecisionMessageAndTaskIDBoundaries() {
        let allow = AITaskResponse(taskID: "gemini-session-abc", provider: .gemini, decision: .allow, message: "  ok \n", createdAt: start)
        #expect(allow.isValid)
        #expect(allow.message == "ok")

        let denyNoMessage = AITaskResponse(taskID: "task-1", provider: .claude, decision: .deny, message: "   \n\t ", createdAt: start)
        #expect(denyNoMessage.isValid)
        #expect(denyNoMessage.message == nil)

        let reply = AITaskResponse(taskID: "task-1", provider: .codex, decision: .reply, message: "Use option 2\nplease\tnow", createdAt: start)
        #expect(reply.isValid)

        let emptyReply = AITaskResponse(taskID: "task-1", provider: .codex, decision: .reply, message: "   \n ", createdAt: start)
        #expect(!emptyReply.isValid)

        let maxTaskID = String(repeating: "a", count: AITaskResponse.maximumTaskIDBytes)
        #expect(AITaskResponse.isValidTaskID(maxTaskID))
        #expect(!AITaskResponse.isValidTaskID(maxTaskID + "b"))
        #expect(!AITaskResponse.isValidTaskID(""))
        #expect(!AITaskResponse.isValidTaskID(" leading"))
        #expect(!AITaskResponse.isValidTaskID("line1\nline2"))
        #expect(!AITaskResponse.isValidTaskID("ctrl\u{0007}"))
        #expect(!AITaskResponse.isValidTaskID("bidi\u{202E}id"))
        #expect(!AITaskResponse.isValidTaskID("bidi\u{2066}id"))

        let maxMessage = String(repeating: "a", count: AITaskResponse.maximumMessageBytes)
        #expect(AITaskResponse.isValidMessage(maxMessage))
        #expect(!AITaskResponse.isValidMessage(maxMessage + "b"))
        #expect(!AITaskResponse.isValidMessage("bad\u{0000}byte"))
        #expect(!AITaskResponse.isValidMessage("spoof\u{202E}text"))
        #expect(!AITaskResponse.isValidMessage("spoof\u{2066}text"))
    }

    @Test
    func parsesResponseHookSubcommandsAndFlagVariants() throws {
        guard case let .responsePoll(taskID, provider, since, consume) = try CLIParser.parse(arguments: [
            "response-poll", "--id", "gemini-session-1", "--provider", "gemini-cli",
            "--since", "1800000000", "--consume",
        ]) else {
            Issue.record("Expected response-poll command")
            return
        }
        #expect(taskID == "gemini-session-1")
        #expect(provider == .gemini)
        #expect(since == Date(timeIntervalSince1970: 1_800_000_000))
        #expect(consume)

        guard case .responsePoll(nil, nil, nil, false) = try CLIParser.parse(arguments: [
            "response-poll", "--consume=false",
        ]) else {
            Issue.record("Expected --consume=false to disable consume")
            return
        }

        guard case .responsePoll(nil, nil, nil, false) = try CLIParser.parse(arguments: [
            "response-poll", "--consume", "false",
        ]) else {
            Issue.record("Expected --consume false to disable consume")
            return
        }

        guard case .responseWait(taskID: "task-1", provider: nil, timeoutSeconds: AITaskResponse.defaultWaitTimeoutSeconds, since: nil)
            = try CLIParser.parse(arguments: ["response-wait", "--id", "task-1"])
        else {
            Issue.record("Expected default timeout for response-wait")
            return
        }

        guard case .responseWait(taskID: nil, provider: .cursor, timeoutSeconds: 90, since: nil)
            = try CLIParser.parse(arguments: ["response-wait", "--provider", "cursor", "--timeout", "90"])
        else {
            Issue.record("Expected provider-only response-wait for hashed IDE task IDs")
            return
        }

        guard case .responseWait(taskID: "task-1", provider: .orca, timeoutSeconds: 1, since: _)
            = try CLIParser.parse(arguments: ["response-wait", "--id=task-1", "--provider=orca", "--timeout=1", "--since=10"])
        else {
            Issue.record("Expected lower timeout boundary with id and provider")
            return
        }

        guard case .responseWait(taskID: "task-1", provider: nil, timeoutSeconds: 3_600, since: nil)
            = try CLIParser.parse(arguments: ["response-wait", "--id=task-1", "--timeout=3600"])
        else {
            Issue.record("Expected upper timeout boundary")
            return
        }

        guard case .responseClear(taskID: nil, provider: nil) = try CLIParser.parse(arguments: ["response-clear"]),
              case .responseClear(taskID: "task-1", provider: nil) = try CLIParser.parse(arguments: ["response-clear", "--id", "task-1"]),
              case .responseClear(taskID: nil, provider: .cursor) = try CLIParser.parse(arguments: ["response-clear", "--provider", "cursor"])
        else {
            Issue.record("Expected response-clear variants")
            return
        }

        // `--consume` is not a flag on `update`, so `--detail --consume` must stay a literal detail value.
        guard case let .update(task) = try CLIParser.parse(arguments: [
            "update", "--id", "u1", "--provider", "gemini", "--title", "T", "--detail", "--consume",
        ]) else {
            Issue.record("Expected update command to accept --consume as --detail value")
            return
        }
        #expect(task.detail == "--consume")
    }

    @Test(arguments: [
        ["response-wait"],
        ["response-wait", "--timeout", "10"],
        ["response-wait", "--provider", "unknown-ai"],
        ["response-wait", "--id", "t", "--timeout", "0"],
        ["response-wait", "--id", "t", "--timeout", "3601"],
        ["response-wait", "--id", "t", "--timeout", "abc"],
        ["response-wait", "--id", "t", "--since", "-1"],
        ["response-wait", "--id", "t", "--since", "NaN"],
        ["response-poll", "--id", "bad\nid"],
        ["response-poll", "--provider", "unknown-ai"],
        ["response-poll", "--id", "a", "--id", "b"],
        ["response-poll", "--since", "-5"],
        ["response-poll", "--consume=maybe"],
        ["response-clear", "--id", "bidi\u{202E}"],
        ["response-clear", "--provider", "unknown-ai"],
    ])
    func rejectsInvalidResponseCLIArguments(_ arguments: [String]) {
        #expect(throws: CLIParseError.self) {
            try CLIParser.parse(arguments: arguments)
        }
    }

    @Test
    func upgradesLegacyDatabaseAndKeepsResponsesSeparateFromTasks() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let task = AIProgressTask(id: "t1", provider: .gemini, title: "Gemini", progress: nil, status: .blocked, updatedAt: start)
        try repo.upsert(task)
        try repo.recordUsage(AIUsageSample(provider: .gemini, timestamp: start, inputTokens: 12, outputTokens: 3))
        let card = ScriptStatusCard(id: "c1", title: "CI", value: "ok")
        try repo.upsertScriptStatusCard(card, at: start)
        try repo.enqueueNotice(IslandNotice(title: "Notice", kind: .info, side: .right, createdAt: start))
        let before = try repo.load()

        try runSQL("DROP TABLE task_responses", in: repo)

        let reopened = AIStateRepository(directoryURL: repo.directoryURL)
        #expect(try reopened.loadTaskResponses().isEmpty)

        let response = AITaskResponse(id: "r1", taskID: task.id, provider: .gemini, decision: .allow, message: "Go", createdAt: start)
        try reopened.enqueueTaskResponse(response)
        try reopened.clearTasks()

        #expect(try reopened.load().usageSamples == before.usageSamples)
        #expect(try reopened.load().notices == before.notices)
        #expect(try reopened.loadScriptStatusCards(at: start) == [card])
        #expect(try reopened.loadTaskResponses() == [response])
    }

    @Test
    func queuesFiltersAndConsumesResponsesInFIFOOrder() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let r1 = AITaskResponse(id: "r1", taskID: "t1", provider: .gemini, decision: .allow, createdAt: start)
        let r2 = AITaskResponse(id: "r2", taskID: "t2", provider: .claude, decision: .deny, createdAt: start.addingTimeInterval(5))
        let r3 = AITaskResponse(id: "r3", taskID: "t1", provider: .gemini, decision: .reply, message: "Retry", createdAt: start.addingTimeInterval(10))
        try repo.enqueueTaskResponse(r1)
        try repo.enqueueTaskResponse(r2)
        try repo.enqueueTaskResponse(r3)

        #expect(try repo.loadTaskResponses(consume: false) == [r1, r2, r3])
        #expect(try repo.loadTaskResponses(taskID: "t1", since: start.addingTimeInterval(5)) == [r3])
        #expect(try repo.loadTaskResponses(provider: .claude) == [r2])

        #expect(try repo.takeNextTaskResponse(taskID: "t1") == r1)
        #expect(try repo.loadTaskResponses(taskID: "t1", consume: true) == [r3])
        #expect(try repo.loadTaskResponses(taskID: "t1").isEmpty)
        #expect(try repo.loadTaskResponses() == [r2])

        #expect(try repo.clearTaskResponses(taskID: "t2") == 1)
        #expect(try repo.loadTaskResponses().isEmpty)
    }

    @Test
    func concurrentConsumersReceiveEachResponseExactlyOnce() async throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let response = AITaskResponse(id: "race-1", taskID: "race", provider: .gemini, decision: .allow, createdAt: start)
        try repo.enqueueTaskResponse(response)

        let results = await withTaskGroup(of: AITaskResponse?.self) { group in
            for _ in 0..<2 {
                group.addTask {
                    try? repo.takeNextTaskResponse(taskID: "race")
                }
            }
            var collected: [AITaskResponse?] = []
            for await item in group { collected.append(item) }
            return collected
        }
        let winners = results.compactMap { $0 }
        #expect(winners == [response])
        #expect(try repo.loadTaskResponses(taskID: "race").isEmpty)
    }

    @Test
    func capsQueueAtNewestMaximumCount() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        for index in 0..<(AITaskResponse.maximumCount + 12) {
            try repo.enqueueTaskResponse(AITaskResponse(
                id: "cap-\(index)",
                taskID: "t1",
                provider: .gemini,
                decision: .allow,
                createdAt: start.addingTimeInterval(TimeInterval(index))
            ))
        }
        let remaining = try repo.loadTaskResponses()
        #expect(remaining.count == AITaskResponse.maximumCount)
        #expect(remaining.first?.id == "cap-12")
        #expect(remaining.last?.id == "cap-\(AITaskResponse.maximumCount + 11)")
    }

    @Test
    func skipsCorruptAndTamperedRowsWithoutHidingHealthyResponses() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let healthy = AITaskResponse(id: "ok", taskID: "t1", provider: .gemini, decision: .allow, createdAt: start)
        let invalid = AITaskResponse(id: "bad", taskID: "t1", provider: .gemini, decision: .reply, message: "   ", createdAt: start)
        #expect(throws: AIStateRepositoryError.corruptedState) {
            try repo.enqueueTaskResponse(invalid)
        }
        try repo.enqueueTaskResponse(healthy)

        try runSQL("""
        INSERT INTO task_responses(id, task_id, provider, created_at, payload) VALUES
            ('malformed', 't1', 'gemini', 1800000000, CAST('{' AS BLOB)),
            ('oversize', 't1', 'gemini', 1800000000, zeroblob(10000)),
            ('wrong-task', 't1', 'gemini', 1800000000, CAST('{"id":"wrong-task","taskID":"other","provider":"gemini","decision":"allow","createdAt":0}' AS BLOB)),
            ('wrong-provider', 't1', 'gemini', 1800000000, CAST('{"id":"wrong-provider","taskID":"t1","provider":"claude","decision":"allow","createdAt":0}' AS BLOB)),
            ('bidi', 't1', 'gemini', 1800000000, CAST('{"id":"bidi","taskID":"t1","provider":"gemini","decision":"reply","message":"\\u202espoof","createdAt":0}' AS BLOB))
        """, in: repo)

        #expect(try repo.loadTaskResponses(taskID: "t1") == [healthy])
    }

    @Test
    func waitForTaskResponseHonorsSinceArrivalAndTimeoutDeterministically() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let old = AITaskResponse(id: "old", taskID: "t1", provider: .gemini, decision: .deny, createdAt: start.addingTimeInterval(-10))
        try repo.enqueueTaskResponse(old)

        var current = start
        var sleeps = 0
        let delayed = AITaskResponse(id: "fresh", taskID: "t1", provider: .gemini, decision: .allow, createdAt: start.addingTimeInterval(2))
        let found = try repo.waitForTaskResponse(
            taskID: "t1",
            since: start,
            timeout: 10,
            pollInterval: 1,
            sleep: { interval in
                sleeps += 1
                current = current.addingTimeInterval(interval)
                if sleeps == 2 {
                    try? repo.enqueueTaskResponse(delayed)
                }
            },
            now: { current }
        )
        #expect(found == delayed)
        #expect(sleeps == 2)
        // Old response before `since` remains untouched.
        #expect(try repo.loadTaskResponses(taskID: "t1") == [old])

        current = start
        var timeoutSleeps = 0
        let timedOut = try repo.waitForTaskResponse(
            taskID: "t1",
            since: start,
            timeout: 3,
            pollInterval: 1,
            sleep: { interval in
                timeoutSleeps += 1
                current = current.addingTimeInterval(interval)
            },
            now: { current }
        )
        #expect(timedOut == nil)
        #expect(timeoutSleeps == 3)

        #expect(throws: AIStateRepositoryError.corruptedState) {
            try repo.waitForTaskResponse(taskID: "bad\nid", timeout: 1)
        }
        #expect(throws: AIStateRepositoryError.corruptedState) {
            try repo.waitForTaskResponse(timeout: 1)
        }
    }

    @Test
    func waitForTaskResponseDoesNotTakeWriteLockWhileQueueIsEmpty() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        // Initialize the WAL schema before another connection holds a write transaction.
        #expect(try repo.loadTaskResponses().isEmpty)

        var locker: OpaquePointer?
        defer {
            if let locker {
                sqlite3_exec(locker, "ROLLBACK", nil, nil, nil)
                sqlite3_close(locker)
            }
        }
        try #require(sqlite3_open_v2(repo.databaseURL.path, &locker, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        try #require(sqlite3_exec(locker, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK)

        let clock = ContinuousClock()
        let started = clock.now
        let response = try repo.waitForTaskResponse(
            taskID: "empty-task",
            timeout: 0.15,
            pollInterval: 0.05
        )
        let elapsed = started.duration(to: clock.now)
        #expect(response == nil)
        #expect(elapsed < .seconds(0.8))
    }

    @Test
    func everySupportedProviderWorksThroughWaitAndClearHooks() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        for (index, provider) in AIProvider.allCases.enumerated() {
            guard case let .responsePoll(nil, pollProvider, nil, false) = try CLIParser.parse(arguments: [
                "response-poll", "--provider", provider.rawValue,
            ]),
                case let .responseWait(nil, waitProvider, _, nil) = try CLIParser.parse(arguments: [
                    "response-wait", "--provider", provider.rawValue,
                ]),
                case let .responseClear(nil, clearProvider) = try CLIParser.parse(arguments: [
                    "response-clear", "--provider", provider.rawValue,
                ])
            else {
                Issue.record("Provider \(provider.rawValue) failed CLI response hook parsing")
                return
            }
            #expect(pollProvider == provider)
            #expect(waitProvider == provider)
            #expect(clearProvider == provider)

            let first = AITaskResponse(
                id: "wait-\(index)",
                taskID: "\(provider.rawValue)-session-\(index)",
                provider: provider,
                decision: .allow,
                createdAt: start.addingTimeInterval(TimeInterval(index))
            )
            let second = AITaskResponse(
                id: "clear-\(index)",
                taskID: "\(provider.rawValue)-session-\(index)",
                provider: provider,
                decision: .deny,
                createdAt: start.addingTimeInterval(TimeInterval(index + 1))
            )
            try repo.enqueueTaskResponse(first)
            try repo.enqueueTaskResponse(second)
        }

        let cursorResult = try repo.waitForTaskResponse(
            provider: .cursor,
            timeout: 1,
            sleep: { _ in },
            now: { start }
        )
        #expect(cursorResult?.provider == .cursor)
        #expect(cursorResult?.decision == .allow)
        #expect(try repo.clearTaskResponses(provider: .cursor) == 1)
        #expect(try repo.loadTaskResponses(provider: .cursor).isEmpty)
        #expect(try repo.loadTaskResponses(provider: .orca).count == 2)
    }

    @Test
    func keepsPrivatePermissionsAndRejectsSymlinkedStorage() throws {
        let repo = repository()
        let files = FileManager.default
        defer { try? files.removeItem(at: repo.directoryURL) }
        try repo.enqueueTaskResponse(AITaskResponse(id: "p1", taskID: "t1", provider: .gemini, decision: .allow, createdAt: start))
        #expect(try (files.attributesOfItem(atPath: repo.directoryURL.path)[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        #expect(try (files.attributesOfItem(atPath: repo.databaseURL.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        let linked = repository()
        defer { try? files.removeItem(at: linked.directoryURL) }
        let target = linked.directoryURL.appendingPathComponent("target")
        try files.createDirectory(at: linked.directoryURL, withIntermediateDirectories: true)
        try Data("untouched".utf8).write(to: target)
        try files.createSymbolicLink(atPath: linked.databaseURL.path, withDestinationPath: target.path)
        #expect(throws: AIStateRepositoryError.self) {
            try linked.loadTaskResponses()
        }
        #expect(try Data(contentsOf: target) == Data("untouched".utf8))
    }

    private func repository() -> AIStateRepository {
        AIStateRepository(directoryURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-task-response-\(UUID().uuidString)", isDirectory: true))
    }

    private func runSQL(_ sql: String, in repository: AIStateRepository) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        try #require(sqlite3_open_v2(repository.databaseURL.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
    }
}
