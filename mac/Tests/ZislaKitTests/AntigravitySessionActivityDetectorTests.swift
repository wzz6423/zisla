import Foundation
import SQLite3
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AntigravitySessionActivityDetectorTests {
    private let referenceDate = Date(timeIntervalSince1970: 1_798_500_000)

    @Test @MainActor
    func defaultActivityDetectorsIncludeAntigravityOnlyWhenEnabled() {
        #expect(AIStateMonitor.defaultActivityDetectors(providers: [.antigravity]).contains {
            $0 is AntigravitySessionActivityDetector
        })
        #expect(!AIStateMonitor.defaultActivityDetectors(providers: [.claude]).contains {
            $0 is AntigravitySessionActivityDetector
        })
    }

    @Test
    func detectsRunningConversationWithFractionalTimestampsAndWorkspaceFallback() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let desktopDir = dir.appendingPathComponent("antigravity")
        let ideDir = dir.appendingPathComponent("antigravity-ide")
        try FileManager.default.createDirectory(at: desktopDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: ideDir, withIntermediateDirectories: true)
        let desktopDB = desktopDir.appendingPathComponent("conversation_summaries.db")
        let ideDB = ideDir.appendingPathComponent("conversation_summaries.db")
        let walURL = URL(fileURLWithPath: desktopDB.path + "-wal")
        try Data().write(to: walURL)

        let recentTS = formatISO(referenceDate.addingTimeInterval(-120), fractional: "123456")
        let startTS = formatISO(referenceDate.addingTimeInterval(-600), fractional: "789")
        let ideTS = formatISO(referenceDate.addingTimeInterval(-60), fractional: "12345")

        try createTable(at: desktopDB)
        try insertSummary(
            at: desktopDB,
            id: "conv-running",
            title: "Fix Quota Probe",
            modified: recentTS,
            workspaceURIs: #"["file:///Users/demo/zisla"]"#,
            status: "CASCADE_RUN_STATUS_RUNNING",
            notFullyIdle: 1,
            lastUserInput: startTS,
            appDataDir: "antigravity"
        )
        try createTable(at: ideDB)
        try insertSummary(
            at: ideDB,
            id: "conv-ide",
            title: "",
            modified: ideTS,
            workspaceURIs: #"[]"#,
            status: "CASCADE_RUN_STATUS_RUNNING",
            notFullyIdle: 0,
            lastUserInput: "0001-01-01 00:00:00+00:00",
            appDataDir: "antigravity-ide"
        )

        let detector = AntigravitySessionActivityDetector(
            databaseURLs: [desktopDB, ideDB],
            maxSessions: 4,
            recencyThreshold: 1_800,
            now: { referenceDate },
            runningProcessIdentifiers: { [6_033] }
        )
        #expect(Set(detector.activityFileURLs) == Set([desktopDB, walURL, ideDB]))

        let tasks = try detector.activeTasks()
        #expect(tasks.count == 2)

        let ideTask = tasks[0]
        #expect(ideTask.id == AntigravitySessionActivityDetector.taskID(forConversationID: "conv-ide"))
        #expect(ideTask.provider == .antigravity)
        #expect(ideTask.title == "Antigravity")
        #expect(ideTask.detail == "IDE")
        #expect(ideTask.startedAt == ideTask.updatedAt)
        #expect(ideTask.processIdentifier == 6_033)

        let desktopTask = tasks[1]
        #expect(desktopTask.id == AntigravitySessionActivityDetector.taskID(forConversationID: "conv-running"))
        #expect(desktopTask.title == "Fix Quota Probe")
        #expect(desktopTask.detail == "zisla")
        let startedAt = try #require(desktopTask.startedAt)
        #expect(startedAt < desktopTask.updatedAt)
        #expect(desktopTask.processIdentifier == 6_033)
    }

    @Test
    func bubblesActiveChildrenUpToRootDeduplicatesAndHandlesCyclesAndKilledRows() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("conversation_summaries.db")
        try createTable(at: dbURL)

        let parentTS = formatISO(referenceDate.addingTimeInterval(-300), fractional: "000")
        let child1TS = formatISO(referenceDate.addingTimeInterval(-60), fractional: "500")
        let child2TS = formatISO(referenceDate.addingTimeInterval(-30), fractional: "900")
        let deadTS = formatISO(referenceDate.addingTimeInterval(-10), fractional: "000")

        // Idle parent should appear once using the newest active child's timestamp.
        try insertSummary(at: dbURL, id: "root", title: "Parent Chat", modified: parentTS, status: "CASCADE_RUN_STATUS_IDLE", notFullyIdle: 0)
        try insertSummary(at: dbURL, id: "child-1", title: "Sub 1", modified: child1TS, status: "CASCADE_RUN_STATUS_IDLE", parentID: "root", notFullyIdle: 1)
        try insertSummary(at: dbURL, id: "child-2", title: "Sub 2", modified: child2TS, status: "CASCADE_RUN_STATUS_RUNNING", parentID: "root", notFullyIdle: 1)
        // Killed root suppresses active child; killed child must not wake an alive idle parent.
        try insertSummary(at: dbURL, id: "killed-root", title: "Dead Root", modified: parentTS, status: "CASCADE_RUN_STATUS_IDLE", killed: 1)
        try insertSummary(at: dbURL, id: "alive-child", title: "Orphan", modified: deadTS, status: "CASCADE_RUN_STATUS_RUNNING", parentID: "killed-root", notFullyIdle: 1)
        try insertSummary(at: dbURL, id: "alive-idle-parent", title: "Alive Idle", modified: parentTS, status: "CASCADE_RUN_STATUS_IDLE", notFullyIdle: 0)
        try insertSummary(at: dbURL, id: "killed-child", title: "Killed Child", modified: deadTS, status: "CASCADE_RUN_STATUS_RUNNING", parentID: "alive-idle-parent", notFullyIdle: 1, killed: 1)
        try insertSummary(at: dbURL, id: "killed-self", title: "Dead Self", modified: deadTS, status: "CASCADE_RUN_STATUS_RUNNING", notFullyIdle: 1, killed: 1)
        // Standalone background activity (IDLE status with not_fully_idle = 1) still activates its parent.
        try insertSummary(at: dbURL, id: "bg-parent", title: "BG Parent", modified: parentTS, status: "CASCADE_RUN_STATUS_IDLE", notFullyIdle: 0)
        try insertSummary(at: dbURL, id: "bg-child", title: "BG Child", modified: child1TS, status: "CASCADE_RUN_STATUS_IDLE", parentID: "bg-parent", notFullyIdle: 1)
        // Cyclic parents must terminate without infinite recursion.
        try insertSummary(at: dbURL, id: "cyc-a", title: "Cycle A", modified: child1TS, status: "CASCADE_RUN_STATUS_RUNNING", parentID: "cyc-b", notFullyIdle: 1)
        try insertSummary(at: dbURL, id: "cyc-b", title: "Cycle B", modified: child1TS, status: "CASCADE_RUN_STATUS_IDLE", parentID: "cyc-a", notFullyIdle: 0)

        let tasks = try AntigravitySessionActivityDetector(
            databaseURLs: [dbURL],
            maxSessions: 10,
            recencyThreshold: 1_800,
            now: { referenceDate },
            runningProcessIdentifiers: { [1_234] }
        ).activeTasks()

        let byID = Dictionary(uniqueKeysWithValues: tasks.map { ($0.id, $0) })
        #expect(byID.count == 3)
        let rootTask = try #require(byID[AntigravitySessionActivityDetector.taskID(forConversationID: "root")])
        #expect(rootTask.title == "Parent Chat")
        #expect(abs(rootTask.updatedAt.timeIntervalSince(referenceDate.addingTimeInterval(-29.1))) < 0.01)
        #expect(byID[AntigravitySessionActivityDetector.taskID(forConversationID: "bg-parent")] != nil)
        #expect(byID[AntigravitySessionActivityDetector.taskID(forConversationID: "alive-idle-parent")] == nil)
        #expect(byID[AntigravitySessionActivityDetector.taskID(forConversationID: "killed-root")] == nil)
        #expect(byID[AntigravitySessionActivityDetector.taskID(forConversationID: "killed-self")] == nil)
    }

    @Test
    func idleExpiredMissingDatabasesDoNotInspectProcesses() throws {
        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let dbURL = dir.appendingPathComponent("conversation_summaries.db")
        let missing = dir.appendingPathComponent("missing.db")
        try createTable(at: dbURL)

        let recentTS = formatISO(referenceDate.addingTimeInterval(-60), fractional: "000")
        let staleTS = formatISO(referenceDate.addingTimeInterval(-3_600), fractional: "000")
        try insertSummary(at: dbURL, id: "idle-row", title: "Idle", modified: recentTS, status: "CASCADE_RUN_STATUS_IDLE", notFullyIdle: 0)
        try insertSummary(at: dbURL, id: "cli-empty", title: "CLI", modified: recentTS, status: "", notFullyIdle: 0)
        try insertSummary(at: dbURL, id: "stale-row", title: "Old", modified: staleTS, status: "CASCADE_RUN_STATUS_RUNNING", notFullyIdle: 1)

        let tasks = try AntigravitySessionActivityDetector(
            databaseURLs: [dbURL, missing],
            recencyThreshold: 1_800,
            now: { referenceDate },
            runningProcessIdentifiers: {
                Issue.record("Idle databases must not query running processes")
                return []
            }
        ).activeTasks()
        #expect(tasks.isEmpty)
    }

    @Test
    func ranksAntigravityProcessesAndRejectsSymlinksAndCorruptDatabases() throws {
        let ps = Data("""
        9001 /usr/local/bin/agy agy chat
        6033 /Applications/Antigravity.app/Contents/Resources/bin/language_server --standalone --app_data_dir antigravity
        5999 /Applications/Antigravity.app/Contents/MacOS/Antigravity
        7000 /Applications/Antigravity.app/Contents/Frameworks/Antigravity Helper.app/Contents/MacOS/Antigravity Helper --type=gpu-process
        8000 /usr/bin/node node antigravity.js
        """.utf8)
        #expect(AntigravitySessionActivityDetector.parseRunningProcessIdentifiers(ps) == [5_999, 6_033, 9_001])

        let dir = makeTempDir()
        defer { try? FileManager.default.removeItem(at: dir) }
        let realDB = dir.appendingPathComponent("real.db")
        try createTable(at: realDB)
        let linkDB = dir.appendingPathComponent("link.db")
        try FileManager.default.createSymbolicLink(at: linkDB, withDestinationURL: realDB)
        #expect(throws: AIStateRepositoryError.self) {
            try AntigravitySessionActivityDetector(databaseURLs: [linkDB]).activeTasks()
        }

        let emptyDB = dir.appendingPathComponent("empty.db")
        var db: OpaquePointer?
        try #require(sqlite3_open(emptyDB.path, &db) == SQLITE_OK)
        sqlite3_close(db)
        #expect(throws: AIStateRepositoryError.self) {
            try AntigravitySessionActivityDetector(databaseURLs: [emptyDB]).activeTasks()
        }
    }

    private func makeTempDir() -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-anti-activity-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private func formatISO(_ date: Date, fractional: String) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        let base = formatter.string(from: date).replacingOccurrences(of: "Z", with: "").replacingOccurrences(of: "T", with: " ")
        return "\(base).\(fractional)+00:00"
    }

    private func createTable(at url: URL) throws {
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

    private func insertSummary(
        at url: URL,
        id: String,
        title: String,
        modified: String,
        workspaceURIs: String = "[]",
        status: String,
        parentID: String = "",
        notFullyIdle: Int64 = 0,
        killed: Int64 = 0,
        lastUserInput: String = "0001-01-01 00:00:00+00:00",
        appDataDir: String = "antigravity"
    ) throws {
        var db: OpaquePointer?
        try #require(sqlite3_open(url.path, &db) == SQLITE_OK && db != nil)
        defer { sqlite3_close(db) }
        let sql = """
        INSERT INTO conversation_summaries (
            conversation_id, title, last_modified_time, workspace_uris, status,
            parent_conversation_id, not_fully_idle, killed, last_user_input_time, app_data_dir
        ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        """
        var stmt: OpaquePointer?
        try #require(sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK && stmt != nil)
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, id, -1, transient)
        sqlite3_bind_text(stmt, 2, title, -1, transient)
        sqlite3_bind_text(stmt, 3, modified, -1, transient)
        sqlite3_bind_text(stmt, 4, workspaceURIs, -1, transient)
        sqlite3_bind_text(stmt, 5, status, -1, transient)
        sqlite3_bind_text(stmt, 6, parentID, -1, transient)
        sqlite3_bind_int64(stmt, 7, notFullyIdle)
        sqlite3_bind_int64(stmt, 8, killed)
        sqlite3_bind_text(stmt, 9, lastUserInput, -1, transient)
        sqlite3_bind_text(stmt, 10, appDataDir, -1, transient)
        try #require(sqlite3_step(stmt) == SQLITE_DONE)
    }
}
