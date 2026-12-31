import Foundation
import Testing
@testable import Zisla

@MainActor
struct OrbitMemoryRegressionTests {
    @Test
    func upsertReturnsUpdatedEntryWithoutCrashingWhenEarlierExpiredDailyIsCompacted() throws {
        let now = Date(timeIntervalSince1970: 1_735_000_000)
        let expiredDate = now.addingTimeInterval(-Double(OrbitMemory.dailyRetentionDays + 2) * 86_400)
        let expiredDaily = OrbitMemoryEntry(
            scope: .daily,
            category: .taskLog,
            content: "Old daily entry",
            tags: ["old"],
            source: .auto,
            createdAt: expiredDate,
            updatedAt: expiredDate,
            dayKey: OrbitMemory.dayKey(for: expiredDate)
        )
        let keptBot = OrbitMemoryEntry(
            scope: .bot,
            category: .preference,
            content: "Prefer concise replies",
            tags: ["style"],
            source: .user,
            createdAt: now.addingTimeInterval(-3_600),
            updatedAt: now.addingTimeInterval(-3_600)
        )
        var entries = [expiredDaily, keptBot]

        let returned = try #require(OrbitMemory.upsert(
            "Prefer concise replies",
            scope: .bot,
            category: .decision,
            tags: ["tone"],
            source: .tool,
            into: &entries,
            now: now
        ))

        #expect(entries.count == 1)
        #expect(returned.id == keptBot.id)
        #expect(returned.category == .decision)
        #expect(returned.tags == ["style", "tone"])
        #expect(returned.source == .tool)
        #expect(returned.updatedAt == now)
        #expect(entries[0] == returned)
    }

    @Test
    func upsertReturnsMatchedEntryInsteadOfShiftedNeighborAfterCompaction() throws {
        let now = Date(timeIntervalSince1970: 1_735_000_000)
        let expiredDate = now.addingTimeInterval(-Double(OrbitMemory.dailyRetentionDays + 5) * 86_400)
        let expiredDaily = OrbitMemoryEntry(
            scope: .daily,
            category: .taskLog,
            content: "Expired log",
            source: .auto,
            createdAt: expiredDate,
            updatedAt: expiredDate,
            dayKey: OrbitMemory.dayKey(for: expiredDate)
        )
        let keptBot = OrbitMemoryEntry(
            scope: .bot,
            category: .fact,
            content: "Project uses Swift 6",
            tags: ["swift"],
            source: .user,
            createdAt: now.addingTimeInterval(-7_200),
            updatedAt: now.addingTimeInterval(-7_200)
        )
        let otherBot = OrbitMemoryEntry(
            scope: .bot,
            category: .fact,
            content: "Favorite color is teal",
            tags: ["color"],
            source: .user,
            createdAt: now.addingTimeInterval(-1_800),
            updatedAt: now.addingTimeInterval(-1_800)
        )
        var entries = [expiredDaily, keptBot, otherBot]

        let returned = try #require(OrbitMemory.upsert(
            "Project uses Swift 6",
            scope: .bot,
            category: .decision,
            tags: ["compiler"],
            source: .tool,
            into: &entries,
            now: now
        ))

        #expect(entries.count == 2)
        #expect(returned.id == keptBot.id)
        #expect(returned.id != otherBot.id)
        #expect(returned.content == "Project uses Swift 6")
        #expect(entries.contains { $0.id == otherBot.id && $0.content == "Favorite color is teal" })
    }

    @Test
    func duplicateBotClonesMemoryUUIDsAndBothBotsPersistAcrossReload() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("orbit-mem-dup-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let suiteName = dir.lastPathComponent
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let storageURL = dir.appendingPathComponent("orbit.sqlite")
        let orbit = AgentChatPlugin(defaults: defaults, storageURL: storageURL, isOrbit: true)

        let createdAt = Date(timeIntervalSince1970: 1_735_000_000)
        let updatedAt = Date(timeIntervalSince1970: 1_735_003_600)
        let recalledAt = Date(timeIntervalSince1970: 1_735_007_200)
        let dayKey = OrbitMemory.dayKey(for: updatedAt)

        let botMemory = OrbitMemoryEntry(
            scope: .bot,
            category: .preference,
            content: "Always answer in bullet points",
            tags: ["format", "bullets"],
            source: .user,
            createdAt: createdAt,
            updatedAt: updatedAt,
            lastRecalledAt: recalledAt,
            dayKey: nil
        )
        let dailyMemory = OrbitMemoryEntry(
            scope: .daily,
            category: .taskLog,
            content: "Reviewed pull request checklist",
            tags: ["pr"],
            source: .auto,
            createdAt: createdAt,
            updatedAt: updatedAt,
            lastRecalledAt: nil,
            dayKey: dayKey
        )

        let original = orbit.selected
        let configured = orbit.configure(
            original,
            name: "Alpha",
            bot: OrbitBot(
                avatar: .star,
                instructions: "Be accurate",
                memoryEntries: [botMemory, dailyMemory]
            )
        )
        #expect(configured)

        let duplicate = try #require(orbit.duplicateBot(original))
        let originalEntries = try #require(original.bot?.memoryEntries)
        let duplicateEntries = try #require(duplicate.bot?.memoryEntries)

        #expect(originalEntries.count == 2)
        #expect(duplicateEntries.count == 2)

        let originalIDs = Set(originalEntries.map(\.id))
        let duplicateIDs = Set(duplicateEntries.map(\.id))
        #expect(originalIDs.isDisjoint(with: duplicateIDs))

        for (lhs, rhs) in zip(originalEntries, duplicateEntries) {
            #expect(lhs.id != rhs.id)
            #expect(rhs.scope == lhs.scope)
            #expect(rhs.category == lhs.category)
            #expect(rhs.content == lhs.content)
            #expect(rhs.tags == lhs.tags)
            #expect(rhs.source == lhs.source)
            #expect(rhs.createdAt == lhs.createdAt)
            #expect(rhs.updatedAt == lhs.updatedAt)
            #expect(rhs.lastRecalledAt == lhs.lastRecalledAt)
            #expect(rhs.dayKey == lhs.dayKey)
        }

        orbit.flushPendingChanges()
        #expect(!orbit.storageFailed)

        let reloaded = AgentChatPlugin(defaults: defaults, storageURL: storageURL, isOrbit: true)
        #expect(!reloaded.storageFailed)

        let reloadedOriginal = try #require(reloaded.sessions.first { $0.id == original.id })
        let reloadedDuplicate = try #require(reloaded.sessions.first { $0.id == duplicate.id })

        let reloadedOriginalEntries = try #require(reloadedOriginal.bot?.memoryEntries)
        let reloadedDuplicateEntries = try #require(reloadedDuplicate.bot?.memoryEntries)

        let byID: (OrbitMemoryEntry, OrbitMemoryEntry) -> Bool = { $0.id.uuidString < $1.id.uuidString }
        #expect(reloadedOriginalEntries.sorted(by: byID) == originalEntries.sorted(by: byID))
        #expect(reloadedDuplicateEntries.sorted(by: byID) == duplicateEntries.sorted(by: byID))
    }
}
