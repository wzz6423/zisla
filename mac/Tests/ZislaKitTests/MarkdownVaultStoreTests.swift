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
}
