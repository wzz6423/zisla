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
        #expect(store.vaults.count == 1)
        #expect(store.hasActiveScopedAccess(for: entry.id))
        #expect(store.notes.count == 2)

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
    func externalModificationBlocksOverwriteUntilReloadOrExplicitConfirm() throws {
        let fixture = try makeFixture()
        defer {
            fixture.defaults.removePersistentDomain(forName: fixture.suite)
            try? FileManager.default.removeItem(at: fixture.root)
        }

        let noteURL = fixture.root.appendingPathComponent("Note.md")
        try Data("# Note\nInitial".utf8).write(to: noteURL)

        let store = MarkdownVaultStore(defaults: fixture.defaults, configKey: "cfg")
        let entry = try store.addVault(url: fixture.root)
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
    }
}
