import Darwin
import Foundation
import SQLite3
import ZislaCore

public protocol AppleScriptRunning: Sendable {
    func run(
        executableURL: URL,
        arguments: [String],
        standardInput: Data
    ) async throws -> (exitCode: Int32, stderr: String)
}

public struct ProcessAppleScriptRunner: AppleScriptRunning, Sendable {
    public init() {}

    public func run(
        executableURL: URL,
        arguments: [String],
        standardInput: Data
    ) async throws -> (exitCode: Int32, stderr: String) {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            let inputPipe = Pipe()
            let errorPipe = Pipe()
            process.executableURL = executableURL
            process.arguments = arguments
            process.standardInput = inputPipe
            process.standardOutput = Pipe()
            process.standardError = errorPipe
            process.terminationHandler = { finished in
                let errorData = errorPipe.fileHandleForReading.readDataToEndOfFile()
                let stderr = String(data: errorData.prefix(4_096), encoding: .utf8) ?? ""
                continuation.resume(returning: (finished.terminationStatus, stderr))
            }
            do {
                try process.run()
                inputPipe.fileHandleForWriting.write(standardInput)
                try? inputPipe.fileHandleForWriting.close()
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }
}

public struct IMessageAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .messages

    /// Static AppleScript body: recipient and message travel solely in argv so untrusted input cannot break out of strings.
    public static let replyScript = """
    on run argv
        if (count of argv) < 2 then error "missing arguments"
        set targetHandle to item 1 of argv
        set messageText to item 2 of argv
        tell application "Messages"
            set targetService to 1st account whose service type = iMessage
            set targetBuddy to participant targetHandle of targetService
            send messageText to targetBuddy
        end tell
    end run
    """

    private let databaseURL: URL
    private let isEnabled: @Sendable () -> Bool
    private let permissionStatus: @Sendable () -> OnboardingPermissionStatus
    private let scriptRunner: any AppleScriptRunning

    public init(
        databaseURL: URL = IMessageAdapter.defaultDatabaseURL(),
        isEnabled: @escaping @Sendable () -> Bool,
        permissionStatus: @escaping @Sendable () -> OnboardingPermissionStatus = {
            IMessageAdapter.currentFullDiskAccessStatus()
        },
        scriptRunner: any AppleScriptRunning = ProcessAppleScriptRunner()
    ) {
        self.databaseURL = databaseURL
        self.isEnabled = isEnabled
        self.permissionStatus = permissionStatus
        self.scriptRunner = scriptRunner
    }

    public static func currentFullDiskAccessStatus() -> OnboardingPermissionStatus {
        SystemPermissionStatusReader().read(.fullDiskAccess)
    }

    public static func defaultDatabaseURL(
        home: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> URL {
        home.appendingPathComponent("Library/Messages/chat.db")
    }

    public func fetchMessages(limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard permissionStatus() == .granted else {
            throw IMNotificationAdapterError.permissionRequired(.fullDiskAccess)
        }
        let boundedLimit = min(max(limit, 1), IMNotificationService.maxBufferCount)
        return try readMessages(limit: boundedLimit)
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard let recipient = message.replyTarget?.trimmingCharacters(in: .whitespacesAndNewlines),
              !recipient.isEmpty,
              !recipient.contains("\0")
        else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMNotificationAdapterError.replyFailed("回复内容不能为空")
        }
        let result = try await scriptRunner.run(
            executableURL: URL(fileURLWithPath: "/usr/bin/osascript"),
            arguments: ["-l", "AppleScript", "-", recipient, trimmed],
            standardInput: Data(Self.replyScript.utf8)
        )
        guard result.exitCode == 0 else {
            let detail = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw IMNotificationAdapterError.replyFailed(detail.isEmpty ? "osascript exit \(result.exitCode)" : detail)
        }
    }

    private func readMessages(limit: Int) throws -> [IMNotificationMessage] {
        var info = stat()
        guard lstat(databaseURL.path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else {
            throw IMNotificationAdapterError.databaseUnavailable
        }
        let parentPath = databaseURL.deletingLastPathComponent().path
        var resolvedParent = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard realpath(parentPath, &resolvedParent) != nil else {
            throw IMNotificationAdapterError.databaseUnavailable
        }
        let parent = String(
            decoding: resolvedParent.prefix(while: { $0 != 0 }).map(UInt8.init(bitPattern:)),
            as: UTF8.self
        )
        let openPath = parent + "/" + databaseURL.lastPathComponent

        var database: OpaquePointer?
        let flags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        guard sqlite3_open_v2(openPath, &database, flags, nil) == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw IMNotificationAdapterError.databaseUnavailable
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 500)

        let sql = """
        SELECT
            COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
            COALESCE(NULLIF(h.id, ''), 'Unknown'),
            COALESCE(NULLIF(c.chat_identifier, ''), NULLIF(h.id, ''), ''),
            m.text,
            m.date,
            COALESCE(m.is_read, 0)
        FROM message m
        LEFT JOIN handle h ON h.ROWID = m.handle_id
        LEFT JOIN chat_message_join cmj ON cmj.message_id = m.ROWID
        LEFT JOIN chat c ON c.ROWID = cmj.chat_id
        WHERE m.is_from_me = 0
          AND m.text IS NOT NULL
          AND m.text != ''
        GROUP BY m.ROWID
        ORDER BY m.date DESC
        LIMIT ?
        """
        var statement: OpaquePointer?
        guard sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil) == SQLITE_OK,
              let statement
        else {
            sqlite3_finalize(statement)
            throw IMNotificationAdapterError.databaseUnavailable
        }
        defer { sqlite3_finalize(statement) }
        guard sqlite3_bind_int(statement, 1, Int32(limit)) == SQLITE_OK else {
            throw IMNotificationAdapterError.databaseUnavailable
        }

        var results: [IMNotificationMessage] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let messageID = SQLiteTextColumn.string(from: statement, at: 0),
                  let sender = SQLiteTextColumn.string(from: statement, at: 1),
                  let channelID = SQLiteTextColumn.string(from: statement, at: 2),
                  let text = SQLiteTextColumn.string(from: statement, at: 3)
            else { continue }
            let rawDate = sqlite3_column_int64(statement, 4)
            let isRead = sqlite3_column_int(statement, 5) != 0
            let replyTarget = channelID.isEmpty ? nil : channelID
            results.append(IMNotificationMessage(
                platform: .messages,
                messageID: messageID,
                sender: sender,
                channelID: channelID,
                previewText: text,
                timestamp: Self.decodeAppleEpoch(rawDate),
                isRead: isRead,
                canReply: replyTarget != nil,
                replyTarget: replyTarget
            ))
        }
        return results
    }

    static func decodeAppleEpoch(_ rawDate: Int64) -> Date {
        let value = Double(rawDate)
        let seconds = abs(value) > 1_000_000_000_000 ? value / 1_000_000_000.0 : value
        return Date(timeIntervalSinceReferenceDate: seconds)
    }
}
