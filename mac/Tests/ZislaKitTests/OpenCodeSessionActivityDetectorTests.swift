import Foundation
import SQLite3
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct OpenCodeSessionActivityDetectorTests {
    @Test
    func detectsUserMessageAsRunning() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-active", title: "Active session", updatedAt: nowMs)
        try insertMessage(at: dbURL, id: "msg-1", sessionID: "ses-active", updatedAt: nowMs,
                          data: #"{"role":"user","time":{"created":\#(nowMs)}}"#)

        let task = try #require(OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().first)
        #expect(task.id == OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-active"))
        #expect(task.provider == .opencode)
        #expect(task.title == "Active session")
        #expect(task.status == .running)
    }

    @Test
    func attachesRunningOpenCodeProcessIdentifier() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-pid", title: "PID", updatedAt: nowMs)
        try insertMessage(
            at: dbURL,
            id: "msg-pid",
            sessionID: "ses-pid",
            updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
        )

        let task = try #require(OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600,
            runningProcessIdentifiers: { [54_321] }
        ).activeTasks().first)
        #expect(task.processIdentifier == 54_321)
    }

    @Test(arguments: ["empty", "completed", "expired", "archived"])
    func idleSessionsDoNotInspectProcesses(state: String) throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }
        try createTables(at: dbURL)
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        let updatedAt = state == "expired" ? nowMs - 7_200_000 : nowMs
        if state != "empty" {
            try insertSession(
                at: dbURL, id: "ses-idle", title: "Idle", updatedAt: updatedAt,
                archivedAt: state == "archived" ? updatedAt : nil
            )
            let data = state == "completed"
                ? #"{"role":"assistant","time":{"created":\#(updatedAt),"completed":\#(updatedAt + 1)},"finish":"stop"}"#
                : #"{"role":"user","time":{"created":\#(updatedAt)}}"#
            try insertMessage(
                at: dbURL, id: "msg-idle", sessionID: "ses-idle",
                updatedAt: updatedAt, data: data
            )
        }
        let detector = OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600,
            runningProcessIdentifiers: {
                Issue.record("Idle databases must not start a system-wide process query")
                return []
            }
        )

        for _ in 0..<3 {
            #expect(try detector.activeTasks().isEmpty)
        }
    }

    @Test
    func processLookupResumesImmediatelyWhenAnIdleSessionBecomesActive() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }
        try createTables(at: dbURL)
        var isActive = false
        var processIdentifiers: [Int32] = []
        let detector = OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600,
            runningProcessIdentifiers: {
                #expect(isActive, "Process lookup must remain dormant until a task needs its PID")
                return processIdentifiers
            }
        )
        #expect(try detector.activeTasks().isEmpty)

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try insertSession(at: dbURL, id: "ses-resumed", title: "Resumed", updatedAt: nowMs)
        try insertMessage(
            at: dbURL, id: "msg-resumed", sessionID: "ses-resumed", updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
        )
        isActive = true
        let task = try #require(detector.activeTasks().first)
        #expect(task.id == OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-resumed"))
        #expect(task.processIdentifier == nil)

        processIdentifiers = [54_321]
        #expect(try detector.activeTasks().first?.processIdentifier == 54_321)
        processIdentifiers = [54_322]
        #expect(try detector.activeTasks().first?.processIdentifier == 54_322)
    }

    @Test
    func parsesOnlyOpenCodeProcessIdentifiers() {
        let output = Data("""
        123 /usr/local/bin/opencode opencode web
        456 /usr/local/bin/node node opencode.js
        789 /usr/local/bin/opencode opencode run task
        901 /Applications/OpenCode.app/Contents/MacOS/OpenCode OpenCode
        902 /Applications/OpenCode.app/Contents/Resources/opencode-cli opencode-cli serve
        """.utf8)
        #expect(OpenCodeSessionActivityDetector.parseRunningProcessIdentifiers(output) == [902, 901, 789, 123])
    }

    @Test
    func detectsV2BusySessionsAndIgnoresIdleViewedSuspendedAndArchivedRows() throws {
        let dbURL = makeTempDB()
        let walURL = URL(fileURLWithPath: dbURL.path + "-wal")
        defer {
            try? FileManager.default.removeItem(at: dbURL)
            try? FileManager.default.removeItem(at: walURL)
        }
        try Data().write(to: walURL)
        let ref = Date(timeIntervalSince1970: 1_798_500_000)
        let nowMs = Int64(ref.timeIntervalSince1970 * 1_000)

        // Include empty v1 tables alongside populated session_v2 tables, matching OpenCode 2.6.x.
        try createTables(at: dbURL)
        try createV2Tables(at: dbURL)
        try insertV2Session(
            at: dbURL, id: "ses-busy", title: "Live V2", slug: "live-slug",
            updatedAt: nowMs - 10_000, timeBusy: nowMs - 5_000, timeIdle: nowMs - 20_000,
            modelJSON: #"{"id":"gemini-4-neon","providerID":"google-ai-plan","variant":"xhigh"}"#
        )
        try insertV2Session(
            at: dbURL, id: "ses-null-idle", title: nil, slug: "slug-fallback",
            updatedAt: nowMs - 8_000, timeBusy: nowMs - 4_000, timeIdle: nil,
            modelJSON: #"{"id":"gemini-4-neon"}"#
        )
        // Viewed recently (time_updated bumped), but time_idle >= time_busy must remain idle.
        try insertV2Session(
            at: dbURL, id: "ses-viewed-idle", title: "Viewed Idle", slug: "viewed-idle",
            updatedAt: nowMs - 1_000, timeBusy: nowMs - 600_000, timeIdle: nowMs - 500_000
        )
        try insertV2Session(
            at: dbURL, id: "ses-suspended", title: "Suspended", slug: "suspended",
            updatedAt: nowMs - 2_000, timeBusy: nowMs - 1_000, timeIdle: nil, timeSuspended: nowMs - 500
        )
        try insertV2Session(
            at: dbURL, id: "ses-archived", title: "Archived", slug: "archived",
            updatedAt: nowMs - 2_000, timeBusy: nowMs - 1_000, timeIdle: nil, timeArchived: nowMs - 500
        )
        // Stale time_busy superseded by a newer idle message row.
        try insertV2Session(
            at: dbURL, id: "ses-idle-msg", title: "Idle Msg", slug: "idle-msg",
            updatedAt: nowMs - 2_000, timeBusy: nowMs - 10_000, timeIdle: nil
        )
        try insertV2Message(
            at: dbURL, id: "msg-idle", sessionID: "ses-idle-msg", type: "idle",
            seq: 10, updatedAt: nowMs - 5_000, data: #"{"outcome":"failed"}"#
        )
        // Fallback to session_message when time_busy is NULL.
        try insertV2Session(
            at: dbURL, id: "ses-msg-user", title: "User Waiting", slug: "user-waiting",
            updatedAt: nowMs - 3_000, timeBusy: nil, timeIdle: nil
        )
        try insertV2Message(
            at: dbURL, id: "msg-user", sessionID: "ses-msg-user", type: "user",
            seq: 1, updatedAt: nowMs - 3_000, data: #"{}"#
        )
        try insertV2Session(
            at: dbURL, id: "ses-msg-tool", title: "Tool Call", slug: "tool-call",
            updatedAt: nowMs - 3_000, timeBusy: nil, timeIdle: nil
        )
        try insertV2Message(
            at: dbURL, id: "msg-tool", sessionID: "ses-msg-tool", type: "assistant",
            seq: 2, updatedAt: nowMs - 3_000, data: #"{"time":{"completed":\#(nowMs - 3_000)},"finish":"tool-calls"}"#
        )
        try insertV2Session(
            at: dbURL, id: "ses-msg-done", title: "Done", slug: "done",
            updatedAt: nowMs - 3_000, timeBusy: nil, timeIdle: nil
        )
        try insertV2Message(
            at: dbURL, id: "msg-done", sessionID: "ses-msg-done", type: "assistant",
            seq: 3, updatedAt: nowMs - 3_000, data: #"{"time":{"completed":\#(nowMs - 3_000)},"finish":"error"}"#
        )

        let detector = OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            maxSessions: 10,
            recencyThreshold: 1_800,
            runningProcessIdentifiers: { [901] },
            now: { ref }
        )
        #expect(Set(detector.activityFileURLs) == Set([dbURL, walURL]))
        let tasks = try detector.activeTasks()
        let ids = Set(tasks.map(\.id))
        #expect(ids == Set([
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-busy"),
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-null-idle"),
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-msg-user"),
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-msg-tool"),
        ]))
        let busy = try #require(tasks.first { $0.id == OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-busy") })
        #expect(busy.title == "Live V2" && busy.detail == "gemini-4-neon" && busy.effort == "xhigh" && busy.processIdentifier == 901)
        let slugTask = try #require(tasks.first { $0.id == OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-null-idle") })
        #expect(slugTask.title == "slug-fallback")

        let link = FileManager.default.temporaryDirectory.appendingPathComponent("Zisla-opencode-link-\(UUID().uuidString).db")
        defer { try? FileManager.default.removeItem(at: link) }
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: dbURL)
        #expect(throws: AIStateRepositoryError.self) {
            try OpenCodeSessionActivityDetector(databaseURL: link).activeTasks()
        }
    }

    @Test
    func exposesNestedModelVariantAndStartTimeOnUserMessage() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-metadata", title: "Metadata", updatedAt: nowMs)
        try insertMessage(
            at: dbURL,
            id: "msg-1",
            sessionID: "ses-metadata",
            updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs)},"model":{"providerID":"opencode","modelID":"x-preview-f-free","variant":"max"}}"#
        )

        let task = try #require(OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().first)
        #expect(task.detail == "x-preview-f-free")
        #expect(task.effort == "max")
        #expect(task.startedAt == Date(timeIntervalSince1970: Double(nowMs - 60000) / 1000))
    }

    @Test
    func fallsBackToMetadataFromEarlierMessage() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-fallback", title: "Fallback", updatedAt: nowMs)
        try insertMessage(
            at: dbURL,
            id: "msg-assistant",
            sessionID: "ses-fallback",
            updatedAt: nowMs - 1000,
            data: #"{"role":"assistant","modelID":"legacy-model","variant":"high"}"#
        )
        try insertMessage(
            at: dbURL,
            id: "msg-user",
            sessionID: "ses-fallback",
            updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
        )

        let task = try #require(OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().first)
        #expect(task.detail == "legacy-model")
        #expect(task.effort == "high")
    }

    @Test
    func ignoresCompletedAssistantWhenUserRowWasUpdatedAfterCompletion() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-updated-user", title: "Updated user", updatedAt: nowMs)
        try insertMessage(
            at: dbURL,
            id: "msg-assistant",
            sessionID: "ses-updated-user",
            updatedAt: nowMs - 100,
            data: #"{"role":"assistant","time":{"created":\#(nowMs - 2000),"completed":\#(nowMs - 1000)},"finish":"stop","modelID":"test-model"}"#
        )
        try insertMessage(
            at: dbURL,
            id: "msg-user",
            sessionID: "ses-updated-user",
            updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs - 3000)}}"#
        )

        #expect(try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().isEmpty)
    }

    @Test
    func reportsSchemaErrorsInsteadOfTreatingDatabaseAsIdle() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }
        try createEmptyDatabase(at: dbURL)

        #expect(throws: AIStateRepositoryError.self) {
            try OpenCodeSessionActivityDetector(databaseURL: dbURL).activeTasks()
        }
    }

    @Test
    func doesNotDuplicateSessionsWhenMessageUpdateTimesTie() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        for sessionID in ["ses-tie-a", "ses-tie-b"] {
            try insertSession(at: dbURL, id: sessionID, title: sessionID, updatedAt: nowMs)
            try insertMessage(
                at: dbURL,
                id: "msg-\(sessionID)",
                sessionID: sessionID,
                updatedAt: nowMs,
                data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
            )
        }

        let tasks = try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            maxSessions: 2,
            recencyThreshold: 3600
        ).activeTasks()
        #expect(Set(tasks.map(\.id)) == Set([
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-tie-a"),
            OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-tie-b"),
        ]))
    }

    @Test
    func ignoresCompletedAssistant() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-done", title: "Done", updatedAt: nowMs)
        try insertMessage(at: dbURL, id: "msg-1", sessionID: "ses-done", updatedAt: nowMs,
                          data: #"{"role":"assistant","time":{"created":\#(nowMs),"completed":\#(nowMs + 1000)},"finish":"stop","modelID":"test-model"}"#)

        #expect(try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().isEmpty)
    }

    @Test
    func detectsAssistantWithoutCompletedAsRunning() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-gen", title: "Generating", updatedAt: nowMs)
        try insertMessage(at: dbURL, id: "msg-1", sessionID: "ses-gen", updatedAt: nowMs,
                          data: #"{"role":"assistant","time":{"created":\#(nowMs)},"modelID":"claude-3.5"}"#)

        let task = try #require(OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().first)
        #expect(task.status == .running)
        #expect(task.detail == "claude-3.5")
    }

    @Test
    func ignoresArchivedSessions() throws {
        let dbURL = makeTempDB()
        defer { try? FileManager.default.removeItem(at: dbURL) }

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try createTables(at: dbURL)
        try insertSession(at: dbURL, id: "ses-archived", title: "Archived", updatedAt: nowMs, archivedAt: nowMs)
        try insertMessage(at: dbURL, id: "msg-1", sessionID: "ses-archived", updatedAt: nowMs,
                          data: #"{"role":"user","time":{"created":\#(nowMs)}}"#)

        #expect(try OpenCodeSessionActivityDetector(
            databaseURL: dbURL,
            recencyThreshold: 3600
        ).activeTasks().isEmpty)
    }

    @Test
    func handlesMissingDatabase() throws {
        let missing = FileManager.default.temporaryDirectory
            .appendingPathComponent("Zisla-opencode-missing-\(UUID().uuidString).db")
        #expect(try OpenCodeSessionActivityDetector(databaseURL: missing).activeTasks().isEmpty)
    }

    @Test
    func detectsTaskAddedAfterInitialRead() throws {
        let dbURL = makeTempDB()
        defer {
            try? FileManager.default.removeItem(at: dbURL)
        }

        try createTables(at: dbURL)
        let detector = OpenCodeSessionActivityDetector(databaseURL: dbURL, recencyThreshold: 3600)
        #expect(try detector.activeTasks().isEmpty)

        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        try insertSession(at: dbURL, id: "ses-wal", title: "WAL session", updatedAt: nowMs)
        try insertMessage(
            at: dbURL,
            id: "msg-wal",
            sessionID: "ses-wal",
            updatedAt: nowMs,
            data: #"{"role":"user","time":{"created":\#(nowMs)}}"#
        )

        let task = try #require(detector.activeTasks().first)
        #expect(task.id == OpenCodeSessionActivityDetector.taskID(forSessionID: "ses-wal"))
    }
}

// MARK: - SQLite Helpers

private func makeTempDB() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("Zisla-opencode-\(UUID().uuidString).db")
}

private func createEmptyDatabase(at url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    sqlite3_close(db)
}

private func createTables(at url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }

    let sessionSQL = """
    CREATE TABLE `session` (
        `id` text PRIMARY KEY,
        `project_id` text NOT NULL,
        `parent_id` text,
        `slug` text NOT NULL,
        `directory` text NOT NULL,
        `title` text NOT NULL,
        `version` text NOT NULL,
        `share_url` text,
        `summary_additions` integer,
        `summary_deletions` integer,
        `summary_files` integer,
        `summary_diffs` text,
        `revert` text,
        `permission` text,
        `time_created` integer NOT NULL,
        `time_updated` integer NOT NULL,
        `time_compacting` integer,
        `time_archived` integer,
        `workspace_id` text
    )
    """
    let messageSQL = """
    CREATE TABLE `message` (
        `id` text PRIMARY KEY,
        `session_id` text NOT NULL,
        `time_created` integer NOT NULL,
        `time_updated` integer NOT NULL,
        `data` text NOT NULL
    )
    """

    var err: UnsafeMutablePointer<CChar>?
    sqlite3_exec(db, sessionSQL, nil, nil, &err)
    sqlite3_free(err)
    sqlite3_exec(db, messageSQL, nil, nil, &err)
    sqlite3_free(err)
}

private func insertSession(
    at url: URL,
    id: String,
    title: String,
    updatedAt: Int64,
    archivedAt: Int64? = nil
) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }

    let sql = """
    INSERT INTO `session` (id, project_id, slug, directory, title, version,
        time_created, time_updated, time_archived)
    VALUES (?, 'proj1', 'slug', '/tmp', ?, '1.0', ?, ?, ?)
    """
    var stmt: OpaquePointer?
    sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
    sqlite3_bind_text(stmt, 1, id, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(stmt, 2, title, -1, SQLITE_TRANSIENT)
    sqlite3_bind_int64(stmt, 3, updatedAt - 60000)
    sqlite3_bind_int64(stmt, 4, updatedAt)
    if let archivedAt {
        sqlite3_bind_int64(stmt, 5, archivedAt)
    } else {
        sqlite3_bind_null(stmt, 5)
    }
    sqlite3_step(stmt)
    sqlite3_finalize(stmt)
}

private func insertMessage(
    at url: URL,
    id: String,
    sessionID: String,
    updatedAt: Int64,
    data: String
) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }

    let sql = """
    INSERT INTO `message` (id, session_id, time_created, time_updated, data)
    VALUES (?, ?, ?, ?, ?)
    """
    var stmt: OpaquePointer?
    sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
    sqlite3_bind_text(stmt, 1, id, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(stmt, 2, sessionID, -1, SQLITE_TRANSIENT)
    sqlite3_bind_int64(stmt, 3, updatedAt - 1000)
    sqlite3_bind_int64(stmt, 4, updatedAt)
    sqlite3_bind_text(stmt, 5, data, -1, SQLITE_TRANSIENT)
    sqlite3_step(stmt)
    sqlite3_finalize(stmt)
}

private enum OpenCodeTestError: Error {
    case openFailed
}

private func createV2Tables(at url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }
    let sessionSQL = """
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
    )
    """
    let messageSQL = """
    CREATE TABLE `session_message` (
        `id` text PRIMARY KEY,
        `session_id` text NOT NULL,
        `type` text NOT NULL,
        `seq` integer NOT NULL,
        `time_created` integer NOT NULL,
        `time_updated` integer NOT NULL,
        `data` text NOT NULL
    )
    """
    try #require(sqlite3_exec(db, sessionSQL, nil, nil, nil) == SQLITE_OK)
    try #require(sqlite3_exec(db, messageSQL, nil, nil, nil) == SQLITE_OK)
}

private func insertV2Session(
    at url: URL,
    id: String,
    title: String?,
    slug: String,
    updatedAt: Int64,
    timeBusy: Int64?,
    timeIdle: Int64?,
    timeArchived: Int64? = nil,
    timeSuspended: Int64? = nil,
    modelJSON: String? = nil
) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }
    let sql = """
    INSERT INTO `session_v2` (
        id, project_id, slug, directory, title, version, model,
        time_created, time_updated, time_archived, time_suspended, time_idle, time_busy
    ) VALUES (?, 'proj1', ?, '/tmp', ?, '2.6.7', ?, ?, ?, ?, ?, ?, ?)
    """
    var stmt: OpaquePointer?
    try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, id, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(stmt, 2, slug, -1, SQLITE_TRANSIENT)
    if let title { sqlite3_bind_text(stmt, 3, title, -1, SQLITE_TRANSIENT) } else { sqlite3_bind_null(stmt, 3) }
    if let modelJSON { sqlite3_bind_text(stmt, 4, modelJSON, -1, SQLITE_TRANSIENT) } else { sqlite3_bind_null(stmt, 4) }
    sqlite3_bind_int64(stmt, 5, updatedAt - 60_000)
    sqlite3_bind_int64(stmt, 6, updatedAt)
    if let timeArchived { sqlite3_bind_int64(stmt, 7, timeArchived) } else { sqlite3_bind_null(stmt, 7) }
    if let timeSuspended { sqlite3_bind_int64(stmt, 8, timeSuspended) } else { sqlite3_bind_null(stmt, 8) }
    if let timeIdle { sqlite3_bind_int64(stmt, 9, timeIdle) } else { sqlite3_bind_null(stmt, 9) }
    if let timeBusy { sqlite3_bind_int64(stmt, 10, timeBusy) } else { sqlite3_bind_null(stmt, 10) }
    try #require(sqlite3_step(stmt) == SQLITE_DONE)
}

private func insertV2Message(
    at url: URL,
    id: String,
    sessionID: String,
    type: String,
    seq: Int64,
    updatedAt: Int64,
    data: String
) throws {
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK else {
        sqlite3_close(db)
        throw OpenCodeTestError.openFailed
    }
    defer { sqlite3_close(db) }
    let sql = """
    INSERT INTO `session_message` (id, session_id, type, seq, time_created, time_updated, data)
    VALUES (?, ?, ?, ?, ?, ?, ?)
    """
    var stmt: OpaquePointer?
    try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
    defer { sqlite3_finalize(stmt) }
    sqlite3_bind_text(stmt, 1, id, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(stmt, 2, sessionID, -1, SQLITE_TRANSIENT)
    sqlite3_bind_text(stmt, 3, type, -1, SQLITE_TRANSIENT)
    sqlite3_bind_int64(stmt, 4, seq)
    sqlite3_bind_int64(stmt, 5, updatedAt - 1_000)
    sqlite3_bind_int64(stmt, 6, updatedAt)
    sqlite3_bind_text(stmt, 7, data, -1, SQLITE_TRANSIENT)
    try #require(sqlite3_step(stmt) == SQLITE_DONE)
}

private let SQLITE_TRANSIENT = unsafeBitCast(
    OpaquePointer(bitPattern: -1),
    to: sqlite3_destructor_type.self
)
