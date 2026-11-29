import Foundation
import SQLite3
import Testing
import ZislaCore
@testable import ZislaKit

struct AntigravityUsageDetectorTests {
    private let firstDay: UInt64 = 1_795_564_800
    private let secondDay: UInt64 = 1_795_737_600

    @Test @MainActor
    func defaultUsageDetectorsIncludeAntigravity() {
        #expect(AIStateMonitor.defaultUsageDetectors().contains { $0 is AntigravityUsageDetector })
    }

    @Test @MainActor
    func backfillsUsageOnOriginalDatesAndDeduplicatesReplays() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let desktop = try conversation(home: home, client: "antigravity")
        let ide = try conversation(home: home, client: "antigravity-ide")
        let cli = try conversation(home: home, client: "antigravity-cli")

        let desktopUsage = integer(2, 70) + integer(3, 32) + integer(4, 5) + integer(5, 25)
            + integer(9, 12) + integer(10, 20) + field(11, Array("desktop-response".utf8))
        let original = generation(usage: desktopUsage, step: 0, model: "gemini-pro")
        try withDatabase(at: desktop) { db in
            try execute("INSERT INTO steps (idx, metadata) VALUES (0, \(blob(timestamp(1, firstDay))))", in: db)
            try execute("INSERT INTO gen_metadata VALUES (4, \(blob(original))), (8, \(blob(original)))", in: db)
        }
        let ideUsage = integer(2, 22) + integer(9, 2) + integer(10, 6)
        try withDatabase(at: ide) { db in
            let data = generation(usage: ideUsage, seconds: secondDay, displayName: "IDE Model")
            try execute("INSERT INTO gen_metadata VALUES (4, \(blob(data)))", in: db)
        }
        let cliUsage = integer(2, 9) + integer(3, 3)
        try withDatabase(at: cli) { db in
            let data = generation(usage: cliUsage, seconds: secondDay)
            try execute("INSERT INTO gen_metadata VALUES (0, \(blob(data)))", in: db)
        }

        let directory = home.appendingPathComponent("zisla-state", isDirectory: true)
        let repository = AIStateRepository(directoryURL: directory)
        func reload() {
            let monitor = AIStateMonitor(
                directoryURL: directory,
                activityDetectors: [],
                usageDetectors: [AntigravityUsageDetector(home: home)]
            )
            monitor.reload()
        }
        reload()

        let history = try repository.loadUsageHistory()
        let expectedDates = [firstDay, secondDay].map {
            Calendar.current.startOfDay(for: Date(timeIntervalSince1970: Double($0)))
        }
        #expect(history.usageSamples.map(\.timestamp) == expectedDates)
        #expect(history.usageSamples.map(\.inputTokens) == [100, 31])
        #expect(history.usageSamples.map(\.outputTokens) == [32, 11])
        let attributed = history.modelUsageSamples.filter { $0.provider == .antigravity }
        #expect(attributed.count == 3)
        #expect(attributed.first { $0.model == "gemini-pro" }?.totalTokens == 132)
        #expect(attributed.first { $0.model == "IDE Model" }?.totalTokens == 30)

        reload()
        #expect(try repository.loadUsageHistory() == history)
        try repository.clearUsageHistory()
        reload()
        #expect(try repository.loadUsageHistory() == AIUsageHistory())
    }

    @Test
    func importsCompletedStepUsageOnceAcrossBothTables() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = try conversation(home: home, client: "antigravity")
        let detector = AntigravityUsageDetector(home: home)
        let firstUsage = integer(1, 42) + integer(2, 40) + field(11, Array("first-response".utf8))
        let stepUsage = integer(1, 42) + integer(2, 50) + integer(5, 15) + integer(3, 6)
            + field(11, Array("step-only-response".utf8))
        try withDatabase(at: file) { db in
            let datedGeneration = generation(usage: firstUsage, seconds: firstDay, model: "fixture-model")
            let duplicate = timestamp(1, firstDay) + field(9, firstUsage + integer(5, 99))
            let step = timestamp(1, secondDay) + field(9, stepUsage)
            let unfinished = timestamp(1, secondDay) + field(9, integer(2, 900) + field(11, Array("running".utf8)))
            let unidentified = timestamp(1, secondDay) + field(9, integer(2, 800))
            try execute("""
            INSERT INTO gen_metadata VALUES (0, \(blob(datedGeneration)));
            INSERT INTO steps (idx, status, metadata) VALUES
                (0, 3, \(blob(duplicate))), (1, 3, \(blob(step))), (2, 3, \(blob(step))),
                (3, 2, \(blob(unfinished))), (4, 3, \(blob(unidentified)));
            """, in: db)
        }

        let samples = try detector.usageSamples()
        #expect(samples.map(\.totalTokens) == [40, 71])
        let imported = try #require(samples.last)
        #expect(imported.model == "fixture-model")
        #expect(imported.timestamp == Date(timeIntervalSince1970: Double(secondDay)))

        try withDatabase(at: file) { db in
            let generationCopy = generation(usage: stepUsage, seconds: secondDay, model: "fixture-model")
            try execute("INSERT INTO gen_metadata VALUES (1, \(blob(generationCopy)));", in: db)
        }
        #expect(try detector.usageSamples() == samples)
    }

    @Test
    func keepsUnidentifiedGenerationFromReplayingAStepCopy() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = try conversation(home: home, client: "antigravity")
        let usage = integer(2, 35)
        let oldGeneration = generation(usage: usage, seconds: firstDay)
        let stepCopy = timestamp(1, firstDay) + field(9, usage + field(11, Array("step-response".utf8)))
        try withDatabase(at: file) { db in
            try execute("""
            INSERT INTO gen_metadata VALUES (0, \(blob(oldGeneration)));
            INSERT INTO steps (idx, status, metadata) VALUES (0, 3, \(blob(stepCopy)));
            """, in: db)
        }

        #expect(try AntigravityUsageDetector(home: home).usageSamples().map(\.totalTokens) == [35])
    }

    @Test
    func readsCheckpointedWALConversationWithoutSidecars() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = try conversation(home: home, client: "antigravity")
        try withDatabase(at: file) { writer in
            let data = generation(usage: integer(2, 31), seconds: firstDay, model: "historical-model")
            try execute("""
            PRAGMA journal_mode=WAL;
            INSERT INTO gen_metadata VALUES (0, \(blob(data)));
            PRAGMA wal_checkpoint(TRUNCATE);
            """, in: writer)
        }
        let directory = file.deletingLastPathComponent()
        let sidecars = ["-wal", "-shm"].map { file.path + $0 }
        for sidecar in sidecars where FileManager.default.fileExists(atPath: sidecar) {
            try FileManager.default.removeItem(atPath: sidecar)
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path) }

        let samples = try AntigravityUsageDetector(home: home).usageSamples()
        #expect(samples.map(\.model) == ["historical-model"])
        #expect(samples.map(\.inputTokens) == [31])
        #expect(sidecars.allSatisfy { !FileManager.default.fileExists(atPath: $0) })
    }

    @Test
    func doesNotReadCheckpointWhileAnUnusableWALHasCommittedRows() throws {
        let root = temporaryHome()
        defer { try? FileManager.default.removeItem(at: root) }
        let file = try conversation(home: root.appendingPathComponent("source"), client: "antigravity")
        let home = root.appendingPathComponent("reader")
        let directory = home.appendingPathComponent(".gemini/antigravity/conversations")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let copy = directory.appendingPathComponent(file.lastPathComponent)

        try withDatabase(at: file) { writer in
            let checkpointed = generation(usage: integer(2, 31), seconds: firstDay)
            let committed = generation(usage: integer(2, 42), seconds: secondDay)
            try execute("""
            INSERT INTO gen_metadata VALUES (0, \(blob(checkpointed)));
            PRAGMA journal_mode=WAL;
            PRAGMA wal_autocheckpoint=0;
            INSERT INTO gen_metadata VALUES (1, \(blob(committed)));
            """, in: writer)
            try FileManager.default.copyItem(at: file, to: copy)
            try FileManager.default.copyItem(atPath: file.path + "-wal", toPath: copy.path + "-wal")
        }
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
        defer { try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: directory.path) }

        #expect(try AntigravityUsageDetector(home: home).usageSamples().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: copy.path + "-shm"))
    }

    @Test
    func readsCommittedWALRowsAndRetriesBusyConversations() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let file = try conversation(home: home, client: "antigravity")
        let detector = AntigravityUsageDetector(home: home)
        let data = generation(usage: integer(2, 30), seconds: firstDay)

        try withDatabase(at: file) { writer in
            try execute("PRAGMA journal_mode=WAL; BEGIN IMMEDIATE", in: writer)
            try execute("INSERT INTO gen_metadata VALUES (0, \(blob(data)))", in: writer)
            #expect(try detector.usageSamples().isEmpty)
            try execute("COMMIT", in: writer)
            let sample = try #require(detector.usageSamples().first)
            #expect(sample.inputTokens == 30)
        }

        try withDatabase(at: file) { writer in
            try execute("PRAGMA journal_mode=DELETE; BEGIN EXCLUSIVE", in: writer)
            #expect(try detector.usageSamples().isEmpty)
            try execute("COMMIT", in: writer)
            #expect(try detector.usageSamples().map(\.inputTokens) == [30])
        }
    }

    @Test
    func skipsUndatedMalformedAndUnrelatedFilesWithoutDroppingValidUsage() throws {
        let home = temporaryHome()
        defer { try? FileManager.default.removeItem(at: home) }
        let detector = AntigravityUsageDetector(home: home)
        #expect(try detector.usageSamples().isEmpty)
        let file = try conversation(home: home, client: "antigravity")
        let valid = generation(usage: integer(2, 7), seconds: firstDay)

        try withDatabase(at: file) { db in
            for (idx, end) in valid.indices.enumerated() {
                let truncated = Array(valid.prefix(end))
                try execute("INSERT INTO gen_metadata VALUES (\(idx), \(blob(truncated)))", in: db)
            }
            let undated = generation(usage: integer(2, 100), step: 10)
            let empty = generation(usage: [], seconds: firstDay)
            let overflow: [UInt8] = [0x0A] + Array(repeating: 0xFF, count: 10)
            let oversizedFieldLength = 16 * 1_024 * 1_024
            let oversizedPrefix = valid + varint((50 << 3) | 2) + varint(UInt64(oversizedFieldLength))
            try execute("""
            INSERT INTO gen_metadata VALUES
                (100, \(blob(undated))), (101, \(blob(empty))), (102, \(blob(overflow))),
                (103, CAST(\(blob(oversizedPrefix)) || zeroblob(\(oversizedFieldLength)) AS BLOB)),
                (104, \(blob(valid)));
            """, in: db)
        }
        let directory = file.deletingLastPathComponent()
        try Data("malformed SQLite".utf8).write(to: directory.appendingPathComponent(UUID().uuidString + ".db"))
        try FileManager.default.copyItem(at: file, to: directory.appendingPathComponent("unrelated.db"))
        try FileManager.default.createSymbolicLink(
            at: directory.appendingPathComponent(UUID().uuidString + ".db"), withDestinationURL: file
        )

        let samples = try detector.usageSamples()
        #expect(samples.count == 1)
        #expect(samples.first?.inputTokens == 7)
        #expect(samples.first?.timestamp == Date(timeIntervalSince1970: Double(firstDay)))
    }

    private func generation(
        usage: [UInt8], seconds: UInt64? = nil, step: UInt64? = nil, model: String? = nil, displayName: String? = nil
    ) -> [UInt8] {
        var chat = field(1, Array("fixture prompt".utf8)) + field(4, usage)
        chat += [0x2D, 0, 0, 0, 0] // The model cost is a fixed32 field.
        if let seconds { chat += field(9, timestamp(4, seconds)) }
        if let model { chat += field(19, Array(model.utf8)) }
        if let displayName { chat += field(21, Array(displayName.utf8)) }
        return field(1, chat) + (step.map { field(2, varint($0)) } ?? [])
    }

    private func timestamp(_ tag: UInt64, _ seconds: UInt64) -> [UInt8] {
        field(tag, integer(1, seconds))
    }

    private func field(_ tag: UInt64, _ bytes: [UInt8]) -> [UInt8] {
        varint((tag << 3) | 2) + varint(UInt64(bytes.count)) + bytes
    }

    private func integer(_ tag: UInt64, _ value: UInt64) -> [UInt8] {
        varint(tag << 3) + varint(value)
    }

    private func varint(_ value: UInt64) -> [UInt8] {
        var remainder = value
        var bytes: [UInt8] = []
        while remainder >= 128 {
            bytes.append(UInt8(remainder & 0x7F) | 0x80)
            remainder >>= 7
        }
        return bytes + [UInt8(remainder)]
    }

    private func blob(_ bytes: [UInt8]) -> String {
        "X'\(bytes.map { String(format: "%02x", $0) }.joined())'"
    }

    private func temporaryHome() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("Zisla-antigravity-\(UUID().uuidString)", isDirectory: true)
    }

    private func conversation(home: URL, client: String) throws -> URL {
        let directory = home.appendingPathComponent(".gemini/\(client)/conversations", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appendingPathComponent(UUID().uuidString + ".db")
        try withDatabase(at: file) { db in
            try execute("""
            CREATE TABLE gen_metadata (idx INTEGER PRIMARY KEY, data BLOB);
            CREATE TABLE steps (idx INTEGER PRIMARY KEY, metadata BLOB, status INTEGER NOT NULL DEFAULT 3);
            """, in: db)
        }
        return file
    }

    private func withDatabase(at file: URL, _ body: (OpaquePointer) throws -> Void) throws {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        try #require(sqlite3_open(file.path, &db) == SQLITE_OK)
        try body(#require(db))
    }

    private func execute(_ sql: String, in db: OpaquePointer) throws {
        try #require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, "\(String(cString: sqlite3_errmsg(db)))")
    }
}
