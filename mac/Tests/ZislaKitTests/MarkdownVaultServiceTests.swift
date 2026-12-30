import Darwin
import Foundation
import Testing
@testable import ZislaKit

struct MarkdownVaultServiceTests {
    private let service = MarkdownVaultService()

    private func makeTempVault(obsidian: Bool = false) throws -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-md-vault-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if obsidian {
            try FileManager.default.createDirectory(
                at: dir.appendingPathComponent(".obsidian", isDirectory: true),
                withIntermediateDirectories: true
            )
        }
        return dir
    }

    @Test
    func detectsObsidianVaultWithoutModifyingDotObsidian() throws {
        let plain = try makeTempVault(obsidian: false)
        let obsidian = try makeTempVault(obsidian: true)
        defer {
            try? FileManager.default.removeItem(at: plain)
            try? FileManager.default.removeItem(at: obsidian)
        }

        let sentinel = obsidian.appendingPathComponent(".obsidian/app.json")
        try Data(#"{"theme":"moonstone"}"#.utf8).write(to: sentinel)
        let before = try Data(contentsOf: sentinel)

        #expect(!service.detectObsidianVault(at: plain))
        #expect(service.detectObsidianVault(at: obsidian))
        #expect(try Data(contentsOf: sentinel) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: obsidian.appendingPathComponent(".obsidian").path) == ["app.json"])
    }

    @Test
    func rejectsPathTraversalAbsolutePathsAndInvalidFilenameCharacters() throws {
        let invalidPaths = [
            "",
            "../secret.md",
            "folder/../../secret.md",
            "/etc/passwd.md",
            "~/notes.md",
            "folder\\note.md",
            "bad:name.md",
            "bad*name.md",
            "bad?name.md",
            "bad\"name.md",
            "bad<name>.md",
            "bad|name.md",
            ".git/config.md",
            ".obsidian/workspace.md",
            ".trash/old.md",
            "plain.txt",
            ".md",
            "folder//note.md",
            "folder/./note.md",
        ]
        for path in invalidPaths {
            #expect(throws: MarkdownVaultError.invalidPath) {
                try service.validateRelativeNotePath(path)
            }
        }
        #expect(try service.validateRelativeNotePath("Daily/2026-12-30.md") == ["Daily", "2026-12-30.md"])
    }

    @Test
    func rejectsSymlinkEscapingVaultAndSkipsSymlinksAndHiddenDirectoriesDuringScan() throws {
        let vaultDir = try makeTempVault(obsidian: true)
        let outsideDir = try makeTempVault(obsidian: false)
        defer {
            try? FileManager.default.removeItem(at: vaultDir)
            try? FileManager.default.removeItem(at: outsideDir)
        }

        let outsideNote = outsideDir.appendingPathComponent("secret.md")
        try Data("# Secret".utf8).write(to: outsideNote)

        let symlinkNote = vaultDir.appendingPathComponent("escape.md")
        try FileManager.default.createSymbolicLink(at: symlinkNote, withDestinationURL: outsideNote)

        let symlinkFolder = vaultDir.appendingPathComponent("linked-dir")
        try FileManager.default.createSymbolicLink(at: symlinkFolder, withDestinationURL: outsideDir)

        for skipped in [".git", ".obsidian", ".trash"] {
            let dir = vaultDir.appendingPathComponent(skipped, isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data("# Hidden \(skipped)".utf8).write(to: dir.appendingPathComponent("ignored.md"))
        }

        let validNote = vaultDir.appendingPathComponent("ok.md")
        try Data("# Safe Note".utf8).write(to: validNote)

        let oversized = vaultDir.appendingPathComponent("huge.md")
        let hugeData = Data(repeating: 0x61, count: MarkdownVaultService.maxNoteSizeBytes + 1)
        try hugeData.write(to: oversized)

        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path, isObsidianVault: true)
        let scanned = try service.scanVault(entry, rootURL: vaultDir)
        #expect(scanned.map(\.summary.relativePath) == ["ok.md"])

        #expect(throws: MarkdownVaultError.symlinkEscape) {
            try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: "escape.md")
        }
        #expect(throws: MarkdownVaultError.symlinkEscape) {
            try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: "linked-dir/secret.md")
        }
        #expect(throws: MarkdownVaultError.fileTooLarge) {
            try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: "huge.md")
        }
    }

    @Test
    func parsesFrontmatterInlineTagsAndWikilinksIgnoringCodeBlocksAndMalformedYAML() {
        let valid = """
        ---
        title: "Design Note"
        tags: [Swift, "macOS/App"]
        ---
        Body mentions #Project/Zisla and #日本語 and [[Architecture|Arch]] plus [[Roadmap#Q1]].

        ```markdown
        #NotATag [[NotALink]]
        ```

        Inline `#AlsoIgnored` and `[[IgnoredInline]]` and color #ff00aa and https://example.com#frag.
        """
        let parsed = service.parseMetadata(from: valid)
        #expect(!parsed.hasMalformedFrontmatter)
        #expect(parsed.title == "Design Note")
        #expect(parsed.tags == ["swift", "macos/app", "project/zisla", "日本語"])
        #expect(parsed.wikilinks == ["Architecture", "Roadmap"])
        #expect(!parsed.body.contains("title: \"Design Note\""))

        let blockTags = """
        ---
        title: Block Tags
        tags:
          - alpha
          - #Beta
        ---
        Content
        """
        let parsedBlock = service.parseMetadata(from: blockTags)
        #expect(!parsedBlock.hasMalformedFrontmatter)
        #expect(parsedBlock.tags == ["alpha", "beta"])

        let unclosed = "---\ntitle: \"Oops\nNo closing fence\n#realtag"
        let parsedUnclosed = service.parseMetadata(from: unclosed)
        #expect(parsedUnclosed.hasMalformedFrontmatter)
        #expect(parsedUnclosed.title == nil)
        #expect(parsedUnclosed.tags == ["realtag"])
        #expect(parsedUnclosed.body.contains("No closing fence"))

        let badInlineArray = "---\ntags: [\"unclosed\n---\nBody"
        let parsedBadArray = service.parseMetadata(from: badInlineArray)
        #expect(parsedBadArray.hasMalformedFrontmatter)
        #expect(parsedBadArray.body == "Body")

        let oversizedFrontmatter = "---\n" + String(repeating: "k: v\n", count: 4_000) + "---\nBody"
        let parsedOversized = service.parseMetadata(from: oversizedFrontmatter)
        #expect(parsedOversized.hasMalformedFrontmatter)
        #expect(parsedOversized.title == nil)
    }

    @Test
    func parsesObsidianYAMLListsUnderArbitraryKeysWithoutFalseMalformedWarning() {
        let obsidian = """
        ---
        title: Architecture Map
        aliases:
          - System Map
          - Core: Overview
        cssclasses:
          - wide-page
          - compact
        tags:
          - zisla
          - #obsidian
        related:
          - "[[Roadmap]]"
        ---
        Body text
        """
        let parsed = service.parseMetadata(from: obsidian)
        #expect(!parsed.hasMalformedFrontmatter)
        #expect(parsed.title == "Architecture Map")
        #expect(parsed.tags == ["zisla", "obsidian"])
        #expect(parsed.body == "Body text")

        let badScalarList = """
        ---
        title: Oops
          - stray item
        ---
        Body
        """
        let parsedBadScalar = service.parseMetadata(from: badScalarList)
        #expect(parsedBadScalar.hasMalformedFrontmatter)

        let badTagItem = """
        ---
        tags:
          - ok
          - "unclosed
        ---
        Body
        """
        let parsedBadTag = service.parseMetadata(from: badTagItem)
        #expect(parsedBadTag.hasMalformedFrontmatter)
    }

    @Test
    func createsNewNotesWith0644AndPreservesExistingPosixPermissionsOnOverwrite() throws {
        let vaultDir = try makeTempVault()
        defer { try? FileManager.default.removeItem(at: vaultDir) }
        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path)

        let currentMask = umask(0)
        umask(currentMask)
        let expectedNewMode = Int(0o644 & ~currentMask)

        let created = try service.createNote(
            vault: entry,
            rootURL: vaultDir,
            title: "Permissions"
        )
        let noteURL = vaultDir.appendingPathComponent(created.summary.relativePath)
        var info = stat()
        #expect(lstat(noteURL.path, &info) == 0)
        #expect(Int(info.st_mode & 0o777) == expectedNewMode)

        for targetMode in [0o644, 0o664, 0o600] {
            #expect(chmod(noteURL.path, mode_t(targetMode)) == 0)
            let reloaded = try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: created.summary.relativePath)
            _ = try service.saveNote(
                vault: entry,
                rootURL: vaultDir,
                relativePath: created.summary.relativePath,
                content: "# Permissions \(targetMode)",
                expectedVersion: reloaded.version
            )
            var updatedInfo = stat()
            #expect(lstat(noteURL.path, &updatedInfo) == 0)
            #expect(Int(updatedInfo.st_mode & 0o777) == targetMode)
        }
    }

    @Test
    func detectsExternalModificationConflictAndPerformsAtomicSaveAndReload() throws {
        let vaultDir = try makeTempVault()
        defer { try? FileManager.default.removeItem(at: vaultDir) }
        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path)

        let created = try service.createNote(
            vault: entry,
            rootURL: vaultDir,
            title: "Meeting: Notes / 2026?",
            subfolder: "Work",
            frontmatterTemplate: MarkdownVaultService.defaultFrontmatterTemplate,
            now: Date(timeIntervalSince1970: 1_767_052_800)
        )
        #expect(created.summary.relativePath == "Work/Meeting- Notes - 2026-.md")
        #expect(created.content.contains("title: \"Meeting: Notes / 2026?\""))

        // Save cleanly with matching expected version.
        let updated = try service.saveNote(
            vault: entry,
            rootURL: vaultDir,
            relativePath: created.summary.relativePath,
            content: "# Updated\nFirst edit",
            expectedVersion: created.version
        )
        #expect(updated.content == "# Updated\nFirst edit")

        // Simulate external edit in Obsidian with the same byte length to test SHA-256 detection.
        let fileURL = vaultDir.appendingPathComponent(created.summary.relativePath)
        try Data("# Extern1\nDisk edit!".utf8).write(to: fileURL)

        var caughtConflict = false
        do {
            _ = try service.saveNote(
                vault: entry,
                rootURL: vaultDir,
                relativePath: created.summary.relativePath,
                content: "# Stale\nShould fail",
                expectedVersion: updated.version
            )
        } catch MarkdownVaultError.conflict {
            caughtConflict = true
        }
        #expect(caughtConflict)
        #expect(try String(contentsOf: fileURL, encoding: .utf8) == "# Extern1\nDisk edit!")

        // Reload picks up disk state and allows clean subsequent save.
        let reloaded = try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: created.summary.relativePath)
        #expect(reloaded.content == "# Extern1\nDisk edit!")
        let merged = try service.saveNote(
            vault: entry,
            rootURL: vaultDir,
            relativePath: created.summary.relativePath,
            content: "# Merged\nSaved after reload",
            expectedVersion: reloaded.version
        )
        #expect(merged.content == "# Merged\nSaved after reload")

        // Ensure no stray temp files remain in the subfolder.
        let workItems = try FileManager.default.contentsOfDirectory(atPath: vaultDir.appendingPathComponent("Work").path)
        #expect(workItems == ["Meeting- Notes - 2026-.md"])
    }

    @Test
    func sanitizesNoteFilenamesAndRanksSearchResults() throws {
        #expect(service.sanitizeNoteFilename("Hello / World: *Test*.md") == "Hello - World- -Test-.md")
        #expect(service.sanitizeNoteFilename("   ...   ") == nil)
        #expect(service.sanitizeNoteFilename("..") == nil)

        let vaultID = UUID()
        let now = Date()
        let titleHit = MarkdownVaultNoteSummary(
            id: "\(vaultID):a.md", vaultID: vaultID, vaultName: "V", relativePath: "a.md",
            title: "Quartz Guide", tags: [], wikilinks: [], excerpt: "", modifiedAt: now, fileSize: 10
        )
        let tagHit = MarkdownVaultNoteSummary(
            id: "\(vaultID):b.md", vaultID: vaultID, vaultName: "V", relativePath: "b.md",
            title: "Other", tags: ["quartz"], wikilinks: [], excerpt: "", modifiedAt: now, fileSize: 10
        )
        let bodyHit = MarkdownVaultNoteSummary(
            id: "\(vaultID):c.md", vaultID: vaultID, vaultName: "V", relativePath: "c.md",
            title: "Third", tags: [], wikilinks: [], excerpt: "", modifiedAt: now, fileSize: 10
        )
        let results = service.search(
            query: "#quartz",
            notes: [bodyHit, tagHit, titleHit],
            searchBodies: [bodyHit.id: "mentions quartz deep in body"]
        )
        #expect(results.map(\.relativePath) == ["a.md", "b.md", "c.md"])
    }
}
