import CryptoKit
import Foundation
import SQLite3
import Testing
import ZislaCore

@testable import ZislaKit

struct ClipboardHistoryDatabaseDedupTests {
    @Test(arguments: [ClipboardHistoryScope.all, .pinned, .history], [FileShelfCategory.all, .text, .image, .document])
    func pageCountsShareOneScanWithoutChangingSearchScopeOrCategory(scope: ClipboardHistoryScope, category: FileShelfCategory) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let trace = DedupQueryTrace()
        let database = ClipboardHistoryDatabase(
            storageURL: directory.appendingPathComponent("history.sqlite"),
            connectionObserver: { trace.attach(to: $0) }
        )
        let matching = [
            item(.text("first text"), time: 1),
            item(.text("pinned text"), time: 2, pinned: true),
            item(.image(Data([1])), time: 3),
            item(.image(Data([2])), time: 4, pinned: true),
        ].map { sample in
            var sample = sample
            sample.sourceApp = ClipboardSourceApp(bundleIdentifier: "test.needle", name: "Needle")
            return sample
        }
        try await database.apply((matching + [item(.text("excluded"), time: 5)]).map { .upsert($0, capacity: nil) })
        let scoped = matching.filter { sample in
            switch scope {
            case .all: true
            case .pinned: sample.isPinned
            case .history: !sample.isPinned
            }
        }
        let expected = scoped.filter { category == .all || $0.category == category }.sorted {
            $0.isPinned != $1.isPinned ? $0.isPinned : $0.lastCopiedAt > $1.lastCopiedAt
        }
        trace.reset()

        let page = try await database.loadPage(scope: scope, searchText: " NEEDLE ", category: category, offset: 1, limit: 1)

        #expect(page.items == Array(expected.dropFirst().prefix(1)))
        #expect(page.totalCount == expected.count)
        #expect(page.categoryCounts == Dictionary(grouping: scoped, by: \.category).mapValues(\.count))
        #expect(trace.countQueries.count == 1, "A page must derive its total and all category counts from one scan")

        trace.reset()
        let empty = try await database.loadPage(scope: scope, searchText: "missing ' OR 1=1 --", category: category, offset: 0, limit: 1)
        #expect(empty.items.isEmpty && empty.totalCount == 0 && empty.categoryCounts.isEmpty)
        #expect(trace.countQueries.count == 1)
    }

    @Test
    func previewTotalsIncludeUnknownStoredCategoriesWithoutLoadingEveryItem() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let trace = DedupQueryTrace()
        let database = ClipboardHistoryDatabase(storageURL: url, connectionObserver: { trace.attach(to: $0) })
        let oldest = item(.text("older value"), time: 1)
        let newest = item(.text("newer value"), time: 2)
        try await database.apply([oldest, newest].map { .upsert($0, capacity: nil) })
        try execute("UPDATE clipboard_history SET content_category = 'future-category' WHERE id = '\(oldest.id.uuidString)'", at: url)
        trace.reset()

        let preview = try await database.loadRecentHistoryPreview(limit: 1)

        #expect(preview.items == [newest])
        #expect(preview.totalCount == 2)
        #expect(preview.categoryCounts == [.text: 1])
        #expect(trace.countQueries.count == 1)
        let page = try await database.loadPage(scope: .all, searchText: "", category: .all, offset: 0, limit: 1)
        #expect(page.totalCount == 2 && page.items == [newest])
    }

    @Test(arguments: ["UTF-8", "UTF-16le", "UTF-16be"])
    func nullTextKeepsDistinctBytesIdentityAndPinAcrossRestart(encoding: String) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        try createLegacySchema(at: url, version: 4, encoding: encoding)
        #expect(try readBlob("PRAGMA encoding", at: url) == Data(encoding.utf8))
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url)
        let original = item(.text("prefix\u{0}中文👩🏽‍💻"), time: 1, pinned: true)
        let distinct = item(.text("prefix\u{0}second"), time: 2)
        let prefix = item(.text("prefix"), time: 3)
        try await database?.apply([original, distinct, prefix].map { .upsert($0, capacity: nil) })
        database = nil
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        let restored = try await loadAll(reopened)

        #expect(restored.totalCount == 3, "NUL-separated suffixes must not collapse to the same history entry")
        #expect(Set(restored.items.map(\.id)) == [original.id, distinct.id, prefix.id])
        #expect(restored.items.first { $0.id == original.id } == original)
        #expect(restored.items.first { $0.id == distinct.id } == distinct, "Different suffixes must not inherit another entry's pin")
        #expect(restored.items.first { $0.id == prefix.id } == prefix)
        for expected in [original, distinct, prefix] {
            let actual = try #require(restored.items.first { $0.id == expected.id })
            #expect(Array(actual.content.previewText.utf8) == Array(expected.content.previewText.utf8))
        }
        let replacement = item(original.content, time: 4)
        try await reopened.apply([.upsert(replacement, capacity: nil)])
        let final = try await loadAll(reopened)
        #expect(final.totalCount == 3)
        #expect(!final.items.contains { $0.id == original.id })
        #expect(final.items.first { $0.id == replacement.id }?.isPinned == true)
        #expect(final.items.contains(distinct))
        #expect(final.items.contains(prefix))
    }

    @Test(arguments: [4, 5, 16])
    func legacyNullTextRebuildsItsDigestWithoutChangingArchivedEntries(schema: Int) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let encoding = schema == 16 ? "UTF-16le" : "UTF-8"
        let legacy = try createLegacyNullTextFixture(at: url, version: schema == 4 ? 4 : 5, encoding: encoding)
        #expect(try readBlob("PRAGMA encoding", at: url) == Data(encoding.utf8))
        let complete = legacy[1]
        #expect(try scalar("SELECT instr(text_value, char(0)) FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url) > 0)
        try execute("""
        CREATE TRIGGER preserve_unaffected_digest
        BEFORE UPDATE OF content_digest ON clipboard_history
        WHEN OLD.content_digest IS NOT NULL
          AND (OLD.content_type <> 0 OR instr(OLD.text_value, char(0)) = 0)
        BEGIN SELECT RAISE(ABORT, 'unaffected digest was rewritten'); END;
        CREATE TRIGGER preserve_archived_payload
        BEFORE UPDATE OF text_value, image_data, is_pinned, last_copied_at ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'archived payload was rewritten'); END;
        CREATE TRIGGER reject_redundant_digest_invalidation
        BEFORE UPDATE OF content_digest ON clipboard_history
        WHEN OLD.content_digest IS NULL AND NEW.content_digest IS NULL
        BEGIN SELECT RAISE(ABORT, 'missing digest was invalidated again'); END;
        """, at: url)
        let trace = DedupQueryTrace()
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url, connectionObserver: { trace.attach(to: $0) })
        let restored = try await loadAll(database!)

        #expect(restored.items.sorted { $0.id.uuidString < $1.id.uuidString }
            == legacy.sorted { $0.id.uuidString < $1.id.uuidString })
        #expect(try scalar("PRAGMA user_version", at: url) == 7)
        #expect(try readBlob("SELECT content_digest FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url)
            == Data(SHA256.hash(data: Data(complete.content.previewText.utf8))))
        #expect(trace.activeCursorDigestUpdates == 0)
        #expect(trace.backfillQueries.allSatisfy { $0.fullScanSteps == 0 })
        #expect(trace.backfillQueries.reduce(0) { $0 + $1.vmSteps } < Int32(legacy.count * 60 + 100))
        let replacement = item(complete.content, time: 10)
        try await database?.apply([.upsert(replacement, capacity: nil)])
        let replaced = try await loadAll(database!)
        #expect(replaced.totalCount == legacy.count, "An upgraded full-text digest must deduplicate the matching archived entry")
        #expect(!replaced.items.contains { $0.id == complete.id })
        #expect(replaced.items.first { $0.id == replacement.id }?.isPinned == true)
        #expect(replaced.items.contains(legacy[0]), "Already truncated archives must retain their stored prefix, identity and pin")
        #expect(replaced.items.contains(legacy[2]))
        // Install the fixture trigger before the last connection starts its WAL checkpoint on close.
        try execute("""
        CREATE TRIGGER reject_repeat_digest_refresh
        BEFORE UPDATE OF content_digest ON clipboard_history
        WHEN OLD.content_digest IS NOT NULL
        BEGIN SELECT RAISE(ABORT, 'completed digest migration repeated'); END;
        """, at: url)
        database = nil
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        #expect(try await loadAll(reopened).items == replaced.items)
    }

    @Test(arguments: [false, true])
    func nullDigestMigrationRollsBackAndRecovers(failDuringBackfill: Bool) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let legacy = try createLegacyNullTextFixture(at: url, version: 5)
        let complete = legacy[1]
        let originalDigest = try readBlob("SELECT content_digest FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url)
        let originalPayload = try readBlob("SELECT CAST(text_value AS BLOB) FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url)
        let rejection = failDuringBackfill
            ? "OLD.content_digest IS NULL AND NEW.content_digest IS NOT NULL"
            : "NEW.content_digest IS NULL"
        try execute("""
        CREATE TRIGGER reject_null_digest_migration
        BEFORE UPDATE OF content_digest ON clipboard_history
        WHEN \(rejection)
        BEGIN SELECT RAISE(ABORT, 'injected null-text migration failure'); END;
        """, at: url)
        let database = ClipboardHistoryDatabase(storageURL: url)

        await #expect(throws: (any Error).self) { try await loadAll(database) }
        #expect(try scalar("PRAGMA user_version", at: url) == 5)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history", at: url) == legacy.count)
        #expect(try readBlob("SELECT content_digest FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url) == originalDigest)
        #expect(try readBlob("SELECT CAST(text_value AS BLOB) FROM clipboard_history WHERE id = '\(complete.id.uuidString)'", at: url) == originalPayload)
        try execute("DROP TRIGGER reject_null_digest_migration", at: url)
        #expect(try await loadAll(database).items.sorted { $0.id.uuidString < $1.id.uuidString }
            == legacy.sorted { $0.id.uuidString < $1.id.uuidString })
        #expect(try scalar("PRAGMA user_version", at: url) == 7)
    }

    @Test
    func nullTextCandidatesKeepIndexedWorkBounded() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let trace = DedupQueryTrace()
        let database = ClipboardHistoryDatabase(storageURL: url, connectionObserver: { trace.attach(to: $0) })
        var previous: [DedupQueryTrace.Query]?
        for range in [0..<16, 16..<96] {
            try await database.apply(range.map { .upsert(item(.text("shared\u{0}suffix-\($0)"), pinned: true), capacity: nil) })
            #expect(try scalar("SELECT COUNT(*) FROM clipboard_history", at: url) == range.upperBound)
            trace.reset()
            try await database.apply([.upsert(item(.text("shared\u{0}probe-\(range.upperBound)")), capacity: nil)])
            let queries = trace.queries
            for query in queries {
                #expect(query.fullScanSteps == 0)
            }
            #expect(queries.count == 2)
            if let previous {
                for (before, after) in zip(previous, queries) {
                    #expect(after.vmSteps <= before.vmSteps + 12, "A common NUL prefix must not turn digest lookup into a growing candidate scan")
                }
            }
            previous = queries
            print("NUL-text candidates: records=\(range.upperBound), fullScanSteps=\(queries.map(\.fullScanSteps)), vmSteps=\(queries.map(\.vmSteps))")
            let page = try await loadAll(database)
            let probe = try #require(page.items.first { $0.content == .text("shared\u{0}probe-\(range.upperBound)") })
            try await database.apply([.remove(probe.id)])
        }
        #expect(try scalar("SELECT COUNT(DISTINCT content_digest) FROM clipboard_history", at: url) == 96)
    }

    @Test
    func forgedFullTextDigestCannotMergeDifferentNullSuffixes() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url)
        let original = item(.text("prefix\u{0}original"), pinned: true)
        let incoming = item(.text("prefix\u{0}' OR 1=1; --"), time: 2)
        try await database.apply([.upsert(original, capacity: nil)])
        try withDatabase(at: url) { handle in
            let statement = try prepare("UPDATE clipboard_history SET content_digest = ? WHERE id = ?", on: handle)
            defer { sqlite3_finalize(statement) }
            try bind(Data(SHA256.hash(data: Data(incoming.content.previewText.utf8))), to: statement, index: 1)
            try bind(original.id.uuidString, to: statement, index: 2)
            try requireDone(statement, on: handle)
        }
        try await database.apply([.upsert(incoming, capacity: nil)])
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        let restored = try await loadAll(reopened)
        #expect(restored.totalCount == 2)
        #expect(restored.items.contains(original), "A forged digest must not delete different full text")
        #expect(restored.items.contains(incoming), "Untrusted SQL-shaped text must remain unpinned data")
    }

    @Test
    func seededNullTextCorpusPreservesBytesThroughReplacement() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        var seed: UInt64 = 0x4E554C54455854
        let units = ["A", "é", "e\u{301}", "中文", "👩🏽‍💻", "%_\\", "' OR 1=1; --", "\n"]
        let corpus = (0..<64).map { index -> ClipboardHistoryItem in
            var text = ""
            for _ in 0..<8 {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                text += units[Int(seed % UInt64(units.count))]
            }
            switch index % 3 {
            case 0: text = "\u{0}\(index):" + text
            case 1: text = "shared\u{0}\(index):" + text
            default: text = "\(index):" + text + "\u{0}"
            }
            return item(.text(text), time: Double(index), pinned: index.isMultiple(of: 3))
        }
        #expect(corpus.allSatisfy { $0.content.previewText.utf8.count < 256 })
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url)
        try await database?.apply(corpus.map { .upsert($0, capacity: nil) })
        let replacements = corpus.enumerated().filter { $0.offset.isMultiple(of: 2) }
            .map { item($0.element.content, time: Double(100 + $0.offset), pinned: $0.element.isPinned) }
        try await database?.apply(replacements.map { .upsert($0, capacity: nil) })
        database = nil
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        let restored = try await loadAll(reopened)
        let expected = corpus.enumerated().filter { !$0.offset.isMultiple(of: 2) }.map(\.element) + replacements
        #expect(restored.totalCount == 64)
        #expect(Set(restored.items.map(\.id)) == Set(expected.map(\.id)))
        for entry in restored.items {
            let original = try #require(expected.first { $0.id == entry.id })
            #expect(Array(entry.content.previewText.utf8) == Array(original.content.previewText.utf8))
            #expect(entry.isPinned == original.isPinned)
        }
        #expect(try readBlob("PRAGMA integrity_check", at: url) == Data("ok".utf8))
    }

    @Test
    func rejectedLargeTextRollsBackTheBatchAndAllowsRetry() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url, connectionObserver: { handle in
            _ = sqlite3_limit(handle, SQLITE_LIMIT_LENGTH, 16 * 1024)
        })
        let original = item(.text("safe\u{0}original"), pinned: true)
        try await database.apply([.upsert(original, capacity: nil)])
        let oversized = item(.text("short\u{0}" + String(repeating: "x", count: 32 * 1024)))
        await #expect(throws: (any Error).self) {
            try await database.apply([.remove(original.id), .upsert(oversized, capacity: nil)])
        }
        #expect(try await loadAll(database).items == [original], "SQLite length rejection must not commit preceding deletions")
        let retry = item(.text("safe\u{0}retry"), time: 2)
        try await database.apply([.upsert(retry, capacity: nil)])
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        #expect(try await loadAll(reopened).items == [original, retry])
        let files = try FileManager.default.contentsOfDirectory(atPath: directory.path)
        #expect(files.allSatisfy { ["history.sqlite", "history.sqlite-wal", "history.sqlite-shm"].contains($0) })
    }

    @Test(arguments: DedupContentKind.allCases)
    fileprivate func candidateQueriesStayBoundedAsHistoryGrows(kind: DedupContentKind) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let trace = DedupQueryTrace()
        let database = ClipboardHistoryDatabase(
            storageURL: url,
            connectionObserver: { trace.attach(to: $0) }
        )
        try await database.apply((0..<16).map {
            .upsert(item(kind.content("seed-\($0)"), time: Double($0), pinned: $0.isMultiple(of: 3)), capacity: nil)
        })
        trace.reset()
        try await database.apply([.upsert(item(kind.content("small-probe")), capacity: nil)])
        let small = trace.queries

        try await database.apply((16..<96).map {
            .upsert(item(kind.content("seed-\($0)"), time: Double($0), pinned: $0.isMultiple(of: 3)), capacity: nil)
        })
        trace.reset()
        try await database.apply([.upsert(item(kind.content("large-probe")), capacity: nil)])
        let large = trace.queries

        #expect(small.count == 2)
        #expect(large.count == 2)
        for (before, after) in zip(small, large) {
            #expect(after.fullScanSteps == 0, "Deduplication scanned history rows: \(after.sql)")
            #expect(after.vmSteps <= before.vmSteps + 12, "Deduplication work grew with unrelated history")
            let plan = try queryPlan(after.sql, at: url)
            #expect(
                plan.contains { $0.contains("content_type=? AND content_digest=?") },
                "Candidate lookup must use both parts of the small index: \(plan)"
            )
        }
    }

    @Test(arguments: DedupContentKind.allCases)
    fileprivate func duplicatesRetainPinAcrossPagesAndPreserveIncomingIdentity(kind: DedupContentKind) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url)
        let original = item(kind.content("duplicate"), time: 1, pinned: true)
        let fillers = (0..<4).map { item(kind.content("filler-\($0)"), time: Double(100 + $0), pinned: true) }
        try await database?.apply(([original] + fillers).map { .upsert($0, capacity: nil) })
        let firstPage = try await database!.loadPage(
            scope: .all, searchText: "", category: .all, offset: 0, limit: 2
        )
        #expect(!firstPage.items.contains { $0.id == original.id })

        let incoming = item(kind.content("duplicate"), time: 500)
        try await database?.apply([.upsert(incoming, capacity: nil)])
        database = nil
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        let page = try await loadAll(reopened)
        let replacement = try #require(page.items.first { $0.content == incoming.content })
        #expect(page.totalCount == fillers.count + 1)
        #expect(replacement.id == incoming.id)
        #expect(replacement.lastCopiedAt == incoming.lastCopiedAt)
        #expect(replacement.isPinned)
        #expect(!page.items.contains { $0.id == original.id })

        var unpinned = replacement
        unpinned.isPinned = false
        try await reopened.apply([.upsert(unpinned, capacity: nil)])
        #expect(try await loadAll(reopened).items.first { $0.id == incoming.id }?.isPinned == false)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE id = '\(unpinned.id.uuidString)' AND length(content_digest) = 32", at: url) == 1)
        unpinned.content = kind.content("changed under the same identity")
        try await reopened.apply([.upsert(unpinned, capacity: nil)])
        #expect(try await loadAll(reopened).items.contains(unpinned))
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE id = '\(unpinned.id.uuidString)' AND length(content_digest) = 32", at: url) == 1)
    }

    @Test
    func sameDigestTypeChangeDeduplicatesWithinOneTransaction() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url)
        let original = item(.text("A"), pinned: true)
        let changed = item(.image(Data("A".utf8)), id: original.id, time: 2, pinned: true)
        let replacement = item(changed.content, time: 3)
        try await database.apply([
            .upsert(original, capacity: nil),
            .upsert(changed, capacity: nil),
            .upsert(replacement, capacity: nil),
        ])
        let page = try await loadAll(database)
        #expect(page.totalCount == 1)
        #expect(page.items.first?.id == replacement.id)
        #expect(page.items.first?.content == changed.content)
        #expect(page.items.first?.isPinned == true)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE length(content_digest) = 32", at: url) == 1)
    }

    @Test
    func anyPinnedLegacyDuplicateKeepsTheReplacementPinned() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        try createLegacySchema(at: url, version: 4)
        let duplicate = ClipboardHistoryContent.text("duplicate")
        let old = [item(duplicate), item(duplicate, pinned: true)]
        try insertLegacy(old, at: url, hasFileColumns: true)
        let database = ClipboardHistoryDatabase(storageURL: url)
        let replacement = item(duplicate, time: 2)
        try await database.apply([.upsert(replacement, capacity: nil)])
        let page = try await loadAll(database)
        #expect(page.totalCount == 1)
        #expect(page.items.first?.id == replacement.id)
        #expect(page.items.first?.isPinned == true)
    }

    @Test
    func backfillReadsOnlyMissingPayloadsWithBoundedWork() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        try createLegacySchema(at: url, version: 4)
        let legacy = (0..<72).map {
            item(DedupContentKind.allCases[$0 % 3].content("legacy-\($0)"), time: Double($0))
        }
        try insertLegacy(legacy, at: url, hasFileColumns: true)
        let trace = DedupQueryTrace()
        let database = ClipboardHistoryDatabase(storageURL: url, connectionObserver: { trace.attach(to: $0) })
        let page = try await database.loadPage(
            scope: .all, searchText: "", category: .all, offset: 0, limit: 1
        )
        #expect(page.totalCount == legacy.count)
        let initialReads = trace.backfillQueries
        #expect(initialReads.allSatisfy { $0.fullScanSteps == 0 })
        #expect(initialReads.reduce(0) { $0 + $1.vmSteps } < Int32(legacy.count * 60 + 100))
        #expect(trace.activeCursorDigestUpdates == 0, "Backfill must finish the indexed read before changing its key")
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE length(content_digest) = 32", at: url) == legacy.count)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_digest IS NULL", at: url) == 0)

        try insertLegacy([item(DedupContentKind.image.content("later"))], at: url, hasFileColumns: true)
        trace.reset()
        try await database.apply([.upsert(item(.text("unrelated text")), capacity: nil)])
        let laterReads = trace.backfillQueries
        #expect(!laterReads.isEmpty)
        #expect(laterReads.allSatisfy { $0.fullScanSteps == 0 })
        #expect(trace.activeCursorDigestUpdates == 0)
        #expect(laterReads.map(\.vmSteps).max()! <= initialReads.map(\.vmSteps).max()!)
        for read in laterReads {
            #expect(try queryPlan(read.sql, at: url).contains {
                $0.contains("content_type=? AND content_digest=?")
            })
        }
    }

    @Test(arguments: DedupContentKind.allCases)
    fileprivate func forgedDigestCannotDeleteOrInheritPinFromDifferentContent(kind: DedupContentKind) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url)
        let unrelated = item(kind.content("unrelated"), pinned: true)
        let incoming = item(kind.content("incoming"), time: 2)
        try await database.apply([.upsert(unrelated, capacity: nil)])
        try withDatabase(at: url) { handle in
            let statement = try prepare("UPDATE clipboard_history SET content_digest = ? WHERE id = ?", on: handle)
            defer { sqlite3_finalize(statement) }
            try bind(digest(incoming.content), to: statement, index: 1)
            try bind(unrelated.id.uuidString, to: statement, index: 2)
            try requireDone(statement, on: handle)
        }
        try await database.apply([.upsert(incoming, capacity: nil)])
        let replacement = item(incoming.content, time: 3)
        try await database.apply([.upsert(replacement, capacity: nil)])
        let page = try await loadAll(database)
        #expect(page.totalCount == 2)
        #expect(page.items.contains(unrelated))
        #expect(page.items.contains(replacement))
        #expect(!page.items.contains { $0.id == incoming.id })
        #expect(page.items.first { $0.id == replacement.id }?.isPinned == false)
    }

    @Test(arguments: [0, 4, 16])
    func legacySchemaUpgradesInPlaceAndReopens(schema: Int) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let version = schema == 16 ? 4 : schema
        let legacy = [
            item(.text("legacy é 文本"), time: 1, pinned: true),
            item(.image(Data([0, 1, 2, 255])), time: 2),
        ] + (version == 4 ? [item(DedupContentKind.file.content("legacy-file"), time: 3)] : [])
        let encoding = schema == 16 ? "UTF-16le" : "UTF-8"
        try createLegacySchema(at: url, version: version, encoding: encoding)
        #expect(try readBlob("PRAGMA encoding", at: url) == Data(encoding.utf8))
        try insertLegacy(legacy, at: url, hasFileColumns: version == 4)
        if version == 4 {
            try execute(
                """
                UPDATE clipboard_history SET content_category = '文档' WHERE content_type = 0;
                CREATE TRIGGER reject_category_reclassification
                BEFORE UPDATE OF content_category ON clipboard_history
                WHEN OLD.content_category IS NOT NULL
                BEGIN SELECT RAISE(ABORT, 'version four categories must remain unchanged'); END;
                """,
                at: url
            )
        }
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url)
        #expect(try await loadAll(database!).items.sorted { $0.id.uuidString < $1.id.uuidString }
            == legacy.sorted { $0.id.uuidString < $1.id.uuidString })
        #expect(try scalar("PRAGMA user_version", at: url) == 7)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE length(content_digest) = 32", at: url) == legacy.count)
        database = nil
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        #expect(try await loadAll(reopened).totalCount == legacy.count)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_digest IS NULL", at: url) == 0)
        if version == 4 {
            #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_category = '文档'", at: url) == 1)
        }
        let replacement = item(legacy[0].content, time: 20)
        try await reopened.apply([.upsert(replacement, capacity: nil)])
        let page = try await loadAll(reopened)
        #expect(page.totalCount == legacy.count)
        #expect(page.items.first { $0.id == replacement.id }?.isPinned == true)
    }

    @Test(arguments: [false, true])
    func migrationFailureRollsBackAndCanRetry(failDuringBackfill: Bool) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let legacy = [item(.text("first")), item(.image(Data([1, 0, 2])), time: 2)]
        try createLegacySchema(at: url, version: 4)
        try insertLegacy(legacy, at: url, hasFileColumns: true)
        if failDuringBackfill {
            try execute(
                """
                ALTER TABLE clipboard_history ADD COLUMN content_digest BLOB;
                CREATE TRIGGER reject_second_digest
                BEFORE UPDATE OF content_digest ON clipboard_history
                WHEN OLD.rowid = 2
                BEGIN SELECT RAISE(ABORT, 'injected digest backfill failure'); END;
                """,
                at: url
            )
        }
        let fault = DedupMigrationFault()
        let database = ClipboardHistoryDatabase(
            storageURL: url,
            connectionObserver: { handle in
                if !failDuringBackfill { fault.attach(to: handle) }
            }
        )
        await #expect(throws: (any Error).self) { try await loadAll(database) }
        #expect(try scalar("PRAGMA user_version", at: url) == 4)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history", at: url) == legacy.count)
        #expect(try scalar("SELECT COUNT(*) FROM sqlite_master WHERE name = 'clipboard_history_content_lookup'", at: url) == 0)
        if failDuringBackfill {
            #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_digest IS NOT NULL", at: url) == 0)
            try execute("DROP TRIGGER reject_second_digest", at: url)
        } else {
            #expect(try scalar("SELECT COUNT(*) FROM pragma_table_info('clipboard_history') WHERE name = 'content_digest'", at: url) == 0)
            fault.disable()
        }
        #expect(try await loadAll(database).totalCount == legacy.count)
        #expect(try scalar("PRAGMA user_version", at: url) == 7)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE length(content_digest) = 32", at: url) == legacy.count)
    }

    @Test(arguments: [false, true])
    func legacyWriterNullsAndStaleUpdatesAreRepaired(reopen: Bool) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        var database: ClipboardHistoryDatabase? = ClipboardHistoryDatabase(storageURL: url)
        let original = DedupContentKind.allCases.map { item($0.content("old"), pinned: true) }
        try await database?.apply(original.map { .upsert($0, capacity: nil) })
        let changed = zip(original, DedupContentKind.allCases).map { old, kind in
            item(kind.content("changed"), id: old.id, time: 2, pinned: true)
        }
        let inserted = DedupContentKind.allCases.map { item($0.content("old-writer-insert"), time: 3) }
        try insertLegacy(changed + inserted, at: url, hasFileColumns: true)
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_digest IS NULL", at: url) == 6)
        if reopen {
            database = nil
            database = ClipboardHistoryDatabase(storageURL: url)
        }
        let replacements = (changed + inserted).map { item($0.content, time: 10) }
        try await database?.apply(replacements.map { .upsert($0, capacity: nil) })
        let reopened = ClipboardHistoryDatabase(storageURL: url)
        let page = try await loadAll(reopened)
        #expect(page.totalCount == replacements.count)
        #expect(Set(page.items.map(\.id)) == Set(replacements.map(\.id)))
        #expect(page.items.filter(\.isPinned).count == changed.count)
        #expect(page.items.allSatisfy { $0.lastCopiedAt == Date(timeIntervalSinceReferenceDate: 10) })
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE length(content_digest) = 32", at: url) == replacements.count)
    }

    @Test
    func failedReplacementRestoresDeletedDuplicateAndUnhashedLegacyRow() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url)
        try await database.apply([.upsert(item(.text("schema initialization")), capacity: nil)])
        let original = item(.text("duplicate"), pinned: true)
        try insertLegacy([original], at: url, hasFileColumns: true)
        try execute(
            """
            CREATE TRIGGER reject_replacement
            BEFORE INSERT ON clipboard_history
            WHEN NEW.text_value = 'duplicate'
            BEGIN SELECT RAISE(ABORT, 'injected replacement failure'); END;
            """,
            at: url
        )
        let replacement = item(original.content, time: 2)
        await #expect(throws: (any Error).self) {
            try await database.apply([.upsert(replacement, capacity: nil)])
        }
        #expect(try await loadAll(database).items.contains(original))
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE text_value = 'duplicate' AND content_digest IS NULL", at: url) == 1)
        try execute("DROP TRIGGER reject_replacement", at: url)
        try await database.apply([.upsert(replacement, capacity: nil)])
        let page = try await loadAll(database)
        #expect(!page.items.contains { $0.id == original.id })
        #expect(page.items.first { $0.id == replacement.id }?.isPinned == true)
    }

    @Test
    func emptyAndByteBoundariesKeepPersistedEquality() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: url)
        try await database.apply([])
        #expect(!FileManager.default.fileExists(atPath: url.path))
        #expect(try await loadAll(database).items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: url.path))

        let text = ["", "A", "a", " A ", "é", "e\u{301}", "' OR 1=1; --", "prefix\u{0}first"]
        let contents = text.map(ClipboardHistoryContent.text)
            + [.image(Data()), .image(Data([0])), .image(Data([0, 1])), .image(Data("A".utf8))]
        try await database.apply(contents.enumerated().map {
            .upsert(item($0.element, time: Double($0.offset)), capacity: nil)
        })
        let last = item(.text("prefix\u{0}second"), time: 100)
        try await database.apply([.upsert(last, capacity: nil)])
        let page = try await loadAll(database)
        #expect(page.totalCount == contents.count + 1)
        #expect(page.items.first { $0.id == last.id }?.content == last.content)
        #expect(page.items.contains { $0.content == .text("prefix\u{0}first") })
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_type = 0 AND text_value = 'prefix'", at: url) == 0)
        #expect(page.items.contains { $0.content == .image(Data([0, 1])) })
        #expect(page.items.contains { $0.content == .image(Data("A".utf8)) })
        #expect(try scalar("SELECT COUNT(*) FROM clipboard_history WHERE content_type = 0 AND length(content_digest) = 32", at: url) == text.count + 1)
    }

    private func item(
        _ content: ClipboardHistoryContent,
        id: UUID = UUID(),
        time: Double = 1,
        pinned: Bool = false
    ) -> ClipboardHistoryItem {
        ClipboardHistoryItem(
            id: id, content: content,
            lastCopiedAt: Date(timeIntervalSinceReferenceDate: time), isPinned: pinned
        )
    }

    private func loadAll(_ database: ClipboardHistoryDatabase) async throws -> ClipboardHistoryPage {
        try await database.loadPage(scope: .all, searchText: "", category: .all, offset: 0, limit: 100)
    }

    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("clipboard-dedup-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func createLegacyNullTextFixture(at url: URL, version: Int, encoding: String = "UTF-8") throws -> [ClipboardHistoryItem] {
        try createLegacySchema(at: url, version: 4, encoding: encoding)
        let legacy = [
            item(.text("prefix"), time: 1, pinned: true),
            item(.text("prefix\u{0}完整👩🏽‍💻"), time: 2, pinned: true),
            item(.image(Data([0, 1, 2])), time: 3),
        ]
        try insertLegacy(legacy, at: url, hasFileColumns: true)
        try execute("""
        UPDATE clipboard_history
        SET text_value = 'prefix' || char(0) || '完整👩🏽‍💻'
        WHERE id = '\(legacy[1].id.uuidString)';
        UPDATE clipboard_history
        SET text_value = 'unused' || char(0) || 'image column'
        WHERE id = '\(legacy[2].id.uuidString)';
        ALTER TABLE clipboard_history ADD COLUMN content_digest BLOB;
        PRAGMA user_version = \(version);
        """, at: url)
        if version == 5 {
            try withDatabase(at: url) { database in
                let statement = try prepare("UPDATE clipboard_history SET content_digest = ? WHERE id = ?", on: database)
                defer { sqlite3_finalize(statement) }
                for entry in legacy {
                    sqlite3_reset(statement)
                    try bind(digest(entry.content), to: statement, index: 1)
                    try bind(entry.id.uuidString, to: statement, index: 2)
                    try requireDone(statement, on: database)
                }
            }
        }
        return legacy
    }

    private func readBlob(_ sql: String, at url: URL) throws -> Data {
        try withDatabase(at: url) { database in
            let statement = try prepare(sql, on: database)
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else { throw DedupSQLiteError() }
            let count = Int(sqlite3_column_bytes(statement, 0))
            guard let bytes = sqlite3_column_blob(statement, 0) else { return Data() }
            return Data(bytes: bytes, count: count)
        }
    }

    private func createLegacySchema(at url: URL, version: Int, encoding: String = "UTF-8") throws {
        let fileColumns = version == 4
            ? ", file_url TEXT, file_display_name TEXT, file_bookmark BLOB, content_category TEXT"
            : ""
        try execute(
            """
            PRAGMA encoding = '\(encoding)';
            CREATE TABLE clipboard_history (
                id TEXT PRIMARY KEY NOT NULL, content_type INTEGER NOT NULL,
                text_value TEXT, image_data BLOB, last_copied_at REAL NOT NULL,
                is_pinned INTEGER NOT NULL\(fileColumns)
            );
            PRAGMA user_version = \(version);
            """,
            at: url
        )
    }

    private func insertLegacy(_ items: [ClipboardHistoryItem], at url: URL, hasFileColumns: Bool) throws {
        try withDatabase(at: url) { database in
            let files = hasFileColumns ? ", file_url, file_display_name, file_bookmark, content_category" : ""
            let fileValues = hasFileColumns ? ", ?, ?, ?, ?" : ""
            let fileUpdates = hasFileColumns
                ? ", file_url = excluded.file_url, file_display_name = excluded.file_display_name, file_bookmark = excluded.file_bookmark, content_category = excluded.content_category"
                : ""
            let statement = try prepare(
                """
                INSERT INTO clipboard_history (
                    id, content_type, text_value, image_data, last_copied_at, is_pinned\(files)
                ) VALUES (?, ?, ?, ?, ?, ?\(fileValues))
                ON CONFLICT(id) DO UPDATE SET content_type = excluded.content_type,
                    text_value = excluded.text_value, image_data = excluded.image_data,
                    last_copied_at = excluded.last_copied_at, is_pinned = excluded.is_pinned\(fileUpdates)
                """,
                on: database
            )
            defer { sqlite3_finalize(statement) }
            for item in items {
                sqlite3_reset(statement)
                sqlite3_clear_bindings(statement)
                try bind(item.id.uuidString, to: statement, index: 1)
                switch item.content {
                case .text(let value):
                    sqlite3_bind_int(statement, 2, 0)
                    try bind(value, to: statement, index: 3)
                case .image(let data):
                    sqlite3_bind_int(statement, 2, 1)
                    try bind(data, to: statement, index: 4)
                case .file(let file):
                    sqlite3_bind_int(statement, 2, 2)
                    try bind(file.url.absoluteString, to: statement, index: 7)
                    try bind(file.displayName, to: statement, index: 8)
                    try bind(file.bookmark, to: statement, index: 9)
                }
                sqlite3_bind_double(statement, 5, item.lastCopiedAt.timeIntervalSinceReferenceDate)
                sqlite3_bind_int(statement, 6, item.isPinned ? 1 : 0)
                if hasFileColumns { try bind(item.category.rawValue, to: statement, index: 10) }
                try requireDone(statement, on: database)
            }
        }
    }

    private func digest(_ content: ClipboardHistoryContent) -> Data {
        let data: Data
        switch content {
        case .text(let text): data = Data(text.utf8.prefix { $0 != 0 })
        case .image(let image): data = image
        case .file(let file): data = Data(file.url.absoluteString.utf8)
        }
        return Data(SHA256.hash(data: data))
    }

    private func queryPlan(_ sql: String, at url: URL) throws -> [String] {
        try withDatabase(at: url) { database in
            let statement = try prepare("EXPLAIN QUERY PLAN \(sql)", on: database)
            defer { sqlite3_finalize(statement) }
            var result: [String] = []
            while true {
                switch sqlite3_step(statement) {
                case SQLITE_ROW:
                    if let detail = sqlite3_column_text(statement, 3) { result.append(String(cString: detail)) }
                case SQLITE_DONE:
                    return result
                default:
                    throw DedupSQLiteError(message: String(cString: sqlite3_errmsg(database)))
                }
            }
        }
    }

    private func scalar(_ sql: String, at url: URL) throws -> Int {
        try withDatabase(at: url) { database in
            let statement = try prepare(sql, on: database)
            defer { sqlite3_finalize(statement) }
            guard sqlite3_step(statement) == SQLITE_ROW else { throw DedupSQLiteError() }
            return Int(sqlite3_column_int64(statement, 0))
        }
    }

    private func execute(_ sql: String, at url: URL) throws {
        try withDatabase(at: url) { database in
            guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else {
                throw DedupSQLiteError(message: String(cString: sqlite3_errmsg(database)))
            }
        }
    }

    private func withDatabase<T>(at url: URL, _ body: (OpaquePointer) throws -> T) throws -> T {
        var handle: OpaquePointer?
        guard sqlite3_open(url.path, &handle) == SQLITE_OK, let handle else {
            sqlite3_close(handle)
            throw DedupSQLiteError()
        }
        defer { sqlite3_close(handle) }
        return try body(handle)
    }

    private func prepare(_ sql: String, on database: OpaquePointer) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            sqlite3_finalize(statement)
            throw DedupSQLiteError(message: String(cString: sqlite3_errmsg(database)))
        }
        return statement
    }

    private func bind(_ value: String, to statement: OpaquePointer, index: Int32) throws {
        let result = value.withCString {
            sqlite3_bind_text(statement, index, $0, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        guard result == SQLITE_OK else { throw DedupSQLiteError() }
    }

    private func bind(_ value: Data, to statement: OpaquePointer, index: Int32) throws {
        let result = value.withUnsafeBytes {
            sqlite3_bind_blob(statement, index, $0.baseAddress, Int32($0.count), unsafeBitCast(-1, to: sqlite3_destructor_type.self))
        }
        guard result == SQLITE_OK else { throw DedupSQLiteError() }
    }

    private func requireDone(_ statement: OpaquePointer, on database: OpaquePointer) throws {
        guard sqlite3_step(statement) == SQLITE_DONE else {
            throw DedupSQLiteError(message: String(cString: sqlite3_errmsg(database)))
        }
    }
}

private enum DedupContentKind: CaseIterable, Sendable {
    case text, image, file

    func content(_ value: String) -> ClipboardHistoryContent {
        switch self {
        case .text: return .text("synthetic \(value)")
        case .image:
            var data = Data(repeating: 0xA5, count: 8 * 1024)
            data.replaceSubrange(0..<value.utf8.count, with: value.utf8)
            return .image(data)
        case .file:
            return .file(ClipboardFileReference(
                url: URL(fileURLWithPath: "/synthetic-clipboard/\(value).dat"),
                displayName: value, bookmark: Data([1, 2])
            ))
        }
    }
}

private final class DedupQueryTrace: @unchecked Sendable {
    struct Query: Sendable {
        var sql: String
        var fullScanSteps: Int32
        var vmSteps: Int32
    }

    private let lock = NSLock()
    private var captured: [Query] = []
    private var backfills: [Query] = []
    private var counts: [Query] = []
    private var activeCursorUpdates = 0
    var queries: [Query] { lock.withLock { captured } }
    var backfillQueries: [Query] { lock.withLock { backfills } }
    var countQueries: [Query] { lock.withLock { counts } }
    var activeCursorDigestUpdates: Int { lock.withLock { activeCursorUpdates } }
    func reset() {
        lock.withLock {
            captured.removeAll()
            backfills.removeAll()
            counts.removeAll()
            activeCursorUpdates = 0
        }
    }

    func attach(to database: OpaquePointer) {
        sqlite3_trace_v2(database, UInt32(SQLITE_TRACE_STMT | SQLITE_TRACE_PROFILE), { event, context, rawStatement, _ in
            guard let context, let rawStatement else { return 0 }
            let trace = Unmanaged<DedupQueryTrace>.fromOpaque(context).takeUnretainedValue()
            let statement = OpaquePointer(rawStatement)
            guard let rawSQL = sqlite3_sql(statement) else { return 0 }
            let sql = String(cString: rawSQL)
            if event == UInt32(SQLITE_TRACE_STMT) {
                if sql == "UPDATE clipboard_history SET content_digest = ? WHERE rowid = ?" {
                    var cursor = sqlite3_next_stmt(sqlite3_db_handle(statement), nil)
                    while let read = cursor {
                        if let rawReadSQL = sqlite3_sql(read),
                           String(cString: rawReadSQL).hasPrefix("SELECT"),
                           sqlite3_stmt_busy(read) != 0 {
                            trace.lock.withLock { trace.activeCursorUpdates += 1 }
                        }
                        cursor = sqlite3_next_stmt(sqlite3_db_handle(statement), read)
                    }
                }
                return 0
            }
            let isBackfill = sql.contains("WHERE content_type IN (0, 1, 2) AND content_digest IS NULL")
            let isCount = sql.hasPrefix("SELECT") && sql.contains("COUNT(*)") && sql.contains("FROM clipboard_history")
            guard isBackfill || isCount || sql.contains("WHERE id <> ?") else { return 0 }
            let query = Query(
                sql: sql,
                fullScanSteps: sqlite3_stmt_status(statement, SQLITE_STMTSTATUS_FULLSCAN_STEP, 1),
                vmSteps: sqlite3_stmt_status(statement, SQLITE_STMTSTATUS_VM_STEP, 1)
            )
            trace.lock.withLock {
                if isBackfill { trace.backfills.append(query) }
                else if isCount { trace.counts.append(query) }
                else { trace.captured.append(query) }
            }
            return 0
        }, Unmanaged.passUnretained(self).toOpaque())
    }
}

private final class DedupMigrationFault: @unchecked Sendable {
    private let lock = NSLock()
    private var enabled = true
    func disable() { lock.withLock { enabled = false } }

    func attach(to database: OpaquePointer) {
        guard lock.withLock({ enabled }) else { return }
        sqlite3_set_authorizer(database, { _, action, name, _, _, _ in
            action == SQLITE_CREATE_INDEX && name.map { String(cString: $0) } == "clipboard_history_content_lookup"
                ? SQLITE_DENY : SQLITE_OK
        }, nil)
    }
}

private struct DedupSQLiteError: LocalizedError {
    var message = "unable to execute synthetic clipboard SQL"
    var errorDescription: String? { message }
}
