import Foundation

struct OrbitMemoryEntry: Identifiable, Codable, Equatable, Sendable {
    enum Scope: String, Codable, CaseIterable, Sendable {
        case bot
        case shared
        case daily
    }

    enum Category: String, Codable, CaseIterable, Sendable {
        case preference
        case fact
        case decision
        case taskLog
    }

    enum Source: String, Codable, CaseIterable, Sendable {
        case auto
        case user
        case tool
    }

    let id: UUID
    var scope: Scope
    var category: Category
    var content: String
    var tags: [String]
    var source: Source
    var createdAt: Date
    var updatedAt: Date
    var lastRecalledAt: Date?
    var dayKey: String?

    var shortID: String {
        String(id.uuidString.prefix(8)).lowercased()
    }

    init(
        id: UUID = UUID(),
        scope: Scope,
        category: Category = .fact,
        content: String,
        tags: [String] = [],
        source: Source = .tool,
        createdAt: Date = Date(),
        updatedAt: Date = Date(),
        lastRecalledAt: Date? = nil,
        dayKey: String? = nil
    ) {
        self.id = id
        self.scope = scope
        self.category = category
        self.content = content
        self.tags = tags
        self.source = source
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastRecalledAt = lastRecalledAt
        self.dayKey = dayKey
    }
}

struct OrbitRecalledMemory: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let scope: OrbitMemoryEntry.Scope
    let content: String
}

/// Deterministic, offline 3-layer memory engine for Orbit bots (per-bot, shared workspace, and daily logs).
enum OrbitMemory {
    static let maxEntriesPerScope = 200
    static let maxEntryBytes = 1_024
    static let maxDailyEntries = 60
    static let dailyRetentionDays = 30
    static let defaultRecallBudgetChars = 3_600
    static let maxTagsPerEntry = 8

    static func dayKey(for date: Date, calendar: Calendar = .current) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        let year = components.year ?? 1970
        let month = components.month ?? 1
        let day = components.day ?? 1
        return String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func normalizeContent(_ raw: String) -> String? {
        let collapsed = raw
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !collapsed.isEmpty, collapsed.utf8.count <= maxEntryBytes else { return nil }
        return collapsed
    }

    static func normalizeTags(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            let tag = item.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !tag.isEmpty, tag.count <= 40, seen.insert(tag).inserted else { continue }
            result.append(tag)
            if result.count >= maxTagsPerEntry { break }
        }
        return result
    }

    static func extractTokens(_ text: String) -> Set<String> {
        let lowered = text.lowercased()
        var tokens = Set<String>()
        var word = ""
        var cjkBuffer: [Character] = []

        func flushWord() {
            if word.count >= 2 {
                tokens.insert(word)
            }
            word.removeAll(keepingCapacity: true)
        }

        func flushCJK() {
            guard !cjkBuffer.isEmpty else { return }
            for ch in cjkBuffer {
                tokens.insert(String(ch))
            }
            if cjkBuffer.count >= 2 {
                for index in 0..<(cjkBuffer.count - 1) {
                    tokens.insert(String([cjkBuffer[index], cjkBuffer[index + 1]]))
                }
            }
            cjkBuffer.removeAll(keepingCapacity: true)
        }

        for scalar in lowered.unicodeScalars {
            let ch = Character(scalar)
            if isCJK(scalar) {
                flushWord()
                cjkBuffer.append(ch)
            } else if CharacterSet.alphanumerics.contains(scalar) || scalar == "_" {
                flushCJK()
                word.append(ch)
            } else {
                flushWord()
                flushCJK()
            }
        }
        flushWord()
        flushCJK()
        return tokens
    }

    private static func isCJK(_ scalar: Unicode.Scalar) -> Bool {
        switch scalar.value {
        case 0x3040...0x30FF, // Hiragana & Katakana
             0x3400...0x4DBF, // CJK Extension A
             0x4E00...0x9FFF, // CJK Unified Ideographs
             0xAC00...0xD7AF, // Hangul Syllables
             0xF900...0xFAFF: // CJK Compatibility Ideographs
            true
        default:
            false
        }
    }

    private static func jaccard(_ lhs: Set<String>, _ rhs: Set<String>) -> Double {
        guard !lhs.isEmpty, !rhs.isEmpty else { return 0 }
        let intersection = lhs.intersection(rhs).count
        let union = lhs.union(rhs).count
        guard union > 0 else { return 0 }
        return Double(intersection) / Double(union)
    }

    @discardableResult
    static func upsert(
        _ rawContent: String,
        scope: OrbitMemoryEntry.Scope,
        category: OrbitMemoryEntry.Category,
        tags: [String] = [],
        source: OrbitMemoryEntry.Source = .tool,
        into entries: inout [OrbitMemoryEntry],
        now: Date = Date()
    ) -> OrbitMemoryEntry? {
        guard let content = normalizeContent(rawContent) else { return nil }
        let normalizedTags = normalizeTags(tags)
        let incomingTokens = extractTokens(content)
        let currentDay = scope == .daily ? dayKey(for: now) : nil

        if let index = entries.firstIndex(where: { existing in
            guard existing.scope == scope else { return false }
            if scope == .daily, existing.dayKey != currentDay { return false }
            if existing.content.caseInsensitiveCompare(content) == .orderedSame { return true }
            return jaccard(extractTokens(existing.content), incomingTokens) >= 0.78
        }) {
            entries[index].content = content
            entries[index].category = category
            entries[index].tags = normalizeTags(entries[index].tags + normalizedTags)
            entries[index].source = source
            entries[index].updatedAt = now
            let updated = entries[index]
            compact(&entries, now: now)
            return entries.first(where: { $0.id == updated.id }) ?? updated
        }

        let created = OrbitMemoryEntry(
            scope: scope,
            category: category,
            content: content,
            tags: normalizedTags,
            source: source,
            createdAt: now,
            updatedAt: now,
            lastRecalledAt: nil,
            dayKey: currentDay
        )
        entries.append(created)
        compact(&entries, now: now)
        return created
    }

    static func compact(_ entries: inout [OrbitMemoryEntry], now: Date = Date()) {
        let cutoff = now.addingTimeInterval(-Double(dailyRetentionDays) * 86_400)
        entries.removeAll { $0.scope == .daily && $0.updatedAt < cutoff }

        var dailyIndices = entries.indices.filter { entries[$0].scope == .daily }
        if dailyIndices.count > maxDailyEntries {
            dailyIndices.sort { entries[$0].updatedAt > entries[$1].updatedAt }
            let removeSet = Set(dailyIndices.dropFirst(maxDailyEntries))
            entries = entries.enumerated().compactMap { removeSet.contains($0.offset) ? nil : $0.element }
        }

        for scope in [OrbitMemoryEntry.Scope.bot, .shared] {
            var indices = entries.indices.filter { entries[$0].scope == scope }
            guard indices.count > maxEntriesPerScope else { continue }
            indices.sort { lhs, rhs in
                let a = entries[lhs]
                let b = entries[rhs]
                let aStamp = a.lastRecalledAt ?? a.updatedAt
                let bStamp = b.lastRecalledAt ?? b.updatedAt
                if aStamp != bStamp { return aStamp > bStamp }
                return a.updatedAt > b.updatedAt
            }
            let removeSet = Set(indices.dropFirst(maxEntriesPerScope))
            entries = entries.enumerated().compactMap { removeSet.contains($0.offset) ? nil : $0.element }
        }
    }

    private static func matchesID(_ entry: OrbitMemoryEntry, identifier: String) -> Bool {
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return false }
        if entry.id.uuidString.lowercased() == trimmed { return true }
        return trimmed.count >= 6 && entry.id.uuidString.lowercased().hasPrefix(trimmed)
    }

    @discardableResult
    static func update(
        identifierOrQuery: String,
        newContent: String,
        category: OrbitMemoryEntry.Category? = nil,
        scope: OrbitMemoryEntry.Scope? = nil,
        in entries: inout [OrbitMemoryEntry],
        now: Date = Date()
    ) -> OrbitMemoryEntry? {
        guard let normalized = normalizeContent(newContent) else { return nil }
        let key = identifierOrQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return nil }

        let targetIndex: Int?
        if let byID = entries.firstIndex(where: { (scope == nil || $0.scope == scope) && matchesID($0, identifier: key) }) {
            targetIndex = byID
        } else {
            let matches = entries.indices.filter {
                (scope == nil || entries[$0].scope == scope)
                    && (entries[$0].content.localizedCaseInsensitiveContains(key)
                        || entries[$0].tags.contains { $0.localizedCaseInsensitiveContains(key) })
            }
            targetIndex = matches.count == 1 ? matches[0] : nil
        }

        guard let index = targetIndex else { return nil }
        entries[index].content = normalized
        if let category { entries[index].category = category }
        entries[index].updatedAt = now
        return entries[index]
    }

    @discardableResult
    static func forget(
        identifierOrQuery: String,
        scope: OrbitMemoryEntry.Scope? = nil,
        from entries: inout [OrbitMemoryEntry]
    ) -> [OrbitMemoryEntry] {
        let key = identifierOrQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { return [] }

        let byID = entries.filter { (scope == nil || $0.scope == scope) && matchesID($0, identifier: key) }
        if !byID.isEmpty {
            let ids = Set(byID.map(\.id))
            entries.removeAll { ids.contains($0.id) }
            return byID
        }

        let matched = entries.filter { entry in
            (scope == nil || entry.scope == scope)
                && (entry.content.localizedCaseInsensitiveContains(key)
                    || entry.tags.contains { $0.localizedCaseInsensitiveContains(key) })
        }
        guard !matched.isEmpty else { return [] }
        let ids = Set(matched.map(\.id))
        entries.removeAll { ids.contains($0.id) }
        return matched
    }

    static func search(
        query: String,
        botEntries: [OrbitMemoryEntry],
        sharedEntries: [OrbitMemoryEntry],
        legacyNote: String?,
        limit: Int = 10,
        now: Date = Date()
    ) -> [OrbitMemoryEntry] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        var candidates = botEntries + sharedEntries
        if let note = legacyNote?.trimmingCharacters(in: .whitespacesAndNewlines), !note.isEmpty {
            candidates.append(OrbitMemoryEntry(
                id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                scope: .bot,
                category: .fact,
                content: note,
                source: .user,
                createdAt: now,
                updatedAt: now
            ))
        }
        guard !trimmed.isEmpty else {
            return Array(candidates.sorted { $0.updatedAt > $1.updatedAt }.prefix(max(1, limit)))
        }
        let queryTokens = extractTokens(trimmed)
        let scored = candidates.compactMap { entry -> (OrbitMemoryEntry, Double)? in
            let score = relevanceScore(entry: entry, query: trimmed, queryTokens: queryTokens, now: now)
            return score > 0 ? (entry, score) : nil
        }
        return Array(scored.sorted { lhs, rhs in
            if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
            return lhs.0.updatedAt > rhs.0.updatedAt
        }.prefix(max(1, limit)).map(\.0))
    }

    private static func relevanceScore(
        entry: OrbitMemoryEntry,
        query: String,
        queryTokens: Set<String>,
        now: Date
    ) -> Double {
        let entryTokens = extractTokens(entry.content + " " + entry.tags.joined(separator: " "))
        let overlap = queryTokens.intersection(entryTokens).count
        let directMatch = entry.content.localizedCaseInsensitiveContains(query)
            || entry.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        guard overlap > 0 || directMatch else { return 0 }

        var score = Double(overlap) * 2.0
        if !queryTokens.isEmpty {
            score += Double(overlap) / Double(queryTokens.count) * 4.0
        }
        if directMatch { score += 5.0 }
        switch entry.category {
        case .preference: score += 1.2
        case .decision: score += 0.9
        case .fact: score += 0.6
        case .taskLog: score += 0.3
        }
        let ageDays = max(0, now.timeIntervalSince(entry.updatedAt) / 86_400)
        score += max(0, 1.5 - ageDays * 0.05)
        return score
    }

    static func buildRecallContext(
        for prompt: String,
        botMemory: String?,
        botEntries: [OrbitMemoryEntry],
        sharedEntries: [OrbitMemoryEntry],
        usesSharedMemory: Bool,
        isPrivateMode: Bool,
        budgetChars: Int = defaultRecallBudgetChars,
        now: Date = Date()
    ) -> (promptBlock: String, recalled: [OrbitRecalledMemory], recalledIDs: Set<UUID>) {
        let coreNote = botMemory?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if isPrivateMode {
            // Private Mode strictly isolates the conversation from shared memory, daily logs, and recorded citations.
            let block = coreNote.isEmpty ? "" : "Long-term memory:\n\(coreNote)\n"
            return (block, [], [])
        }

        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let queryTokens = extractTokens(trimmedPrompt)

        func rank(_ items: [OrbitMemoryEntry], fallbackCount: Int) -> [OrbitMemoryEntry] {
            guard !items.isEmpty else { return [] }
            let matched = items.compactMap { entry -> (OrbitMemoryEntry, Double)? in
                let score = relevanceScore(entry: entry, query: trimmedPrompt, queryTokens: queryTokens, now: now)
                return score > 0 ? (entry, score) : nil
            }.sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                return lhs.0.updatedAt > rhs.0.updatedAt
            }.map(\.0)

            var selected = matched
            let seen = Set(selected.map(\.id))
            let recent = items.filter { !seen.contains($0.id) }.sorted { $0.updatedAt > $1.updatedAt }
            selected.append(contentsOf: recent.prefix(fallbackCount))
            return selected
        }

        let botLongTerm = rank(botEntries.filter { $0.scope == .bot }, fallbackCount: 4)
        let shared = usesSharedMemory ? rank(sharedEntries.filter { $0.scope == .shared }, fallbackCount: 4) : []
        let daily = rank(botEntries.filter { $0.scope == .daily }, fallbackCount: 3)

        var remaining = max(200, budgetChars)
        var sections: [String] = []
        var recalled: [OrbitRecalledMemory] = []
        var recalledIDs = Set<UUID>()

        if !coreNote.isEmpty {
            let clipped = String(coreNote.prefix(min(coreNote.count, remaining)))
            sections.append("Long-term memory:\n\(clipped)")
            remaining -= clipped.count
        }

        func appendSection(title: String, items: [OrbitMemoryEntry], lineFor: (OrbitMemoryEntry) -> String) {
            guard !items.isEmpty, remaining > 40 else { return }
            var lines: [String] = []
            for entry in items {
                let line = lineFor(entry)
                guard line.count <= remaining else { break }
                lines.append(line)
                remaining -= line.count + 1
                recalled.append(OrbitRecalledMemory(id: entry.id, scope: entry.scope, content: entry.content))
                recalledIDs.insert(entry.id)
            }
            if !lines.isEmpty {
                sections.append("\(title):\n" + lines.joined(separator: "\n"))
            }
        }

        appendSection(title: "Bot long-term memories", items: botLongTerm) {
            "- [\($0.shortID)] (\($0.category.rawValue)) \($0.content)"
        }
        appendSection(title: "Shared workspace memories", items: shared) {
            "- [\($0.shortID)] (\($0.category.rawValue)) \($0.content)"
        }
        appendSection(title: "Recent daily log", items: daily) {
            let dateTag = $0.dayKey ?? dayKey(for: $0.updatedAt)
            return "- [\($0.shortID)] [\(dateTag)] \($0.content)"
        }

        let block = sections.isEmpty ? "" : sections.joined(separator: "\n") + "\n"
        return (block, recalled, recalledIDs)
    }
}
