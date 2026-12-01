import Foundation
import Testing
import ZislaCore
@testable import ZislaKit

struct RakazoUsageDetectorTests {
    @Test @MainActor
    func defaultUsageMonitorCanReadRakazo() {
        #expect(AIStateMonitor.defaultUsageDetectors().contains { $0 is RakazoUsageDetector })
    }

    @Test @MainActor
    func backfillsOriginalDatesAndModelsWithoutReplayingAfterRestartOrClear() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        fixture.pages = [try jsonLines([
            row("a", timestamp: 1_795_564_800, input: 150, output: 32, model: "first-model"),
            row("b", timestamp: 1_795_737_600, input: 70, output: 11, model: "second-model"),
        ])]
        let state = fixture.home.appendingPathComponent("state")
        let repository = AIStateRepository(directoryURL: state)
        func reload() {
            let monitor = AIStateMonitor(directoryURL: state, activityDetectors: [],
                                         usageDetectors: [fixture.detector()])
            monitor.reload()
        }
        reload()
        let history = try repository.loadUsageHistory()
        #expect(history.usageSamples.map(\.provider) == [.pi, .pi])
        #expect(history.usageSamples.map(\.timestamp) == [1_795_564_800.0, 1_795_737_600.0].map {
            Calendar.current.startOfDay(for: Date(timeIntervalSince1970: $0))
        })
        #expect(history.usageSamples.map(\.totalTokens) == [182, 81])
        #expect(history.modelUsageSamples.map(\.model) == ["first-model", "second-model"])
        reload()
        #expect(try repository.loadUsageHistory() == history)
        try repository.clearUsageHistory()
        reload()
        #expect(try repository.loadUsageHistory() == AIUsageHistory())
    }

    @Test
    func paginatesWithoutDroppingUsageAndUsesOnlyReadOnlyMetadataQueries() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let first = (0..<512).map { row(String(format: "%04d", $0), input: 1) }
        fixture.pages = [try jsonLines(first), try jsonLines([row("0512", input: 7)])]
        let samples = try fixture.detector().usageSamples()
        #expect(samples.count == 513)
        #expect(samples.reduce(0) { $0 + $1.totalTokens } == 519)
        #expect(Set(samples.compactMap(\.sourceID)).count == 513)
        #expect(fixture.queries.count == 2)
        let query = try #require(fixture.queries.first)
        #expect(query.contains("BEGIN READ ONLY;"))
        #expect(query.contains("statement_timeout = '3s'"))
        #expect(query.contains("lock_timeout = '500ms'"))
        #expect(query.contains("COALESCE(\"cacheReadTokens\", 0)"))
        #expect(query.contains("COALESCE(\"cacheWriteTokens\", 0)"))
        #expect(!query.contains("cacheWrite1hTokens"))
        #expect(!query.contains("reasoningTokens"))
        #expect(!query.contains("costSource"))
        #expect(query.contains("LIMIT 512"))
        #expect(fixture.queries[1].contains("\"id\" COLLATE \"C\" > '0511'"))
        #expect(!query.contains("SELECT *"))
        #expect(!query.contains("messages"))
        #expect(!query.contains("secrets"))
        #expect(fixture.arguments.allSatisfy {
            $0 == ["system", "status", "--format", "json"] || $0 == ["list", "--quiet"]
                || $0 == ["exec", "--interactive", "rakazo-postgres", "psql", "-X", "-qAt",
                          "-v", "ON_ERROR_STOP=1", "-U", "rakazo", "-d", "rakazo"]
        })
    }

    @Test
    func escapesUntrustedCursorWithoutExecutingSQLOrShellFragments() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let cursor = "zz'; SELECT pg_sleep(60); -- $(touch /tmp/unwanted)"
        let first = (0..<511).map { row(String(format: "%04d", $0), input: 1) } + [row(cursor, input: 1)]
        fixture.pages = [try jsonLines(first), Data()]
        #expect(try fixture.detector().usageSamples().count == 512)
        #expect(fixture.queries.last?.contains("\"id\" COLLATE \"C\" > 'zz''; SELECT pg_sleep(60); -- $(touch /tmp/unwanted)'") == true)
        #expect(fixture.arguments.allSatisfy { !$0.contains(where: { $0.contains("pg_sleep") || $0.contains("touch") }) })
    }

    @Test(arguments: ["missing", "untrusted", "unavailable", "stopped", "wrong-root", "no-database"])
    func doesNotQueryUnavailableOrUntrustedRuntime(mode: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        switch mode {
        case "missing": try FileManager.default.removeItem(at: fixture.runtime.deletingLastPathComponent().deletingLastPathComponent())
        case "untrusted": fixture.trust = false
        case "unavailable": fixture.systemExit = 1
        case "stopped": fixture.systemState = "stopped"
        case "wrong-root": fixture.appRoot = fixture.home.appendingPathComponent("other-vm").path
        case "no-database": fixture.containers = "other-postgres\n"
        default: break
        }
        #expect(try fixture.detector().usageSamples().isEmpty)
        #expect(fixture.queries.isEmpty)
    }

    @Test
    func defaultSignatureValidationRejectsAnUnsignedRuntimeWithoutLaunchingIt() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let detector = RakazoUsageDetector(home: fixture.home, command: fixture.run)
        #expect(try detector.usageSamples().isEmpty)
        #expect(fixture.arguments.isEmpty)
    }

    @Test(arguments: [false, true])
    func matchesRuntimeDirectoryWithOrWithoutTrailingSlash(trailingSlash: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        if !trailingSlash { fixture.appRoot.removeLast() }
        fixture.pages = [try jsonLines([row("a", input: 2)])]
        #expect(try fixture.detector().usageSamples().map(\.totalTokens) == [2])
    }

    @Test(arguments: ["timeout", "exit", "truncated", "negative", "bad-date", "duplicate", "oversized", "complete-prefix"])
    func rejectsIncompleteQueryWithoutPartialPersistenceAndCanRecover(mode: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        let fullPage = try jsonLines((0..<512).map { row(String(format: "%04d", $0), input: 1) })
        fixture.pages = [fullPage, try jsonLines([row("0512", input: 7)])]
        switch mode {
        case "timeout": fixture.queryTimeoutAt = 1
        case "exit": fixture.queryFailureAt = 1
        case "truncated": fixture.pages[1] = Data("{\"id\":\"0512\"".utf8)
        case "negative": fixture.pages[1] = try jsonLines([row("0512", input: -1)])
        case "bad-date": fixture.pages[1] = try jsonLines([row("0512", timestamp: 0, input: 7)])
        case "duplicate": fixture.pages[1] = try jsonLines([row("0511", input: 7)])
        case "oversized": fixture.pages[1] = Data(repeating: 32, count: 1_024 * 1_024)
        case "complete-prefix":
            var line = try jsonLines([row("0512", input: 7)])
            line.insert(contentsOf: Data(repeating: 32, count: 1_024 * 1_024 - line.count), at: line.count - 1)
            fixture.pages[1] = line
        default: break
        }
        let repository = AIStateRepository(directoryURL: fixture.home.appendingPathComponent("state"))
        let detector = fixture.detector()
        #expect(throws: (any Error).self) {
            _ = try repository.recordDetectedUsage(detector.usageSamples())
        }
        #expect(try repository.loadUsageHistory() == AIUsageHistory())
        fixture.queryFailureAt = nil
        fixture.queryTimeoutAt = nil
        fixture.pages[1] = try jsonLines([row("0512", input: 7)])
        _ = try repository.recordDetectedUsage(detector.usageSamples())
        #expect(try repository.loadUsageHistory().usageSamples.map(\.totalTokens) == [519])
    }

    @Test
    func acceptsEmptyHistoryAndRejectsSeededMalformedRows() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        #expect(try fixture.detector().usageSamples().isEmpty)
        fixture.pages = [try jsonLines([row("a", input: 0)])]
        #expect(try fixture.detector().usageSamples().isEmpty)
        var seed: UInt64 = 0x72616B617A6F
        for _ in 0..<32 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            var malformed = row("a", input: 2)
            let fields = ["id", "timestamp", "input", "output", "model"]
            let key = fields[Int(seed % UInt64(fields.count))]
            malformed[key] = ["unexpected": true]
            fixture.pages = [try jsonLines([malformed])]
            #expect(throws: (any Error).self) { _ = try fixture.detector().usageSamples() }
        }
    }

    @Test(arguments: ["time", "pages"])
    func stopsWholeHistoryScansAtTheirResourceBudgetWithoutPartialPersistence(budget: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        fixture.repeatFullPages = true
        if budget == "time" { fixture.advanceTimeBy = 30 }
        let repository = AIStateRepository(directoryURL: fixture.home.appendingPathComponent("state"))
        #expect(throws: (any Error).self) {
            _ = try repository.recordDetectedUsage(fixture.detector().usageSamples())
        }
        #expect(fixture.queries.count == (budget == "time" ? 1 : 256))
        #expect(try repository.loadUsageHistory() == AIUsageHistory())
    }

    private func row(_ id: String, timestamp: Double = 1_795_564_800, input: Int, output: Int = 0,
                     model: String = "fixture-model") -> [String: Any] {
        ["id": id, "timestamp": timestamp, "input": input, "output": output, "model": model]
    }

    private func jsonLines(_ rows: [[String: Any]]) throws -> Data {
        try rows.reduce(into: Data()) { data, row in
            data.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
            data.append(10)
        }
    }

    private final class Fixture {
        let home: URL
        let runtime: URL
        var trust = true
        var systemState = "running"
        var systemExit: Int32 = 0
        var appRoot: String
        var containers = "rakazo-postgres\n"
        var pages: [Data] = [Data()]
        var queryFailureAt: Int?
        var queryTimeoutAt: Int?
        var queries: [String] = []
        var arguments: [[String]] = []
        var repeatFullPages = false
        var advanceTimeBy: TimeInterval = 0
        private var now: TimeInterval = 0
        private var page = 0

        init() throws {
            home = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-rakazo-\(UUID().uuidString)")
            let stack = home.appendingPathComponent("Library/Application Support/Rakazo/stack")
            appRoot = stack.appendingPathComponent("vm").path + "/"
            runtime = stack.appendingPathComponent("runtime/container-1.7.1/bin/container")
            try FileManager.default.createDirectory(at: runtime.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("fixture executable\n".utf8).write(to: runtime)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: runtime.path)
        }

        func remove() { try? FileManager.default.removeItem(at: home) }

        func detector() -> RakazoUsageDetector {
            RakazoUsageDetector(home: home, trustedRuntime: { _ in self.trust }, uptime: { self.now }, command: run)
        }

        func run(_ executable: URL, _ args: [String], _ input: Data?) throws -> AIAgentProcessOutput {
            #expect(executable.resolvingSymlinksInPath() == runtime.resolvingSymlinksInPath())
            arguments.append(args)
            if args.first == "system" {
                page = 0
                let data = try JSONSerialization.data(withJSONObject: ["status": systemState, "paths": ["appRoot": appRoot]])
                return .init(status: systemExit, standardOutput: data, standardError: "", didTimeout: false)
            }
            if args.first == "list" {
                return .init(status: 0, standardOutput: Data(containers.utf8), standardError: "", didTimeout: false)
            }
            let sql = String(decoding: try #require(input), as: UTF8.self)
            queries.append(sql)
            let index = page
            page += 1
            now += advanceTimeBy
            if repeatFullPages {
                let rows = (0..<512).map {
                    ["id": String(format: "%08d", index * 512 + $0), "timestamp": 1_795_564_800,
                     "input": 1, "output": 0, "model": "fixture-model"] as [String: Any]
                }
                let data = try rows.reduce(into: Data()) { data, row in
                    data.append(try JSONSerialization.data(withJSONObject: row, options: [.sortedKeys]))
                    data.append(10)
                }
                return .init(status: 0, standardOutput: data, standardError: "", didTimeout: false)
            }
            return .init(status: index == queryFailureAt ? 1 : 0,
                         standardOutput: pages[min(index, pages.count - 1)],
                         standardError: "fake-secret must not escape", didTimeout: index == queryTimeoutAt)
        }
    }
}
