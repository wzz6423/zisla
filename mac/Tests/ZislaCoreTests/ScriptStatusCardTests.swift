import Foundation
import SQLite3
import Testing
@testable import ZislaCore

struct ScriptStatusCardTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    @Test
    func parsesUpdatesAndKeepsExistingTaskCommands() throws {
        let command = try CLIParser.parse(arguments: [
            "card-update", "--id=checks.pr-53", "--title", "GitHub PR #53", "--value", "2/3", "--status", "Running",
            "--ttl", "604800", "--open-https", "https://github.com/example/project/pull/53?tab=checks",
        ], now: start)
        guard case let .cardUpdate(card) = command else {
            Issue.record("Expected a script status card update")
            return
        }
        #expect(card.id == "checks.pr-53")
        #expect(card.title == "GitHub PR #53")
        #expect(card.value == "2/3")
        #expect(card.status == "Running")
        #expect(card.expiresAt == start.addingTimeInterval(604_800))
        #expect(card.action?.httpsURL?.scheme == "https")

        guard case .cardList = try CLIParser.parse(arguments: ["card-list"]),
              case .cardRemove(id: "checks.pr-53") = try CLIParser.parse(arguments: ["card-remove", "--id", card.id]),
              case .list = try CLIParser.parse(arguments: ["list"]),
              case .remove(id: "checks.pr-53") = try CLIParser.parse(arguments: ["remove", "--id", card.id])
        else { Issue.record("Expected the respective card and AI task commands"); return }
    }

    @Test(arguments: [
        ["--ttl=0"], ["--ttl=604801"], ["--ttl=NaN"], ["--ttl=1.5"],
        ["--status= "], ["--status=first\nsecond"], ["--status=\u{202E}spoof"],
        ["--open-https=http://example.com"], ["--open-https=file:///tmp/file"],
        ["--open-https=https:///path"], ["--open-https=https://friend@example.com"],
        ["--open-https=https://example.com:65536"], ["--open-https=https://example.com\\evil"],
        ["--copy-ssh-target=-oProxyCommand=wrong"], ["--copy-ssh-command=host;echo"],
        ["--copy-ssh-command=dev@host -p 22"], ["--copy-ssh-target=user@@host"],
        ["--copy-ssh-target=foo:22"], ["--copy-ssh-target=[::1]"],
        ["--stop-tcp-port=0"], ["--stop-tcp-port=65536"], ["--stop-tcp-port=53/tcp"],
        ["--stop-tcp-port=53", "--open-https=https://example.com"],
        ["--open-https=https://example.com", "--open-https=https://other.test"],
        ["--shell=ls"],
    ])
    func rejectsUnsafeOrAmbiguousArguments(_ arguments: [String]) {
        #expect(throws: CLIParseError.self) {
            try CLIParser.parse(arguments: [
                "card-update", "--id=pr", "--title=Checks", "--value=Ready",
            ] + arguments)
        }
    }

    @Test
    func acceptsByteBoundariesAndBuildsOnlyStructuredActions() throws {
        let id = String(repeating: "a", count: 64)
        let value = String(repeating: "é", count: 128)
        let command = try CLIParser.parse(arguments: [
            "card-update", "--id=\(id)", "--title=发布 ✅", "--value=\(value)", "--ttl=1",
            "--copy-ssh-command=deploy@2001:db8::1",
        ], now: start)
        guard case let .cardUpdate(card) = command else {
            Issue.record("Expected a valid boundary input")
            return
        }
        #expect(card.value == value)
        #expect(card.action?.sshClipboardText == "ssh deploy@2001:db8::1")
        #expect(ScriptStatusCard.Action.copySSHTarget("deploy@example.com").sshClipboardText == "deploy@example.com")
        #expect(card.expiresAt == start.addingTimeInterval(1))
        #expect(throws: CLIParseError.invalidCardField("--value")) {
            try CLIParser.parse(arguments: ["card-update", "--id=pr", "--title=Checks", "--value=\(value)x"])
        }
        #expect(throws: CLIParseError.invalidCardField("--id")) {
            try CLIParser.parse(arguments: ["card-remove", "--id=../card"])
        }
        #expect(throws: CLIParseError.invalidCardField("--id")) {
            try CLIParser.parse(arguments: ["card-remove", "--id=\(id)x"])
        }

        guard case let .cardUpdate(port) = try CLIParser.parse(arguments: [
            "card-update", "--id=dev", "--title=Dev server", "--value=Live", "--stop-tcp-port=65535",
        ]) else { Issue.record("Expected a TCP port action"); return }
        #expect(port.action == .stopTCPPort(65_535))
        #expect(port.expiresAt == nil)
    }

    @Test
    func featureSettingsIgnoresRemovedStatusCardKeyAndCLIUsesStatusCardWording() throws {
        let legacyPayload = Data(#"{"aiProgressEnabled":false,"scriptStatusCardsEnabled":false}"#.utf8)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: legacyPayload)
        #expect(!decoded.aiProgressEnabled)
        let encoded = try String(decoding: JSONEncoder().encode(decoded), as: UTF8.self)
        #expect(!encoded.contains("scriptStatusCardsEnabled"))

        let invalidField = CLIParseError.invalidCardField("--id").description
        let multipleActions = CLIParseError.multipleCardActions.description
        #expect(invalidField.contains("状态卡片"))
        #expect(!invalidField.contains("脚本"))
        #expect(multipleActions.contains("状态卡片"))
        #expect(!multipleActions.contains("脚本"))
    }

    @Test
    func upgradesOldDatabaseAndKeepsTheCardSeparateFromAIWithTheSameID() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let task = AIProgressTask(id: "checks", provider: .coder, title: "Build", progress: 0.5, status: .running, updatedAt: start)
        try repo.upsert(task)
        try repo.recordUsage(AIUsageSample(provider: .coder, timestamp: start, inputTokens: 10, outputTokens: 2))
        try repo.enqueueNotice(IslandNotice(title: "Test", kind: .info, side: .right, createdAt: start))
        let before = try repo.load()
        try runSQL("DROP TABLE script_status_cards", in: repo)

        let reopened = AIStateRepository(directoryURL: repo.directoryURL)
        #expect(try reopened.loadScriptStatusCards(at: start).isEmpty)
        let expiring = ScriptStatusCard(id: task.id, title: "GitHub CI", value: "1/3",
                                        status: "Pending", expiresAt: start.addingTimeInterval(1), action: .stopTCPPort(8080))
        try reopened.upsertScriptStatusCard(expiring, at: start)
        #expect(try reopened.load() == before)
        #expect(try reopened.loadScriptStatusCards(at: start) == [expiring])
        #expect(try reopened.loadScriptStatusCards(at: start.addingTimeInterval(1)).isEmpty)

        let replace = ScriptStatusCard(id: task.id, title: "GitHub CI", value: "3/3")
        try reopened.upsertScriptStatusCard(replace, at: start)
        let restart = AIStateRepository(directoryURL: repo.directoryURL)
        #expect(try restart.loadScriptStatusCards(at: start.addingTimeInterval(2)) == [replace])
        try restart.clearTasks()
        #expect(try restart.loadScriptStatusCards(at: start.addingTimeInterval(2)) == [replace])
        #expect(try restart.removeScriptStatusCard(id: task.id))
        #expect(try !restart.removeScriptStatusCard(id: task.id))
        #expect(try restart.loadScriptStatusCards(at: start).isEmpty)
        #expect(try restart.load().usageSamples == before.usageSamples)
    }

    @Test(arguments: [true, false])
    func boundsFirstWriteRetriesWhenAReaderBlocksWAL(shouldRelease: Bool) throws {
        let repo = repository()
        let files = FileManager.default
        defer { try? files.removeItem(at: repo.directoryURL) }
        try files.createDirectory(at: repo.directoryURL, withIntermediateDirectories: true)
        try withSQLiteConnection(for: repo, create: true) { reader in
            try #require(sqlite3_exec(reader, """
            CREATE TABLE old_data(id);
            BEGIN;
            SELECT * FROM old_data;
            """, nil, nil, nil) == SQLITE_OK)
            defer { sqlite3_exec(reader, "ROLLBACK", nil, nil, nil) }
            var retries = 0
            let waitForRetry = {
                retries += 1
                if shouldRelease, retries == 1 {
                    #expect(sqlite3_exec(reader, "COMMIT", nil, nil, nil) == SQLITE_OK)
                }
            }
            let card = ScriptStatusCard(id: "first", title: "Build", value: "Ready")
            if shouldRelease {
                let database = try AIStateDatabase(url: repo.databaseURL, maximumUsageSamples: 10, waitForJournalRetry: waitForRetry)
                try database.upsertScriptStatusCard(card, at: start)
                #expect(try database.loadScriptStatusCards(at: start) == [card])
                #expect(retries == 1)
            } else {
                #expect(throws: AIStateRepositoryError.storageFailure("database is locked")) {
                    try AIStateDatabase(url: repo.databaseURL, maximumUsageSamples: 10, waitForJournalRetry: waitForRetry)
                }
                #expect(retries == 40)
            }
        }
    }

    @Test
    func doesNotRetryAFileThatIsNotSQLite() throws {
        let repo = repository()
        let files = FileManager.default
        defer { try? files.removeItem(at: repo.directoryURL) }
        try files.createDirectory(at: repo.directoryURL, withIntermediateDirectories: true)
        let corrupt = Data(repeating: 0x78, count: 512)
        try corrupt.write(to: repo.databaseURL)

        var retries = 0
        #expect(throws: AIStateRepositoryError.self) {
            try AIStateDatabase(url: repo.databaseURL, maximumUsageSamples: 10, waitForJournalRetry: { retries += 1 })
        }
        #expect(retries == 0)
        #expect(try Data(contentsOf: repo.databaseURL) == corrupt)
    }

    @Test
    func cardWriteLeavesOldUsageVersionIntactWhenMigrationFails() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        try repo.recordUsage(AIUsageSample(provider: .coder, timestamp: start, inputTokens: 30, outputTokens: 7))
        let existingUsage = try repo.loadUsageSamples()
        try runSQL("""
        INSERT INTO detected_usage_cursor(id, timestamp) VALUES (1, 1);
        CREATE TRIGGER block_usage_upgrade BEFORE DELETE ON detected_usage_cursor
          BEGIN SELECT RAISE(ABORT, 'blocked by fixture'); END;
        PRAGMA user_version = 2;
        """, in: repo)

        let card = ScriptStatusCard(id: "pr", title: "GitHub PR", value: "Ready")
        #expect(throws: AIStateRepositoryError.storageFailure("blocked by fixture")) {
            try repo.upsertScriptStatusCard(card, at: start)
        }
        try withSQLiteConnection(for: repo) { reader in
            for (query, expected) in [("PRAGMA user_version", 2), ("SELECT COUNT(*) FROM script_status_cards", 0)] {
                var statement: OpaquePointer?
                defer { sqlite3_finalize(statement) }
                try #require(sqlite3_prepare_v2(reader, query, -1, &statement, nil) == SQLITE_OK)
                try #require(sqlite3_step(statement) == SQLITE_ROW)
                #expect(sqlite3_column_int(statement, 0) == expected)
            }
        }

        try runSQL("DROP TRIGGER block_usage_upgrade", in: repo)
        try repo.upsertScriptStatusCard(card, at: start)
        #expect(try repo.loadScriptStatusCards(at: start) == [card])
        #expect(try repo.loadUsageSamples() == existingUsage)
    }

    @Test
    func enforcesCapacityAndFreesExpiredSlotsWithoutEvictingOtherCards() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let expiring = ScriptStatusCard(id: "expiring", title: "Temporary", value: "pending", expiresAt: start.addingTimeInterval(1))
        try repo.upsertScriptStatusCard(expiring, at: start)
        for id in 1..<ScriptStatusCard.maximumCount {
            try repo.upsertScriptStatusCard(ScriptStatusCard(id: "slot-\(id)", title: "Status", value: "pending"), at: start)
        }
        let added = ScriptStatusCard(id: "new", title: "New card", value: "3")
        #expect(throws: AIStateRepositoryError.self) { try repo.upsertScriptStatusCard(added, at: start) }
        let replacement = ScriptStatusCard(id: "slot-1", title: "Status", value: "success")
        try repo.upsertScriptStatusCard(replacement, at: start)
        #expect(try repo.loadScriptStatusCards(at: start).contains(replacement))

        let afterExpiry = start.addingTimeInterval(1)
        try repo.upsertScriptStatusCard(added, at: afterExpiry)
        let cards = try repo.loadScriptStatusCards(at: afterExpiry)
        #expect(cards.count == ScriptStatusCard.maximumCount)
        #expect(cards.contains(added))
        #expect(!cards.contains(expiring))
    }

    @Test
    func rejectsDirectAndPersistedUntrustedActionsWithoutHidingOtherCards() throws {
        let repo = repository()
        defer { try? FileManager.default.removeItem(at: repo.directoryURL) }
        let healthy = ScriptStatusCard(id: "healthy", title: "PR", value: "Success")
        let dangerous = ScriptStatusCard(id: "unsafe", title: "PR", value: "Success", action: .openHTTPS("file:///tmp/test"))
        #expect(throws: AIStateRepositoryError.corruptedState) { try repo.upsertScriptStatusCard(dangerous, at: start) }
        try repo.upsertScriptStatusCard(healthy, at: start)
        try runSQL("""
        INSERT INTO script_status_cards(id, payload) VALUES
            ('malformed', CAST('{' AS BLOB)),
            ('oversize', zeroblob(10000)),
            ('unsafe', CAST('{"id":"unsafe","title":"PR","value":"Success","action":{"openHTTPS":{"_0":"file:///tmp/test"}}}' AS BLOB)),
            ('wrong-id', CAST('{"id":"other","title":"PR","value":"Success"}' AS BLOB))
        """, in: repo)
        #expect(try repo.loadScriptStatusCards(at: start) == [healthy])
        #expect(try repo.load().tasks.isEmpty)
    }

    @Test(arguments: ["", "-wal", "-shm", "-journal"])
    func blocksSymlinkedSQLiteFilesBeforeChangingTheirTargets(_ suffix: String) throws {
        let repo = repository()
        let files = FileManager.default
        let target = repo.directoryURL.appendingPathComponent("test-target")
        defer { try? files.removeItem(at: repo.directoryURL) }
        try files.createDirectory(at: repo.directoryURL, withIntermediateDirectories: true)
        let bytes = Data("fixture".utf8)
        try bytes.write(to: target)
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: target.path)
        try files.createSymbolicLink(atPath: repo.databaseURL.path + suffix, withDestinationPath: target.path)

        #expect(throws: AIStateRepositoryError.self) { try repo.loadScriptStatusCards(at: start) }
        #expect(try Data(contentsOf: target) == bytes)
        #expect(try (files.attributesOfItem(atPath: target.path)[.posixPermissions] as? NSNumber)?.intValue == 0o644)
    }

    @Test
    func keepsStoragePrivateAndRejectsWritableOrLinkedStorage() throws {
        let repo = repository()
        let files = FileManager.default
        defer { try? files.removeItem(at: repo.directoryURL) }
        _ = try repo.loadScriptStatusCards(at: start)
        #expect(try (files.attributesOfItem(atPath: repo.directoryURL.path)[.posixPermissions] as? NSNumber)?.intValue == 0o700)
        #expect(try (files.attributesOfItem(atPath: repo.databaseURL.path)[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        try files.setAttributes([.posixPermissions: 0o666], ofItemAtPath: repo.databaseURL.path)
        #expect(throws: AIStateRepositoryError.self) { try repo.loadScriptStatusCards(at: start) }
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: repo.databaseURL.path)
        try files.linkItem(at: repo.databaseURL, to: repo.directoryURL.appendingPathComponent("hard-link"))
        #expect(throws: AIStateRepositoryError.self) { try repo.loadScriptStatusCards(at: start) }
    }

    @Test
    func toleratesConcurrentlyUnlinkedSidecarWhileRejectingHardlinksAndUnlinkedPrimaryDatabase() throws {
        let repo = repository()
        let files = FileManager.default
        defer { try? files.removeItem(at: repo.directoryURL) }
        try files.createDirectory(at: repo.directoryURL, withIntermediateDirectories: true,
                                  attributes: [.posixPermissions: 0o700])

        let journalURL = URL(fileURLWithPath: repo.databaseURL.path + "-journal")
        try Data("journal".utf8).write(to: journalURL)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: journalURL.path)
        try AIStateDatabase.protectStoragePath(journalURL.path, beforeFstat: {
            try? files.removeItem(at: journalURL)
        })

        try Data("shared".utf8).write(to: journalURL)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: journalURL.path)
        let hardLink = repo.directoryURL.appendingPathComponent("journal-hard-link")
        try files.linkItem(at: journalURL, to: hardLink)
        #expect(throws: CocoaError.self) {
            try AIStateDatabase.protectStoragePath(journalURL.path)
        }
        try files.removeItem(at: hardLink)
        try files.removeItem(at: journalURL)

        try Data("db".utf8).write(to: repo.databaseURL)
        try files.setAttributes([.posixPermissions: 0o600], ofItemAtPath: repo.databaseURL.path)
        #expect(throws: CocoaError.self) {
            try AIStateDatabase.protectStoragePath(repo.databaseURL.path, create: true, beforeFstat: {
                try? files.removeItem(at: repo.databaseURL)
            })
        }
    }

    private func repository() -> AIStateRepository {
        AIStateRepository(directoryURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-script-status-\(UUID().uuidString)", isDirectory: true))
    }

    private func withSQLiteConnection(for repository: AIStateRepository, create: Bool = false, body: (OpaquePointer) throws -> Void) throws {
        var database: OpaquePointer?
        defer { sqlite3_close(database) }
        let flags = SQLITE_OPEN_READWRITE | (create ? SQLITE_OPEN_CREATE : 0)
        try #require(sqlite3_open_v2(repository.databaseURL.path, &database, flags, nil) == SQLITE_OK)
        try body(#require(database))
    }

    private func runSQL(_ sql: String, in repository: AIStateRepository) throws {
        try withSQLiteConnection(for: repository) { database in
            try #require(sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK)
        }
    }
}
