import Foundation
import SQLite3
import ZislaCore
import ZislaKit

/// Persists Orbit bots and Luma chats in normalized relational SQLite tables with row-level incremental updates.
/// Loaded once during init, then accessed exclusively on AgentChatPlugin's serial storage queue.
final class OrbitDatabase: @unchecked Sendable {
    typealias Library = AgentChatPlugin.Library
    private typealias Record = AgentChatSession.Record
    private typealias Index = [UUID: (index: Int, archived: Bool, record: Record)]
    private enum Failure: Error { case storage, invalidData, staleWriter }

    private let url: URL
    private let isOrbit: Bool
    private var revision: String?
    private var previous: Index = [:]
    private var previousGroups: [String]?
    private var previousSkills: [String: OrbitSkill] = [:]
    private var previousMemories: [UUID: (botID: UUID?, entry: OrbitMemoryEntry)] = [:]
    private var previousProjects: [URL]?
    private var previousAutomations: [UUID: (position: Int, automation: AgentChatAutomation)] = [:]

    init(url: URL, isOrbit: Bool = true) {
        self.url = url
        self.isOrbit = isOrbit
    }

    func load() throws -> Library? {
        let legacy = url.deletingLastPathComponent().appendingPathComponent("sessions.json")
        var info = stat()
        let hasDatabase = lstat(url.path, &info) == 0
        let hasLegacy = FileManager.default.fileExists(atPath: legacy.path)
        guard hasDatabase || hasLegacy else {
            return nil
        }
        // Validate legacy JSON before creating the SQLite file so corrupt legacy data leaves no empty database behind.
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
                try write(
                    try indexed(old),
                    botGroups: old.botGroups,
                    botSkills: old.botSkills,
                    sharedMemories: old.sharedMemories,
                    projects: isOrbit ? [] : old.projects,
                    automations: isOrbit ? [] : old.automations,
                    selected: old.selected,
                    pinnedBotID: old.pinnedBotID,
                    hasExplicitPinnedBot: old.hasExplicitPinnedBot,
                    to: db
                )
            } else if let version, (1...5).contains(version) {
                try migrateToV6(in: db)
            } else if version != 6 {
                throw Failure.invalidData
            }
            return try readLibrary(from: db)
        }
    }

    func save(_ library: Library) throws {
        let db = try Connection(url)
        let index = try indexed(library)
        let skillsMap = Dictionary(uniqueKeysWithValues: library.botSkills.map { ($0.name, $0) })
        let memoriesMap = memoryIndex(records: index, sharedMemories: library.sharedMemories)
        let effectiveProjects = isOrbit ? [] : library.projects
        let effectiveAutomations = isOrbit ? [] : library.automations
        let automationsMap = Dictionary(uniqueKeysWithValues: effectiveAutomations.enumerated().map { ($0.element.id, ($0.offset, $0.element)) })
        let next = try db.transaction {
            if let revision {
                guard try db.rows("SELECT revision FROM state WHERE id=1", map: { $0.string(0) }).first == revision else {
                    throw Failure.staleWriter
                }
            } else {
                try createSchema(in: db)
            }
            return try write(
                index,
                botGroups: library.botGroups,
                botSkills: library.botSkills,
                sharedMemories: library.sharedMemories,
                projects: effectiveProjects,
                automations: effectiveAutomations,
                selected: library.selected,
                pinnedBotID: library.pinnedBotID,
                hasExplicitPinnedBot: library.hasExplicitPinnedBot,
                to: db
            )
        }
        revision = next
        previous = index
        previousGroups = library.botGroups
        previousSkills = skillsMap
        previousMemories = memoriesMap
        previousProjects = effectiveProjects
        previousAutomations = automationsMap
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

    private func memoryIndex(records: Index, sharedMemories: [OrbitMemoryEntry]) -> [UUID: (botID: UUID?, entry: OrbitMemoryEntry)] {
        var map: [UUID: (botID: UUID?, entry: OrbitMemoryEntry)] = [:]
        for (botID, entry) in records {
            for item in entry.record.bot?.memoryEntries ?? [] {
                map[item.id] = (botID, item)
            }
        }
        for item in sharedMemories {
            map[item.id] = (nil, item)
        }
        return map
    }

    private func tableColumns(_ table: String, in db: Connection) throws -> Set<String> {
        let names = try db.rows("PRAGMA table_info(\(table))") { $0.string(1) }
        return Set(names)
    }

    private func tableExists(_ table: String, in db: Connection) throws -> Bool {
        let names = try db.rows("SELECT name FROM sqlite_master WHERE type='table' AND name=?", [.text(table)]) { $0.string(0) }
        return !names.isEmpty
    }

    private func createSchema(in db: Connection) throws {
        try db.exec("""
        CREATE TABLE state (id INTEGER PRIMARY KEY CHECK(id=1), selected TEXT NOT NULL, revision TEXT NOT NULL, pinned_bot TEXT);
        CREATE TABLE bots (
            id TEXT PRIMARY KEY, position INTEGER NOT NULL, archived INTEGER NOT NULL, name TEXT NOT NULL,
            avatar TEXT NOT NULL, instructions TEXT NOT NULL, memory TEXT, routine BLOB, model BLOB,
            draft TEXT NOT NULL, attachment BLOB, steps BLOB, effort TEXT, thinking_disabled INTEGER NOT NULL,
            context_limit INTEGER, permission TEXT NOT NULL, group_name TEXT, hidden INTEGER NOT NULL DEFAULT 0,
            auto_memory INTEGER NOT NULL DEFAULT 1, uses_shared_memory INTEGER NOT NULL DEFAULT 1,
            private_mode INTEGER NOT NULL DEFAULT 0, project_url TEXT
        );
        CREATE TABLE groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE skills (name TEXT PRIMARY KEY, instructions TEXT NOT NULL, updated REAL NOT NULL);
        CREATE TABLE bot_skills (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            position INTEGER NOT NULL,
            skill_name TEXT NOT NULL,
            PRIMARY KEY(bot, position)
        );
        CREATE TABLE memories (
            id TEXT PRIMARY KEY,
            bot TEXT REFERENCES bots(id) ON DELETE CASCADE,
            scope TEXT NOT NULL,
            category TEXT NOT NULL,
            content TEXT NOT NULL,
            tags TEXT NOT NULL,
            source TEXT NOT NULL,
            created REAL NOT NULL,
            updated REAL NOT NULL,
            last_recalled REAL,
            day_key TEXT
        );
        CREATE INDEX idx_memories_bot_scope ON memories(bot, scope, updated DESC);
        CREATE INDEX idx_memories_shared ON memories(scope, updated DESC);
        CREATE TABLE turn_recalled_memories (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            turn_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            memory_id TEXT NOT NULL,
            scope TEXT NOT NULL,
            content TEXT NOT NULL,
            PRIMARY KEY(bot, turn_id, position)
        );
        CREATE TABLE turn_activities (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            turn_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            step_id TEXT NOT NULL,
            kind TEXT NOT NULL,
            text TEXT NOT NULL,
            tool_name TEXT,
            tool_input TEXT,
            failed INTEGER NOT NULL DEFAULT 0,
            started REAL NOT NULL,
            finished REAL,
            PRIMARY KEY(bot, turn_id, position)
        );
        CREATE TABLE projects (position INTEGER PRIMARY KEY, path TEXT NOT NULL);
        CREATE TABLE automations (
            id TEXT PRIMARY KEY,
            position INTEGER NOT NULL,
            name TEXT NOT NULL,
            prompt TEXT NOT NULL,
            schedule_kind TEXT NOT NULL,
            schedule_data TEXT NOT NULL,
            enabled INTEGER NOT NULL,
            model BLOB,
            permission TEXT NOT NULL,
            session_id TEXT,
            next_run REAL,
            last_run REAL
        );
        CREATE TABLE avatars (bot TEXT PRIMARY KEY REFERENCES bots(id) ON DELETE CASCADE, image BLOB NOT NULL);
        CREATE TABLE turns (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE, position INTEGER NOT NULL, id TEXT NOT NULL,
            question TEXT NOT NULL, answer TEXT, attachment BLOB, started REAL NOT NULL, finished REAL,
            results BLOB, failure TEXT, PRIMARY KEY(bot, position)
        );
        PRAGMA user_version=6;
        """)
    }

    private func migrateToV6(in db: Connection) throws {
        let stateCols = try tableColumns("state", in: db)
        if !stateCols.contains("pinned_bot") {
            try db.exec("ALTER TABLE state ADD COLUMN pinned_bot TEXT;")
        }
        let botCols = try tableColumns("bots", in: db)
        if !botCols.contains("group_name") {
            try db.exec("ALTER TABLE bots ADD COLUMN group_name TEXT;")
        }
        if !botCols.contains("hidden") {
            try db.exec("ALTER TABLE bots ADD COLUMN hidden INTEGER NOT NULL DEFAULT 0;")
        }
        if !botCols.contains("auto_memory") {
            try db.exec("ALTER TABLE bots ADD COLUMN auto_memory INTEGER NOT NULL DEFAULT 1;")
        }
        if !botCols.contains("uses_shared_memory") {
            try db.exec("ALTER TABLE bots ADD COLUMN uses_shared_memory INTEGER NOT NULL DEFAULT 1;")
        }
        if !botCols.contains("private_mode") {
            try db.exec("ALTER TABLE bots ADD COLUMN private_mode INTEGER NOT NULL DEFAULT 0;")
        }
        if !botCols.contains("project_url") {
            try db.exec("ALTER TABLE bots ADD COLUMN project_url TEXT;")
        }
        try db.exec("""
        CREATE TABLE IF NOT EXISTS groups (name TEXT PRIMARY KEY, position INTEGER NOT NULL);
        CREATE TABLE IF NOT EXISTS skills (name TEXT PRIMARY KEY, instructions TEXT NOT NULL, updated REAL NOT NULL);
        CREATE TABLE IF NOT EXISTS bot_skills (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            position INTEGER NOT NULL,
            skill_name TEXT NOT NULL,
            PRIMARY KEY(bot, position)
        );
        CREATE TABLE IF NOT EXISTS memories (
            id TEXT PRIMARY KEY,
            bot TEXT REFERENCES bots(id) ON DELETE CASCADE,
            scope TEXT NOT NULL,
            category TEXT NOT NULL,
            content TEXT NOT NULL,
            tags TEXT NOT NULL,
            source TEXT NOT NULL,
            created REAL NOT NULL,
            updated REAL NOT NULL,
            last_recalled REAL,
            day_key TEXT
        );
        CREATE INDEX IF NOT EXISTS idx_memories_bot_scope ON memories(bot, scope, updated DESC);
        CREATE INDEX IF NOT EXISTS idx_memories_shared ON memories(scope, updated DESC);
        CREATE TABLE IF NOT EXISTS turn_recalled_memories (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            turn_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            memory_id TEXT NOT NULL,
            scope TEXT NOT NULL,
            content TEXT NOT NULL,
            PRIMARY KEY(bot, turn_id, position)
        );
        CREATE TABLE IF NOT EXISTS turn_activities (
            bot TEXT NOT NULL REFERENCES bots(id) ON DELETE CASCADE,
            turn_id TEXT NOT NULL,
            position INTEGER NOT NULL,
            step_id TEXT NOT NULL,
            kind TEXT NOT NULL,
            text TEXT NOT NULL,
            tool_name TEXT,
            tool_input TEXT,
            failed INTEGER NOT NULL DEFAULT 0,
            started REAL NOT NULL,
            finished REAL,
            PRIMARY KEY(bot, turn_id, position)
        );
        CREATE TABLE IF NOT EXISTS projects (position INTEGER PRIMARY KEY, path TEXT NOT NULL);
        CREATE TABLE IF NOT EXISTS automations (
            id TEXT PRIMARY KEY,
            position INTEGER NOT NULL,
            name TEXT NOT NULL,
            prompt TEXT NOT NULL,
            schedule_kind TEXT NOT NULL,
            schedule_data TEXT NOT NULL,
            enabled INTEGER NOT NULL,
            model BLOB,
            permission TEXT NOT NULL,
            session_id TEXT,
            next_run REAL,
            last_run REAL
        );
        """)
        if botCols.contains("skills") {
            let legacySkillRows = try db.rows("SELECT id, skills FROM bots WHERE skills IS NOT NULL") { row in
                (try row.uuid(0), try row.decode(1) as [String]? ?? [])
            }
            for (botID, names) in legacySkillRows {
                for (position, name) in names.enumerated() {
                    try db.run(
                        "INSERT OR IGNORE INTO bot_skills (bot, position, skill_name) VALUES (?, ?, ?)",
                        [.text(botID.uuidString), .number(position), .text(name)]
                    )
                }
            }
        }
        // Migrate intermediate v5 blob columns/tables that were stamped user_version=5 before normalization.
        if botCols.contains("memory_entries") {
            let legacyMemoryRows = try db.rows("SELECT id, memory_entries FROM bots WHERE memory_entries IS NOT NULL") { row in
                (try row.uuid(0), try row.decode(1) as [OrbitMemoryEntry]? ?? [])
            }
            for (botID, entries) in legacyMemoryRows {
                for entry in entries {
                    let owner: String? = entry.scope == .shared ? nil : botID.uuidString
                    try db.run("""
                    INSERT OR IGNORE INTO memories
                        (id, bot, scope, category, content, tags, source, created, updated, last_recalled, day_key)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?)
                    """, [
                        .text(entry.id.uuidString), .text(owner), .text(entry.scope.rawValue),
                        .text(entry.category.rawValue), .text(entry.content), .text(entry.tags.joined(separator: "\n")),
                        .text(entry.source.rawValue), .date(entry.createdAt), .date(entry.updatedAt),
                        .date(entry.lastRecalledAt), .text(entry.dayKey),
                    ])
                }
            }
        }
        if try tableExists("shared_memories", in: db) {
            let sharedCols = try tableColumns("shared_memories", in: db)
            if sharedCols.contains("entry") {
                let rows = try db.rows("SELECT entry FROM shared_memories WHERE entry IS NOT NULL") { row in
                    try row.decode(0) as OrbitMemoryEntry?
                }
                for case let entry? in rows {
                    try db.run("""
                    INSERT OR IGNORE INTO memories
                        (id, bot, scope, category, content, tags, source, created, updated, last_recalled, day_key)
                    VALUES (?,?,?,?,?,?,?,?,?,?,?)
                    """, [
                        .text(entry.id.uuidString), .text(nil), .text(OrbitMemoryEntry.Scope.shared.rawValue),
                        .text(entry.category.rawValue), .text(entry.content), .text(entry.tags.joined(separator: "\n")),
                        .text(entry.source.rawValue), .date(entry.createdAt), .date(entry.updatedAt),
                        .date(entry.lastRecalledAt), .text(entry.dayKey),
                    ])
                }
            }
            try db.exec("DROP TABLE shared_memories;")
        }
        let turnCols = try tableColumns("turns", in: db)
        if turnCols.contains("recalled_memories") {
            let legacyRecalledRows = try db.rows("SELECT bot, id, recalled_memories FROM turns WHERE recalled_memories IS NOT NULL") { row in
                (try row.uuid(0), try row.uuid(1), try row.decode(2) as [OrbitRecalledMemory]? ?? [])
            }
            for (botID, turnID, items) in legacyRecalledRows {
                for (position, item) in items.enumerated() {
                    try db.run("""
                    INSERT OR IGNORE INTO turn_recalled_memories (bot, turn_id, position, memory_id, scope, content)
                    VALUES (?,?,?,?,?,?)
                    """, [
                        .text(botID.uuidString), .text(turnID.uuidString), .number(position),
                        .text(item.id.uuidString), .text(item.scope.rawValue), .text(item.content),
                    ])
                }
            }
        }
        try db.exec("PRAGMA user_version=6;")
    }

    private func readLibrary(from db: Connection) throws -> Library {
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
        let botSkills = try db.rows("SELECT name, instructions, updated FROM skills ORDER BY name") {
            OrbitSkill(
                name: $0.string(0),
                instructions: $0.string(1),
                updatedAt: Date(timeIntervalSinceReferenceDate: $0.double(2))
            )
        }
        var skillsByBot: [UUID: [String]] = [:]
        _ = try db.rows("SELECT bot, skill_name FROM bot_skills ORDER BY bot, position") { row in
            let id = try row.uuid(0)
            skillsByBot[id, default: []].append(row.string(1))
        }

        var sharedMemories: [OrbitMemoryEntry] = []
        var memoriesByBot: [UUID: [OrbitMemoryEntry]] = [:]
        _ = try db.rows("""
        SELECT id, bot, scope, category, content, tags, source, created, updated, last_recalled, day_key
        FROM memories ORDER BY updated DESC
        """) { row in
            let id = try row.uuid(0)
            let botID = try row.optionalString(1).map { raw -> UUID in
                guard let parsed = UUID(uuidString: raw) else { throw Failure.invalidData }
                return parsed
            }
            guard let scope = OrbitMemoryEntry.Scope(rawValue: row.string(2)),
                  let category = OrbitMemoryEntry.Category(rawValue: row.string(3)),
                  let source = OrbitMemoryEntry.Source(rawValue: row.string(6)) else {
                throw Failure.invalidData
            }
            let tags = row.string(5).split(separator: "\n").map(String.init).filter { !$0.isEmpty }
            let entry = OrbitMemoryEntry(
                id: id,
                scope: scope,
                category: category,
                content: row.string(4),
                tags: tags,
                source: source,
                createdAt: Date(timeIntervalSinceReferenceDate: row.double(7)),
                updatedAt: Date(timeIntervalSinceReferenceDate: row.double(8)),
                lastRecalledAt: row.isNull(9) ? nil : Date(timeIntervalSinceReferenceDate: row.double(9)),
                dayKey: row.optionalString(10)
            )
            if botID == nil || scope == .shared {
                sharedMemories.append(entry)
            } else if let botID {
                memoriesByBot[botID, default: []].append(entry)
            }
        }

        struct RecalledKey: Hashable {
            let botID: UUID
            let turnID: UUID
        }
        var recalledByTurn: [RecalledKey: [OrbitRecalledMemory]] = [:]
        _ = try db.rows("""
        SELECT bot, turn_id, memory_id, scope, content
        FROM turn_recalled_memories ORDER BY bot, turn_id, position
        """) { row in
            let botID = try row.uuid(0)
            let turnID = try row.uuid(1)
            let memoryID = try row.uuid(2)
            guard let scope = OrbitMemoryEntry.Scope(rawValue: row.string(3)) else {
                throw Failure.invalidData
            }
            recalledByTurn[RecalledKey(botID: botID, turnID: turnID), default: []].append(
                OrbitRecalledMemory(id: memoryID, scope: scope, content: row.string(4))
            )
        }

        var activitiesByTurn: [RecalledKey: [AgentChatSession.ActivityStep]] = [:]
        _ = try db.rows("""
        SELECT bot, turn_id, step_id, kind, text, tool_name, tool_input, failed, started, finished
        FROM turn_activities ORDER BY bot, turn_id, position
        """) { row in
            let botID = try row.uuid(0)
            let turnID = try row.uuid(1)
            guard let kind = AgentChatSession.ActivityStep.Kind(rawValue: row.string(3)) else {
                throw Failure.invalidData
            }
            let toolName = row.optionalString(5).flatMap(AIChatTools.Name.init(rawValue:))
            activitiesByTurn[RecalledKey(botID: botID, turnID: turnID), default: []].append(
                AgentChatSession.ActivityStep(
                    id: row.string(2),
                    kind: kind,
                    text: row.string(4),
                    toolName: toolName,
                    toolInput: row.optionalString(6),
                    failed: row.int(7) != 0,
                    startedAt: Date(timeIntervalSinceReferenceDate: row.double(8)),
                    finishedAt: row.isNull(9) ? nil : Date(timeIntervalSinceReferenceDate: row.double(9))
                )
            )
        }

        let projects: [URL] = isOrbit ? [] : try db.rows("SELECT path FROM projects ORDER BY position") {
            URL(fileURLWithPath: $0.string(0)).standardizedFileURL
        }
        let automations: [AgentChatAutomation] = isOrbit ? [] : try db.rows("""
        SELECT id, name, prompt, schedule_kind, schedule_data, enabled, model, permission, session_id, next_run, last_run
        FROM automations ORDER BY position
        """) { row in
            let id = try row.uuid(0)
            let schedule = try Self.decodeSchedule(kind: row.string(3), data: row.string(4))
            guard let permission = AgentPermissionMode(rawValue: row.string(7)) else {
                throw Failure.invalidData
            }
            let sessionID = try row.optionalString(8).map { raw -> UUID in
                guard let parsed = UUID(uuidString: raw) else { throw Failure.invalidData }
                return parsed
            }
            return try AgentChatAutomation(
                id: id,
                name: row.string(1),
                prompt: row.string(2),
                schedule: schedule,
                isEnabled: row.int(5) != 0,
                model: row.decode(6),
                permissionMode: permission,
                sessionID: sessionID,
                nextRunAt: row.isNull(9) ? nil : Date(timeIntervalSinceReferenceDate: row.double(9)),
                lastRunAt: row.isNull(10) ? nil : Date(timeIntervalSinceReferenceDate: row.double(10))
            )
        }

        var active: [Record] = []
        var archived: [Record] = []
        let records = try db.rows("""
        SELECT b.id, b.archived, b.name, b.avatar, b.instructions, b.memory, b.routine, a.image,
               b.model, b.draft, b.attachment, b.steps, b.effort, b.thinking_disabled, b.context_limit,
               b.permission, b.group_name, b.hidden, b.auto_memory, b.uses_shared_memory, b.private_mode,
               b.project_url
        FROM bots b LEFT JOIN avatars a ON a.bot=b.id ORDER BY b.position
        """) { row in
            let id = try row.uuid(0)
            guard let avatar = OrbitBot.Avatar(rawValue: row.string(3)),
                  let permission = AgentPermissionMode(rawValue: row.string(15)) else { throw Failure.invalidData }
            let bot: OrbitBot? = isOrbit ? OrbitBot(
                avatar: avatar,
                instructions: row.string(4),
                routine: try row.decode(6),
                memory: row.optionalString(5),
                avatarData: row.data(7),
                group: row.optionalString(16),
                isHidden: row.int(17) != 0,
                skillNames: skillsByBot[id] ?? [],
                memoryEntries: memoriesByBot[id] ?? [],
                autoMemoryEnabled: row.int(18) != 0,
                usesSharedMemory: row.int(19) != 0,
                isPrivateMode: row.int(20) != 0
            ) : nil
            let project = isOrbit ? nil : row.optionalString(21).map { URL(fileURLWithPath: $0).standardizedFileURL }
            let turns = try db.rows("""
            SELECT id, question, answer, attachment, started, finished, results, failure
            FROM turns WHERE bot=? ORDER BY position
            """, [.text(id.uuidString)]) { item in
                let turnID = try item.uuid(0)
                return try AgentChatSession.Turn(
                    id: turnID, question: item.string(1), attachment: item.decode(3),
                    startedAt: Date(timeIntervalSinceReferenceDate: item.double(4)),
                    finishedAt: item.isNull(5) ? nil : Date(timeIntervalSinceReferenceDate: item.double(5)),
                    results: item.decode(6) ?? [],
                    activities: activitiesByTurn[RecalledKey(botID: id, turnID: turnID)] ?? [],
                    answer: item.optionalString(2),
                    failure: item.optionalString(7).flatMap(AgentChatSession.Failure.init(rawValue:)),
                    recalledMemories: recalledByTurn[RecalledKey(botID: id, turnID: turnID)] ?? []
                )
            }
            let record = try Record(
                id: id, model: row.decode(8), name: row.string(2), bot: bot, project: project,
                draft: row.string(9), attachment: row.decode(10), steps: row.decode(11) ?? [], turns: turns,
                effort: row.optionalString(12).flatMap(AgentModelEffort.init(rawValue:)),
                thinkingDisabled: row.int(13) != 0, contextLimit: row.isNull(14) ? nil : row.int(14),
                permissionMode: permission
            )
            return (record, row.int(1) != 0)
        }
        for (record, isArchived) in records {
            if isArchived {
                if !isOrbit { archived.append(record) }
            } else {
                active.append(record)
            }
        }
        let result = Library(
            selected: state.0,
            active: active,
            archived: archived,
            projects: projects,
            automations: automations,
            botGroups: isOrbit ? botGroups : [],
            botSkills: isOrbit ? botSkills : [],
            sharedMemories: isOrbit ? sharedMemories : [],
            pinnedBotID: pinnedBotID,
            hasExplicitPinnedBot: hasExplicitPinnedBot
        )
        previous = try indexed(result)
        previousGroups = result.botGroups
        previousSkills = Dictionary(uniqueKeysWithValues: result.botSkills.map { ($0.name, $0) })
        previousMemories = memoryIndex(records: previous, sharedMemories: result.sharedMemories)
        previousProjects = result.projects
        previousAutomations = Dictionary(uniqueKeysWithValues: result.automations.enumerated().map { ($0.element.id, ($0.offset, $0.element)) })
        return result
    }

    private func botRowChanged(old: (index: Int, archived: Bool, record: Record)?, new: (index: Int, archived: Bool, record: Record)) -> Bool {
        guard let old else { return true }
        guard old.index == new.index,
              old.archived == new.archived,
              old.record.name == new.record.name,
              old.record.model == new.record.model,
              old.record.project == new.record.project,
              old.record.draft == new.record.draft,
              old.record.attachment == new.record.attachment,
              old.record.steps == new.record.steps,
              old.record.effort == new.record.effort,
              old.record.thinkingDisabled == new.record.thinkingDisabled,
              old.record.contextLimit == new.record.contextLimit,
              old.record.permissionMode == new.record.permissionMode else {
            return true
        }
        let oldBot = old.record.bot
        let newBot = new.record.bot
        return oldBot?.avatar != newBot?.avatar
            || oldBot?.instructions != newBot?.instructions
            || oldBot?.memory != newBot?.memory
            || oldBot?.routine != newBot?.routine
            || oldBot?.group != newBot?.group
            || oldBot?.isHidden != newBot?.isHidden
            || oldBot?.autoMemoryEnabled != newBot?.autoMemoryEnabled
            || oldBot?.usesSharedMemory != newBot?.usesSharedMemory
            || oldBot?.isPrivateMode != newBot?.isPrivateMode
    }

    private func turnRowChanged(_ old: AgentChatSession.Turn, _ new: AgentChatSession.Turn) -> Bool {
        old.id != new.id
            || old.question != new.question
            || old.answer != new.answer
            || old.attachment != new.attachment
            || old.startedAt != new.startedAt
            || old.finishedAt != new.finishedAt
            || old.results != new.results
            || old.failure != new.failure
    }

    private static func encodeSchedule(_ schedule: AgentChatAutomation.Schedule) -> (kind: String, data: String) {
        switch schedule {
        case .once(let date):
            ("once", String(date.timeIntervalSinceReferenceDate))
        case .intervalMinutes(let minutes):
            ("interval", String(minutes))
        case .daily(let hour, let minute):
            ("daily", "\(hour):\(minute)")
        case .weekly(let weekdays, let hour, let minute):
            ("weekly", "\(weekdays.map(String.init).joined(separator: ","))|\(hour):\(minute)")
        }
    }

    private static func decodeSchedule(kind: String, data: String) throws -> AgentChatAutomation.Schedule {
        switch kind {
        case "once":
            guard let seconds = Double(data) else { throw Failure.invalidData }
            return .once(Date(timeIntervalSinceReferenceDate: seconds))
        case "interval":
            guard let minutes = Int(data) else { throw Failure.invalidData }
            return .intervalMinutes(minutes)
        case "daily":
            let parts = data.split(separator: ":")
            guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]) else {
                throw Failure.invalidData
            }
            return .daily(hour: hour, minute: minute)
        case "weekly":
            let sections = data.split(separator: "|", omittingEmptySubsequences: false)
            guard sections.count == 2 else { throw Failure.invalidData }
            let weekdays = sections[0].split(separator: ",").compactMap { Int($0) }
            let timeParts = sections[1].split(separator: ":")
            guard timeParts.count == 2, let hour = Int(timeParts[0]), let minute = Int(timeParts[1]) else {
                throw Failure.invalidData
            }
            return .weekly(weekdays: weekdays, hour: hour, minute: minute)
        default:
            throw Failure.invalidData
        }
    }

    @discardableResult
    private func write(
        _ records: Index,
        botGroups: [String],
        botSkills: [OrbitSkill],
        sharedMemories: [OrbitMemoryEntry],
        projects: [URL],
        automations: [AgentChatAutomation],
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

        let currentSkills = Dictionary(uniqueKeysWithValues: botSkills.map { ($0.name, $0) })
        for name in previousSkills.keys where currentSkills[name] == nil {
            try db.run("DELETE FROM skills WHERE name=?", [.text(name)])
        }
        for (name, skill) in currentSkills where previousSkills[name] != skill {
            try db.run(
                "INSERT OR REPLACE INTO skills (name, instructions, updated) VALUES (?, ?, ?)",
                [.text(skill.name), .text(skill.instructions), .date(skill.updatedAt)]
            )
        }

        if previousProjects != projects {
            try db.exec("DELETE FROM projects")
            for (position, folder) in projects.enumerated() {
                try db.run(
                    "INSERT INTO projects (position, path) VALUES (?, ?)",
                    [.number(position), .text(folder.standardizedFileURL.path)]
                )
            }
        }

        let currentAutomations = Dictionary(uniqueKeysWithValues: automations.enumerated().map { ($0.element.id, ($0.offset, $0.element)) })
        for id in previousAutomations.keys where currentAutomations[id] == nil {
            try db.run("DELETE FROM automations WHERE id=?", [.text(id.uuidString)])
        }
        for (id, entry) in currentAutomations {
            if let old = previousAutomations[id], old.position == entry.0, old.automation == entry.1 { continue }
            let automation = entry.1
            let schedule = Self.encodeSchedule(automation.schedule)
            try db.run("""
            INSERT OR REPLACE INTO automations
                (id, position, name, prompt, schedule_kind, schedule_data, enabled, model, permission, session_id, next_run, last_run)
            VALUES (?,?,?,?,?,?,?,?,?,?,?,?)
            """, [
                .text(id.uuidString), .number(entry.0), .text(automation.name), .text(automation.prompt),
                .text(schedule.kind), .text(schedule.data), .number(automation.isEnabled ? 1 : 0),
                try .encoded(automation.model), .text(automation.permissionMode.rawValue),
                .text(automation.sessionID?.uuidString), .date(automation.nextRunAt), .date(automation.lastRunAt),
            ])
        }

        var removedBotIDs = Set<UUID>()
        for id in previous.keys where records[id] == nil {
            removedBotIDs.insert(id)
            try db.run("DELETE FROM bots WHERE id=?", [.text(id.uuidString)])
        }

        for (key, entry) in records {
            let old = previous[key]
            let record = entry.record
            let id = Value.text(key.uuidString)
            let bot = record.bot ?? OrbitBot()
            if botRowChanged(old: old, new: entry) {
                let storedName = isOrbit
                    ? (record.name.isEmpty ? String(record.turns.first?.question.prefix(100) ?? "Orbit") : record.name)
                    : record.name
                try db.run("""
                INSERT INTO bots (id,position,archived,name,avatar,instructions,memory,routine,model,draft,attachment,
                                  steps,effort,thinking_disabled,context_limit,permission,group_name,hidden,
                                  auto_memory,uses_shared_memory,private_mode,project_url)
                VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                ON CONFLICT(id) DO UPDATE SET
                    position=excluded.position, archived=excluded.archived, name=excluded.name, avatar=excluded.avatar,
                    instructions=excluded.instructions, memory=excluded.memory, routine=excluded.routine, model=excluded.model,
                    draft=excluded.draft, attachment=excluded.attachment, steps=excluded.steps, effort=excluded.effort,
                    thinking_disabled=excluded.thinking_disabled, context_limit=excluded.context_limit, permission=excluded.permission,
                    group_name=excluded.group_name, hidden=excluded.hidden, auto_memory=excluded.auto_memory,
                    uses_shared_memory=excluded.uses_shared_memory, private_mode=excluded.private_mode,
                    project_url=excluded.project_url
                """, [
                    id, .number(entry.index), .number(entry.archived ? 1 : 0), .text(storedName), .text(bot.avatar.rawValue),
                    .text(bot.instructions), .text(bot.memory), try .encoded(bot.routine), try .encoded(record.model),
                    .text(record.draft), try .encoded(record.attachment), try .encoded(record.steps), .text(record.effort?.rawValue),
                    .number(record.thinkingDisabled ? 1 : 0), .number(record.contextLimit), .text(record.permissionMode.rawValue),
                    .text(bot.group), .number(bot.isHidden ? 1 : 0), .number(bot.autoMemoryEnabled ? 1 : 0),
                    .number(bot.usesSharedMemory ? 1 : 0), .number(bot.isPrivateMode ? 1 : 0),
                    .text(record.project?.standardizedFileURL.path),
                ])
            }

            if isOrbit, old?.record.bot?.skillNames != bot.skillNames {
                try db.run("DELETE FROM bot_skills WHERE bot=?", [id])
                for (position, skillName) in bot.skillNames.enumerated() {
                    try db.run(
                        "INSERT INTO bot_skills (bot, position, skill_name) VALUES (?, ?, ?)",
                        [id, .number(position), .text(skillName)]
                    )
                }
            }

            if isOrbit, old?.record.bot?.avatarData != bot.avatarData {
                if let image = bot.avatarData {
                    try db.run("INSERT OR REPLACE INTO avatars (bot, image) VALUES (?,?)", [id, .blob(image)])
                } else {
                    try db.run("DELETE FROM avatars WHERE bot=?", [id])
                }
            }

            let priorTurns = old?.record.turns ?? []
            if priorTurns != record.turns {
                if priorTurns.count > record.turns.count {
                    for removedTurn in priorTurns.dropFirst(record.turns.count) {
                        try db.run(
                            "DELETE FROM turn_recalled_memories WHERE bot=? AND turn_id=?",
                            [id, .text(removedTurn.id.uuidString)]
                        )
                        try db.run(
                            "DELETE FROM turn_activities WHERE bot=? AND turn_id=?",
                            [id, .text(removedTurn.id.uuidString)]
                        )
                    }
                    try db.run("DELETE FROM turns WHERE bot=? AND position>=?", [id, .number(record.turns.count)])
                }
                for (position, turn) in record.turns.enumerated() {
                    let prior = position < priorTurns.count ? priorTurns[position] : nil
                    if prior == nil || turnRowChanged(prior!, turn) {
                        try db.run("""
                        INSERT OR REPLACE INTO turns (bot,position,id,question,answer,attachment,started,finished,results,failure)
                        VALUES (?,?,?,?,?,?,?,?,?,?)
                        """, [
                            id, .number(position), .text(turn.id.uuidString), .text(turn.question), .text(turn.answer),
                            try .encoded(turn.attachment), .date(turn.startedAt), .date(turn.finishedAt),
                            try .encoded(turn.results), .text(turn.failure?.rawValue),
                        ])
                    }
                    if prior?.recalledMemories != turn.recalledMemories || prior?.id != turn.id {
                        if let prior, prior.id != turn.id {
                            try db.run(
                                "DELETE FROM turn_recalled_memories WHERE bot=? AND turn_id=?",
                                [id, .text(prior.id.uuidString)]
                            )
                        }
                        try db.run(
                            "DELETE FROM turn_recalled_memories WHERE bot=? AND turn_id=?",
                            [id, .text(turn.id.uuidString)]
                        )
                        for (recallPos, item) in turn.recalledMemories.enumerated() {
                            try db.run("""
                            INSERT INTO turn_recalled_memories (bot, turn_id, position, memory_id, scope, content)
                            VALUES (?,?,?,?,?,?)
                            """, [
                                id, .text(turn.id.uuidString), .number(recallPos),
                                .text(item.id.uuidString), .text(item.scope.rawValue), .text(item.content),
                            ])
                        }
                    }
                    if prior?.activities != turn.activities || prior?.id != turn.id {
                        if let prior, prior.id != turn.id {
                            try db.run(
                                "DELETE FROM turn_activities WHERE bot=? AND turn_id=?",
                                [id, .text(prior.id.uuidString)]
                            )
                        }
                        try db.run(
                            "DELETE FROM turn_activities WHERE bot=? AND turn_id=?",
                            [id, .text(turn.id.uuidString)]
                        )
                        for (actPos, step) in turn.activities.enumerated() {
                            try db.run("""
                            INSERT INTO turn_activities
                                (bot, turn_id, position, step_id, kind, text, tool_name, tool_input, failed, started, finished)
                            VALUES (?,?,?,?,?,?,?,?,?,?,?)
                            """, [
                                id, .text(turn.id.uuidString), .number(actPos),
                                .text(step.id), .text(step.kind.rawValue), .text(step.text),
                                .text(step.toolName?.rawValue), .text(step.toolInput),
                                .number(step.failed ? 1 : 0), .date(step.startedAt), .date(step.finishedAt),
                            ])
                        }
                    }
                }
            }
        }

        let currentMemories = memoryIndex(records: records, sharedMemories: sharedMemories)
        for (memoryID, prev) in previousMemories where currentMemories[memoryID] == nil {
            if let botID = prev.botID, removedBotIDs.contains(botID) { continue }
            try db.run("DELETE FROM memories WHERE id=?", [.text(memoryID.uuidString)])
        }
        for (memoryID, current) in currentMemories {
            if let prev = previousMemories[memoryID], prev.botID == current.botID, prev.entry == current.entry {
                continue
            }
            let entry = current.entry
            try db.run("""
            INSERT OR REPLACE INTO memories
                (id, bot, scope, category, content, tags, source, created, updated, last_recalled, day_key)
            VALUES (?,?,?,?,?,?,?,?,?,?,?)
            """, [
                .text(entry.id.uuidString), .text(current.botID?.uuidString), .text(entry.scope.rawValue),
                .text(entry.category.rawValue), .text(entry.content), .text(entry.tags.joined(separator: "\n")),
                .text(entry.source.rawValue), .date(entry.createdAt), .date(entry.updatedAt),
                .date(entry.lastRecalledAt), .text(entry.dayKey),
            ])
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

        // Encode only nested values such as pinned model references, never collections of records or memories.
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
