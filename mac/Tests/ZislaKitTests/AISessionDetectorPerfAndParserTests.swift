import Foundation
import SQLite3
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AISessionDetectorPerfAndParserTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_798_500_000)

    // MARK: - AntigravitySessionActivityDetector

    @Test
    func antigravityParseTimestampCoversSeparatorsFractionsOffsetsAndZeroDates() throws {
        let baseSeconds: TimeInterval = 1_798_502_400 // 2026-12-29T00:00:00Z
        let expectedWhole = Date(timeIntervalSince1970: baseSeconds)

        // Verify whole-second parsing with T/space separators and explicit UTC/positive offsets.
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29T00:00:00Z") == expectedWhole)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29 00:00:00Z") == expectedWhole)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29T00:00:00+00:00") == expectedWhole)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29 00:00:00+00:00") == expectedWhole)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29T08:00:00+08:00") == expectedWhole)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("2026-12-29 08:00:00+08:00") == expectedWhole)

        // Verify 1, 3, 5, 6, and 9 fractional digits normalize to millisecond precision.
        let fractionalCases: [(String, TimeInterval)] = [
            ("2026-12-29 00:00:00.5+00:00", 0.500),
            ("2026-12-29T00:00:00.123Z", 0.123),
            ("2026-12-29 00:00:00.12345+00:00", 0.123),
            ("2026-12-29T00:00:00.123456+00:00", 0.123),
            ("2026-12-29 08:00:00.123456789+08:00", 0.123),
        ]
        for (raw, expectedFraction) in fractionalCases {
            let parsed = try #require(AntigravitySessionActivityDetector.parseTimestamp(raw), "Failed to parse \(raw)")
            #expect(abs(parsed.timeIntervalSince1970 - (baseSeconds + expectedFraction)) < 0.001, "Mismatch for \(raw)")
        }

        // Verify zero, pre-epoch, empty, and malformed inputs return nil.
        #expect(AntigravitySessionActivityDetector.parseTimestamp("0001-01-01 00:00:00+00:00") == nil)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("1970-01-01T00:00:00Z") == nil)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("1970-01-01 00:00:00.000+00:00") == nil)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("   ") == nil)
        #expect(AntigravitySessionActivityDetector.parseTimestamp("not-a-timestamp") == nil)
    }

    @Test
    func antigravityDetectsSingleRunningRowAmong256Rows() throws {
        let dir = makeTempDir(prefix: "zisla-anti-256")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("conversation_summaries.db")
        try createAntigravityTable(at: dbURL)

        let startTS = formatAntigravityISO(referenceDate.addingTimeInterval(-300), fractional: "250")
        let modifiedTS = formatAntigravityISO(referenceDate.addingTimeInterval(-10), fractional: "500")
        try insertAntigravityRows(at: dbURL, count: 256) { index in
            if index == 255 {
                return (
                    id: "conv-active",
                    title: "Active 256th",
                    modified: modifiedTS,
                    status: "CASCADE_RUN_STATUS_RUNNING",
                    notFullyIdle: 1,
                    lastUserInput: startTS
                )
            }
            let idleModified = formatAntigravityISO(referenceDate.addingTimeInterval(-Double(index + 1)), fractional: "123456")
            let idleInput = formatAntigravityISO(referenceDate.addingTimeInterval(-Double(index + 20)), fractional: "654321")
            return (
                id: "conv-idle-\(index)",
                title: "Idle \(index)",
                modified: idleModified,
                status: "CASCADE_RUN_STATUS_IDLE",
                notFullyIdle: 0,
                lastUserInput: idleInput
            )
        }

        let tasks = try AntigravitySessionActivityDetector(
            databaseURLs: [dbURL],
            maxSessions: 4,
            recencyThreshold: 1_800,
            now: { referenceDate },
            runningProcessIdentifiers: { [4_242] }
        ).activeTasks()

        #expect(tasks.count == 1)
        let task = try #require(tasks.first)
        #expect(task.id == AntigravitySessionActivityDetector.taskID(forConversationID: "conv-active"))
        #expect(task.title == "Active 256th")
        #expect(abs(task.updatedAt.timeIntervalSince(referenceDate.addingTimeInterval(-9.5))) < 0.001)
        let startedAt = try #require(task.startedAt)
        #expect(abs(startedAt.timeIntervalSince(referenceDate.addingTimeInterval(-299.75))) < 0.001)
        #expect(task.processIdentifier == 4_242)
    }

    // MARK: - OpenCodeSessionActivityDetector

    @Test
    func openCodeV2FindsActiveSessionWithNewerTimeBusyBeyondTwentySessions() throws {
        let dir = makeTempDir(prefix: "zisla-opencode-limit")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("opencode.db")
        try createOpenCodeV2Tables(at: dbURL)

        let nowMs = Int64(referenceDate.timeIntervalSince1970 * 1_000)
        // Insert 25 idle sessions with newer time_updated than the active session's time_updated,
        // while the active session has the newest time_busy.
        try withOpenCodeDB(at: dbURL) { db in
            for index in 0..<25 {
                try insertOpenCodeV2Session(
                    in: db,
                    id: "ses-idle-\(index)",
                    title: "Idle \(index)",
                    slug: "idle-\(index)",
                    updatedAt: nowMs - Int64(index) * 100,
                    timeBusy: nowMs - 600_000,
                    timeIdle: nowMs - 500_000
                )
                try insertOpenCodeV2Message(
                    in: db,
                    id: "msg-idle-\(index)",
                    sessionID: "ses-idle-\(index)",
                    type: "idle",
                    seq: 1,
                    updatedAt: nowMs - 500_000,
                    data: #"{}"#
                )
            }
            try insertOpenCodeV2Session(
                in: db,
                id: "ses-busy-older-updated",
                title: "Busy With Newer time_busy",
                slug: "busy-older-updated",
                updatedAt: nowMs - 300_000,
                timeBusy: nowMs - 50,
                timeIdle: nowMs - 200_000
            )
            try insertOpenCodeV2Message(
                in: db,
                id: "msg-busy-older-updated",
                sessionID: "ses-busy-older-updated",
                type: "user",
                seq: 1,
                updatedAt: nowMs - 50,
                data: #"{}"#
            )
        }

        let tasks = try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            maxSessions: 4,
            recencyThreshold: 1_800,
            runningProcessIdentifiers: { [7_777] },
            now: { referenceDate }
        ).activeTasks()

        #expect(tasks.map(\.id) == [OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-busy-older-updated")])
        #expect(tasks.first?.processIdentifier == 7_777)
    }

    @Test(arguments: ["idle", "archived", "suspended"])
    func openCodeV2RowSuppressesStaleRunningV1Session(v2State: String) throws {
        let dir = makeTempDir(prefix: "zisla-opencode-precedence")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("opencode.db")
        try createOpenCodeLegacyTables(at: dbURL)
        try createOpenCodeV2Tables(at: dbURL)

        let nowMs = Int64(referenceDate.timeIntervalSince1970 * 1_000)
        try withOpenCodeDB(at: dbURL) { db in
            // Legacy v1 reports the session as still running via an unanswered user message.
            try insertOpenCodeLegacySession(in: db, id: "ses-shared", title: "Stale V1", updatedAt: nowMs)
            try insertOpenCodeLegacyMessage(
                in: db,
                id: "msg-v1",
                sessionID: "ses-shared",
                updatedAt: nowMs,
                data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
            )
            // Keep a distinct active v1-only session to confirm unrelated legacy rows still surface.
            try insertOpenCodeLegacySession(in: db, id: "ses-v1-only", title: "Legacy Active", updatedAt: nowMs - 1_000)
            try insertOpenCodeLegacyMessage(
                in: db,
                id: "msg-v1-only",
                sessionID: "ses-v1-only",
                updatedAt: nowMs - 1_000,
                data: #"{"role":"user","time":{"created":\#(nowMs - 1_000)}}"#
            )

            switch v2State {
            case "idle":
                try insertOpenCodeV2Session(
                    in: db,
                    id: "ses-shared",
                    title: "Idle V2",
                    slug: "idle-v2",
                    updatedAt: nowMs,
                    timeBusy: nowMs - 5_000,
                    timeIdle: nowMs - 1_000
                )
            case "archived":
                try insertOpenCodeV2Session(
                    in: db,
                    id: "ses-shared",
                    title: "Archived V2",
                    slug: "archived-v2",
                    updatedAt: nowMs,
                    timeBusy: nowMs - 500,
                    timeIdle: nil,
                    timeArchived: nowMs - 100
                )
            case "suspended":
                try insertOpenCodeV2Session(
                    in: db,
                    id: "ses-shared",
                    title: "Suspended V2",
                    slug: "suspended-v2",
                    updatedAt: nowMs,
                    timeBusy: nowMs - 500,
                    timeIdle: nil,
                    timeSuspended: nowMs - 100
                )
            default:
                Issue.record("Unexpected v2State: \(v2State)")
            }
        }

        let tasks = try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            maxSessions: 10,
            recencyThreshold: 1_800,
            runningProcessIdentifiers: { [8_888] },
            now: { referenceDate }
        ).activeTasks()

        let ids = Set(tasks.map(\.id))
        #expect(!ids.contains(OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-shared")))
        #expect(ids == [OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-v1-only")])
    }

    @Test
    func openCodeQueryPlansMaterializeRecentSessionsBeforeMessageSubqueries() throws {
        let dir = makeTempDir(prefix: "zisla-opencode-plan")
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("opencode.db")
        try createOpenCodeLegacyTables(at: dbURL)
        try createOpenCodeV2Tables(at: dbURL)

        let v2Plan = try explainQueryPlan(
            at: dbURL,
            sql: OpenCodeSessionActivityDetector.v2SessionQuerySQL(hasSessionMessage: true),
            limit: 20
        )
        let v2MaterializeIndex = try #require(v2Plan.firstIndex { $0.contains("MATERIALIZE recent") })
        let v2MessageLookupIndex = try #require(v2Plan.firstIndex {
            $0.contains("session_message") || $0.contains("CORRELATED SCALAR SUBQUERY")
        })
        #expect(v2MaterializeIndex < v2MessageLookupIndex, "Unexpected v2 plan: \(v2Plan)")

        let legacyPlan = try explainQueryPlan(
            at: dbURL,
            sql: OpenCodeSessionActivityDetector.legacySessionQuerySQL(excludeV2Sessions: true),
            limit: 10
        )
        let legacyMaterializeIndex = try #require(legacyPlan.firstIndex { $0.contains("MATERIALIZE recent") })
        let legacyMessageLookupIndex = try #require(legacyPlan.firstIndex {
            $0.contains("SEARCH m ") || $0.contains("message")
        })
        #expect(legacyMaterializeIndex < legacyMessageLookupIndex, "Unexpected legacy plan: \(legacyPlan)")
        #expect(legacyPlan.contains { $0.contains("v2") || $0.contains("session_v2") }, "Missing v2 exclusion in plan: \(legacyPlan)")
    }

    // MARK: - AIAccountBalanceParser

    @Test
    func accountBalanceParserAppliesIgnoreNonPositiveToISO8601ZeroDates() throws {
        #expect(try AIAccountBalanceParser.date("1970-01-01T00:00:00Z", ignoreNonPositive: true) == nil)
        #expect(try AIAccountBalanceParser.date("0001-01-01T00:00:00Z", ignoreNonPositive: true) == nil)

        #expect(throws: AIAccountBalanceError.invalidResponse) {
            try AIAccountBalanceParser.date("1970-01-01T00:00:00Z", ignoreNonPositive: false)
        }
        #expect(throws: AIAccountBalanceError.invalidResponse) {
            try AIAccountBalanceParser.date("0001-01-01T00:00:00Z", ignoreNonPositive: false)
        }
        #expect(throws: AIAccountBalanceError.invalidResponse) {
            try AIAccountBalanceParser.date("not-a-date", ignoreNonPositive: true)
        }

        let payload = Data(#"{"remainingPercentage":65,"resetTime":"1970-01-01T00:00:00Z"}"#.utf8)
        let windows = try AIAccountBalanceParser.googleAIUltra(payload)
        #expect(windows.count == 1)
        #expect(windows[0].id == "monthly")
        #expect(windows[0].remainingPercent == 65)
        #expect(windows[0].resetsAt == nil)
    }

    // MARK: - AIStateMonitor Credential Scan Cancellation

    @Test @MainActor
    func credentialScanCancelsDetachedWorkWhenSupersededOrStopped() async throws {
        let dir = makeTempDir(prefix: "zisla-cred-cancel")
        defer { try? FileManager.default.removeItem(at: dir) }

        // Superseding scan must cancel the earlier detached credential lookup.
        let supersedeDetector = CancellingCredentialDetector()
        let supersedeMonitor = AIStateMonitor(
            directoryURL: dir,
            activityDetectors: [],
            accountBalanceDetector: supersedeDetector,
            accountBalanceNotificationCenter: NotificationCenter(),
            detectorRefreshInterval: 3_600,
            usageRefreshInterval: 3_600,
            availableProviders: [.claude]
        )
        defer { supersedeMonitor.stop() }

        let firstTask = Task { await supersedeMonitor.refreshAccountBalanceCredentials() }
        try #require(await waitFor { await supersedeDetector.startedCount == 1 })

        let secondTask = Task { await supersedeMonitor.refreshAccountBalanceCredentials() }
        try #require(await waitFor { await supersedeDetector.startedCount == 2 })
        try #require(await waitFor { await supersedeDetector.cancelledIDs.contains(0) })

        await supersedeDetector.finish(id: 0, rows: [AIAccountBalanceCatalog.placeholder(for: [.claude])])
        await supersedeDetector.finish(id: 1, rows: [AIAccountBalance(id: "claude", providers: [.claude], status: .available)])
        try #require(await waitForCompletion(of: [firstTask, secondTask]))
        #expect(supersedeMonitor.accountBalanceCredentialStatuses.first?.status == .available)

        // stop() must cancel an in-flight detached credential lookup.
        let stopDetector = CancellingCredentialDetector()
        let stopMonitor = AIStateMonitor(
            directoryURL: dir,
            activityDetectors: [],
            accountBalanceDetector: stopDetector,
            accountBalanceNotificationCenter: NotificationCenter(),
            detectorRefreshInterval: 3_600,
            usageRefreshInterval: 3_600,
            availableProviders: [.claude]
        )
        let stoppedTask = Task { await stopMonitor.refreshAccountBalanceCredentials() }
        try #require(await waitFor { await stopDetector.startedCount == 1 })
        stopMonitor.stop()
        try #require(await waitFor { await stopDetector.cancelledIDs.contains(0) })
        await stopDetector.finish(id: 0, rows: [AIAccountBalance(id: "claude", providers: [.claude], status: .available)])
        try #require(await waitForCompletion(of: [stoppedTask]))
        #expect(stopMonitor.accountBalanceCredentialStatuses.isEmpty)
    }

    // MARK: - Helpers

    private func makeTempDir(prefix: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("\(prefix)-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func formatAntigravityISO(_ date: Date, fractional: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let base = formatter.string(from: date).replacingOccurrences(of: "Z", with: "").replacingOccurrences(of: "T", with: " ")
        return "\(base).\(fractional)+00:00"
    }

    private func createAntigravityTable(at url: URL) throws {
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK && db != nil)
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE conversation_summaries (
            conversation_id TEXT PRIMARY KEY,
            title TEXT NOT NULL DEFAULT '',
            last_modified_time DATETIME NOT NULL,
            workspace_uris TEXT NOT NULL DEFAULT '[]',
            status TEXT NOT NULL DEFAULT '',
            parent_conversation_id TEXT NOT NULL DEFAULT '',
            not_fully_idle INTEGER NOT NULL DEFAULT 0,
            killed INTEGER NOT NULL DEFAULT 0,
            last_user_input_time DATETIME NOT NULL DEFAULT '0001-01-01 00:00:00+00:00',
            app_data_dir TEXT NOT NULL DEFAULT 'antigravity'
        )
        """
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
    }

    private func insertAntigravityRows(
        at url: URL,
        count: Int,
        row: (Int) -> (id: String, title: String, modified: String, status: String, notFullyIdle: Int64, lastUserInput: String)
    ) throws {
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK && db != nil)
        defer { sqlite3_close(db) }
        try #require(sqlite3_exec(db, "BEGIN TRANSACTION", nil, nil, nil) == SQLITE_OK)
        let sql = """
        INSERT INTO conversation_summaries (
            conversation_id, title, last_modified_time, workspace_uris, status,
            parent_conversation_id, not_fully_idle, killed, last_user_input_time, app_data_dir
        ) VALUES (?, ?, ?, '[]', ?, '', ?, 0, ?, 'antigravity')
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        for index in 0..<count {
            let item = row(index)
            sqlite3_reset(stmt)
            sqlite3_clear_bindings(stmt)
            sqlite3_bind_text(stmt, 1, item.id, -1, testSQLiteTransient)
            sqlite3_bind_text(stmt, 2, item.title, -1, testSQLiteTransient)
            sqlite3_bind_text(stmt, 3, item.modified, -1, testSQLiteTransient)
            sqlite3_bind_text(stmt, 4, item.status, -1, testSQLiteTransient)
            sqlite3_bind_int64(stmt, 5, item.notFullyIdle)
            sqlite3_bind_text(stmt, 6, item.lastUserInput, -1, testSQLiteTransient)
            try #require(sqlite3_step(stmt) == SQLITE_DONE)
        }
        try #require(sqlite3_exec(db, "COMMIT", nil, nil, nil) == SQLITE_OK)
    }

    private func withOpenCodeDB(at url: URL, _ body: (OpaquePointer) throws -> Void) throws {
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK)
        let opened = try #require(db)
        defer { sqlite3_close(opened) }
        try body(opened)
    }

    private func createOpenCodeLegacyTables(at url: URL) throws {
        try withOpenCodeDB(at: url) { db in
            let sql = """
            CREATE TABLE `session` (
                `id` text PRIMARY KEY,
                `project_id` text NOT NULL,
                `slug` text NOT NULL,
                `directory` text NOT NULL,
                `title` text NOT NULL,
                `version` text NOT NULL,
                `time_created` integer NOT NULL,
                `time_updated` integer NOT NULL,
                `time_archived` integer
            );
            CREATE TABLE `message` (
                `id` text PRIMARY KEY,
                `session_id` text NOT NULL,
                `time_created` integer NOT NULL,
                `time_updated` integer NOT NULL,
                `data` text NOT NULL
            );
            """
            try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        }
    }

    private func createOpenCodeV2Tables(at url: URL) throws {
        try withOpenCodeDB(at: url) { db in
            let sql = """
            CREATE TABLE `session_v2` (
                `id` text PRIMARY KEY,
                `project_id` text NOT NULL,
                `slug` text NOT NULL,
                `directory` text NOT NULL,
                `title` text,
                `version` text NOT NULL,
                `model` text,
                `time_created` integer NOT NULL,
                `time_updated` integer NOT NULL,
                `time_archived` integer,
                `time_suspended` integer,
                `time_idle` integer,
                `time_busy` integer
            );
            CREATE TABLE `session_message` (
                `id` text PRIMARY KEY,
                `session_id` text NOT NULL,
                `type` text NOT NULL,
                `seq` integer NOT NULL,
                `time_created` integer NOT NULL,
                `time_updated` integer NOT NULL,
                `data` text NOT NULL
            );
            """
            try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK)
        }
    }

    private func insertOpenCodeLegacySession(in db: OpaquePointer, id: String, title: String, updatedAt: Int64) throws {
        let sql = """
        INSERT INTO `session` (id, project_id, slug, directory, title, version, time_created, time_updated, time_archived)
        VALUES (?, 'proj1', 'slug', '/tmp', ?, '1.0', ?, ?, NULL)
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, id, -1, testSQLiteTransient)
        sqlite3_bind_text(stmt, 2, title, -1, testSQLiteTransient)
        sqlite3_bind_int64(stmt, 3, updatedAt - 60_000)
        sqlite3_bind_int64(stmt, 4, updatedAt)
        try #require(sqlite3_step(stmt) == SQLITE_DONE)
    }

    private func insertOpenCodeLegacyMessage(in db: OpaquePointer, id: String, sessionID: String, updatedAt: Int64, data: String) throws {
        let sql = """
        INSERT INTO `message` (id, session_id, time_created, time_updated, data)
        VALUES (?, ?, ?, ?, ?)
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, id, -1, testSQLiteTransient)
        sqlite3_bind_text(stmt, 2, sessionID, -1, testSQLiteTransient)
        sqlite3_bind_int64(stmt, 3, updatedAt - 1_000)
        sqlite3_bind_int64(stmt, 4, updatedAt)
        sqlite3_bind_text(stmt, 5, data, -1, testSQLiteTransient)
        try #require(sqlite3_step(stmt) == SQLITE_DONE)
    }

    private func insertOpenCodeV2Session(
        in db: OpaquePointer,
        id: String,
        title: String?,
        slug: String,
        updatedAt: Int64,
        timeBusy: Int64?,
        timeIdle: Int64?,
        timeArchived: Int64? = nil,
        timeSuspended: Int64? = nil
    ) throws {
        let sql = """
        INSERT INTO `session_v2` (
            id, project_id, slug, directory, title, version, model,
            time_created, time_updated, time_archived, time_suspended, time_idle, time_busy
        ) VALUES (?, 'proj1', ?, '/tmp', ?, '2.6.7', NULL, ?, ?, ?, ?, ?, ?)
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, id, -1, testSQLiteTransient)
        sqlite3_bind_text(stmt, 2, slug, -1, testSQLiteTransient)
        if let title { sqlite3_bind_text(stmt, 3, title, -1, testSQLiteTransient) } else { sqlite3_bind_null(stmt, 3) }
        sqlite3_bind_int64(stmt, 4, updatedAt - 60_000)
        sqlite3_bind_int64(stmt, 5, updatedAt)
        if let timeArchived { sqlite3_bind_int64(stmt, 6, timeArchived) } else { sqlite3_bind_null(stmt, 6) }
        if let timeSuspended { sqlite3_bind_int64(stmt, 7, timeSuspended) } else { sqlite3_bind_null(stmt, 7) }
        if let timeIdle { sqlite3_bind_int64(stmt, 8, timeIdle) } else { sqlite3_bind_null(stmt, 8) }
        if let timeBusy { sqlite3_bind_int64(stmt, 9, timeBusy) } else { sqlite3_bind_null(stmt, 9) }
        try #require(sqlite3_step(stmt) == SQLITE_DONE)
    }

    private func insertOpenCodeV2Message(
        in db: OpaquePointer,
        id: String,
        sessionID: String,
        type: String,
        seq: Int64,
        updatedAt: Int64,
        data: String
    ) throws {
        let sql = """
        INSERT INTO `session_message` (id, session_id, type, seq, time_created, time_updated, data)
        VALUES (?, ?, ?, ?, ?, ?, ?)
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        sqlite3_bind_text(stmt, 1, id, -1, testSQLiteTransient)
        sqlite3_bind_text(stmt, 2, sessionID, -1, testSQLiteTransient)
        sqlite3_bind_text(stmt, 3, type, -1, testSQLiteTransient)
        sqlite3_bind_int64(stmt, 4, seq)
        sqlite3_bind_int64(stmt, 5, updatedAt - 1_000)
        sqlite3_bind_int64(stmt, 6, updatedAt)
        sqlite3_bind_text(stmt, 7, data, -1, testSQLiteTransient)
        try #require(sqlite3_step(stmt) == SQLITE_DONE)
    }

    private func explainQueryPlan(at url: URL, sql: String, limit: Int64) throws -> [String] {
        var details: [String] = []
        try withOpenCodeDB(at: url) { db in
            var stmt: OpaquePointer?
            try #require(sqlite3_prepare_v2(db, "EXPLAIN QUERY PLAN \(sql)", -1, &stmt, nil) == SQLITE_OK && stmt != nil)
            defer { sqlite3_finalize(stmt) }
            try #require(sqlite3_bind_int64(stmt, 1, limit) == SQLITE_OK)
            while sqlite3_step(stmt) == SQLITE_ROW {
                if let text = sqlite3_column_text(stmt, 3) {
                    details.append(String(cString: text))
                }
            }
        }
        return details
    }

    private func waitFor(_ condition: @MainActor () async -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(2)
        while ContinuousClock.now < deadline {
            if await condition() { return true }
            try? await Task.sleep(for: .milliseconds(10))
        }
        return await condition()
    }

    private func waitForCompletion(of tasks: [Task<Void, Never>]) async -> Bool {
        await withTaskGroup(of: Bool.self) { group in
            group.addTask {
                for task in tasks { await task.value }
                return true
            }
            group.addTask {
                try? await Task.sleep(for: .seconds(2))
                return false
            }
            let finished = await group.next() ?? false
            group.cancelAll()
            return finished
        }
    }
}

private let testSQLiteTransient = unsafeBitCast(
    OpaquePointer(bitPattern: -1),
    to: sqlite3_destructor_type.self
)

private actor CancellingCredentialDetector: AIAccountBalanceDetecting {
    private var continuations: [Int: CheckedContinuation<[AIAccountBalance], Never>] = [:]
    private(set) var startedCount = 0
    private(set) var cancelledIDs: Set<Int> = []

    func accountBalances(for providers: Set<AIProvider>, qoderRegions: Set<AIAccountBalanceQoderRegion>) async throws -> [AIAccountBalance] {
        []
    }

    func credentialStatuses(for providers: Set<AIProvider>) async -> [AIAccountBalance] {
        let id = startedCount
        startedCount += 1
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    cancelledIDs.insert(id)
                }
                continuations[id] = continuation
            }
        } onCancel: {
            Task { await self.markCancelled(id) }
        }
    }

    func finish(id: Int, rows: [AIAccountBalance]) {
        continuations.removeValue(forKey: id)?.resume(returning: rows)
    }

    private func markCancelled(_ id: Int) {
        cancelledIDs.insert(id)
    }
}
