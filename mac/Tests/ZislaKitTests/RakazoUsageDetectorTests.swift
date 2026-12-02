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
    func importsOfflineHistoryOncePerVolumeVersionAndRestoresStoppedState() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        fixture.pages = [try jsonLines([row("a", input: 12, output: 3)])]
        let detector = fixture.detector()

        let original = try detector.usageSamples()
        #expect(original.map(\.totalTokens) == [15])
        #expect(fixture.databaseState == "stopped")
        #expect(fixture.arguments.filter { $0.first == "start" }.count == 1)
        #expect(try detector.usageSamples() == original)
        #expect(fixture.arguments.filter { $0.first == "start" }.count == 1)

        try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_795_000_200)],
                                              ofItemAtPath: fixture.volume.path)
        #expect(try detector.usageSamples().map(\.totalTokens) == [15])
        #expect(fixture.arguments.filter { $0.first == "start" }.count == 2)
        #expect(fixture.databaseState == "stopped")
    }

    @Test
    func failedOfflineReadRestoresDatabaseAndCanRetry() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        fixture.pages = [try jsonLines([row("a", input: 9)])]
        fixture.queryFailureAt = 0
        let detector = fixture.detector()

        #expect(throws: (any Error).self) { _ = try detector.usageSamples() }
        #expect(fixture.databaseState == "stopped")
        fixture.queryFailureAt = nil
        #expect(try detector.usageSamples().map(\.totalTokens) == [9])
        #expect(fixture.arguments.filter { $0.first == "start" }.count == 2)
    }

    @Test(arguments: ["desktop", "wrong-port", "wrong-image", "wrong-volume", "uninitialized"])
    func refusesToStartAnythingOtherThanTheKnownLocalDatabase(mode: String) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        if mode != "uninitialized" { try fixture.prepareOfflineVolume() }
        fixture.containers = ""
        switch mode {
        case "desktop": fixture.desktopRunning = true
        case "wrong-port": fixture.portAddress = "0.0.0.0"
        case "wrong-image": fixture.image = "example.invalid/postgres:latest"
        case "wrong-volume": fixture.mountSource = fixture.home.appendingPathComponent("other.img").path
        default: break
        }
        #expect(try fixture.detector().usageSamples().isEmpty)
        #expect(!fixture.arguments.contains { $0.first == "start" || $0.first == "bootstrap" })
        #expect(fixture.queries.isEmpty)
    }

    @Test(arguments: [false, true])
    func coldStackCanStartWithoutTakingOverAnotherNamespace(namespaceRace: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        fixture.systemState = "unregistered"
        fixture.systemExit = 1
        fixture.namespaceRace = namespaceRace
        fixture.pages = [try jsonLines([row("a", input: 4)])]

        #expect(try fixture.detector().usageSamples().map(\.totalTokens) == (namespaceRace ? [] : [4]))
        #expect(fixture.bootstrappedPlist != nil)
        let plist = try #require(fixture.bootstrappedPlist)
        let apiserver = fixture.runtime.deletingLastPathComponent().appendingPathComponent("container-apiserver")
        let arguments = try #require(plist["ProgramArguments"] as? [String])
        #expect(Array(arguments.dropFirst()) == ["start"])
        let programPath = try #require(arguments.first)
        let launched = try #require(realpath(programPath, nil))
        defer { free(launched) }
        let expected = try #require(realpath(apiserver.path, nil))
        defer { free(expected) }
        #expect(String(cString: launched) == String(cString: expected))
        #expect(plist["Label"] as? String == "com.apple.container.apiserver")
        #expect(!FileManager.default.fileExists(atPath: try #require(fixture.bootstrapFile).path))
        #expect(fixture.arguments.contains { $0.first == "start" } == !namespaceRace)
        #expect(!fixture.arguments.contains { $0.first == "bootout" || $0.contains("pull") })
    }

    @Test(arguments: [false, true])
    func leavesAnAdoptedDatabaseRunning(desktopActive: Bool) throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        fixture.pages = [try jsonLines([row("a", input: 6)])]
        fixture.onRead = {
            if desktopActive {
                fixture.desktopRunning = true
            } else {
                fixture.databaseGeneration = "replacement"
            }
        }

        #expect(try fixture.detector().usageSamples().map(\.totalTokens) == [6])
        #expect(fixture.databaseState == "running")
        #expect(!fixture.arguments.contains { $0.first == "stop" })
        fixture.onRead = nil
    }

    @Test
    func failedStartDoesNotStopAConcurrentOwner() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        fixture.startExit = 1

        #expect(throws: (any Error).self) { _ = try fixture.detector().usageSamples() }
        #expect(fixture.databaseState == "running")
        #expect(!fixture.arguments.contains { $0.first == "stop" })
        #expect(fixture.queries.isEmpty)
    }

    @Test
    func sharedLockStopsAnotherReaderFromStartingTheSameDatabase() throws {
        let fixture = try Fixture()
        defer { fixture.remove() }
        try fixture.prepareOfflineVolume()
        let lock = fixture.home.appendingPathComponent("Library/Caches/dev.wzz.zisla/rakazo-usage.lock")
        try FileManager.default.createDirectory(at: lock.deletingLastPathComponent(), withIntermediateDirectories: true)
        let owner = open(lock.path, O_RDWR | O_CREAT, 0o600)
        try #require(owner >= 0)
        defer { close(owner) }
        try #require(flock(owner, LOCK_EX | LOCK_NB) == 0)

        #expect(try fixture.detector().usageSamples().isEmpty)
        #expect(!fixture.arguments.contains { $0.first == "start" })
        #expect(fixture.queries.isEmpty)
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
        let volume: URL
        var trust = true
        var systemState = "running"
        var systemExit: Int32 = 0
        var appRoot: String
        var containers = "rakazo-postgres\n"
        var databaseState = "stopped"
        var databaseGeneration = "previous"
        var desktopRunning = false
        var namespaceRace = false
        var portAddress = "127.0.0.1"
        var image = "docker.io/library/postgres@sha256:e17e86066e5ef83e0952a9347f5c792b7ece00972e2aa787a6986f471b3dd3d5"
        var mountSource: String
        var startExit: Int32 = 0
        var bootstrappedPlist: [String: Any]?
        var bootstrapFile: URL?
        var onRead: (() -> Void)?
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
            volume = stack.appendingPathComponent("vm/volumes/rakazo-postgres/volume.img")
            mountSource = volume.path
            try FileManager.default.createDirectory(at: runtime.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("fixture executable\n".utf8).write(to: runtime)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: runtime.path)
        }

        func remove() { try? FileManager.default.removeItem(at: home) }

        func prepareOfflineVolume() throws {
            let stack = volume.deletingLastPathComponent().deletingLastPathComponent()
                .deletingLastPathComponent().deletingLastPathComponent()
            try FileManager.default.createDirectory(at: volume.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("fixture disk".utf8).write(to: volume)
            try FileManager.default.setAttributes([.modificationDate: Date(timeIntervalSince1970: 1_795_000_100)],
                                                  ofItemAtPath: volume.path)
            try Data(#"{"postgres":58876,"database":"ours"}"#.utf8).write(to: stack.appendingPathComponent(".native-ports"))
            let launchState = stack.appendingPathComponent("vm/apiserver")
            try FileManager.default.createDirectory(at: launchState, withIntermediateDirectories: true)
            try Data().write(to: launchState.appendingPathComponent("apiserver.plist"))
            let sibling = runtime.deletingLastPathComponent().appendingPathComponent("container-apiserver")
            try Data().write(to: sibling)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: sibling.path)
            containers = ""
        }

        func detector() -> RakazoUsageDetector {
            RakazoUsageDetector(home: home, trustedRuntime: { _ in self.trust }, uptime: { self.now },
                                desktopIsRunning: { self.desktopRunning }, command: run)
        }

        func run(_ executable: URL, _ args: [String], _ input: Data?) throws -> AIAgentProcessOutput {
            arguments.append(args)
            if args.first == "bootstrap" {
                #expect(executable.path == "/bin/launchctl")
                let file = URL(fileURLWithPath: try #require(args.last))
                bootstrapFile = file
                bootstrappedPlist = try PropertyListSerialization.propertyList(from: Data(contentsOf: file),
                                                                               format: nil) as? [String: Any]
                systemState = "running"
                systemExit = 0
                if namespaceRace { appRoot = home.appendingPathComponent("other-vm").path }
                return .init(status: namespaceRace ? 1 : 0, standardOutput: Data(), standardError: "", didTimeout: false)
            }
            #expect(executable.resolvingSymlinksInPath() == runtime.resolvingSymlinksInPath())
            if args.first == "system" {
                page = 0
                let data = try JSONSerialization.data(withJSONObject: ["status": systemState, "paths": ["appRoot": appRoot]])
                return .init(status: systemExit, standardOutput: data, standardError: "", didTimeout: false)
            }
            if args.first == "list" {
                return .init(status: 0, standardOutput: Data(containers.utf8), standardError: "", didTimeout: false)
            }
            if args.first == "inspect" {
                let data = try JSONSerialization.data(withJSONObject: [[
                    "id": "rakazo-postgres",
                    "configuration": [
                        "image": ["reference": image],
                        "mounts": [["source": mountSource, "destination": "/var/lib/postgresql/data"]],
                        "initProcess": ["executable": "docker-entrypoint.sh", "arguments": ["postgres"]],
                        "publishedPorts": [["hostAddress": portAddress, "containerPort": 5432,
                                            "hostPort": 58876, "count": 1, "proto": "tcp"]],
                        "publishedSockets": [],
                    ],
                    "status": ["state": databaseState, "startedDate": databaseGeneration],
                ]])
                return .init(status: 0, standardOutput: data, standardError: "", didTimeout: false)
            }
            if args.first == "start" {
                let disk = open(volume.path, O_RDONLY)
                try #require(disk >= 0)
                defer { close(disk) }
                try #require(flock(disk, LOCK_EX | LOCK_NB) == 0)
                databaseState = "running"
                databaseGeneration += "+new"
                containers = "rakazo-postgres\n"
                return .init(status: startExit, standardOutput: Data(), standardError: "", didTimeout: false)
            }
            if args.first == "stop" {
                databaseState = "stopped"
                containers = ""
                return .init(status: 0, standardOutput: Data(), standardError: "", didTimeout: false)
            }
            if args.contains("pg_isready") {
                return .init(status: 0, standardOutput: Data(), standardError: "", didTimeout: false)
            }
            let sql = String(decoding: try #require(input), as: UTF8.self)
            queries.append(sql)
            onRead?()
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
