import Darwin
import Foundation
import SQLite3
import ZislaCore

/// Infers active Antigravity sessions from its local `conversation_summaries.db` SQLite stores.
///
/// Paths: `~/.gemini/{antigravity,antigravity-ide,antigravity-cli}/conversation_summaries.db`.
/// Active child subagents bubble up to their root conversation so the island tracks one running
/// entry per top-level chat.
public final class AntigravitySessionActivityDetector: AIActivityDetecting {
    private struct SummaryRow {
        let conversationID: String
        let title: String
        let updatedAt: Date
        let workspaceURIs: String
        let status: String
        let parentConversationID: String
        let notFullyIdle: Int64
        let killed: Int64
        let lastUserInputTime: Date?
        let appDataDir: String
        let sourceClient: String
    }

    public static let taskIDPrefix = "antigravity-session-"

    public let databaseURLs: [URL]
    public let maxSessions: Int
    public let recencyThreshold: TimeInterval

    private let fileManager: FileManager
    private let now: () -> Date
    private let runningProcessIdentifiers: () -> [Int32]

    public init(
        databaseURLs: [URL]? = nil,
        maxSessions: Int = 4,
        recencyThreshold: TimeInterval = 30 * 60,
        now: @escaping () -> Date = Date.init,
        fileManager: FileManager = .default,
        runningProcessIdentifiers: @escaping () -> [Int32] = AntigravitySessionActivityDetector.defaultRunningProcessIdentifiers
    ) {
        self.databaseURLs = databaseURLs ?? Self.defaultDatabaseURLs(
            home: fileManager.homeDirectoryForCurrentUser
        )
        self.maxSessions = max(1, maxSessions)
        self.recencyThreshold = recencyThreshold.isFinite ? max(0, recencyThreshold) : .greatestFiniteMagnitude
        self.now = now
        self.fileManager = fileManager
        self.runningProcessIdentifiers = runningProcessIdentifiers
    }

    public var activityFileURLs: [URL] {
        databaseURLs.flatMap { url in
            [url, URL(fileURLWithPath: url.path + "-wal")]
        }.filter { fileManager.fileExists(atPath: $0.path) }
    }

    public static func taskID(forConversationID conversationID: String) -> String {
        "\(taskIDPrefix)\(conversationID)"
    }

    public static func defaultDatabaseURLs(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [URL] {
        ["antigravity", "antigravity-ide", "antigravity-cli"].map { client in
            home.appendingPathComponent(".gemini/\(client)/conversation_summaries.db", isDirectory: false)
        }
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
        var candidates: [(rank: Int, pid: Int32)] = []
        for rawLine in String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            guard let spaceIndex = trimmed.firstIndex(where: \.isWhitespace),
                  let pid = Int32(trimmed[..<spaceIndex]) else { continue }
            let rest = trimmed[spaceIndex...].trimmingCharacters(in: .whitespaces)
            let lower = rest.lowercased()
            let rank: Int?
            if lower.contains("/antigravity.app/contents/macos/antigravity") {
                rank = 0
            } else if lower.contains("language_server"),
                      lower.contains("--app_data_dir antigravity") || lower.contains("--app_data_dir=antigravity") {
                rank = 1
            } else if let firstToken = rest.split(whereSeparator: \.isWhitespace).first,
                      URL(fileURLWithPath: String(firstToken)).lastPathComponent == "agy" {
                rank = 2
            } else {
                rank = nil
            }
            if let rank {
                candidates.append((rank, pid))
            }
        }
        return candidates.sorted {
            $0.rank != $1.rank ? $0.rank < $1.rank : $0.pid > $1.pid
        }.map(\.pid)
    }

    public func activeTasks() throws -> [AIProgressTask] {
        let referenceDate = now()
        var mergedByID: [String: AIProgressTask] = [:]
        for databaseURL in databaseURLs {
            let tasks = try activeTasks(inDatabaseAt: databaseURL, now: referenceDate)
            for task in tasks {
                if let existing = mergedByID[task.id], existing.updatedAt >= task.updatedAt {
                    continue
                }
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

    private func activeTasks(inDatabaseAt databaseURL: URL, now referenceDate: Date) throws -> [AIProgressTask] {
        var info = stat()
        guard lstat(databaseURL.path, &info) == 0 else {
            if errno == ENOENT { return [] }
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 Antigravity 会话数据库"))
        }
        guard (info.st_mode & S_IFMT) == S_IFREG else {
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 Antigravity 会话数据库"))
        }
        // Resolve ancestor symlinks (such as /var -> /private/var on macOS) without dereferencing the leaf file.
        var resolvedParent = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(databaseURL.deletingLastPathComponent().path, &resolvedParent) != nil else {
            throw AIStateRepositoryError.storageFailure(AppLocalization.text("无法打开 Antigravity 会话数据库"))
        }
        let parentPath = String(
            decoding: resolvedParent.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        let openPath = parentPath + "/" + databaseURL.lastPathComponent
        var database: OpaquePointer?
        let openResult = sqlite3_open_v2(
            openPath,
            &database,
            SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW,
            nil
        )
        guard openResult == SQLITE_OK, let database else {
            let message = SQLiteErrorMessage.string(for: database, fallback: AppLocalization.text("无法打开 Antigravity 会话数据库"))
            sqlite3_close(database)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 500)

        let sql = """
        SELECT conversation_id, title, last_modified_time, workspace_uris, status,
               parent_conversation_id, not_fully_idle, killed, last_user_input_time, app_data_dir
        FROM conversation_summaries
        ORDER BY last_modified_time DESC
        LIMIT 256
        """
        var statement: OpaquePointer?
        let prepareResult = sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil)
        guard prepareResult == SQLITE_OK, let statement else {
            let message = SQLiteErrorMessage.string(for: database, fallback: AppLocalization.text("无法查询 Antigravity 会话"))
            sqlite3_finalize(statement)
            throw AIStateRepositoryError.storageFailure(message)
        }
        defer { sqlite3_finalize(statement) }

        let sourceClient = databaseURL.deletingLastPathComponent().lastPathComponent
        var rows: [SummaryRow] = []
        var rowsByID: [String: SummaryRow] = [:]
        readRows: while true {
            switch sqlite3_step(statement) {
            case SQLITE_ROW:
                guard let conversationID = SQLiteTextColumn.string(from: statement, at: 0)?
                    .trimmingCharacters(in: .whitespacesAndNewlines),
                    !conversationID.isEmpty,
                    let modifiedText = SQLiteTextColumn.string(from: statement, at: 2),
                    let updatedAt = Self.parseTimestamp(modifiedText) else { continue }
                let row = SummaryRow(
                    conversationID: conversationID,
                    title: SQLiteTextColumn.string(from: statement, at: 1)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    updatedAt: updatedAt,
                    workspaceURIs: SQLiteTextColumn.string(from: statement, at: 3) ?? "",
                    status: SQLiteTextColumn.string(from: statement, at: 4) ?? "",
                    parentConversationID: SQLiteTextColumn.string(from: statement, at: 5)?
                        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
                    notFullyIdle: sqlite3_column_int64(statement, 6),
                    killed: sqlite3_column_int64(statement, 7),
                    lastUserInputTime: SQLiteTextColumn.string(from: statement, at: 8).flatMap(Self.parseTimestamp),
                    appDataDir: SQLiteTextColumn.string(from: statement, at: 9) ?? "",
                    sourceClient: sourceClient
                )
                rows.append(row)
                rowsByID[conversationID] = row
            case SQLITE_DONE:
                break readRows
            default:
                throw AIStateRepositoryError.storageFailure(
                    SQLiteErrorMessage.string(for: database, fallback: AppLocalization.text("无法读取 Antigravity 会话"))
                )
            }
        }

        // Bubble active descendants up to their root conversation while preventing cycles and killed roots.
        var activeRoots: [String: (root: SummaryRow, latestUpdate: Date)] = [:]
        for row in rows {
            guard row.killed == 0,
                  row.status == "CASCADE_RUN_STATUS_RUNNING" || row.notFullyIdle != 0,
                  referenceDate.timeIntervalSince(row.updatedAt) < recencyThreshold else { continue }

            var current = row
            var visited: Set<String> = [row.conversationID]
            var hops = 0
            while !current.parentConversationID.isEmpty, hops < 8,
                  let parent = rowsByID[current.parentConversationID],
                  visited.insert(parent.conversationID).inserted {
                current = parent
                hops += 1
            }
            guard current.killed == 0 else { continue }
            let mergedUpdate = max(row.updatedAt, current.updatedAt)
            if let existing = activeRoots[current.conversationID] {
                if mergedUpdate > existing.latestUpdate {
                    activeRoots[current.conversationID] = (current, mergedUpdate)
                }
            } else {
                activeRoots[current.conversationID] = (current, mergedUpdate)
            }
        }

        return activeRoots.values.map { entry in
            let root = entry.root
            let workspace = Self.workspaceName(from: root.workspaceURIs)
            let title = !root.title.isEmpty ? root.title : (workspace ?? "Antigravity")
            let clientLabel: String? = switch root.sourceClient {
            case "antigravity-ide": "IDE"
            case "antigravity-cli": "CLI"
            default: nil
            }
            let detail: String? = if let workspace, workspace != title {
                workspace
            } else {
                clientLabel
            }
            let startedAt = root.lastUserInputTime ?? entry.latestUpdate
            return AIProgressTask(
                id: Self.taskID(forConversationID: root.conversationID),
                provider: .antigravity,
                title: title,
                detail: detail,
                progress: nil,
                status: .running,
                updatedAt: entry.latestUpdate,
                sessionURL: nil,
                effort: nil,
                startedAt: startedAt
            )
        }
    }

    static func parseTimestamp(_ raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let normalized = Self.normalizeTimestamp(trimmed)
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let standard = ISO8601DateFormatter()
        standard.formatOptions = [.withInternetDateTime]
        guard let date = fractional.date(from: normalized) ?? standard.date(from: normalized),
              date.timeIntervalSince1970 > 0 else {
            return nil
        }
        return date
    }

    private static func normalizeTimestamp(_ raw: String) -> String {
        var text = raw
        if text.count >= 11 {
            let index = text.index(text.startIndex, offsetBy: 10)
            if text[index] == " " {
                text.replaceSubrange(index...index, with: "T")
            }
        }
        // Normalize timezone offsets and cap fractional digits at milliseconds for ISO8601DateFormatter.
        guard let dotIndex = text.firstIndex(of: ".") else { return text }
        let fracStart = text.index(after: dotIndex)
        var fracEnd = fracStart
        while fracEnd < text.endIndex, text[fracEnd].isNumber {
            fracEnd = text.index(after: fracEnd)
        }
        let digits = text[fracStart..<fracEnd]
        let trimmedDigits = digits.prefix(3)
        let padded = trimmedDigits + String(repeating: "0", count: max(0, 3 - trimmedDigits.count))
        return String(text[..<fracStart]) + padded + String(text[fracEnd...])
    }

    private static func workspaceName(from rawJSON: String) -> String? {
        guard let data = rawJSON.data(using: .utf8),
              let uris = try? JSONSerialization.jsonObject(with: data) as? [String] else { return nil }
        for raw in uris {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let url = URL(string: trimmed) else { continue }
            let name = url.lastPathComponent
            if !name.isEmpty, name != "/" {
                return name
            }
        }
        return nil
    }
}
