import Foundation
import SQLite3
import ZislaCore

/// Persists Orbit bots, long-term memory, avatars, and message history in SQLite.
/// Loaded once during init, then accessed exclusively on AgentChatPlugin's serial storage queue.
final class OrbitDatabase: @unchecked Sendable {
    typealias Library = AgentChatPlugin.Library
    private typealias Record = AgentChatSession.Record
    private typealias Index = [UUID: (index: Int, archived: Bool, record: Record)]
    private enum Failure: Error { case storage, invalidData, staleWriter }

    private let url: URL
    private var revision: String?
    private var previous: Index = [:]
    private var previousGroups: [String]?

    init(url: URL) {
        self.url = url
    }

    func load() throws -> Library? {
        let legacy = url.deletingLastPathComponent().appendingPathComponent("sessions.json")
        var info = stat()
        let hasDatabase = lstat(url.path, &info) == 0
        let hasLegacy = FileManager.default.fileExists(atPath: legacy.path)
        guard hasDatabase || hasLegacy else {
            return nil
        }
        // Validate legacy JSON before creating bots.sqlite so corrupt legacy data leaves no empty database behind.
        let migrated = !hasDatabase && hasLegacy
            ? try JSONDecoder().decode(Library.self, from: Data(contentsOf: legacy))
            : nil
        let db = try Connection(url)
        return try db.transaction {
            let version = try db.rows("PRAGMA user_version") { $0.int(0) }.first
            if version == 0 {
                guard try db.rows("SELECT name FROM sqlite_master", map: { $0.string(0) }).isEmpty else {
                    throw Failure.invalidData
                }
                let old = try migrated ?? (hasLegacy
                    ? JSONDecoder().decode(Library.self, from: Data(contentsOf: legacy))
                    : Library(selected: UUID(), active: [], archived: [], projects: []))
                try createSchema(in: db)
                try write(try indexed(old), botGroups: old.botGroups, selected: old.selected,
                          pinnedBotID: old.pinnedBotID, hasExplicitPinnedBot: old.hasExplicitPinnedBot, to: db)
            } else if version == 1 {
                try db.exec("""
                ALTER TABLE bots ADD COLUMN group_name TEXT;
                CREATE TABLE IF NOT EXISTS groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
                ALTER TABLE state ADD COLUMN pinned_bot TEXT;
                PRAGMA user_version=3;
                """)
            } else if version == 2 {
                try db.exec("""
                ALTER TABLE state ADD COLUMN pinned_bot TEXT;
                PRAGMA user_version=3;
                """)
            } else if version != 3 {
                throw Failure.invalidData
            }
            guard let state = try db.rows("SELECT selected, revision, pinned_bot FROM state WHERE id=1", map: {
                (try $0.uuid(0), $0.string(1), $0.optionalString(2))
            }).first else { throw Failure.invalidData }
            revision = state.1
            let pinnedBotID: UUID?
            let hasExplicitPinnedBot: Bool
            if let rawPinned = state.2 {
                hasExplicitPinnedBot = true
                if rawPinned.isEmpty {
                    pinnedBotID = nil
                } else {
                    guard let parsed = UUID(uuidString: rawPinned) else { throw Failure.invalidData }
                    pinnedBotID = parsed
                }
            } else {
                hasExplicitPinnedBot = false
                pinnedBotID = nil
            }
            let botGroups = try db.rows("SELECT name FROM groups ORDER BY position") { $0.string(0) }
            var active: [Record] = []
            let records = try db.rows("""
            SELECT b.id, b.archived, b.name, b.avatar, b.instructions, b.memory, b.routine, a.image,
                   b.model, b.draft, b.attachment, b.steps, b.effort, b.thinking_disabled, b.context_limit, b.permission, b.group_name
            FROM bots b LEFT JOIN avatars a ON a.bot=b.id ORDER BY b.position
            """) { row in
                let id = try row.uuid(0)
                guard let avatar = OrbitBot.Avatar(rawValue: row.string(3)),
                      let permission = AgentPermissionMode(rawValue: row.string(15)) else { throw Failure.invalidData }
                let bot = OrbitBot(avatar: avatar, instructions: row.string(4), routine: try row.decode(6),
                                   memory: row.optionalString(5), avatarData: row.data(7), group: row.optionalString(16))
                let turns = try db.rows("""
                SELECT id, question, answer, attachment, started, finished, results, failure
                FROM turns WHERE bot=? ORDER BY position
                """, [.text(id.uuidString)]) { item in
                    try AgentChatSession.Turn(
                        id: item.uuid(0), question: item.string(1), attachment: item.decode(3),
                        startedAt: Date(timeIntervalSinceReferenceDate: item.double(4)),
                        finishedAt: item.isNull(5) ? nil : Date(timeIntervalSinceReferenceDate: item.double(5)),
                        results: item.decode(6) ?? [], answer: item.optionalString(2),
                        failure: item.optionalString(7).flatMap(AgentChatSession.Failure.init(rawValue:))
                    )
                }
                let record = try Record(
                    id: id, model: row.decode(8), name: row.string(2), bot: bot, project: nil,
                    draft: row.string(9), attachment: row.decode(10), steps: row.decode(11) ?? [], turns: turns,
                    effort: row.optionalString(12).flatMap(AgentModelEffort.init(rawValue:)),
                    thinkingDisabled: row.int(13) != 0, contextLimit: row.isNull(14) ? nil : row.int(14),
                    permissionMode: permission
                )
                return (record, row.int(1) != 0)
            }
            for (record, isArchived) in records where !isArchived {
                active.append(record)
            }
            let result = Library(
                selected: state.0,
                active: active,
                archived: [],
                projects: [],
                botGroups: botGroups,
                pinnedBotID: pinnedBotID,
                hasExplicitPinnedBot: hasExplicitPinnedBot
            )
            previous = try indexed(result)
            previousGroups = botGroups
            return result
        }
    }

    func save(_ library: Library) throws {
        let db = try Connection(url)
        let index = try indexed(library)
        let next = try db.transaction {
            if let revision {
                guard try db.rows("SELECT revision FROM state WHERE id=1", map: { $0.string(0) }).first == revision else {
                    throw Failure.staleWriter
                }
            } else {
                try createSchema(in: db)
            }
            return try write(index, botGroups: library.botGroups, selected: library.selected,
                             pinnedBotID: library.pinnedBotID, hasExplicitPinnedBot: library.hasExplicitPinnedBot, to: db)
        }
        revision = next
        previous = index
        previousGroups = library.botGroups
    }

    private func indexed(_ library: Library) throws -> Index {
        var result: Index = [:]
        for (archived, records) in [(false, library.active), (true, library.archived)] {
            for (index, record) in records.enumerated() {
                guard result[record.id] == nil else { throw Failure.invalidData }
                result[record.id] = (index, archived, record)
            }
        }
        return result
    }

    private func createSchema(in db: Connection) throws {
        try db.exec("""
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        PRAGMA user_version=3;
        """)
    }

    @discardableResult
    private func write(
        _ records: Index,
        botGroups: [String],
        selected: UUID,
        pinnedBotID: UUID?,
        hasExplicitPinnedBot: Bool,
        to db: Connection
    ) throws -> String {
        if previousGroups != botGroups {
            try db.exec("DELETE FROM groups")
            for (position, name) in botGroups.enumerated() {
                try db.run("INSERT INTO groups (name, position) VALUES (?, ?)", [.text(name), .number(position)])
            }
        }
        for id in previous.keys where records[id] == nil {
            try db.run("DELETE FROM bots WHERE id=?", [.text(id.uuidString)])
        }
        for (key, entry) in records {
            let old = previous[key]
            let record = entry.record
            if let old, old.index == entry.index, old.archived == entry.archived, old.record == record { continue }
            let id = Value.text(key.uuidString)
            let bot = record.bot ?? OrbitBot()
            let name = record.name.isEmpty ? String(record.turns.first?.question.prefix(100) ?? "Orbit") : record.name
            try db.run("""
            INSERT INTO bots (id,position,archived,name,avatar,instructions,memory,routine,model,draft,attachment,
                              steps,effort,thinking_disabled,context_limit,permission,group_name)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
            ON CONFLICT(id) DO UPDATE SET
                position=excluded.position, archived=excluded.archived, name=excluded.name, avatar=excluded.avatar,
                instructions=excluded.instructions, memory=excluded.memory, routine=excluded.routine, model=excluded.model,
                draft=excluded.draft, attachment=excluded.attachment, steps=excluded.steps, effort=excluded.effort,
                thinking_disabled=excluded.thinking_disabled, context_limit=excluded.context_limit, permission=excluded.permission,
                group_name=excluded.group_name
            """, [
                id, .number(entry.index), .number(entry.archived ? 1 : 0), .text(name), .text(bot.avatar.rawValue),
                .text(bot.instructions), .text(bot.memory), try .encoded(bot.routine), try .encoded(record.model),
                .text(record.draft), try .encoded(record.attachment), try .encoded(record.steps), .text(record.effort?.rawValue),
                .number(record.thinkingDisabled ? 1 : 0), .number(record.contextLimit), .text(record.permissionMode.rawValue),
                .text(bot.group),
            ])
            if old?.record.bot?.avatarData != bot.avatarData {
                if let image = bot.avatarData {
                    try db.run("INSERT OR REPLACE INTO avatars (bot, image) VALUES (?,?)", [id, .blob(image)])
                } else {
                    try db.run("DELETE FROM avatars WHERE bot=?", [id])
                }
            }
            let priorTurns = old?.record.turns ?? []
            guard priorTurns != record.turns else { continue }
            if priorTurns.count > record.turns.count {
                try db.run("DELETE FROM turns WHERE bot=? AND position>=?", [id, .number(record.turns.count)])
            }
            for (position, turn) in record.turns.enumerated() {
                if position < priorTurns.count, turn == priorTurns[position] { continue }
                try db.run("""
                INSERT OR REPLACE INTO turns (bot,position,id,question,answer,attachment,started,finished,results,failure)
                VALUES (?,?,?,?,?,?,?,?,?,?)
                """, [
                    id, .number(position), .text(turn.id.uuidString), .text(turn.question), .text(turn.answer),
                    try .encoded(turn.attachment), .date(turn.startedAt), .date(turn.finishedAt),
                    try .encoded(turn.results), .text(turn.failure?.rawValue)
                ])
            }
        }
        let next = UUID().uuidString
        let pinnedBotValue: String? = hasExplicitPinnedBot ? (pinnedBotID?.uuidString ?? "") : pinnedBotID?.uuidString
        try db.run("INSERT OR REPLACE INTO state(id,selected,revision,pinned_bot) VALUES (1,?,?,?)",
                   [.text(selected.uuidString), .text(next), .text(pinnedBotValue)])
        return next
    }
}

private extension OrbitDatabase {
    enum Value {
        case text(String?), blob(Data?), number(Int?), date(Date?)

        // Encode only nested values such as pinned model references, never a bot or its transcript.
        static func encoded<T: Encodable>(_ value: T?) throws -> Self {
            .blob(try value.map { try PropertyListEncoder().encode($0) })
        }
    }

    final class Connection {
        private let handle: OpaquePointer

        init(_ url: URL) throws {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                                                    attributes: [.posixPermissions: 0o700])
            let file = open(url.path, O_CREAT | O_RDWR | O_NOFOLLOW | O_NONBLOCK, 0o600)
            guard file >= 0 else { throw Failure.storage }
            defer { close(file) }
            var info = stat()
            guard fstat(file, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_nlink == 1,
                  fchmod(file, 0o600) == 0 else { throw Failure.storage }
            // Resolve parent directory symlinks (such as /var -> /private/var on macOS) so SQLITE_OPEN_NOFOLLOW
            // only rejects a symlink at the database leaf, verified by matching device and inode.
            let path = try url.path.withCString { original -> String in
                guard let resolved = realpath(original, nil) else { throw Failure.storage }
                defer { free(resolved) }
                return String(cString: resolved)
            }
            var pathInfo = stat()
            guard stat(path, &pathInfo) == 0, pathInfo.st_dev == info.st_dev, pathInfo.st_ino == info.st_ino else {
                throw Failure.storage
            }
            var db: OpaquePointer?
            guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_NOFOLLOW, nil) == SQLITE_OK, let db else {
                sqlite3_close(db)
                throw Failure.storage
            }
            handle = db
            sqlite3_busy_timeout(db, 1_500)
            try exec("PRAGMA foreign_keys=ON; PRAGMA secure_delete=ON;")
        }

        deinit { sqlite3_close(handle) }

        func transaction<T>(_ body: () throws -> T) throws -> T {
            try exec("BEGIN IMMEDIATE")
            do {
                let value = try body()
                try exec("COMMIT")
                return value
            } catch {
                try? exec("ROLLBACK")
                throw error
            }
        }

        func exec(_ sql: String) throws {
            guard sqlite3_exec(handle, sql, nil, nil, nil) == SQLITE_OK else { throw Failure.storage }
        }

        func run(_ sql: String, _ values: [Value]) throws {
            try rows(sql, values) { _ in () }
        }

        @discardableResult
        func rows<T>(_ sql: String, _ values: [Value] = [], map: (Row) throws -> T) throws -> [T] {
            var statement: OpaquePointer?
            guard sqlite3_prepare_v2(handle, sql, -1, &statement, nil) == SQLITE_OK, let statement else { throw Failure.storage }
            defer { sqlite3_finalize(statement) }
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            for (index, value) in values.enumerated() {
                let column = Int32(index + 1)
                let result: Int32
                switch value {
                case .text(let text?):
                    result = sqlite3_bind_text(statement, column, text, Int32(text.utf8.count), transient)
                case .blob(let data?):
                    result = data.withUnsafeBytes { sqlite3_bind_blob(statement, column, $0.baseAddress, Int32(data.count), transient) }
                case .number(let number?):
                    result = sqlite3_bind_int64(statement, column, Int64(number))
                case .date(let date?):
                    result = sqlite3_bind_double(statement, column, date.timeIntervalSinceReferenceDate)
                default:
                    result = sqlite3_bind_null(statement, column)
                }
                guard result == SQLITE_OK else { throw Failure.storage }
            }
            var result: [T] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW: result.append(try map(Row(statement: statement)))
                case SQLITE_DONE: return result
                default: throw Failure.storage
                }
            }
        }
    }

    struct Row {
        let statement: OpaquePointer
        func isNull(_ column: Int32) -> Bool { sqlite3_column_type(statement, column) == SQLITE_NULL }
        func int(_ column: Int32) -> Int { Int(sqlite3_column_int64(statement, column)) }
        func double(_ column: Int32) -> Double { sqlite3_column_double(statement, column) }
        func string(_ column: Int32) -> String {
            let buffer = UnsafeBufferPointer(start: sqlite3_column_text(statement, column), count: Int(sqlite3_column_bytes(statement, column)))
            return String(decoding: buffer, as: UTF8.self)
        }
        func optionalString(_ column: Int32) -> String? { isNull(column) ? nil : string(column) }
        func uuid(_ column: Int32) throws -> UUID {
            guard let value = UUID(uuidString: string(column)) else { throw Failure.invalidData }
            return value
        }
        func data(_ column: Int32) -> Data? {
            guard let bytes = sqlite3_column_blob(statement, column) else { return nil }
            return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, column)))
        }
        func decode<T: Decodable>(_ column: Int32) throws -> T? {
            guard let data = data(column) else { return nil }
            return try PropertyListDecoder().decode(T.self, from: data)
        }
    }
}
