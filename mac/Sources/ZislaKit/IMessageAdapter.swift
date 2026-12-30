import AppKit
import Darwin
import Foundation
import SQLite3
import ZislaCore

public protocol IMessageComposing: Sendable {
    @MainActor func composeMessage(to recipient: String, body: String) -> Bool
}

public struct NativeIMessageComposer: IMessageComposing, Sendable {
    public init() {}

    @MainActor public func composeMessage(to recipient: String, body: String) -> Bool {
        if let service = NSSharingService(named: .composeMessage),
           service.canPerform(withItems: [body]) {
            service.recipients = [recipient]
            service.perform(withItems: [body])
            return true
        }
        guard let url = Self.fallbackComposeURL(recipient: recipient, body: body) else {
            return false
        }
        return NSWorkspace.shared.open(url)
    }

    static func fallbackComposeURL(recipient: String, body: String) -> URL? {
        guard !recipient.isEmpty,
              !recipient.contains("\0"),
              !body.contains("\0")
        else { return nil }
        var components = URLComponents()
        components.scheme = "imessage"
        components.path = recipient
        components.queryItems = [URLQueryItem(name: "body", value: body)]
        return components.url
    }
}

public struct IMessageAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .messages

    private static let typedStreamHeader = [UInt8]([0x04, 0x0B]) + Array("streamtyped".utf8)
    private static let nsStringClassMarker = [UInt8]([0x08]) + Array("NSString".utf8)
    private static let maxAttributedBodyBytes = 1_048_576
    private static let maxDecodedTextBytes = 262_144

    private let databaseURL: URL
    private let isEnabled: @Sendable () -> Bool
    private let permissionStatus: @Sendable () -> OnboardingPermissionStatus
    private let composer: any IMessageComposing

    public init(
        databaseURL: URL = IMessageAdapter.defaultDatabaseURL(),
        isEnabled: @escaping @Sendable () -> Bool,
        permissionStatus: @escaping @Sendable () -> OnboardingPermissionStatus = {
            IMessageAdapter.currentFullDiskAccessStatus()
        },
        composer: any IMessageComposing = NativeIMessageComposer()
    ) {
        self.databaseURL = databaseURL
        self.isEnabled = isEnabled
        self.permissionStatus = permissionStatus
        self.composer = composer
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
        let opened = await composer.composeMessage(to: recipient, body: trimmed)
        guard opened else {
            throw IMNotificationAdapterError.replyFailed("Unable to open Messages compose sheet")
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

        guard let database = Self.openReadOnlyDatabase(at: openPath) else {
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
            m.attributedBody,
            m.date,
            COALESCE(m.is_read, 0)
        FROM message m
        LEFT JOIN handle h ON h.ROWID = m.handle_id
        LEFT JOIN chat_message_join cmj ON cmj.message_id = m.ROWID
        LEFT JOIN chat c ON c.ROWID = cmj.chat_id
        WHERE m.is_from_me = 0
          AND ((m.text IS NOT NULL AND m.text != '') OR m.attributedBody IS NOT NULL)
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
                  let channelID = SQLiteTextColumn.string(from: statement, at: 2)
            else { continue }
            let rawText = SQLiteTextColumn.string(from: statement, at: 3)
            let resolvedText: String? = if let rawText, !rawText.isEmpty {
                rawText
            } else {
                Self.attributedBodyText(from: statement, at: 4)
            }
            guard let text = resolvedText, !text.isEmpty else { continue }
            let rawDate = sqlite3_column_int64(statement, 5)
            let isRead = sqlite3_column_int(statement, 6) != 0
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

    static func openReadOnlyDatabase(
        at path: String,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> OpaquePointer? {
        var database: OpaquePointer?
        let baseFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        let status = opener(path, &database, baseFlags)
        if status == SQLITE_OK, let database {
            return database
        }
        sqlite3_close(database)
        database = nil
        // Retry with an immutable SQLite URI when a read-only directory blocks WAL/SHM creation.
        guard status == SQLITE_CANTOPEN,
              let uri = immutableReadOnlyURI(for: path)
        else { return nil }
        // macOS libsqlite3 rejects SQLITE_OPEN_NOFOLLOW when combined with SQLITE_OPEN_URI; re-check lstat instead.
        var info = stat()
        guard lstat(path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else { return nil }
        let uriFlags = SQLITE_OPEN_URI | SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX
        guard opener(uri, &database, uriFlags) == SQLITE_OK, let database else {
            sqlite3_close(database)
            return nil
        }
        return database
    }

    static func immutableReadOnlyURI(for path: String) -> String? {
        guard path.hasPrefix("/") else { return nil }
        var components = URLComponents()
        components.scheme = "file"
        components.host = ""
        components.path = path
        components.queryItems = [
            URLQueryItem(name: "mode", value: "ro"),
            URLQueryItem(name: "immutable", value: "1"),
        ]
        return components.string
    }

    static func attributedBodyText(from statement: OpaquePointer, at column: Int32) -> String? {
        guard sqlite3_column_type(statement, column) == SQLITE_BLOB else { return nil }
        let byteCount = Int(sqlite3_column_bytes(statement, column))
        guard byteCount > 0, byteCount <= maxAttributedBodyBytes,
              let pointer = sqlite3_column_blob(statement, column)
        else { return nil }
        return decodeAttributedBody(Data(bytes: pointer, count: byteCount))
    }

    /// Parses the UTF-8 payload out of macOS Messages NSAttributedString typedstream blobs without NSUnarchiver.
    static func decodeAttributedBody(_ data: Data) -> String? {
        guard data.count <= maxAttributedBodyBytes else { return nil }
        let bytes = [UInt8](data)
        guard bytes.starts(with: typedStreamHeader),
              let markerRange = firstRange(of: nsStringClassMarker, in: bytes, from: typedStreamHeader.count)
        else { return nil }
        let scanStart = markerRange.upperBound
        let scanEnd = min(scanStart + 16, bytes.count)
        // Skip typedstream class metadata (e.g. 0x01 0x94 0x84 0x01) up to the '+' UTF-8 string tag.
        guard let plusIndex = bytes[scanStart..<scanEnd].firstIndex(of: 0x2B) else {
            return nil
        }
        var cursor = plusIndex + 1
        guard cursor < bytes.count else { return nil }

        let tag = bytes[cursor]
        cursor += 1
        let length: Int
        switch tag {
        case 0x00...0x7F:
            length = Int(tag)
        case 0x81:
            guard cursor + 2 <= bytes.count else { return nil }
            length = Int(bytes[cursor]) | (Int(bytes[cursor + 1]) << 8)
            cursor += 2
        case 0x82:
            guard cursor + 4 <= bytes.count else { return nil }
            let rawLength = UInt32(bytes[cursor])
                | (UInt32(bytes[cursor + 1]) << 8)
                | (UInt32(bytes[cursor + 2]) << 16)
                | (UInt32(bytes[cursor + 3]) << 24)
            guard rawLength <= UInt32(maxDecodedTextBytes) else { return nil }
            length = Int(rawLength)
            cursor += 4
        default:
            return nil
        }

        guard length > 0, length <= maxDecodedTextBytes, cursor + length <= bytes.count else {
            return nil
        }
        guard let decoded = String(bytes: bytes[cursor..<(cursor + length)], encoding: .utf8),
              !decoded.isEmpty
        else { return nil }
        return decoded
    }

    private static func firstRange(of needle: [UInt8], in haystack: [UInt8], from start: Int) -> Range<Int>? {
        guard !needle.isEmpty, start + needle.count <= haystack.count else { return nil }
        let limit = haystack.count - needle.count
        for index in start...limit where haystack[index..<(index + needle.count)].elementsEqual(needle) {
            return index..<(index + needle.count)
        }
        return nil
    }

    static func decodeAppleEpoch(_ rawDate: Int64) -> Date {
        let value = Double(rawDate)
        let seconds = abs(value) > 1_000_000_000_000 ? value / 1_000_000_000.0 : value
        return Date(timeIntervalSinceReferenceDate: seconds)
    }
}
