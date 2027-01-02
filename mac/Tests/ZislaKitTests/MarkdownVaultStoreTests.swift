import Foundation
import Testing
@testable import ZislaKit

@MainActor
struct MarkdownVaultStoreTests {
    private func makeFixture() throws -> (root: URL, defaults: UserDefaults, suite: String) {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-store-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let suite = "zisla.md-store.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        return (root, defaults, suite)
    }

    @Test
    func managesVaultLifecycleReleasesScopedAccessAndFlushesCleanEdits() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        try Data("# Alpha\nLinks to [[Beta]]".utf8).write(to: fixture.root.appendingPathComponent("Alpha.md"))
        try Data("# Beta\nTarget body".utf8).write(to: fixture.root.appendingPathComponent("Beta.md"))

        var stopCount = 0
        let store = MarkdownVaultStore(
            defaults: fixture.defaults,
            configKey: "cfg",
            saveDebounceDuration: .milliseconds(30),
            resolveVaultURL: { entry in
                (URL(fileURLWithPath: entry.path, isDirectory: true), { stopCount += 1 })
            }
        )

        let entry = try store.addVault(url: fixture.root)
        await store.refreshAll().value
        #expect(store.vaults.count == 1)
        #expect(store.hasActiveScopedAccess(for: entry.id))
        #expect(store.notes.count == 2)
        #expect(store.filteredNotes.count == 2)

        store.searchQuery = "Alpha"
        #expect(store.filteredNotes.map(\.relativePath) == ["Alpha.md"])
        store.searchQuery = ""
        #expect(store.filteredNotes.count == 2)

        store.selectNote(id: "\(entry.id.uuidString):Alpha.md")
        #expect(store.openWikilink("Beta"))
        #expect(store.selectedNoteID == "\(entry.id.uuidString):Beta.md")
        #expect(!store.openWikilink("MissingNote"))

        // Debounced save writes to disk when idle.
        store.updateDraft("# Beta\nEdited via store")
        #expect(store.isDirty)
        try await Task.sleep(for: .milliseconds(120))
        #expect(!store.isDirty)
        #expect(try String(contentsOf: fixture.root.appendingPathComponent("Beta.md"), encoding: .utf8) == "# Beta\nEdited via store")

        // Deactivate flushes dirty edits and releases security-scoped access.
        store.updateDraft("# Beta\nFlushed on deactivate")
        #expect(store.isDirty)
        store.deactivate()
        #expect(!store.hasActiveScopedAccess(for: entry.id))
        #expect(stopCount == 1)
        #expect(store.notes.isEmpty)
        #expect(try String(contentsOf: fixture.root.appendingPathComponent("Beta.md"), encoding: .utf8) == "# Beta\nFlushed on deactivate")
    }

    @Test
    func externalModificationBlocksOverwriteUntilReloadOrExplicitConfirm() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let noteURL = fixture.root.appendingPathComponent("Note.md")
        try Data("# Note\nInitial".utf8).write(to: noteURL)

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let entry = try store.addVault(url: fixture.root)
        await store.refreshAll().value
        store.selectNote(id: "\(entry.id.uuidString):Note.md")

        store.updateDraft("# Note\nLocal draft")
        try Data("# Note\nChanged in Obsidian".utf8).write(to: noteURL)

        #expect(!store.flushPendingSave())
        #expect(store.hasConflict)
        #expect(store.draftText == "# Note\nLocal draft")
        #expect(try String(contentsOf: noteURL, encoding: .utf8) == "# Note\nChanged in Obsidian")

        // Explicit overwrite writes the preserved draft cleanly.
        #expect(store.overwriteConflict())
        #expect(!store.hasConflict)
        #expect(try String(contentsOf: noteURL, encoding: .utf8) == "# Note\nLocal draft")

        // Reload discards stale local draft and pulls fresh disk content.
        store.updateDraft("# Note\nStale")
        try Data("# Note\nExternal v2".utf8).write(to: noteURL)
        store.reloadSelectedNote()
        #expect(!store.hasConflict)
        #expect(!store.isDirty)
        #expect(store.draftText == "# Note\nExternal v2")
    }

    @Test
    func validatesDefaultSubfolderAndCreatesNoteWithTemplate() throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        store.defaultSubfolder = "../escape"
        #expect(store.subfolderValidationError != nil)

        store.defaultSubfolder = "Inbox"
        #expect(store.subfolderValidationError == nil)

        _ = try store.addVault(url: fixture.root)
        let created = try #require(store.createNote(title: "Idea"))
        #expect(created.summary.relativePath == "Inbox/Idea.md")
        #expect(store.selectedNoteID == created.summary.id)
        #expect(store.filteredNotes.map(\.relativePath) == ["Inbox/Idea.md"])
    }

    @Test
    func resolvesMinimalBookmarkAndFallsBackToVerifiedDirectoryPathOnly() throws {
        let fixture = try makeFixture()
        let symlinkRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-symlink-\(UUID().uuidString)", isDirectory: true)
        let missingRoot = fixture.root.appendingPathComponent("does-not-exist", isDirectory: true)
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
            try? FileManager.default.removeItem(at: symlinkRoot)
        }

        try FileManager.default.createSymbolicLink(at: symlinkRoot, withDestinationURL: fixture.root)

        let minimalBookmark = try fixture.root.bookmarkData(
            options: .minimalBookmark,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        let minimalEntry = MarkdownVaultEntry(
            displayName: "Minimal",
            path: fixture.root.path,
            bookmarkData: minimalBookmark
        )
        let resolvedMinimal = try #require(MarkdownVaultStore.defaultResolveVaultURL(minimalEntry))
        resolvedMinimal.stopAccessing?()
        #expect(resolvedMinimal.url.resolvingSymlinksInPath() == fixture.root.resolvingSymlinksInPath())

        let corruptEntry = MarkdownVaultEntry(
            displayName: "Corrupt",
            path: fixture.root.path,
            bookmarkData: Data("not-a-bookmark".utf8)
        )
        let resolvedFallback = try #require(MarkdownVaultStore.defaultResolveVaultURL(corruptEntry))
        resolvedFallback.stopAccessing?()
        #expect(resolvedFallback.url.path == fixture.root.path)

        let missingEntry = MarkdownVaultEntry(
            displayName: "Missing",
            path: missingRoot.path,
            bookmarkData: Data("not-a-bookmark".utf8)
        )
        #expect(MarkdownVaultStore.defaultResolveVaultURL(missingEntry) == nil)

        let symlinkEntry = MarkdownVaultEntry(
            displayName: "Symlink",
            path: symlinkRoot.path,
            bookmarkData: Data("not-a-bookmark".utf8)
        )
        #expect(MarkdownVaultStore.defaultResolveVaultURL(symlinkEntry) == nil)
    }

    @Test
    func refreshAllReloadsCleanOpenNoteAndPreservesDirtyDraft() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let noteURL = fixture.root.appendingPathComponent("Alpha.md")
        try Data("# Alpha\nv1".utf8).write(to: noteURL)

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let entry = try store.addVault(url: fixture.root)
        await store.refreshAll().value
        #expect(store.selectedNoteID == "\(entry.id.uuidString):Alpha.md")
        #expect(store.draftText == "# Alpha\nv1")

        // Clean note reloads fresh disk text when refreshing.
        try Data("# Alpha\nv2-from-disk".utf8).write(to: noteURL)
        await store.refreshAll().value
        #expect(!store.isDirty)
        #expect(store.draftText == "# Alpha\nv2-from-disk")

        // Dirty note retains unsaved local draft during refresh.
        store.updateDraft("# Alpha\nlocal-unsaved")
        try Data("# Alpha\nv3-from-disk".utf8).write(to: noteURL)
        await store.refreshAll().value
        #expect(store.isDirty)
        #expect(store.draftText == "# Alpha\nlocal-unsaved")
    }

    @Test
    func selectNoteCreateNoteAndWikilinkAbortWhenDirtySaveHitsConflict() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let alphaURL = fixture.root.appendingPathComponent("Alpha.md")
        let betaURL = fixture.root.appendingPathComponent("Beta.md")
        try Data("# Alpha\nLinks to [[Beta]]".utf8).write(to: alphaURL)
        try Data("# Beta\nTarget".utf8).write(to: betaURL)

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let entry = try store.addVault(url: fixture.root)
        await store.refreshAll().value
        let alphaID = "\(entry.id.uuidString):Alpha.md"
        let betaID = "\(entry.id.uuidString):Beta.md"
        store.selectNote(id: alphaID)

        // Dirty edit followed by external change blocks switching, wikilink navigation, and creation.
        store.updateDraft("# Alpha\nLocal dirty draft")
        try Data("# Alpha\nExternal edit".utf8).write(to: alphaURL)

        store.selectNote(id: betaID)
        #expect(store.hasConflict)
        #expect(store.selectedNoteID == alphaID)
        #expect(store.draftText == "# Alpha\nLocal dirty draft")

        #expect(!store.openWikilink("Beta"))
        #expect(store.selectedNoteID == alphaID)
        #expect(store.draftText == "# Alpha\nLocal dirty draft")

        #expect(store.createNote(title: "ShouldNotExist") == nil)
        #expect(store.selectedNoteID == alphaID)
        #expect(store.draftText == "# Alpha\nLocal dirty draft")
        #expect(!FileManager.default.fileExists(atPath: fixture.root.appendingPathComponent("ShouldNotExist.md").path))
        #expect(try String(contentsOf: alphaURL, encoding: .utf8) == "# Alpha\nExternal edit")
    }

    @Test
    func deactivateCancelsInFlightRefreshGeneration() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }
        try Data("# Alpha\nBody".utf8).write(to: fixture.root.appendingPathComponent("Alpha.md"))

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        _ = try store.addVault(url: fixture.root)
        let pending = store.refreshAll()
        store.deactivate()
        await pending.value
        #expect(store.notes.isEmpty)
        #expect(store.filteredNotes.isEmpty)
        #expect(!store.isScanning)
    }

    @Test
    func emptyVaultScanCompletesWithoutErrorAndDuplicateAddRefreshesBookmark() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let first = try store.addVault(url: fixture.root, bookmarkData: Data("old".utf8))
        await store.refreshAll().value
        #expect(store.vaults.count == 1)
        #expect(store.notes.isEmpty)
        #expect(!store.isScanning)
        #expect(store.errorMessage == nil)

        try Data("# Added".utf8).write(to: fixture.root.appendingPathComponent("Added.md"))
        let refreshed = try store.addVault(url: fixture.root, bookmarkData: Data("new".utf8))
        #expect(refreshed.id == first.id)
        #expect(store.vaults.first?.bookmarkData == Data("new".utf8))
        for _ in 0..<50 where store.isScanning {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(store.notes.map(\.relativePath) == ["Added.md"])
        #expect(store.errorMessage == nil)
    }

    @Test
    func seedsPickedScopeOnlyWhenBookmarkResolutionLacksScopeToken() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }
        try Data("# Scoped".utf8).write(to: fixture.root.appendingPathComponent("Scoped.md"))

        // 1. Bookmark resolver already provides a stop token: picked scope is not acquired.
        var bookmarkStops = 0
        var pickedCalls = 0
        let bookmarkStore = MarkdownVaultStore(
            defaults: fixture.defaults,
            configKey: "bookmark",
            resolveVaultURL: { entry in
                (URL(fileURLWithPath: entry.path, isDirectory: true), { bookmarkStops += 1 })
            },
            acquirePickedScope: { _ in
                pickedCalls += 1
                return {}
            }
        )
        _ = try bookmarkStore.addVault(url: fixture.root)
        #expect(pickedCalls == 0)
        bookmarkStore.deactivate()
        #expect(bookmarkStops == 1)

        // 2. Fallback resolver returns nil stop token: picked scope is retained until deactivate.
        var fallbackPickedStops = 0
        let fallbackStore = MarkdownVaultStore(
            defaults: fixture.defaults,
            configKey: "fallback",
            resolveVaultURL: { entry in
                (URL(fileURLWithPath: entry.path, isDirectory: true), nil)
            },
            acquirePickedScope: { _ in
                { fallbackPickedStops += 1 }
            }
        )
        let fallbackEntry = try fallbackStore.addVault(url: fixture.root)
        #expect(fallbackStore.hasActiveScopedAccess(for: fallbackEntry.id))
        await fallbackStore.refreshAll().value
        #expect(fallbackStore.notes.count == 1)
        fallbackStore.deactivate()
        #expect(fallbackPickedStops == 1)

        // 3. Resolver returns nil: picked scope rescues accessible dir and is released on deactivate.
        var rescuePickedStops = 0
        let rescueStore = MarkdownVaultStore(
            defaults: fixture.defaults,
            configKey: "rescue",
            resolveVaultURL: { _ in nil },
            acquirePickedScope: { _ in
                { rescuePickedStops += 1 }
            }
        )
        let rescueEntry = try rescueStore.addVault(url: fixture.root)
        #expect(rescueStore.hasActiveScopedAccess(for: rescueEntry.id))
        await rescueStore.refreshAll().value
        #expect(rescueStore.notes.count == 1)
        rescueStore.deactivate()
        #expect(rescuePickedStops == 1)

        // 4. Resolver returns nil and directory is unreadable: picked scope is released immediately.
        if geteuid() != 0 {
            let locked = fixture.root.appendingPathComponent("locked", isDirectory: true)
            try FileManager.default.createDirectory(at: locked, withIntermediateDirectories: true)
            try FileManager.default.setAttributes([.posixPermissions: 0o000], ofItemAtPath: locked.path)
            defer { try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: locked.path) }

            var lockedStops = 0
            let lockedStore = MarkdownVaultStore(
                defaults: fixture.defaults,
                configKey: "locked",
                resolveVaultURL: { _ in nil },
                acquirePickedScope: { _ in
                    { lockedStops += 1 }
                }
            )
            let lockedEntry = try lockedStore.addVault(url: locked)
            #expect(!lockedStore.hasActiveScopedAccess(for: lockedEntry.id))
            #expect(lockedStops == 1)
            await lockedStore.refreshAll().value
            #expect(lockedStore.errorMessage == MarkdownVaultError.invalidVaultRoot.localizationKey)
        }
    }

    @Test
    func createsEmptyNoteRenamesAndTogglesTasksViaStore() async throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        _ = try store.addVault(url: fixture.root)

        let empty1 = try #require(store.createEmptyNote())
        let empty2 = try #require(store.createEmptyNote())
        #expect(empty1.summary.relativePath == "Untitled.md")
        #expect(empty2.summary.relativePath == "Untitled 2.md")
        #expect(store.draftText.isEmpty)

        // Rename updates index and selection, while refusing collision with Untitled.md.
        #expect(store.renameSelectedNote(to: "Untitled") == nil)
        #expect(store.selectedNoteID == empty2.summary.id)

        let renamed = try #require(store.renameSelectedNote(to: "Roadmap"))
        #expect(renamed.summary.relativePath == "Roadmap.md")
        #expect(store.selectedNoteID == renamed.summary.id)
        #expect(store.filteredNotes.contains { $0.relativePath == "Roadmap.md" })
        #expect(!store.filteredNotes.contains { $0.relativePath == "Untitled 2.md" })

        store.updateDraft("- [ ] Ship Folio\nLinks to [[Untitled]]")
        #expect(store.flushPendingSave())
        #expect(store.toggleTask(atLine: 0))
        #expect(store.draftText.hasPrefix("- [x] Ship Folio"))
        #expect(try String(contentsOf: fixture.root.appendingPathComponent("Roadmap.md"), encoding: .utf8).hasPrefix("- [x] Ship Folio"))

        await store.refreshAll().value
        let untitled = try #require(store.notes.first { $0.relativePath == "Untitled.md" })
        #expect(store.backlinks(for: untitled).map(\.relativePath) == ["Roadmap.md"])
        #expect(store.activeVaultRootURL(for: untitled.vaultID) != nil)
        #expect(store.fileURL(for: untitled)?.lastPathComponent == "Untitled.md")

        // Navigation wraps in both directions.
        let before = store.selectedNoteID
        store.selectAdjacent(in: .next)
        #expect(store.selectedNoteID != before)
        store.selectAdjacent(in: .previous)
        #expect(store.selectedNoteID == before)
    }

    @Test
    func deleteNoteUsesTrashSeamRefusesSymlinksAndPreservesStateOnFailure() async throws {
        let fixture = try makeFixture()
        let outside = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            outside.defaults.removePersistentDomain(forName: outside.suite)
            try? FileManager.default.removeItem(at: fixture.root)
            try? FileManager.default.removeItem(at: outside.root)
        }

        let noteA = fixture.root.appendingPathComponent("A.md")
        let noteB = fixture.root.appendingPathComponent("B.md")
        try Data("# A".utf8).write(to: noteA)
        try Data("# B".utf8).write(to: noteB)

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let entry = try store.addVault(url: fixture.root)
        await store.refreshAll().value
        let idA = "\(entry.id.uuidString):A.md"
        let idB = "\(entry.id.uuidString):B.md"
        store.selectNote(id: idA)

        // Trash failure must leave note selected and indexed.
        let failed = store.deleteNote(id: idA) { _ in
            throw NSError(domain: "Test", code: 1)
        }
        #expect(!failed)
        #expect(store.notes.count == 2)
        #expect(store.selectedNoteID == idA)

        // Successful trash removes note and advances selection.
        var trashed: [URL] = []
        let ok = store.deleteNote(id: idA) { url in
            trashed.append(url)
            try FileManager.default.removeItem(at: url)
        }
        #expect(ok)
        #expect(trashed.map(\.lastPathComponent) == ["A.md"])
        #expect(store.selectedNoteID == idB)

        // Replace B.md with an escaping symlink after scan; deleteNote must refuse to trash it.
        let secret = outside.root.appendingPathComponent("secret.md")
        try Data("secret".utf8).write(to: secret)
        try FileManager.default.removeItem(at: noteB)
        try FileManager.default.createSymbolicLink(at: noteB, withDestinationURL: secret)

        var symlinkTrashed = false
        let refused = store.deleteNote(id: idB) { _ in
            symlinkTrashed = true
        }
        #expect(!refused)
        #expect(!symlinkTrashed)
        #expect(FileManager.default.fileExists(atPath: secret.path))
    }

    @Test
    func createEmptyNoteSkipsInaccessibleFirstVaultClearsMismatchedSearchAndEmitsRepeatedErrorRevisions() async throws {
        let valid = try makeFixture()
        let missing = try makeFixture()
        defer {
            valid.defaults.removePersistentDomain(forName: valid.suite)
            missing.defaults.removePersistentDomain(forName: missing.suite)
            try? FileManager.default.removeItem(at: valid.root)
            try? FileManager.default.removeItem(at: missing.root)
        }

        // Empty vault list emits repeated errorRevision updates with the empty-vault message.
        let emptyStore = MarkdownVaultStore(defaults: valid.defaults, configKey: "empty-cfg")
        #expect(emptyStore.createEmptyNote() == nil)
        #expect(emptyStore.errorMessage == "尚未添加笔记库")
        #expect(emptyStore.errorRevision == 1)
        #expect(emptyStore.createEmptyNote() == nil)
        #expect(emptyStore.errorMessage == "尚未添加笔记库")
        #expect(emptyStore.errorRevision == 2)

        // [inaccessibleVault, validVault] skips the broken vault and clears a mismatched search query.
        let brokenEntry = MarkdownVaultEntry(
            displayName: "Broken",
            path: missing.root.appendingPathComponent("does-not-exist", isDirectory: true).path
        )
        let validEntry = MarkdownVaultEntry(
            displayName: "Valid",
            path: valid.root.path
        )
        let config = MarkdownVaultStore.Configuration(vaults: [brokenEntry, validEntry])
        valid.defaults.set(try JSONEncoder().encode(config), forKey: "multi-cfg")
        let multiStore = MarkdownVaultStore(defaults: valid.defaults, configKey: "multi-cfg")
        multiStore.searchQuery = "nonexistent-filter"

        let created = try #require(multiStore.createEmptyNote())
        #expect(created.summary.vaultID == validEntry.id)
        #expect(created.summary.relativePath == "Untitled.md")
        #expect(created.content.isEmpty)
        #expect(multiStore.searchQuery.isEmpty)
        #expect(multiStore.selectedNoteID == created.summary.id)
        #expect(multiStore.filteredNotes.contains { $0.id == created.summary.id })

        // Only an inaccessible vault fails repeatedly and increments errorRevision each time.
        let onlyBrokenConfig = MarkdownVaultStore.Configuration(vaults: [brokenEntry])
        missing.defaults.set(try JSONEncoder().encode(onlyBrokenConfig), forKey: "broken-cfg")
        let brokenStore = MarkdownVaultStore(defaults: missing.defaults, configKey: "broken-cfg")
        #expect(brokenStore.createEmptyNote() == nil)
        #expect(brokenStore.errorMessage == MarkdownVaultError.invalidVaultRoot.localizationKey)
        #expect(brokenStore.errorRevision == 1)
        #expect(brokenStore.createEmptyNote() == nil)
        #expect(brokenStore.errorMessage == MarkdownVaultError.invalidVaultRoot.localizationKey)
        #expect(brokenStore.errorRevision == 2)

        // Dirty note with an external conflict aborts createEmptyNote and increments errorRevision.
        let conflictFixture = try makeFixture()
        defer {
            conflictFixture.defaults.removePersistentDomain(forName: conflictFixture.suite)
            try? FileManager.default.removeItem(at: conflictFixture.root)
        }
        let existingURL = conflictFixture.root.appendingPathComponent("Alpha.md")
        try Data("# v1".utf8).write(to: existingURL)
        let conflictStore = MarkdownVaultStore(defaults: conflictFixture.defaults, configKey: "conflict-cfg")
        let conflictEntry = try conflictStore.addVault(url: conflictFixture.root)
        await conflictStore.refreshAll().value
        conflictStore.selectNote(id: "\(conflictEntry.id.uuidString):Alpha.md")
        conflictStore.updateDraft("# local edit")
        try Data("# external change".utf8).write(to: existingURL)
        #expect(!conflictStore.flushPendingSave())
        #expect(conflictStore.hasConflict)
        let revisionBefore = conflictStore.errorRevision
        #expect(conflictStore.createEmptyNote() == nil)
        #expect(conflictStore.errorRevision == revisionBefore + 1)
        #expect(conflictStore.errorMessage == "文件已在外部被修改，请先重新加载或确认覆盖保存。")
    }
}
