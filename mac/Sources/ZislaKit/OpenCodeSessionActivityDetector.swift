import Darwin
import Foundation
import SQLite3
import ZislaCore

/// Infers active AI sessions from OpenCode's SQLite database.
///
/// Database path: `~/.local/share/opencode/opencode.db`.
/// Supports OpenCode v2 (`session_v2` / `session_message`) and legacy v1 (`session` / `message`).
public final class OpenCodeSessionActivityDetector: AIActivityDetecting {
    private struct LegacySessionRow {
        var id: String
        var title: String
        var createdAt: Int64
        var updatedAt: Int64
        var latestRole: String?
        var latestCompleted: Int64?
        var latestUserCreated: Int64?
        var latestAssistantCreated: Int64?
        var latestAssistantCompleted: Int64?
        var latestAssistantFinish: String?
        var latestModel: String?
        var latestVariant: String?
        var latestFinish: String?
    }

    private struct V2SessionRow {
        var id: String
        var title: String
        var slug: String
        var createdAt: Int64
        var updatedAt: Int64
        var timeBusy: Int64?
        var timeIdle: Int64?
        var model: String?
        var variant: String?
        var latestMessageType: String?
        var latestMessageUpdated: Int64?
        var latestMessageCompleted: Int64?
        var latestMessageFinish: String?
    }

    public let databaseURL: URL
    public let maxSessions: Int
    public let recencyThreshold: TimeInterval

    private let fileManager: FileManager
    private let now: () -> Date
    private let runningProcessIdentifiers: () -> [Int32]

    public init(
        databaseURL: URL? = nil,
        maxSessions: Int = 10,
        recencyThreshold: TimeInterval = 30 * 60,
        fileManager: FileManager = .default,
        runningProcessIdentifiers: @escaping () -> [Int32] = OpenCodeSessionActivityDetector.defaultRunningProcessIdentifiers,
        now: @escaping () -> Date = Date.init
    ) {
        if let databaseURL {
            self.databaseURL = databaseURL
        } else {
            self.databaseURL = Self.defaultDatabaseURL(
                home: fileManager.homeDirectoryForCurrentUser
            )
        }
        self.maxSessions = max(1, maxSessions)
        self.recencyThreshold = recencyThreshold.isFinite ? max(0, recencyThreshold) : .greatestFiniteMagnitude
        self.fileManager = fileManager
        self.runningProcessIdentifiers = runningProcessIdentifiers
        self.now = now
    }

    public var activityFileURLs: [URL] {
        [databaseURL, URL(fileURLWithPath: databaseURL.path + "-wal")]
            .filter { fileManager.fileExists(atPath: $0.path) }
    }

    public func activeTasks() throws -> [AIProgressTask] {
        var info = stat()
        guard lstat(databaseURL.path, &info) == 0 else {
            if errno == ENOENT { return [] }
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 OpenCode 数据库"))
        }
        guard (info.st_mode & S_IFMT) == S_IFREG else {
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 OpenCode 数据库"))
        }
        return try queryActiveSessions()
    }

    public static func taskID(forSessionID sessionID: String) -> String {
        "opencode-session-\(sessionID)"
    }

    public static func defaultDatabaseURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        home.appendingPathComponent(".local/share/opencode/opencode.db", isDirectory: false)
    }

    public static func defaultRunningProcessIdentifiers() -> [Int32] {
        guard let data = CodexSessionActivityDetector.runProcessOutput(
            executableURL: URL(fileURLWithPath: "/bin/ps"),
            arguments: ["-axo", "pid=,comm=,args="],
            timeout: 2
        ) else { return [] }
        return parseRunningProcessIdentifiers(data)
    }

    static func parseRunningProcessIdentifiers(_ data: Data) -> [Int32] {
        let executableNames: Set<String> = ["opencode", "opencode-cli", "OpenCode"]
        return String(decoding: data, as: UTF8.self)
            .split(whereSeparator: \.isNewline)
            .compactMap { line -> Int32? in
                let fields = line.split(whereSeparator: \.isWhitespace)
                guard fields.count >= 2,
                      let processIdentifier = Int32(fields[0]),
                      executableNames.contains(URL(fileURLWithPath: String(fields[1])).lastPathComponent)
                else { return nil }
                return processIdentifier
            }
            .sorted(by: >)
    }

    // MARK: - SQLite Query

    private func queryActiveSessions() throws -> [AIProgressTask] {
        // Resolve ancestor symlinks (such as /var -> /private/var on macOS) without dereferencing the leaf file.
        var resolvedParent = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(databaseURL.deletingLastPathComponent().path, &resolvedParent) != nil else {
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 OpenCode 数据库"))
        }
        let parentPath = String(
            decoding: resolvedParent.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        let openPath = parentPath + "/" + databaseURL.lastPathComponent
        var db: OpaquePointer?
        let openResult = sqlite3_open_v2(
            openPath,
            &db,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW,
            nil
        )
        guard openResult == SQLITE_OK, let db else {
            let message = SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法打开 OpenCode 数据库"))
            sqlite3_close(db)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_close(db) }

        // Set a short busy timeout to avoid blocking if the DB is locked.
        sqlite3_busy_timeout(db, 500)

        let tables = try tableNames(in: db)
        let hasV2 = tables.contains("session_v2")
        let hasLegacy = tables.contains("session") && tables.contains("message")
        guard hasV2 || hasLegacy else {
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法查询 OpenCode 会话"))
        }

        let referenceTime = now().timeIntervalSince1970
        var mergedByID: [String: AIProgressTask] = [:]
        if hasLegacy {
            for task in try queryLegacySessions(in: db, excludeV2Sessions: hasV2, now: referenceTime) {
                mergedByID[task.id] = task
            }
        }
        if hasV2 {
            // session_v2 takes precedence when both v1 and v2 tables carry the same session ID.
            for task in try queryV2Sessions(in: db, hasSessionMessage: tables.contains("session_message"), now: referenceTime) {
                mergedByID[task.id] = task
            }
        }

        var tasks = Array(mergedByID.values.sorted {
            if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
            return $0.id < $1.id
        }.prefix(maxSessions))
        guard !tasks.isEmpty else { return [] }
        let processIdentifier = runningProcessIdentifiers().first
        for index in tasks.indices {
            tasks[index].processIdentifier = processIdentifier
        }
        return tasks
    }

    private func tableNames(in db: OpaquePointer) throws -> Set<String> {
        var stmt: OpaquePointer?
        let sql = "SELECT name FROM sqlite_master WHERE type = 'table'"
        guard sqlite3_prepare_v3(db, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &stmt, nil) == SQLITE_OK,
              let stmt else {
            let message = SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法查询 OpenCode 会话"))
            sqlite3_finalize(stmt)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_finalize(stmt) }
        var names: Set<String> = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                if let name = SQLiteTextColumn.string(from: stmt, at: 0) {
                    names.insert(name)
                }
            case SQLITE_DONE:
                return names
            default:
                throw AIStateRepositoryError.storageFailure(
                    SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法读取 OpenCode 会话"))
                )
            }
        }
    }

    static func v2SessionQuerySQL(hasSessionMessage: Bool) -> String {
        if hasSessionMessage {
            return """
            WITH recent AS MATERIALIZED (
                SELECT s.id, s.title, s.slug, s.time_created, s.time_updated, s.time_busy, s.time_idle, s.model
                FROM session_v2 s
                WHERE s.time_archived IS NULL AND s.time_suspended IS NULL
                ORDER BY MAX(COALESCE(s.time_busy, 0), s.time_updated) DESC
                LIMIT ?
            )
            SELECT s.id, s.title, s.slug, s.time_created, s.time_updated, s.time_busy, s.time_idle,
                   COALESCE(json_extract(s.model, '$.id'), json_extract(m.data, '$.model.id'), json_extract(m.data, '$.modelID')) AS model,
                   COALESCE(json_extract(s.model, '$.variant'), json_extract(m.data, '$.model.variant'), json_extract(m.data, '$.variant')) AS variant,
                   m.type AS latest_type,
                   m.time_updated AS latest_updated,
                   json_extract(m.data, '$.time.completed') AS latest_completed,
                   json_extract(m.data, '$.finish') AS latest_finish
            FROM recent s
            LEFT JOIN session_message m ON m.id = (
                SELECT m2.id
                FROM session_message m2
                WHERE m2.session_id = s.id
                ORDER BY m2.seq DESC, m2.time_updated DESC, m2.id DESC
                LIMIT 1
            )
            ORDER BY MAX(COALESCE(s.time_busy, 0), s.time_updated) DESC
            """
        }
        return """
        SELECT s.id, s.title, s.slug, s.time_created, s.time_updated, s.time_busy, s.time_idle,
               json_extract(s.model, '$.id') AS model,
               json_extract(s.model, '$.variant') AS variant,
               NULL AS latest_type,
               NULL AS latest_updated,
               NULL AS latest_completed,
               NULL AS latest_finish
        FROM session_v2 s
        WHERE s.time_archived IS NULL AND s.time_suspended IS NULL
        ORDER BY MAX(COALESCE(s.time_busy, 0), s.time_updated) DESC
        LIMIT ?
        """
    }

    static func legacySessionQuerySQL(excludeV2Sessions: Bool) -> String {
        let v2Exclusion = excludeV2Sessions
            ? "AND NOT EXISTS (SELECT 1 FROM session_v2 v2 WHERE v2.id = s.id)"
            : ""
        return """
        WITH recent AS MATERIALIZED (
            SELECT s.id, s.title, s.time_created, s.time_updated
            FROM session s
            WHERE s.time_archived IS NULL
              \(v2Exclusion)
            ORDER BY s.time_updated DESC
            LIMIT ?
        )
        SELECT s.id, s.title, s.time_created, s.time_updated,
               json_extract(m.data, '$.role') AS role,
               json_extract(m.data, '$.time.completed') AS completed,
               (
                   SELECT MAX(CAST(json_extract(m2.data, '$.time.created') AS INTEGER))
                   FROM message m2
                   WHERE m2.session_id = s.id
                     AND json_extract(m2.data, '$.role') = 'user'
               ) AS latest_user_created,
               (
                   SELECT json_extract(m2.data, '$.time.created')
                   FROM message m2
                   WHERE m2.session_id = s.id
                     AND json_extract(m2.data, '$.role') = 'assistant'
                   ORDER BY CAST(json_extract(m2.data, '$.time.created') AS INTEGER) DESC,
                            m2.time_updated DESC,
                            m2.id DESC
                   LIMIT 1
               ) AS latest_assistant_created,
               (
                   SELECT json_extract(m2.data, '$.time.completed')
                   FROM message m2
                   WHERE m2.session_id = s.id
                     AND json_extract(m2.data, '$.role') = 'assistant'
                   ORDER BY CAST(json_extract(m2.data, '$.time.created') AS INTEGER) DESC,
                            m2.time_updated DESC,
                            m2.id DESC
                   LIMIT 1
               ) AS latest_assistant_completed,
               (
                   SELECT json_extract(m2.data, '$.finish')
                   FROM message m2
                   WHERE m2.session_id = s.id
                     AND json_extract(m2.data, '$.role') = 'assistant'
                   ORDER BY CAST(json_extract(m2.data, '$.time.created') AS INTEGER) DESC,
                            m2.time_updated DESC,
                            m2.id DESC
                   LIMIT 1
               ) AS latest_assistant_finish,
               COALESCE(
                   json_extract(m.data, '$.modelID'),
                   json_extract(m.data, '$.model.modelID'),
                   (
                       SELECT COALESCE(
                           json_extract(m2.data, '$.modelID'),
                           json_extract(m2.data, '$.model.modelID')
                       )
                       FROM message m2
                       WHERE m2.session_id = s.id
                         AND (
                             json_extract(m2.data, '$.modelID') IS NOT NULL
                             OR json_extract(m2.data, '$.model.modelID') IS NOT NULL
                         )
                       ORDER BY m2.time_updated DESC, m2.id DESC
                       LIMIT 1
                   )
               ) AS model,
               COALESCE(
                   json_extract(m.data, '$.variant'),
                   json_extract(m.data, '$.model.variant'),
                   (
                       SELECT COALESCE(
                           json_extract(m2.data, '$.variant'),
                           json_extract(m2.data, '$.model.variant')
                       )
                       FROM message m2
                       WHERE m2.session_id = s.id
                         AND (
                             json_extract(m2.data, '$.variant') IS NOT NULL
                             OR json_extract(m2.data, '$.model.variant') IS NOT NULL
                         )
                       ORDER BY m2.time_updated DESC, m2.id DESC
                       LIMIT 1
                   )
               ) AS variant,
               json_extract(m.data, '$.finish') AS finish
        FROM recent s
        LEFT JOIN message m ON m.id = (
            SELECT m2.id
            FROM message m2
            WHERE m2.session_id = s.id
            ORDER BY m2.time_updated DESC, m2.time_created DESC, m2.id DESC
            LIMIT 1
        )
        ORDER BY s.time_updated DESC
        """
    }

    private func queryV2Sessions(
        in db: OpaquePointer,
        hasSessionMessage: Bool,
        now referenceTime: TimeInterval
    ) throws -> [AIProgressTask] {
        let queryLimit = Int64(max(maxSessions * 4, 20))
        let sql = Self.v2SessionQuerySQL(hasSessionMessage: hasSessionMessage)

        var stmt: OpaquePointer?
        let prepareResult = sqlite3_prepare_v3(db, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &stmt, nil)
        guard prepareResult == SQLITE_OK, let stmt else {
            let message = SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法查询 OpenCode 会话"))
            sqlite3_finalize(stmt)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_bind_int64(stmt, 1, queryLimit) == SQLITE_OK else {
            throw AIStateRepositoryError.storageFailure(
                SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法设置 OpenCode 会话查询范围"))
            )
        }

        var rows: [V2SessionRow] = []
        readRows: while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                let id = SQLiteTextColumn.string(from: stmt, at: 0) ?? ""
                guard !id.isEmpty else { continue }
                rows.append(V2SessionRow(
                    id: id,
                    title: SQLiteTextColumn.string(from: stmt, at: 1)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    slug: SQLiteTextColumn.string(from: stmt, at: 2)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    createdAt: sqlite3_column_int64(stmt, 3),
                    updatedAt: sqlite3_column_int64(stmt, 4),
                    timeBusy: optionalInt64Column(stmt, 5),
                    timeIdle: optionalInt64Column(stmt, 6),
                    model: SQLiteTextColumn.string(from: stmt, at: 7),
                    variant: SQLiteTextColumn.string(from: stmt, at: 8),
                    latestMessageType: SQLiteTextColumn.string(from: stmt, at: 9),
                    latestMessageUpdated: optionalInt64Column(stmt, 10),
                    latestMessageCompleted: optionalInt64Column(stmt, 11),
                    latestMessageFinish: SQLiteTextColumn.string(from: stmt, at: 12)
                ))
            case SQLITE_DONE:
                break readRows
            default:
                throw AIStateRepositoryError.storageFailure(
                    SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法读取 OpenCode 会话"))
                )
            }
        }

        return rows.compactMap { row -> AIProgressTask? in
            let activityMs: Int64 = if let timeBusy = row.timeBusy, timeBusy > 0 {
                max(timeBusy, row.latestMessageUpdated ?? timeBusy)
            } else {
                max(row.latestMessageUpdated ?? 0, row.updatedAt)
            }
            guard referenceTime - Double(activityMs) / 1000 < recencyThreshold else { return nil }

            let isActive: Bool
            if let timeBusy = row.timeBusy, timeBusy > 0 {
                let notIdle = row.timeIdle == nil || timeBusy > row.timeIdle!
                let supersededByIdleMessage = row.latestMessageType == "idle"
                    && (row.latestMessageUpdated ?? 0) >= timeBusy
                isActive = notIdle && !supersededByIdleMessage
            } else {
                isActive = row.latestMessageType == "user"
                    || (row.latestMessageType == "assistant"
                        && (row.latestMessageCompleted == nil
                            || row.latestMessageCompleted == 0
                            || row.latestMessageFinish == nil
                            || row.latestMessageFinish == "tool-calls"))
            }
            guard isActive else { return nil }

            let title = !row.title.isEmpty ? row.title : (!row.slug.isEmpty ? row.slug : "opencode")
            return AIProgressTask(
                id: Self.taskID(forSessionID: row.id),
                provider: .opencode,
                title: title,
                detail: row.model,
                progress: nil,
                status: .running,
                updatedAt: Date(timeIntervalSince1970: Double(activityMs) / 1000),
                sessionURL: nil,
                effort: row.variant,
                startedAt: Date(timeIntervalSince1970: Double(row.createdAt) / 1000)
            )
        }
    }

    private func queryLegacySessions(
        in db: OpaquePointer,
        excludeV2Sessions: Bool,
        now referenceTime: TimeInterval
    ) throws -> [AIProgressTask] {
        let sql = Self.legacySessionQuerySQL(excludeV2Sessions: excludeV2Sessions)

        var stmt: OpaquePointer?
        let prepareResult = sqlite3_prepare_v3(db, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &stmt, nil)
        guard prepareResult == SQLITE_OK, let stmt else {
            let message = SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法查询 OpenCode 会话"))
            sqlite3_finalize(stmt)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_finalize(stmt) }

        guard sqlite3_bind_int64(stmt, 1, Int64(maxSessions)) == SQLITE_OK else {
            throw AIStateRepositoryError.storageFailure(
                SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法设置 OpenCode 会话查询范围"))
            )
        }

        var rows: [LegacySessionRow] = []
        readRows: while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW:
                let id = SQLiteTextColumn.string(from: stmt, at: 0) ?? ""
                let title = SQLiteTextColumn.string(from: stmt, at: 1) ?? "opencode"
                let createdAt = sqlite3_column_int64(stmt, 2)
                let updatedAt = sqlite3_column_int64(stmt, 3)
                let role = SQLiteTextColumn.string(from: stmt, at: 4)
                let completed = sqlite3_column_type(stmt, 5) == SQLITE_NULL
                    ? nil
                    : sqlite3_column_int64(stmt, 5)
                let latestUserCreated = optionalInt64Column(stmt, 6)
                let latestAssistantCreated = optionalInt64Column(stmt, 7)
                let latestAssistantCompleted = optionalInt64Column(stmt, 8)
                let latestAssistantFinish = SQLiteTextColumn.string(from: stmt, at: 9)
                let model = SQLiteTextColumn.string(from: stmt, at: 10)
                let variant = SQLiteTextColumn.string(from: stmt, at: 11)
                let finish = SQLiteTextColumn.string(from: stmt, at: 12)

                guard !id.isEmpty else { continue }
                rows.append(LegacySessionRow(
                    id: id,
                    title: title,
                    createdAt: createdAt,
                    updatedAt: updatedAt,
                    latestRole: role,
                    latestCompleted: completed,
                    latestUserCreated: latestUserCreated,
                    latestAssistantCreated: latestAssistantCreated,
                    latestAssistantCompleted: latestAssistantCompleted,
                    latestAssistantFinish: latestAssistantFinish,
                    latestModel: model,
                    latestVariant: variant,
                    latestFinish: finish
                ))
            case SQLITE_DONE:
                break readRows
            default:
                throw AIStateRepositoryError.storageFailure(
                    SQLiteErrorMessage.string(for: db, fallback: AppLocalization.text("无法读取 OpenCode 会话"))
                )
            }
        }

        return rows.compactMap { row -> AIProgressTask? in
            guard referenceTime - Double(row.updatedAt) / 1000 < recencyThreshold else { return nil }

            let isActive: Bool
            if let latestUserCreated = row.latestUserCreated,
               latestUserCreated > (row.latestAssistantCreated ?? 0) {
                isActive = true
            } else if let assistantCreated = row.latestAssistantCreated {
                isActive = row.latestAssistantCompleted == nil
                    || row.latestAssistantCompleted == 0
                    || row.latestAssistantFinish != "stop"
                    || assistantCreated == 0
            } else {
                isActive = row.latestRole == "user"
            }
            guard isActive else { return nil }

            return AIProgressTask(
                id: Self.taskID(forSessionID: row.id),
                provider: .opencode,
                title: row.title.isEmpty ? "opencode" : row.title,
                detail: row.latestModel,
                progress: nil,
                status: .running,
                updatedAt: Date(timeIntervalSince1970: Double(row.updatedAt) / 1000),
                sessionURL: nil,
                effort: row.latestVariant,
                startedAt: Date(timeIntervalSince1970: Double(row.createdAt) / 1000)
            )
        }
    }

    private func optionalInt64Column(_ stmt: OpaquePointer?, _ index: Int32) -> Int64? {
        guard sqlite3_column_type(stmt, index) != SQLITE_NULL else { return nil }
        return sqlite3_column_int64(stmt, index)
    }
}
