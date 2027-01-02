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

    @Test
    func createsZeroByteEmptyNotesWithAutoNumberedNamesAndRejectsInvalidBaseName() throws {
        let vaultDir = try makeTempVault()
        defer { try? FileManager.default.removeItem(at: vaultDir) }
        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path)

        let first = try service.createEmptyNote(vault: entry, rootURL: vaultDir, subfolder: "Drafts")
        let second = try service.createEmptyNote(vault: entry, rootURL: vaultDir, subfolder: "Drafts")
        let third = try service.createEmptyNote(vault: entry, rootURL: vaultDir, subfolder: "Drafts")

        #expect(first.summary.relativePath == "Drafts/Untitled.md")
        #expect(second.summary.relativePath == "Drafts/Untitled 2.md")
        #expect(third.summary.relativePath == "Drafts/Untitled 3.md")
        #expect(first.content.isEmpty)
        #expect(first.version.fileSize == 0)
        #expect(first.summary.excerpt.isEmpty)
        #expect(try Data(contentsOf: vaultDir.appendingPathComponent("Drafts/Untitled.md")).isEmpty)

        #expect(throws: MarkdownVaultError.invalidPath) {
            try service.createEmptyNote(vault: entry, rootURL: vaultDir, baseName: "   ...   ")
        }
    }

    @Test
    func renamesNotesWithoutOverwritingExistingFilesAndAllowsCaseOnlyRename() throws {
        let vaultDir = try makeTempVault()
        defer { try? FileManager.default.removeItem(at: vaultDir) }
        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path)

        let alpha = try service.createNote(vault: entry, rootURL: vaultDir, title: "alpha", frontmatterTemplate: "")
        let beta = try service.createNote(vault: entry, rootURL: vaultDir, title: "beta", frontmatterTemplate: "")

        // Attempting to overwrite an existing file must fail cleanly without modifying either note.
        #expect(throws: MarkdownVaultError.noteAlreadyExists) {
            try service.renameNote(vault: entry, rootURL: vaultDir, relativePath: alpha.summary.relativePath, newTitle: "beta")
        }
        #expect(FileManager.default.fileExists(atPath: vaultDir.appendingPathComponent("alpha.md").path))
        #expect(try String(contentsOf: vaultDir.appendingPathComponent("beta.md"), encoding: .utf8) == beta.content)

        // Case-only rename on APFS succeeds for the same inode.
        let recased = try service.renameNote(vault: entry, rootURL: vaultDir, relativePath: "alpha.md", newTitle: "Alpha")
        #expect(recased.summary.relativePath == "Alpha.md")
        #expect(recased.content == alpha.content)

        // Normal rename moves the file and keeps body intact.
        let renamed = try service.renameNote(vault: entry, rootURL: vaultDir, relativePath: "Alpha.md", newTitle: "Renamed Note")
        #expect(renamed.summary.relativePath == "Renamed Note.md")
        #expect(!FileManager.default.fileExists(atPath: vaultDir.appendingPathComponent("Alpha.md").path))

        // Invalid filename is rejected.
        #expect(throws: MarkdownVaultError.invalidPath) {
            try service.renameNote(vault: entry, rootURL: vaultDir, relativePath: "Renamed Note.md", newTitle: "...")
        }
    }

    @Test
    func stripsMarkdownFromExcerptsAndPlainTextCopy() throws {
        let vaultDir = try makeTempVault()
        defer { try? FileManager.default.removeItem(at: vaultDir) }
        let entry = MarkdownVaultEntry(displayName: "Vault", path: vaultDir.path)

        let raw = """
        ---
        title: "Clean Summary"
        ---
        # test
        ### Hello World
        > [!NOTE] Important note
        - [x] **Done** with `code` and [link](https://example.com) and [[Target|Alias]]
        ![diagram](img.png) ==highlight==
        ```swift
        let x = 1
        ```
        """
        let noteURL = vaultDir.appendingPathComponent("summary.md")
        try Data(raw.utf8).write(to: noteURL)
        let doc = try service.loadNote(vault: entry, rootURL: vaultDir, relativePath: "summary.md")
        #expect(!doc.summary.excerpt.contains("#"))
        #expect(!doc.summary.excerpt.contains("```"))
        #expect(!doc.summary.excerpt.contains("**"))
        #expect(doc.summary.excerpt.contains("test Hello World"))
        #expect(doc.summary.excerpt.contains("Alias"))
        #expect(doc.summary.excerpt.contains("link"))

        let plain = service.plainText(from: raw)
        #expect(!plain.contains("title:"))
        #expect(!plain.contains("```"))
        #expect(!plain.contains("[!NOTE]"))
        #expect(plain.contains("Hello World"))
        #expect(plain.contains("Done with code and link and Alias"))
        #expect(plain.contains("let x = 1"))
    }

    @Test
    func extractsOutlineSkippingFrontmatterAndCodeFences() {
        let markdown = """
        ---
        title: Doc
        tags: [a]
        ---
        # Top Heading

        ```md
        # Not A Heading
        ```

        ## Second **Styled** Heading
        ### Third [Link](https://example.com)
        """
        let outline = service.extractOutline(from: markdown)
        #expect(outline.count == 3)
        #expect(outline[0] == MarkdownVaultHeading(id: "folio-h-0", level: 1, text: "Top Heading", lineIndex: 4))
        #expect(outline[1] == MarkdownVaultHeading(id: "folio-h-1", level: 2, text: "Second Styled Heading", lineIndex: 10))
        #expect(outline[2] == MarkdownVaultHeading(id: "folio-h-2", level: 3, text: "Third Link", lineIndex: 11))
    }

    @Test
    func togglesTaskItemsPreservingCRLFAndSkippingCodeFencesAndFrontmatter() {
        let content = "---\r\ntitle: Tasks\r\n---\r\n- [ ] First\r\n* [X] Second\r\n+ [ ] Third\r\n```\r\n- [ ] Inside Fence\r\n```\r\nPlain line"
        #expect(service.toggleTaskListItem(atLine: 1, in: content) == nil)
        #expect(service.toggleTaskListItem(atLine: 7, in: content) == nil)
        #expect(service.toggleTaskListItem(atLine: 9, in: content) == nil)
        #expect(service.toggleTaskListItem(atLine: 99, in: content) == nil)

        let toggledFirst = service.toggleTaskListItem(atLine: 3, in: content)
        #expect(toggledFirst?.contains("- [x] First\r\n") == true)
        #expect(toggledFirst?.contains("\r\n") == true)

        let toggledSecond = service.toggleTaskListItem(atLine: 4, in: content)
        #expect(toggledSecond?.contains("* [ ] Second\r\n") == true)

        let toggledThird = service.toggleTaskListItem(atLine: 5, in: content)
        #expect(toggledThird?.contains("+ [x] Third\r\n") == true)
    }

    @Test
    func computesDocumentStatsForEmptyAndMixedCJKText() {
        let empty = service.documentStats(from: "")
        #expect(empty == MarkdownVaultStats(wordCount: 0, characterCount: 0, lineCount: 0, readingMinutes: 0))

        let mixed = "---\ntitle: Mix\n---\nHello world 你好世界\nSecond line"
        let stats = service.documentStats(from: mixed)
        #expect(stats.wordCount == 8)
        #expect(stats.lineCount == 2)
        #expect(stats.readingMinutes == 1)
    }
}
