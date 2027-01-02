import AppKit
import Darwin
import Foundation
import SQLite3
import ZislaCore

public protocol IMessageComposing: Sendable {
    @MainActor func composeMessage(to recipient: String, body: String) async -> Bool
}

public struct NativeIMessageComposer: IMessageComposing, Sendable {
    public init() {}

    @MainActor public func composeMessage(to recipient: String, body: String) async -> Bool {
        if let service = NSSharingService(named: .composeMessage),
           service.canPerform(withItems: [body]) {
            NSApp.activate(ignoringOtherApps: true)
            let token = UUID()
            return await withCheckedContinuation { continuation in
                let delegate = ComposeDelegate { succeeded in
                    Task { @MainActor in
                        DelegateStore.shared.delegates.removeValue(forKey: token)
                        continuation.resume(returning: succeeded)
                    }
                }
                DelegateStore.shared.delegates[token] = delegate
                service.delegate = delegate
                service.recipients = [recipient]
                service.perform(withItems: [body])
            }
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

    @MainActor
    private final class DelegateStore {
        static let shared = DelegateStore()
        var delegates: [UUID: ComposeDelegate] = [:]
    }

    private final class ComposeDelegate: NSObject, NSSharingServiceDelegate {
        private var completion: ((Bool) -> Void)?

        init(completion: @escaping (Bool) -> Void) {
            self.completion = completion
        }

        func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
            finish(true)
        }

        func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: any Error) {
            finish(false)
        }

        private func finish(_ succeeded: Bool) {
            guard let completion else { return }
            self.completion = nil
            completion(succeeded)
        }
    }
}

public struct IMessageAdapter: IMNotificationAdapter, Sendable {
    public let platform: IMPlatform = .messages

    private static let typedStreamHeader = [UInt8]([0x04, 0x0B]) + Array("streamtyped".utf8)
    private static let nsStringClassMarker = [UInt8]([0x08]) + Array("NSString".utf8)
    private static let maxAttributedBodyBytes = 1_048_576
    private static let maxDecodedTextBytes = 262_144
    private static let groupChatStyle: Int32 = 43
    private static let objectReplacementScalar = "\u{FFFC}"

    private let databaseURL: URL
    private let isEnabled: @Sendable () -> Bool
    private let permissionStatus: @Sendable () -> OnboardingPermissionStatus
    private let composer: any IMessageComposing
    private let locale: @Sendable () -> Locale

    public init(
        databaseURL: URL = IMessageAdapter.defaultDatabaseURL(),
        isEnabled: @escaping @Sendable () -> Bool,
        permissionStatus: @escaping @Sendable () -> OnboardingPermissionStatus = {
            IMessageAdapter.currentFullDiskAccessStatus()
        },
        composer: any IMessageComposing = NativeIMessageComposer(),
        locale: @escaping @Sendable () -> Locale = { AppLocalization.currentLanguage.locale }
    ) {
        self.databaseURL = databaseURL
        self.isEnabled = isEnabled
        self.permissionStatus = permissionStatus
        self.composer = composer
        self.locale = locale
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
        let boundedLimit = min(max(limit, 1), IMNotificationService.maxMessagesPerPlatform)
        return try readMessages(channelID: nil, limit: boundedLimit)
    }

    public func fetchConversationHistory(for channelID: String, limit: Int) async throws -> [IMNotificationMessage] {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard permissionStatus() == .granted else {
            throw IMNotificationAdapterError.permissionRequired(.fullDiskAccess)
        }
        let trimmedChannel = channelID.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedChannel.isEmpty, !trimmedChannel.contains("\0") else {
            return []
        }
        let boundedLimit = min(max(limit, 1), 100)
        let fetched = try readMessages(channelID: trimmedChannel, limit: boundedLimit)
        var seen: Set<String> = []
        var deduped: [IMNotificationMessage] = []
        deduped.reserveCapacity(fetched.count)
        for message in fetched where seen.insert(message.messageID).inserted {
            deduped.append(message)
        }
        return deduped.sorted { lhs, rhs in
            if lhs.timestamp != rhs.timestamp { return lhs.timestamp < rhs.timestamp }
            return lhs.id < rhs.id
        }
    }

    public func sendReply(to message: IMNotificationMessage, text: String) async throws {
        guard isEnabled() else {
            throw IMNotificationAdapterError.disabled
        }
        guard message.canReply,
              let recipient = message.replyTarget?.trimmingCharacters(in: .whitespacesAndNewlines),
              !recipient.isEmpty,
              !recipient.contains("\0")
        else {
            throw IMNotificationAdapterError.replyUnsupported
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("\0") else {
            throw IMNotificationAdapterError.emptyReply
        }
        let sent = await composer.composeMessage(to: recipient, body: trimmed)
        guard sent else {
            throw IMNotificationAdapterError.replyComposeFailed
        }
    }

    private func readMessages(channelID: String?, limit: Int) throws -> [IMNotificationMessage] {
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

        let sql: String
        if channelID != nil {
            sql = """
            SELECT
                COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
                COALESCE(NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT NULLIF(c.chat_identifier, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT c.style
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), 0),
                COALESCE((
                    SELECT NULLIF(c.display_name, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), ''),
                m.text,
                m.attributedBody,
                m.date,
                COALESCE(m.is_read, 0),
                COALESCE(m.is_from_me, 0)
            FROM message m
            LEFT JOIN handle h ON h.ROWID = m.handle_id
            WHERE (
                EXISTS (
                    SELECT 1
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID AND c.chat_identifier = ?1
                )
                OR (
                    NOT EXISTS (SELECT 1 FROM chat_message_join cmj WHERE cmj.message_id = m.ROWID)
                    AND h.id = ?1
                )
            )
              AND COALESCE(m.associated_message_type, 0) = 0
              AND COALESCE(m.item_type, 0) = 0
              AND COALESCE(m.date_retracted, 0) = 0
              AND ((m.text IS NOT NULL AND m.text != '') OR m.attributedBody IS NOT NULL)
            ORDER BY m.date DESC
            LIMIT ?2
            """
        } else {
            sql = """
            SELECT
                COALESCE(NULLIF(m.guid, ''), CAST(m.ROWID AS TEXT)),
                COALESCE(NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT NULLIF(c.chat_identifier, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), NULLIF(h.id, ''), ''),
                COALESCE((
                    SELECT c.style
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), 0),
                COALESCE((
                    SELECT NULLIF(c.display_name, '')
                    FROM chat_message_join cmj
                    JOIN chat c ON c.ROWID = cmj.chat_id
                    WHERE cmj.message_id = m.ROWID
                    LIMIT 1
                ), ''),
                m.text,
                m.attributedBody,
                m.date,
                COALESCE(m.is_read, 0),
                COALESCE(m.is_from_me, 0)
            FROM message m
            LEFT JOIN handle h ON h.ROWID = m.handle_id
            WHERE m.is_from_me = 0
              AND COALESCE(m.associated_message_type, 0) = 0
              AND COALESCE(m.item_type, 0) = 0
              AND COALESCE(m.date_retracted, 0) = 0
              AND ((m.text IS NOT NULL AND m.text != '') OR m.attributedBody IS NOT NULL)
            ORDER BY m.date DESC
            LIMIT ?1
            """
        }

        // Keep WAL active on normal reads; only retry with immutable=1 when open/prepare hits a read-only WAL/SHM error.
        do {
            return try queryMessages(at: openPath, sql: sql, channelID: channelID, limit: limit, immutable: false)
        } catch QueryFailure.readOnlyWALBlocked {
            do {
                return try queryMessages(at: openPath, sql: sql, channelID: channelID, limit: limit, immutable: true)
            } catch {
                throw IMNotificationAdapterError.databaseUnavailable
            }
        } catch {
            throw IMNotificationAdapterError.databaseUnavailable
        }
    }

    private enum QueryFailure: Error {
        case readOnlyWALBlocked
        case unavailable
    }

    private func queryMessages(
        at path: String,
        sql: String,
        channelID: String?,
        limit: Int,
        immutable: Bool
    ) throws -> [IMNotificationMessage] {
        let database: OpaquePointer
        if immutable {
            guard let fallbackDB = Self.openImmutableReadOnlyDatabase(at: path) else {
                throw QueryFailure.unavailable
            }
            database = fallbackDB
        } else {
            let (normalDB, status) = Self.openReadOnlyDatabaseWithStatus(at: path)
            if let normalDB {
                database = normalDB
            } else {
                let baseCode = status & 0xFF
                throw (baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY)
                    ? QueryFailure.readOnlyWALBlocked
                    : QueryFailure.unavailable
            }
        }
        defer { sqlite3_close(database) }
        sqlite3_busy_timeout(database, 500)

        var statement: OpaquePointer?
        let prepareStatus = sqlite3_prepare_v3(database, sql, -1, UInt32(SQLITE_PREPARE_NO_VTAB), &statement, nil)
        guard prepareStatus == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            let baseCode = prepareStatus & 0xFF
            throw (baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY)
                ? QueryFailure.readOnlyWALBlocked
                : QueryFailure.unavailable
        }
        defer { sqlite3_finalize(statement) }
        if let channelID {
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            guard sqlite3_bind_text(statement, 1, channelID, -1, transient) == SQLITE_OK,
                  sqlite3_bind_int(statement, 2, Int32(limit)) == SQLITE_OK
            else {
                throw QueryFailure.unavailable
            }
        } else {
            guard sqlite3_bind_int(statement, 1, Int32(limit)) == SQLITE_OK else {
                throw QueryFailure.unavailable
            }
        }

        let currentLocale = locale()
        var results: [IMNotificationMessage] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let messageID = SQLiteTextColumn.string(from: statement, at: 0),
                  let rawSender = SQLiteTextColumn.string(from: statement, at: 1),
                  let rowChannelID = SQLiteTextColumn.string(from: statement, at: 2)
            else { continue }
            let chatStyle = sqlite3_column_int(statement, 3)
            let displayName = SQLiteTextColumn.string(from: statement, at: 4) ?? ""
            let rawText = SQLiteTextColumn.string(from: statement, at: 5)
            let resolvedText: String? = if let rawText, !rawText.isEmpty {
                rawText
            } else {
                Self.attributedBodyText(from: statement, at: 6)
            }
            guard let text = Self.cleanedPreviewText(resolvedText, locale: currentLocale) else { continue }
            let rawDate = sqlite3_column_int64(statement, 7)
            let isFromMe = sqlite3_column_int(statement, 9) != 0
            let isRead = isFromMe || sqlite3_column_int(statement, 8) != 0
            let isGroup = chatStyle == Self.groupChatStyle
            let resolvedChannel = rowChannelID.isEmpty ? (channelID ?? "") : rowChannelID
            let sender: String
            if isFromMe {
                sender = ""
            } else if !rawSender.isEmpty {
                sender = rawSender
            } else if isGroup && !displayName.isEmpty {
                sender = displayName
            } else {
                sender = ""
            }
            let replyTarget = (!isGroup && !resolvedChannel.isEmpty) ? resolvedChannel : nil
            results.append(IMNotificationMessage(
                platform: .messages,
                messageID: messageID,
                sender: sender,
                channelID: resolvedChannel,
                previewText: text,
                timestamp: Self.decodeAppleEpoch(rawDate),
                isRead: isRead,
                canReply: replyTarget != nil,
                replyTarget: replyTarget,
                isFromMe: isFromMe,
                conversationTitle: displayName.isEmpty ? nil : displayName
            ))
        }
        return results
    }

    static func cleanedPreviewText(_ raw: String?, locale: Locale) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        let hadAttachment = raw.contains(objectReplacementScalar)
        let stripped = raw
            .replacingOccurrences(of: objectReplacementScalar, with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if !stripped.isEmpty {
            return stripped
        }
        return hadAttachment ? AppLocalization.string("im.preview.attachment", locale: locale) : nil
    }

    private static func openReadOnlyDatabaseWithStatus(
        at path: String,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> (OpaquePointer?, Int32) {
        var database: OpaquePointer?
        let baseFlags = SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX | SQLITE_OPEN_NOFOLLOW
        let status = opener(path, &database, baseFlags)
        if status == SQLITE_OK, let database {
            return (database, SQLITE_OK)
        }
        sqlite3_close(database)
        return (nil, status)
    }

    static func openReadOnlyDatabase(
        at path: String,
        allowImmutableFallback: Bool = true,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> OpaquePointer? {
        let (database, status) = openReadOnlyDatabaseWithStatus(at: path, opener: opener)
        if let database { return database }
        let baseCode = status & 0xFF
        guard allowImmutableFallback, baseCode == SQLITE_CANTOPEN || baseCode == SQLITE_READONLY else {
            return nil
        }
        return openImmutableReadOnlyDatabase(at: path, opener: opener)
    }

    static func openImmutableReadOnlyDatabase(
        at path: String,
        opener: (String, UnsafeMutablePointer<OpaquePointer?>, Int32) -> Int32 = { target, db, flags in
            sqlite3_open_v2(target, db, flags, nil)
        }
    ) -> OpaquePointer? {
        guard let uri = immutableReadOnlyURI(for: path) else { return nil }
        // macOS libsqlite3 rejects SQLITE_OPEN_NOFOLLOW when combined with SQLITE_OPEN_URI; re-check lstat instead.
        var info = stat()
        guard lstat(path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG
        else { return nil }
        var database: OpaquePointer?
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
        // Allow up to 64 bytes for NSObject superclass metadata headers before the '+' UTF-8 length tag.
        let scanEnd = min(scanStart + 64, bytes.count)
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
