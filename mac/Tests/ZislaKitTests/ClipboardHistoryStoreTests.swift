import Combine
import Foundation
import SQLite3
import Testing
import ZislaCore

@testable import ZislaKit

@Suite(.serialized)
@MainActor
struct ClipboardHistoryStoreTests {
    @Test
    func defaultCapacityIsUnlimited() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }

        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite")
        )
        await store.waitUntilLoaded()

        #expect(store.capacity == nil)
    }

    @Test
    func pinnedItemsSurviveHistoryCapacityAndPersist() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.text("常用信息")))
        let pinnedID = try #require(store.items.first?.id)
        #expect(!store.setPinned(id: UUID(), isPinned: true))
        #expect(store.setPinned(id: pinnedID, isPinned: true))
        #expect(!store.setPinned(id: pinnedID, isPinned: true))
        #expect(store.record(.text("第一条历史")))
        #expect(store.record(.text("第二条历史")))
        #expect(store.record(.text("第三条历史")))

        #expect(store.pinnedItems.map(\.content) == [.text("常用信息")])
        #expect(store.historyItems.map(\.content) == [.text("第三条历史"), .text("第二条历史")])

        store.flushPendingChanges()
        let restored = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await restored.waitUntilLoaded()
        #expect(restored.items == store.items)
    }

    @Test
    func recordingExistingContentMovesItToTheLatestHistoryPosition() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite"),
            capacity: 3
        )
        await store.waitUntilLoaded()

        #expect(store.record(.text("first")))
        #expect(store.record(.text("second")))
        #expect(store.record(.text("first")))

        #expect(store.historyItems.map(\.content) == [.text("first"), .text("second")])
        store.flushPendingChanges()
    }

    @Test(arguments: ["é", "Å", "가", "prefix\u{0}é", " a\u{301}\u{323}\n"], [false, true])
    func canonicallyEquivalentCopiesKeepSeparateBytesAndPinsAcrossRestart(originalText: String, originalIsOnFirstPage: Bool) async throws {
        func textBytes(_ item: ClipboardHistoryItem?) -> Data? {
            guard case .text(let text) = item?.content else { return nil }
            return Data(text.utf8)
        }

        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let incomingText = originalText.decomposedStringWithCanonicalMapping
        #expect(originalText == incomingText)
        #expect(!originalText.utf8.elementsEqual(incomingText.utf8))
        let original = ClipboardHistoryItem(
            content: .text(originalText), lastCopiedAt: Date(timeIntervalSinceReferenceDate: 1), isPinned: true
        )
        let filler = ClipboardHistoryItem(
            content: .text("another favorite"), lastCopiedAt: Date(timeIntervalSinceReferenceDate: 2), isPinned: true
        )
        let seeded = originalIsOnFirstPage ? [original] : [original, filler]
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush(seeded.map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(
            storageURL: storageURL, pageSize: originalIsOnFirstPage ? 20 : 1,
            persistenceDelay: .seconds(60), now: { Date(timeIntervalSinceReferenceDate: 3) }
        )
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        #expect(store.items.contains { $0.id == original.id } == originalIsOnFirstPage)

        #expect(store.record(.text(incomingText)))
        let firstCopyID = store.historyItems.first?.id
        #expect(store.record(.text(incomingText)))
        if originalIsOnFirstPage {
            #expect(store.items.count == 2, "Canonical equivalence must not overwrite a different UTF-8 payload")
            #expect(textBytes(store.items.first { $0.id == original.id }) == Data(originalText.utf8))
            #expect(store.historyItems.first?.id == firstCopyID, "An exact byte-for-byte repeat must reuse its existing identity")
        }
        store.flushPendingChanges()
        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()

        #expect(restored.totalItemCount == seeded.count + 1)
        let preserved = try #require(restored.items.first { $0.id == original.id })
        #expect(textBytes(preserved) == Data(originalText.utf8), "The original text bytes must survive a canonically equivalent copy")
        #expect(preserved.isPinned)
        let incoming = try #require(restored.historyItems.first)
        #expect(incoming.id != original.id)
        #expect(textBytes(incoming) == Data(incomingText.utf8))
        #expect(restored.historyItems.count == 1, "Exact repeats must deduplicate without inheriting another representation's pin")
        if originalIsOnFirstPage { #expect(incoming.id == firstCopyID) }
        #expect(restored.pinnedItems.count == seeded.count)
        if !originalIsOnFirstPage { #expect(restored.items.contains(filler)) }
        #expect(restored.errorDescription == nil)
    }

    @Test
    func longTextCopiesMatchThePersistedUTF8AfterAnEmbeddedNull() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        let prefix = String(repeating: "🙂", count: 16_384) + "\u{0}"
        let text = prefix + "\u{fffd}"
        // Swift repairs unpaired UTF-16 surrogates when producing the bytes stored in SQLite.
        let units = Array(prefix.utf16) + [0xd800]
        let bridged = NSString(characters: units, length: units.count) as String
        #expect(bridged.utf8.elementsEqual(text.utf8))

        #expect(!store.record(.text("")))
        #expect(store.recordPinned(.text(prefix)))
        #expect(store.record(.text(text)))
        let id = try #require(store.historyItems.first?.id, "A matching prefix must not inherit the shorter entry's pin")
        #expect(store.record(.text(bridged)))
        #expect(store.historyItems.map(\.id) == [id], "Identical persisted bytes must reuse the existing entry")
        store.flushPendingChanges()
        #expect(store.errorDescription == nil)

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.pinnedItems.map(\.content) == [.text(prefix)])
        #expect(restored.historyItems.map(\.id) == [id])
        #expect(restored.historyItems.first?.content == .text(text))
    }

    @Test
    func rejectsImagesOverConfiguredLimit() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite"),
            maxImageBytes: 3
        )
        await store.waitUntilLoaded()

        #expect(!store.record(.image(Data([0, 1, 2, 3]))))
        #expect(store.items.isEmpty)
    }

    @Test
    func changesAreCoalescedUntilTheyAreFlushed() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(
            storageURL: storageURL,
            persistenceDelay: .seconds(60)
        )
        await store.waitUntilLoaded()

        #expect(store.record(.text("first")))
        #expect(store.record(.text("second")))
        #expect(!FileManager.default.fileExists(atPath: storageURL.path))

        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.historyItems.map(\.content) == [.text("second"), .text("first")])
    }

    @Test
    func queryReloadKeepsAPendingCopyAndPersistsItBeforeLoading() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }

        #expect(store.record(.text("pending copy")))
        store.updateQuery(scope: .history, searchText: "pending", category: .text)
        try await waitUntil { !store.isLoading }
        await store.waitUntilLoaded()

        #expect(store.items.map(\.content) == [.text("pending copy")], "A query reload must not replace a pending copy with an older database page")
        #expect(store.totalItemCount == 1)
        #expect(store.categoryCounts == [.text: 1])
        #expect(!store.isLoading)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items == store.items, "Loading a query must include preceding writes in persisted history")
    }

    @Test
    func flushingAnUnstartedBatchCannotRestoreClearedHistory() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()

        for index in 0..<512 {
            #expect(store.record(.text("batch copy \(index)")))
        }
        store.removeAllHistory()
        store.flushPendingChanges()
        store.updateQuery(scope: .history, searchText: "")
        await store.waitUntilLoaded()

        #expect(store.items.isEmpty, "A flushed clear must not be overwritten by a batch task that starts afterward")
        #expect(store.totalItemCount == 0)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.isEmpty)
        #expect(restored.totalItemCount == 0)
    }

    @Test(arguments: ["pin", "unpin", "remove", "clear"])
    func queryReloadIncludesPendingUserChanges(action: String) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let item = ClipboardHistoryItem(content: .text("target"), isPinned: action == "unpin")
        try database.flush([.upsert(item, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }

        switch action {
        case "pin": store.setPinned(id: item.id, isPinned: true)
        case "unpin": store.setPinned(id: item.id, isPinned: false)
        case "remove": store.remove(id: item.id)
        default: store.removeAllHistory()
        }
        store.updateQuery(scope: action == "pin" ? .pinned : .history, searchText: "target", category: .text)
        await store.waitUntilLoaded()

        let remaining = action == "pin" || action == "unpin"
        #expect(store.totalItemCount == (remaining ? 1 : 0))
        #expect(store.items.map(\.id) == (remaining ? [item.id] : []), "Querying must include the preceding user action")
        #expect(store.items.first?.isPinned == (remaining ? action == "pin" : nil))
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items == store.items)
    }

    @Test
    func aCopyDuringInitialLoadingSurvivesItsOlderSnapshot() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        defer { store.flushPendingChanges() }

        #expect(store.record(.text("initial copy")))
        await store.waitUntilLoaded()

        #expect(store.items.map(\.content) == [.text("initial copy")])
        #expect(store.totalItemCount == 1)
        #expect(!store.isLoading)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items == store.items)
    }

    @Test
    func reloadReportsWriteFailureWithoutRestoringDeletedHistoryAndCanRetry() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let original = ClipboardHistoryItem(content: .text("target"))
        try database.flush([.upsert(original, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_removal BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected reload write failure'); END;
        """, at: storageURL)

        store.remove(id: original.id)
        store.updateQuery(scope: .history, searchText: "target", category: .text)
        await store.waitUntilLoaded()

        #expect(store.items.isEmpty, "A failed write must not restore an older page over the user's removal")
        #expect(!store.isLoading)
        #expect(store.errorDescription?.contains("injected reload write failure") == true)
        let failed = ClipboardHistoryStore(storageURL: storageURL)
        await failed.waitUntilLoaded()
        #expect(failed.items == [original], "A failed transaction must leave persisted history intact")

        try executeSQL("DROP TRIGGER reject_removal", at: storageURL)
        store.updateQuery(scope: .all, searchText: "")
        await store.waitUntilLoaded()
        #expect(store.items.isEmpty)
        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.isEmpty)
    }

    @Test(arguments: ["pin", "unpin", "remove", "clear"])
    func queryReloadIncludesChangesQueuedBehindAnInFlightBatch(action: String) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let target = ClipboardHistoryItem(content: .text("target"), isPinned: action == "unpin")
        try database.flush([.upsert(target, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }

        var blockingDatabase: OpaquePointer?
        #expect(sqlite3_open(storageURL.path, &blockingDatabase) == SQLITE_OK)
        let blocker = try #require(blockingDatabase)
        defer { sqlite3_close(blocker) }
        #expect(sqlite3_exec(blocker, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK)
        defer { sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) }

        #expect(store.record(.text("first batch")))
        store.updateQuery(scope: .all, searchText: "target", category: .text)
        switch action {
        case "pin": store.setPinned(id: target.id, isPinned: true)
        case "unpin": store.setPinned(id: target.id, isPinned: false)
        case "remove": store.remove(id: target.id)
        default: store.removeAllHistory()
        }
        #expect(store.record(.text("copy after action")))
        store.updateQuery(scope: action == "pin" ? .pinned : .history, searchText: "target", category: .text)
        #expect(sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) == SQLITE_OK)
        await store.waitUntilLoaded()

        let remaining = action == "pin" || action == "unpin"
        #expect(store.items.map(\.id) == (remaining ? [target.id] : []))
        #expect(store.items.first?.isPinned == (remaining ? action == "pin" : nil))
        #expect(store.totalItemCount == (remaining ? 1 : 0))
        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        var expected: Set<String> = ["copy after action"]
        if action != "clear" { expected.insert("first batch") }
        if remaining { expected.insert("target") }
        #expect(Set(restored.items.map(\.content.previewText)) == expected, "Later actions must stay ordered after the completed batch")
    }

    @Test
    func completedPersistenceDoesNotKeepTheStoreAlive() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        var store: ClipboardHistoryStore? = ClipboardHistoryStore(storageURL: storageURL)
        await store?.waitUntilLoaded()
        #expect(store?.record(.text("release after saving")) == true)
        store?.updateQuery(scope: .history, searchText: "")
        await store?.waitUntilLoaded()
        weak let released = store

        store = nil

        #expect(released == nil, "A completed persistence wait must not retain the store")
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == [.text("release after saving")])
    }

    @Test
    func supersededLoadsCannotFinishANewerPendingBatch() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }

        #expect(store.record(.text("first batch")))
        store.updateQuery(scope: .history, searchText: "")
        #expect(store.record(.text("second batch")))
        store.updateQuery(scope: .history, searchText: "batch", category: .text)
        #expect(store.record(.text("third batch")))
        var earlyCompletions = 0
        let observation = store.$isLoading.dropFirst().sink { loading in
            guard !loading, store.totalItemCount != 3 else { return }
            earlyCompletions += 1
            _ = store.record(.text("late batch"))
        }
        defer { observation.cancel() }
        await store.waitUntilLoaded()

        #expect(earlyCompletions == 0, "A superseded load must not finish while newer mutations still await persistence")
        #expect(store.totalItemCount == 3)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(Set(restored.items.map(\.content.previewText)) == ["first batch", "second batch", "third batch"])
    }

    @Test
    func failedWritesCannotPublishANewPageNumberOverThePreviousPage() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let original = (0..<6).map { index in
            ClipboardHistoryItem(content: .text("item \(index)"), lastCopiedAt: Date(timeIntervalSince1970: Double(index)))
        }
        try database.flush(original.map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_removal BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected navigation failure'); END;
        """, at: storageURL)
        store.remove(id: original[5].id)
        let previousItems = store.items
        let previousCount = store.totalItemCount

        for number in [2, 3, 2] {
            store.loadPage(number: number)
            await store.waitUntilLoaded()

            #expect(store.currentPage == 0, "A skipped page load must retain the page number corresponding to its visible items")
            #expect(store.items == previousItems)
            #expect(store.totalItemCount == previousCount)
            #expect(store.errorDescription?.contains("injected navigation failure") == true)
        }

        try executeSQL("DROP TRIGGER reject_removal", at: storageURL)
        store.loadPage(number: 2)
        await store.waitUntilLoaded()
        #expect(store.currentPage == 1)
        #expect(store.items.map(\.content) == [.text("item 2"), .text("item 1")])
        #expect(store.totalItemCount == 5)
    }

    @Test
    func supersededFailedLoadsCannotFinishAQueryRetry() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let original = ClipboardHistoryItem(content: .text("target"))
        try database.flush([.upsert(original, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_removal BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected superseded load failure'); END;
        """, at: storageURL)

        store.remove(id: original.id)
        store.updateQuery(scope: .history, searchText: "")
        store.updateQuery(scope: .pinned, searchText: "")
        store.updateQuery(scope: .history, searchText: "target", category: .text)
        var finishedLoads = 0
        var retry: Task<Void, Never>?
        let observation = store.$isLoading.dropFirst().sink { loading in
            guard !loading else { return }
            finishedLoads += 1
            guard finishedLoads == 1 else { return }
            retry = Task {
                #expect(store.record(.text("retry copy")))
                store.updateQuery(scope: .history, searchText: "retry", category: .text)
                await store.waitUntilLoaded()
            }
        }
        defer { observation.cancel() }
        await store.waitUntilLoaded()
        await retry?.value

        #expect(finishedLoads == 2, "Only the latest query and its retry may publish a finished load")
        #expect(!store.isLoading)
        #expect(store.errorDescription?.contains("injected superseded load failure") == true)
    }

    @Test(arguments: ["scope", "search", "category"])
    func failedQueryChangesKeepThePreviousQueryAndOptimisticItems(dimension: String) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let removed = ClipboardHistoryItem(content: .text("removed"), lastCopiedAt: Date(timeIntervalSince1970: 1))
        let kept = ClipboardHistoryItem(content: .text("kept"), lastCopiedAt: Date(timeIntervalSince1970: 0))
        try database.flush([.upsert(removed, capacity: nil), .upsert(kept, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_removal BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected query change failure'); END;
        """, at: storageURL)
        store.remove(id: removed.id)
        let previousCounts = store.categoryCounts

        store.updateQuery(
            scope: dimension == "scope" ? .pinned : .all,
            searchText: dimension == "search" ? "missing" : "",
            category: dimension == "category" ? .url : .all
        )
        await store.waitUntilLoaded()

        #expect(store.isShowingHistoryPreview, "A skipped query must preserve the previous history presentation")
        #expect(store.items == [kept])
        #expect(store.totalItemCount == 1)
        #expect(store.categoryCounts == previousCounts)
        #expect(store.errorDescription?.contains("injected query change failure") == true)
        #expect(store.record(.text("copy after failure")))
        #expect(store.items.map(\.content) == [.text("copy after failure"), .text("kept")],
                "Later copies must match the query whose items are still visible")

        try executeSQL("DROP TRIGGER reject_removal", at: storageURL)
        store.updateQuery(scope: .all, searchText: "")
        await store.waitUntilLoaded()
        #expect(store.items.map(\.content) == [.text("copy after failure"), .text("kept")])
        #expect(store.totalItemCount == 2)
        #expect(store.errorDescription == nil)
    }

    @Test(arguments: ["copy", "pin", "unpin"])
    func changesDuringAFailedQueryRemainConsistentWithTheDisplayedQuery(action: String) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let original = ClipboardHistoryItem(content: .text("A target"), isPinned: action == "unpin")
        try database.flush([.upsert(original, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        let displayedScope: ClipboardHistoryScope = action == "unpin" ? .pinned : .history
        store.updateQuery(scope: displayedScope, searchText: "A", category: .text)
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_insert BEFORE INSERT ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected query interleaving failure'); END;
        """, at: storageURL)
        try executeSQL("""
        CREATE TRIGGER reject_update BEFORE UPDATE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected query interleaving failure'); END;
        """, at: storageURL)

        switch action {
        case "pin":
            store.updateQuery(scope: .pinned, searchText: "A", category: .text)
            store.setPinned(id: original.id, isPinned: true)
        case "unpin":
            store.updateQuery(scope: .history, searchText: "A", category: .text)
            store.setPinned(id: original.id, isPinned: false)
        default:
            store.updateQuery(scope: .history, searchText: "B", category: .text)
            #expect(store.record(.text("B copy")))
        }
        await store.waitUntilLoaded()

        #expect(store.items.map(\.content) == (action == "copy" ? [.text("A target")] : []),
                "Optimistic actions must preserve the query corresponding to the page that remains visible")
        #expect(store.errorDescription?.contains("injected query interleaving failure") == true)

        try executeSQL("DROP TRIGGER reject_insert", at: storageURL)
        try executeSQL("DROP TRIGGER reject_update", at: storageURL)
        store.updateQuery(scope: displayedScope, searchText: "A", category: .text)
        await store.waitUntilLoaded()
        #expect(store.items.map(\.content) == (action == "copy" ? [.text("A target")] : []))
        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        if action == "copy" {
            #expect(Set(restored.items.map(\.content.previewText)) == ["A target", "B copy"])
        } else {
            #expect(restored.items.first?.isPinned == (action == "pin"))
        }
    }

    @Test
    func aRestoredPreviewDoesNotAutomaticallyRetryFailedWrites() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let original = (0..<8).map { index in
            ClipboardHistoryItem(content: .text("item \(index)"), lastCopiedAt: Date(timeIntervalSince1970: Double(index)))
        }
        try database.flush(original.map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()
        defer { store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_insert BEFORE INSERT ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected preview failure'); END;
        """, at: storageURL)
        #expect(store.recordPinned(.text("pending favorite")))
        store.loadFullHistory()
        await store.waitUntilLoaded()
        #expect(store.isShowingHistoryPreview)
        let previousItems = store.items
        var startedLoads = 0
        let observation = store.$isLoading.dropFirst().sink { loading in
            if loading { startedLoads += 1 }
        }
        defer { observation.cancel() }

        store.loadFullHistory()
        await store.waitUntilLoaded()

        #expect(startedLoads == 0, "Reappearing at the preview boundary must not retry a rejected write")
        #expect(store.items == previousItems)
        #expect(store.errorDescription?.contains("injected preview failure") == true)
        try executeSQL("DROP TRIGGER reject_insert", at: storageURL)
        store.updateQuery(scope: .all, searchText: "")
        await store.waitUntilLoaded()
        store.loadFullHistory()
        await store.waitUntilLoaded()
        #expect(!store.isShowingHistoryPreview)
        #expect(store.items.count == 9)
        #expect(store.errorDescription == nil)
    }

    @Test
    func removalsAndHistoryClearArePersistedIncrementally() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()

        #expect(store.record(.text("pinned")))
        let pinnedID = try #require(store.items.first?.id)
        store.setPinned(id: pinnedID, isPinned: true)
        #expect(store.record(.text("remove")))
        let removedID = try #require(store.historyItems.first?.id)
        #expect(store.record(.text("clear")))
        store.flushPendingChanges()

        store.remove(id: removedID)
        store.removeAllHistory()
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == [.text("pinned")])
        #expect(restored.items.first?.isPinned == true)
    }

    @Test
    func historyClearRemovesItemsBeyondCurrentPage() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.text("older history")))
        #expect(store.record(.text("newer history")))
        #expect(store.recordPinned(.text("older pinned")))
        #expect(store.recordPinned(.text("newer pinned")))
        store.flushPendingChanges()

        let firstPage = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await firstPage.waitUntilLoaded()
        #expect(firstPage.items.allSatisfy { $0.isPinned })
        #expect(firstPage.totalItemCount == 4)

        firstPage.removeAllHistory()
        firstPage.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 2)
        #expect(restored.items.allSatisfy { $0.isPinned })
    }

    @Test
    func clipboardDatabaseIsRestrictedToTheCurrentUser() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()

        #expect(store.record(.text("private clipboard")))
        store.flushPendingChanges()

        let databaseFileNames = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasPrefix(storageURL.lastPathComponent) }
        #expect(databaseFileNames.contains(storageURL.lastPathComponent))
        for fileName in databaseFileNames {
            let path = directory.appendingPathComponent(fileName).path
            let attributes = try FileManager.default.attributesOfItem(atPath: path)
            #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
        }
    }

    @Test
    func oldJSONStorageIsIgnored() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let legacyURL = directory.appendingPathComponent("clipboard-history.json")
        let databaseURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let legacyItems = [ClipboardHistoryItem(content: .text("legacy"))]
        try JSONEncoder().encode(legacyItems).write(to: legacyURL)

        let store = ClipboardHistoryStore(storageURL: databaseURL)
        await store.waitUntilLoaded()

        #expect(store.items.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: databaseURL.path))
        #expect(FileManager.default.fileExists(atPath: legacyURL.path))
    }

    @Test
    func corruptedDatabaseIsNotOverwritten() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let corrupted = Data("not a sqlite database".utf8)
        try corrupted.write(to: storageURL)

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.errorDescription != nil)

        #expect(store.record(.text("new value")))
        store.flushPendingChanges()

        #expect(store.errorDescription != nil)
        #expect(try Data(contentsOf: storageURL) == corrupted)
    }

    @Test
    func asynchronousPersistenceFailureRetainsMutationOrderForTheNextBatch() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(
            storageURL: storageURL,
            persistenceDelay: .milliseconds(1)
        )
        await store.waitUntilLoaded()

        #expect(store.record(.text("existing")))
        store.flushPendingChanges()
        try executeSQL(
            """
            CREATE TRIGGER reject_history_removal
            BEFORE DELETE ON clipboard_history
            BEGIN
                SELECT RAISE(ABORT, 'simulated asynchronous persistence failure');
            END
            """,
            at: storageURL
        )

        store.removeAllHistory()
        try await waitUntil { store.errorDescription != nil }
        try executeSQL("DROP TRIGGER reject_history_removal", at: storageURL)

        #expect(store.record(.text("later")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.historyItems.map(\.content) == [.text("later")])
    }

    @Test
    func updatingTextDoesNotRewriteUnchangedImageBlob() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()

        #expect(store.record(.image(Data([0, 1, 2, 3]))))
        #expect(store.record(.text("text")))
        store.flushPendingChanges()
        try executeSQL(
            """
            CREATE TRIGGER reject_unchanged_image_update
            BEFORE UPDATE ON clipboard_history
            WHEN OLD.content_type = 1
            BEGIN
                SELECT RAISE(ABORT, 'unchanged image was rewritten');
            END
            """,
            at: storageURL
        )

        #expect(store.record(.text("text")))
        store.flushPendingChanges()

        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == store.items.map(\.content))
    }

    @Test
    func recordPinnedAddsEmojiTextAndKeepsItPinnedAcrossRestart() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await store.waitUntilLoaded()

        let emoji = "常用信息 🎉👨‍👩‍👧‍👦🚀"
        #expect(store.recordPinned(.text(emoji)))
        // Append history past capacity; pinned items must not be evicted.
        #expect(store.record(.text("历史一")))
        #expect(store.record(.text("历史二")))
        #expect(store.record(.text("历史三")))

        #expect(store.pinnedItems.map(\.content) == [.text(emoji)])
        #expect(store.pinnedItems.first?.isPinned == true)

        store.flushPendingChanges()
        let restored = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await restored.waitUntilLoaded()
        #expect(restored.pinnedItems.map(\.content) == [.text(emoji)])
        #expect(restored.pinnedItems.first?.isPinned == true)
    }

    @Test
    func recordPinnedDeduplicatesRepeatedRecords() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite")
        )
        await store.waitUntilLoaded()

        #expect(store.recordPinned(.text("重复")))
        #expect(store.recordPinned(.text("重复")))

        #expect(store.pinnedItems.map(\.content) == [.text("重复")])
        #expect(store.items.count == 1)
        store.flushPendingChanges()
    }

    @Test
    func fileItemIsWrittenAndRestoredAfterRestart() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let fileURL = directory.appendingPathComponent("附件.txt")
        try Data("hello".utf8).write(to: fileURL)

        let store = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await store.waitUntilLoaded()
        let content = try ClipboardHistoryContent.file(at: fileURL)
        #expect(store.recordPinned(content))

        let pinned = try #require(store.pinnedItems.first)
        #expect(pinned.isPinned)
        guard case .file(let reference) = pinned.content else {
            Issue.record("期望文件内容")
            return
        }
        #expect(reference.displayName == "附件.txt")
        #expect(reference.url.standardizedFileURL == fileURL.standardizedFileURL)

        store.flushPendingChanges()
        let restored = ClipboardHistoryStore(storageURL: storageURL, capacity: 2)
        await restored.waitUntilLoaded()
        let restoredItem = try #require(restored.pinnedItems.first)
        #expect(restoredItem.isPinned)
        guard case .file(let restoredReference) = restoredItem.content else {
            Issue.record("重启后期望文件内容")
            return
        }
        #expect(restoredReference.displayName == "附件.txt")
        #expect(restoredReference.url.standardizedFileURL == fileURL.standardizedFileURL)
    }

    @Test
    func missingFileItemIsDroppedOnLoad() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let fileURL = directory.appendingPathComponent("临时.txt")
        try Data("bye".utf8).write(to: fileURL)

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.recordPinned(try ClipboardHistoryContent.file(at: fileURL)))
        #expect(store.record(.text("保留文字")))
        store.flushPendingChanges()

        try FileManager.default.removeItem(at: fileURL)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == [.text("保留文字")])
    }

    @Test
    func legacyTextAndImageRowsRemainReadableAfterMigration() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        // Build a history DB with only the old 6 columns to simulate pre-migration data.
        try executeSQL(
            """
            CREATE TABLE clipboard_history (
                id TEXT PRIMARY KEY NOT NULL,
                content_type INTEGER NOT NULL,
                text_value TEXT,
                image_data BLOB,
                last_copied_at REAL NOT NULL,
                is_pinned INTEGER NOT NULL
            );
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned)
            VALUES ('\(UUID().uuidString)', 0, '旧文字', NULL, 1000.0, 1);
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned)
            VALUES ('\(UUID().uuidString)', 0, 'https://legacy.example/path', NULL, 950.0, 0);
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned)
            VALUES ('\(UUID().uuidString)', 1, NULL, x'00010203', 900.0, 0);
            """,
            at: storageURL
        )

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.errorDescription == nil)
        #expect(store.pinnedItems.map(\.content) == [.text("旧文字")])
        #expect(store.historyItems.map(\.content) == [
            .text("https://legacy.example/path"),
            .image(Data([0, 1, 2, 3])),
        ])

        // After migration, file items can still be written and read back.
        let fileURL = directory.appendingPathComponent("新文件.dat")
        try Data([9]).write(to: fileURL)
        #expect(store.recordPinned(try ClipboardHistoryContent.file(at: fileURL)))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.contains { $0.content == .text("旧文字") })
        #expect(restored.items.contains { if case .file = $0.content { return true }; return false })

        restored.updateQuery(scope: .all, searchText: "", category: .image)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.map(\.content) == [.image(Data([0, 1, 2, 3]))])

        restored.updateQuery(scope: .all, searchText: "", category: .url)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.map(\.content) == [.text("https://legacy.example/path")])

        restored.updateQuery(scope: .all, searchText: "", category: .text)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.map(\.content) == [.text("旧文字")])
    }

    @Test
    func historyIsPagedAndOlderItemsRemainSearchable() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.text("old searchable value")))
        #expect(store.record(.text("middle value")))
        #expect(store.record(.text("latest value")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 3)
        #expect(restored.items.count == 2)
        #expect(restored.historyItems.map(\.content) == [
            .text("latest value"),
            .text("middle value"),
        ])

        restored.updateQuery(scope: .all, searchText: "old searchable")
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.map(\.content) == [.text("old searchable value")])

        restored.updateQuery(scope: .all, searchText: "")
        await restored.waitUntilLoaded()
        restored.loadNextPage()
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == [.text("old searchable value")])
    }

    @Test
    func initialLoadShowsOnlyRecentEightHistoryItemsUntilExpanded() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()

        for value in 0..<10 {
            #expect(store.record(.text("history \(value)")))
        }
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()

        #expect(restored.isShowingHistoryPreview)
        #expect(restored.historyItems.map(\.content) == (2...9).reversed().map { .text("history \($0)") })

        restored.loadFullHistory()
        await restored.waitUntilLoaded()

        #expect(!restored.isShowingHistoryPreview)
        #expect(restored.historyItems.map(\.content) == (0...9).reversed().map { .text("history \($0)") })
    }

    @Test
    func historyCanJumpToAPageByItsOneBasedNumber() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.text("oldest value")))
        #expect(store.record(.text("middle value")))
        #expect(store.record(.text("latest value")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await restored.waitUntilLoaded()
        restored.loadPage(number: 2)
        await restored.waitUntilLoaded()

        #expect(restored.currentPage == 1)
        #expect(restored.items.map(\.content) == [.text("oldest value")])

        restored.loadPage(number: 0)
        restored.loadPage(number: 3)

        #expect(restored.currentPage == 1)
    }

    @Test
    func categoryFilterAppliesToPaginationAndTotalCount() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.image(Data([1, 2, 3]))))
        #expect(store.record(.text("文本一")))
        #expect(store.record(.image(Data([4, 5, 6]))))
        #expect(store.record(.text("文本二")))
        #expect(store.record(.image(Data([7, 8, 9]))))
        store.flushPendingChanges()

        let allItems = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await allItems.waitUntilLoaded()
        #expect(allItems.totalItemCount == 5)
        #expect(allItems.items.count == 2)
        #expect(allItems.categoryCounts[.image] == 3)
        #expect(allItems.categoryCounts[.text] == 2)

        allItems.updateQuery(scope: .all, searchText: "", category: .image)
        await allItems.waitUntilLoaded()
        #expect(allItems.totalItemCount == 3)
        #expect(allItems.items.count == 2)
        #expect(allItems.items.allSatisfy { $0.category == .image })
        #expect(allItems.categoryCounts[.text] == 2)

        allItems.loadNextPage()
        await allItems.waitUntilLoaded()
        #expect(allItems.items.count == 1)
        #expect(allItems.items.first?.category == .image)

        allItems.updateQuery(scope: .all, searchText: "", category: .text)
        await allItems.waitUntilLoaded()
        #expect(allItems.totalItemCount == 2)
        #expect(allItems.items.allSatisfy { $0.category == .text })

        allItems.updateQuery(scope: .all, searchText: "图片", category: .image)
        await allItems.waitUntilLoaded()
        #expect(allItems.totalItemCount == 3)
        #expect(allItems.items.allSatisfy { $0.category == .image })
    }

    @Test
    func categoryFilterDistinguishesFileTypes() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let imageURL = directory.appendingPathComponent("image.png")
        let videoURL = directory.appendingPathComponent("video.mp4")
        let documentURL = directory.appendingPathComponent("document.txt")
        try Data([0]).write(to: imageURL)
        try Data([1]).write(to: videoURL)
        try Data([2]).write(to: documentURL)
        let imageContent = try ClipboardHistoryContent.file(at: imageURL)
        let videoContent = try ClipboardHistoryContent.file(at: videoURL)
        let documentContent = try ClipboardHistoryContent.file(at: documentURL)

        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 1)
        await store.waitUntilLoaded()
        #expect(store.record(imageContent))
        #expect(store.record(videoContent))
        #expect(store.record(documentContent))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 1)
        await restored.waitUntilLoaded()
        #expect(restored.categoryCounts[.image] == 1)
        #expect(restored.categoryCounts[.video] == 1)
        #expect(restored.categoryCounts[.document] == 1)

        restored.updateQuery(scope: .all, searchText: "", category: .video)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.first?.content == videoContent)

        restored.updateQuery(scope: .all, searchText: "", category: .image)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.first?.content == imageContent)

        restored.updateQuery(scope: .all, searchText: "", category: .document)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.first?.content == documentContent)
    }

    @Test
    func recordingRespectsActiveCategoryFilter() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite")
        )
        await store.waitUntilLoaded()

        store.updateQuery(scope: .all, searchText: "", category: .image)
        await store.waitUntilLoaded()
        #expect(store.record(.text("不应显示")))
        #expect(store.items.isEmpty)
        #expect(store.record(.image(Data([1]))))
        #expect(store.items.map(\.content) == [.image(Data([1]))])
    }

    @Test
    func urlCategoryRecognizesCompleteHTTPAndHTTPSLinks() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite")
        )
        await store.waitUntilLoaded()

        #expect(store.record(.text("https://example.com")))
        #expect(store.record(.text("http://github.com/user/repo")))
        #expect(store.record(.text("普通文本")))
        #expect(store.record(.text("包含链接 https://example.com 的文本")))
        #expect(store.record(.text("https://example.com/path?query=value#fragment")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(
            storageURL: directory.appendingPathComponent("clipboard-history.sqlite")
        )
        await restored.waitUntilLoaded()

        let urlItems = restored.items.filter { $0.category == .url }
        let textItems = restored.items.filter { $0.category == .text }

        #expect(urlItems.count == 4)
        #expect(urlItems.contains { $0.content == .text("https://example.com") })
        #expect(urlItems.contains { $0.content == .text("http://github.com/user/repo") })
        #expect(urlItems.contains { $0.content == .text("包含链接 https://example.com 的文本") })
        #expect(urlItems.contains { $0.content == .text("https://example.com/path?query=value#fragment") })

        #expect(textItems.count == 1)
        #expect(textItems.contains { $0.content == .text("普通文本") })
    }

    @Test
    func urlCategoryAcceptsNormalizedHTTPLinks() {
        #expect(FileShelfCategory.url.rawValue == "URL")
        #expect(FileShelfCategory.clipboardCases.contains(.url))
        #expect(FileShelfCategory.fileShelfCases.contains(.url))
        #expect(FileShelfCategory.fileShelfCases.contains(.document))
        #expect(FileShelfCategory.fileShelfCases.contains(.text))
        #expect(
            ClipboardHistoryItem(content: .text("  HTTPS://Example.com/中文路径  ")).category == .url
        )
        #expect(
            ClipboardHistoryItem(content: .text("https://example.com/path with spaces")).category == .url
        )
        #expect(ClipboardHistoryItem(content: .text("www.example.com")).category == .url)
        #expect(ClipboardHistoryItem(content: .text("cy.ncss.cn")).category == .url)
        #expect(
            ClipboardHistoryItem(content: .text("[Example link](https://example.com)")).category == .url
        )
        #expect(
            ClipboardHistoryItem(
                content: .text("3.56 复制打开抖音，看看【测试】 https://v.douyin.com/example/ 11/12")
            ).category == .url
        )
        #expect(ClipboardHistoryItem(content: .text("user@example.com")).category == .text)
        #expect(ClipboardHistoryItem(content: .text("ftp://example.com")).category == .text)
    }

    @Test
    func urlCategoryFilterWorksWithPaginationAndCounts() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await store.waitUntilLoaded()

        #expect(store.record(.text("https://example.com")))
        #expect(store.record(.text("普通文档")))
        #expect(store.record(.text("http://github.com")))
        #expect(store.record(.image(Data([1, 2, 3]))))
        #expect(store.record(.text("https://apple.com")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2)
        await restored.waitUntilLoaded()
        #expect(restored.categoryCounts[.url] == 3)
        #expect(restored.categoryCounts[.text] == 1)
        #expect(restored.categoryCounts[.image] == 1)

        restored.updateQuery(scope: .all, searchText: "", category: .url)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 3)
        #expect(restored.items.count == 2)
        #expect(restored.items.allSatisfy { $0.category == .url })

        restored.loadNextPage()
        await restored.waitUntilLoaded()
        #expect(restored.items.count == 1)
        #expect(restored.items.first?.category == .url)

        restored.updateQuery(scope: .all, searchText: "github", category: .url)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 1)
        #expect(restored.items.map(\.content) == [.text("http://github.com")])
    }

    @Test
    func pathCategoryFiltersPlainFilePaths() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let pathRawValue = "路径"
        #expect(FileShelfCategory.allCases.contains { $0.rawValue == pathRawValue })
        guard let pathCategory = FileShelfCategory(rawValue: pathRawValue) else { return }

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.record(.text("/Users/example/Documents/report.pdf")))
        #expect(store.record(.text("file:///Users/example/Documents/archive.zip")))
        #expect(store.record(.text("普通文本")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.categoryCounts[pathCategory] == 2)
        #expect(
            ClipboardHistoryItem(content: .text("/Users/example/Documents/report.pdf")).category
                == pathCategory
        )
        #expect(
            ClipboardHistoryItem(content: .text("file:///Users/example/Documents/archive.zip")).category
                == pathCategory
        )

        restored.updateQuery(scope: .all, searchText: "", category: pathCategory)
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 2)
        #expect(restored.items.allSatisfy { $0.category == pathCategory })
    }

    @Test
    func legacyDocumentTextIsReclassifiedAsURLOnMigration() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")

        try executeSQL(
            """
            CREATE TABLE clipboard_history (
                id TEXT PRIMARY KEY NOT NULL,
                content_type INTEGER NOT NULL,
                text_value TEXT,
                image_data BLOB,
                last_copied_at REAL NOT NULL,
                is_pinned INTEGER NOT NULL,
                file_url TEXT,
                file_display_name TEXT,
                file_bookmark BLOB,
                content_category TEXT
            );
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '  HTTPS://Example.com/中文路径  ', NULL, 1000.0, 0, '文档');
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '普通文本', NULL, 900.0, 0, '文档');
            """,
            at: storageURL
        )

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.errorDescription == nil)
        #expect(store.categoryCounts[.url] == 1)
        #expect(store.categoryCounts[.text] == 1)

        store.updateQuery(scope: .all, searchText: "", category: .url)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 1)
        #expect(store.items.map(\.content) == [.text("  HTTPS://Example.com/中文路径  ")])

        store.updateQuery(scope: .all, searchText: "", category: .text)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 1)
        #expect(store.items.map(\.content) == [.text("普通文本")])
    }

    @Test
    func legacyTextPathsAreReclassifiedOnMigration() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let pathRawValue = "路径"
        #expect(FileShelfCategory.allCases.contains { $0.rawValue == pathRawValue })
        guard let pathCategory = FileShelfCategory(rawValue: pathRawValue) else { return }

        try executeSQL(
            """
            CREATE TABLE clipboard_history (
                id TEXT PRIMARY KEY NOT NULL,
                content_type INTEGER NOT NULL,
                text_value TEXT,
                image_data BLOB,
                last_copied_at REAL NOT NULL,
                is_pinned INTEGER NOT NULL,
                file_url TEXT,
                file_display_name TEXT,
                file_bookmark BLOB,
                content_category TEXT
            );
            PRAGMA user_version = 2;
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '/Users/example/Documents/report.pdf', NULL, 1000.0, 0, '文本');
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, 'https://legacy.example/file', NULL, 950.0, 0, '文本');
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '普通文本', NULL, 900.0, 0, '文本');
            """,
            at: storageURL
        )

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.errorDescription == nil)
        #expect(store.categoryCounts[pathCategory] == 1)
        #expect(store.categoryCounts[.url] == 1)
        #expect(store.categoryCounts[.text] == 1)

        store.updateQuery(scope: .all, searchText: "", category: pathCategory)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 1)
        #expect(store.items.map(\.content) == [.text("/Users/example/Documents/report.pdf")])
    }

    @Test
    func staleDocumentTextRowsAreReclassifiedAfterCategorySchemaUpgrade() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")

        try executeSQL(
            """
            CREATE TABLE clipboard_history (
                id TEXT PRIMARY KEY NOT NULL,
                content_type INTEGER NOT NULL,
                text_value TEXT,
                image_data BLOB,
                last_copied_at REAL NOT NULL,
                is_pinned INTEGER NOT NULL,
                file_url TEXT,
                file_display_name TEXT,
                file_bookmark BLOB,
                content_category TEXT
            );
            PRAGMA user_version = 3;
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '旧文档文本一', NULL, 1000.0, 0, '文档');
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, '旧文档文本二', NULL, 900.0, 0, '文档');
            INSERT INTO clipboard_history (id, content_type, text_value, image_data, last_copied_at, is_pinned, content_category)
            VALUES ('\(UUID().uuidString)', 0, 'https://legacy.example', NULL, 800.0, 0, '文档');
            """,
            at: storageURL
        )

        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        #expect(store.categoryCounts[.document, default: 0] == 0)
        #expect(store.categoryCounts[.text] == 2)
        #expect(store.categoryCounts[.url] == 1)

        store.updateQuery(scope: .all, searchText: "", category: .document)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 0)
        #expect(store.items.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func immediateCleanupWaitsForPersistenceAndKeepsTheExistingTimer() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        var now = Date(timeIntervalSince1970: 2_000_000_000)
        let expired = ClipboardHistoryItem(content: .text("expired"), lastCopiedAt: now.addingTimeInterval(-6 * 86_400))
        let pinned = ClipboardHistoryItem(content: .text("pinned"), lastCopiedAt: .distantPast, isPinned: true)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([expired, pinned].map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(600), now: { now })
        await store.waitUntilLoaded()
        store.configureCleanup(policy: .sevenDays)
        defer { store.stopCleanup(); store.flushPendingChanges() }
        await store.waitUntilLoaded()
        let timer = try #require(store.cleanupTimer)
        let deadline = timer.fireDate
        now.addTimeInterval(2 * 86_400)

        #expect(await store.cleanupOldHistoryNow(policy: .sevenDays, now: now) == nil)

        #expect(store.items.map(\.id) == [pinned.id])
        let reopened = ClipboardHistoryStore(storageURL: storageURL)
        await reopened.waitUntilLoaded()
        #expect(reopened.items.map(\.id) == [pinned.id])
        #expect(store.cleanupTimer === timer)
        #expect(timer.isValid && timer.fireDate == deadline)
    }

    @Test
    func changingAutomaticCleanupDoesNotCancelTheManualDeletion() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let expired = ClipboardHistoryItem(content: .text("manual cleanup"), lastCopiedAt: now.addingTimeInterval(-8 * 86_400))
        let pinned = ClipboardHistoryItem(content: .text("pinned"), lastCopiedAt: .distantPast, isPinned: true)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([expired, pinned].map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), now: { now })
        await store.waitUntilLoaded()
        store.configureCleanup(policy: .thirtyDays)
        store.flushPendingChanges()
        defer { store.stopCleanup(); store.flushPendingChanges() }
        var connection: OpaquePointer?
        #expect(sqlite3_open(storageURL.path, &connection) == SQLITE_OK)
        let blocker = try #require(connection)
        defer { sqlite3_close(blocker) }
        #expect(sqlite3_exec(blocker, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK)
        defer { sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) }
        let (started, continuation) = AsyncStream<Void>.makeStream()
        let manual = Task {
            continuation.yield(())
            continuation.finish()
            return await store.cleanupOldHistoryNow(policy: .sevenDays, now: now)
        }
        var iterator = started.makeAsyncIterator()
        _ = await iterator.next()
        store.configureCleanup(policy: .never)
        #expect(sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) == SQLITE_OK)

        #expect(await manual.value == nil)
        let reopened = ClipboardHistoryStore(storageURL: storageURL)
        await reopened.waitUntilLoaded()
        #expect(reopened.items.map(\.id) == [pinned.id])
        #expect(store.cleanupTimer == nil)
    }

    @Test
    func immediateCleanupFailureReturnsWithoutLosingHistoryAndCanRetry() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let expired = ClipboardHistoryItem(content: .text("keep on failure"), lastCopiedAt: .distantPast)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([.upsert(expired, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()
        try executeSQL("""
        CREATE TRIGGER reject_immediate_cleanup BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected immediate cleanup failure'); END;
        """, at: storageURL)

        #expect(await store.cleanupOldHistoryNow(policy: .sevenDays, now: Date())?.contains("injected immediate cleanup failure") == true)
        #expect(store.errorDescription?.contains("injected immediate cleanup failure") == true)
        #expect(store.items.map(\.id) == [expired.id])
        try executeSQL("DROP TRIGGER reject_immediate_cleanup", at: storageURL)
        #expect(await store.cleanupOldHistoryNow(policy: .sevenDays, now: Date()) == nil)
        #expect(store.items.isEmpty)
        #expect(store.cleanupTimer == nil)
    }

    @Test(arguments: VoiceRecordingCleanupPolicy.allCases)
    func immediateCleanupOnEmptyHistorySucceedsWithoutScheduling(policy: VoiceRecordingCleanupPolicy) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(storageURL: directory.appendingPathComponent("clipboard-history.sqlite"))
        await store.waitUntilLoaded()
        #expect(await store.cleanupOldHistoryNow(policy: policy, now: Date()) == nil)
        #expect(store.items.isEmpty && store.errorDescription == nil)
        #expect(store.cleanupTimer == nil)
    }

    @Test(arguments: [
        VoiceRecordingCleanupPolicy.sevenDays,
        .fifteenDays,
        .thirtyDays,
    ])
    func cleanupRemovesExpiredHistoryAcrossPagesAndKeepsPinnedItems(policy: VoiceRecordingCleanupPolicy) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let days = try #require(policy.daysThreshold)
        let cutoff = now.addingTimeInterval(-Double(days) * 24 * 60 * 60)
        let fileURL = directory.appendingPathComponent("referenced.txt")
        try Data("original file".utf8).write(to: fileURL)
        let expiredContents: [ClipboardHistoryContent] = [
            .text("expired text"),
            .image(Data([1, 2, 3])),
            try .file(at: fileURL),
        ]
        let expired = expiredContents.map {
            ClipboardHistoryItem(content: $0, lastCopiedAt: cutoff.addingTimeInterval(-0.001))
        }
        let retained = [
            ClipboardHistoryItem(content: .text("pinned"), lastCopiedAt: .distantPast, isPinned: true),
            ClipboardHistoryItem(content: .text("at boundary"), lastCopiedAt: cutoff),
            ClipboardHistoryItem(content: .text("newer"), lastCopiedAt: now),
            ClipboardHistoryItem(content: .text("future"), lastCopiedAt: now.addingTimeInterval(1)),
        ]
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush((expired + retained).map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, pageSize: 2, persistenceDelay: .zero)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 7)

        store.updateQuery(scope: .history, searchText: "")
        await store.waitUntilLoaded()
        store.loadPage(number: 3)
        await store.waitUntilLoaded()
        #expect(store.currentPage == 2)
        #expect(store.items.allSatisfy { $0.lastCopiedAt < cutoff })

        store.cleanupOldHistory(policy: policy, now: now)
        try await waitUntil { !store.isLoading && store.totalItemCount == 3 }

        #expect(store.currentPage == 1)
        #expect(store.pageCount == 2)
        #expect(store.categoryCounts == [.text: 3])
        #expect(store.errorDescription == nil)
        #expect(try Data(contentsOf: fileURL) == Data("original file".utf8))

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(Set(restored.items.map(\.id)) == Set(retained.map(\.id)))
    }

    @Test
    func cleanupAppliesToTheWholeDatabaseWhileSearchAndCategoryFiltersAreActive() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let retained = ClipboardHistoryItem(content: .text("keep"), lastCopiedAt: now)
        let oldDate = now.addingTimeInterval(-8 * 24 * 60 * 60)
        try database.flush([
            .upsert(ClipboardHistoryItem(content: .text("remove"), lastCopiedAt: oldDate), capacity: nil),
            .upsert(ClipboardHistoryItem(content: .image(Data([1])), lastCopiedAt: oldDate), capacity: nil),
            .upsert(retained, capacity: nil),
        ])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .zero)
        await store.waitUntilLoaded()
        store.updateQuery(scope: .history, searchText: "remove", category: .text)
        await store.waitUntilLoaded()
        #expect(store.totalItemCount == 1)

        store.cleanupOldHistory(policy: .sevenDays, now: now)
        try await waitUntil { !store.isLoading && store.totalItemCount == 0 }

        #expect(store.items.isEmpty)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items == [retained])
    }

    @Test
    func cleanupPreservesPendingCopiesPinsAndMutationOrder() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        var now = Date(timeIntervalSince1970: 2_000_000_000)
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), now: { now })
        await store.waitUntilLoaded()
        #expect(store.record(.text("recopied")))
        #expect(store.record(.text("pin later")))
        #expect(store.record(.text("expires")))
        let pinnedID = try #require(store.items.first { $0.content == .text("pin later") }?.id)
        now = now.addingTimeInterval(8 * 24 * 60 * 60)
        #expect(store.record(.text("recopied")))
        store.setPinned(id: pinnedID, isPinned: true)
        store.cleanupOldHistory(policy: .sevenDays, now: now)
        #expect(store.record(.text("new after cleanup")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(Set(restored.items.map(\.content.previewText)) == ["recopied", "pin later", "new after cleanup"])
        #expect(restored.pinnedItems.map(\.id) == [pinnedID])
        #expect(restored.items.allSatisfy { $0.lastCopiedAt == now })
    }

    @Test(arguments: VoiceRecordingCleanupPolicy.allCases)
    func cleanupOnEmptyHistoryDoesNotReportErrors(policy: VoiceRecordingCleanupPolicy) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ClipboardHistoryStore(storageURL: directory.appendingPathComponent("clipboard-history.sqlite"))
        await store.waitUntilLoaded()

        store.cleanupOldHistory(policy: policy, now: Date(timeIntervalSince1970: 2_000_000_000))
        store.flushPendingChanges()

        #expect(store.items.isEmpty)
        #expect(store.totalItemCount == 0)
        #expect(store.errorDescription == nil)
    }

    @Test
    func neverCleanupPolicyLeavesExpiredHistoryUntouched() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let item = ClipboardHistoryItem(content: .text("keep indefinitely"), lastCopiedAt: .distantPast)
        try database.flush([.upsert(item, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL)
        await store.waitUntilLoaded()

        store.configureCleanup(policy: .never)
        store.cleanupOldHistory(policy: .never, now: Date(timeIntervalSince1970: 2_000_000_000))
        store.flushPendingChanges()

        #expect(store.cleanupTimer == nil)
        #expect(store.items == [item])
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items == [item])
    }

    @Test
    func failedCleanupRollsBackAndRetriesWithoutLosingPendingCopies() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let oldItem = ClipboardHistoryItem(content: .text("old"), lastCopiedAt: .distantPast)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([.upsert(oldItem, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), now: { now })
        await store.waitUntilLoaded()
        try executeSQL("""
        CREATE TRIGGER reject_cleanup BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected cleanup failure'); END;
        """, at: storageURL)
        #expect(store.record(.text("pending new copy")))

        store.cleanupOldHistory(policy: .sevenDays, now: now)
        store.flushPendingChanges()

        #expect(store.errorDescription?.contains("injected cleanup failure") == true)
        #expect(store.items.contains(oldItem))
        let afterFailure = ClipboardHistoryStore(storageURL: storageURL)
        await afterFailure.waitUntilLoaded()
        #expect(afterFailure.items == [oldItem], "The failed transaction must roll back the pending insert as well as the delete")

        try executeSQL("DROP TRIGGER reject_cleanup", at: storageURL)
        store.flushPendingChanges()
        #expect(store.errorDescription == nil)
        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(restored.items.map(\.content) == [.text("pending new copy")])
    }

    @Test(arguments: [
        VoiceRecordingCleanupPolicy.sevenDays,
        .fifteenDays,
        .thirtyDays,
    ])
    func configuredCleanupRunsImmediatelyAndRepeatsAtTheVoiceInterval(policy: VoiceRecordingCleanupPolicy) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        var now = Date(timeIntervalSince1970: 2_000_000_000)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        let currentItem = ClipboardHistoryItem(content: .text("expires next tick"), lastCopiedAt: now)
        try database.flush([
            .upsert(ClipboardHistoryItem(content: .text("already expired"), lastCopiedAt: .distantPast), capacity: nil),
            .upsert(currentItem, capacity: nil),
        ])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .zero, now: { now })
        await store.waitUntilLoaded()
        defer { store.stopCleanup(); store.flushPendingChanges() }

        store.configureCleanup(policy: policy)
        let timer = try #require(store.cleanupTimer)
        let days = try #require(policy.daysThreshold)
        #expect(timer.timeInterval == Double(days) * 24 * 60 * 60)
        try await waitUntil { store.items == [currentItem] && !store.isLoading }

        store.configureCleanup(policy: policy)
        #expect(store.cleanupTimer === timer)
        now = now.addingTimeInterval(Double(days) * 24 * 60 * 60 + 1)
        timer.fire()
        try await waitUntil { store.items.isEmpty && !store.isLoading }

        #expect(timer.isValid)
        #expect(store.errorDescription == nil)
    }

    @Test(arguments: [VoiceRecordingCleanupPolicy.never, .fifteenDays, .thirtyDays])
    func changingCleanupPolicyCancelsQueuedDeletionAndPreservesOtherChanges(policy: VoiceRecordingCleanupPolicy) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let retained = ClipboardHistoryItem(content: .text("ten days old"), lastCopiedAt: now.addingTimeInterval(-10 * 24 * 60 * 60))
        let expired = ClipboardHistoryItem(content: .text("forty days old"), lastCopiedAt: now.addingTimeInterval(-40 * 24 * 60 * 60))
        let removed = ClipboardHistoryItem(content: .text("manual removal"), lastCopiedAt: now)
        let favorite = ClipboardHistoryItem(content: .text("favorite"), lastCopiedAt: .distantPast, isPinned: true)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([retained, expired, removed, favorite].map { .upsert($0, capacity: nil) })
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), now: { now })
        await store.waitUntilLoaded()
        defer { store.stopCleanup(); store.flushPendingChanges() }

        store.configureCleanup(policy: .sevenDays)
        #expect(store.record(.text("pending copy")))
        store.remove(id: removed.id)
        store.configureCleanup(policy: policy)
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        var expected: Set<String> = ["ten days old", "favorite", "pending copy"]
        if policy == .never { expected.insert("forty days old") }
        #expect(Set(restored.items.map(\.content.previewText)) == expected)
        #expect(restored.pinnedItems == [favorite])
        #expect(store.errorDescription == nil)
    }

    @Test(arguments: [false, true])
    func changingCleanupPolicyCancelsFailedDeletionBeforeRetry(asynchronous: Bool) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let old = ClipboardHistoryItem(content: .text("keep after disabling"), lastCopiedAt: .distantPast)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([.upsert(old, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL,
                                          persistenceDelay: asynchronous ? .zero : .seconds(60), now: { now })
        await store.waitUntilLoaded()
        defer { store.stopCleanup(); store.flushPendingChanges() }
        try executeSQL("""
        CREATE TRIGGER reject_cleanup BEFORE DELETE ON clipboard_history
        BEGIN SELECT RAISE(ABORT, 'injected cleanup failure'); END;
        """, at: storageURL)
        #expect(store.record(.text("pending copy")))
        store.configureCleanup(policy: .sevenDays)
        if asynchronous {
            try await waitUntil { store.errorDescription?.contains("injected cleanup failure") == true }
        } else {
            store.flushPendingChanges()
            #expect(store.errorDescription?.contains("injected cleanup failure") == true)
        }

        store.configureCleanup(policy: .never)
        try executeSQL("DROP TRIGGER reject_cleanup", at: storageURL)
        #expect(store.record(.text("copy after disabling")))
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL)
        await restored.waitUntilLoaded()
        #expect(Set(restored.items.map(\.content.previewText)) == ["keep after disabling", "pending copy", "copy after disabling"])
        #expect(store.errorDescription == nil)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func stoppingCleanupCancelsInFlightDeletionWhileTheDatabaseIsBusy(failingCopy: Bool) async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        let old = ClipboardHistoryItem(content: .text("keep while stopping"), lastCopiedAt: .distantPast)
        let database = ClipboardHistoryDatabase(storageURL: storageURL)
        try database.flush([.upsert(old, capacity: nil)])
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60), now: { now })
        await store.waitUntilLoaded()
        defer { store.stopCleanup(); store.flushPendingChanges() }
        if failingCopy {
            try executeSQL("""
            CREATE TRIGGER reject_copy BEFORE INSERT ON clipboard_history
            BEGIN SELECT RAISE(ABORT, 'injected copy failure'); END;
            """, at: storageURL)
        }

        var blockingDatabase: OpaquePointer?
        let opened = sqlite3_open(storageURL.path, &blockingDatabase)
        let blocker = try #require(blockingDatabase)
        defer { sqlite3_close(blocker) }
        #expect(opened == SQLITE_OK)
        #expect(sqlite3_exec(blocker, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK)
        defer { sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) }

        store.configureCleanup(policy: .sevenDays)
        for index in 0..<512 {
            #expect(store.record(.text("pending copy \(index)")))
        }
        store.stopCleanup()
        let (completed, continuation) = AsyncStream<Void>.makeStream()
        let observation = Publishers.CombineLatest3(store.$isLoading, store.$totalItemCount, store.$errorDescription)
            .sink { loading, count, error in
                if failingCopy ? error?.contains("injected copy failure") == true : (!loading && count == 513) {
                    continuation.yield(())
                    continuation.finish()
                }
            }
        defer { observation.cancel(); continuation.finish() }
        #expect(sqlite3_exec(blocker, "ROLLBACK", nil, nil, nil) == SQLITE_OK)
        var iterator = completed.makeAsyncIterator()
        _ = try #require(await iterator.next(), "Stopping cleanup must finish the pending batch")
        if failingCopy {
            try executeSQL("DROP TRIGGER reject_copy", at: storageURL)
        }
        store.flushPendingChanges()

        let restored = ClipboardHistoryStore(storageURL: storageURL, pageSize: 200)
        await restored.waitUntilLoaded()
        restored.loadFullHistory()
        await restored.waitUntilLoaded()
        #expect(restored.totalItemCount == 513, "Stopping cleanup must retain every pending copy and the old entry")
        while restored.canLoadNextPage {
            restored.loadNextPage()
            await restored.waitUntilLoaded()
        }
        #expect(restored.items.contains { $0.id == old.id })
        #expect(store.errorDescription == nil)
    }

    @Test
    func changingAndStoppingCleanupCancelsTheTimerAndAllowsRestarting() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        let store = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store.waitUntilLoaded()

        store.configureCleanup(policy: .sevenDays)
        let first = try #require(store.cleanupTimer)
        store.configureCleanup(policy: .fifteenDays)
        let second = try #require(store.cleanupTimer)
        #expect(!first.isValid)
        #expect(second !== first)
        #expect(second.timeInterval == 15 * 24 * 60 * 60)

        store.configureCleanup(policy: .never)
        #expect(!second.isValid)
        #expect(store.cleanupTimer == nil)
        store.configureCleanup(policy: .fifteenDays)
        let third = try #require(store.cleanupTimer)
        #expect(third.isValid)
        store.stopCleanup()
        #expect(!third.isValid)
        #expect(store.cleanupTimer == nil)

        store.configureCleanup(policy: .fifteenDays)
        let fourth = try #require(store.cleanupTimer)
        #expect(fourth !== third)
        #expect(fourth.isValid)
        store.stopCleanup()
        store.flushPendingChanges()
    }

    @Test
    func cleanupTimerDoesNotKeepTheStoreAlive() async throws {
        let directory = try makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storageURL = directory.appendingPathComponent("clipboard-history.sqlite")
        var store: ClipboardHistoryStore? = ClipboardHistoryStore(storageURL: storageURL, persistenceDelay: .seconds(60))
        await store?.waitUntilLoaded()
        store?.configureCleanup(policy: .sevenDays)
        let timer = try #require(store?.cleanupTimer)
        store?.flushPendingChanges()
        weak let releasedStore = store

        store = nil

        #expect(releasedStore == nil)
        #expect(!timer.isValid)
    }
    private func makeDirectory() throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    private func waitUntil(
        _ condition: @escaping @MainActor () -> Bool
    ) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
        throw PersistenceWaitTimeout()
    }

    private func executeSQL(_ sql: String, at url: URL) throws {
        var database: OpaquePointer?
        guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
            sqlite3_close(database)
            throw SQLiteTestError(message: "unable to open test database")
        }
        defer { sqlite3_close(database) }

        var errorMessage: UnsafeMutablePointer<CChar>?
        let result = sqlite3_exec(database, sql, nil, nil, &errorMessage)
        defer { sqlite3_free(errorMessage) }
        guard result == SQLITE_OK else {
            throw SQLiteTestError(
                message: errorMessage.map { String(cString: $0) } ?? "unable to execute test SQL"
            )
        }
    }
}

private struct SQLiteTestError: Error {
    let message: String
}

private struct PersistenceWaitTimeout: Error {}
