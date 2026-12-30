import Darwin
import Foundation
import os
import Testing
import ZislaCore

@testable import ZislaKit

struct DevPortsServiceTests {
    @Test
    func parsesIPv4IPv6WildcardAndDeduplicatesEndpoints() {
        let output = [
            "p1200",
            "cnode",
            "u501",
            "n127.0.0.1:3000",
            "n[::1]:3000",
            "n127.0.0.1:3000 (LISTEN)",
            "p1200",
            "cnode",
            "u501",
            "n*:3000",
            "p2400",
            "cpython3.12",
            "u501",
            "n[::]:8000",
            "p99",
            "cnginx",
            "u0",
            "n0.0.0.0:80",
        ].joined(separator: "\n")

        let sockets = DevPortsParser.parseListeningPorts(from: output)
        #expect(sockets.count == 3)

        #expect(sockets[0].port == 80)
        #expect(sockets[0].pid == 99)
        #expect(sockets[0].uid == 0)

        #expect(sockets[1].port == 3000)
        #expect(sockets[1].pid == 1200)
        #expect(sockets[1].commandName == "node")
        #expect(sockets[1].endpoints == ["*", "127.0.0.1", "[::1]"])

        #expect(sockets[2].port == 8000)
        #expect(sockets[2].pid == 2400)
        #expect(sockets[2].endpoints == ["[::]"])
    }

    @Test
    func rejectsMalformedLinesOversizedDataAndPreventsRecordBleed() {
        let output = [
            "n127.0.0.1:9999",
            "p1000",
            "cnode",
            "u501",
            "n127.0.0.1:3000",
            "pnotapid",
            "cevil",
            "u0",
            "n127.0.0.1:4000",
            "p0",
            "n127.0.0.1:4001",
            "p2000",
            "ubaduid",
            "n127.0.0.1:0",
            "n127.0.0.1:65536",
            "n[::1]:abc",
            "n[::1]3000",
            "n127.0.0.1:3000 extra",
            "n127.0.0.1:5000",
        ].joined(separator: "\n")

        let sockets = DevPortsParser.parseListeningPorts(from: output)
        #expect(sockets.map(\.port) == [3000, 5000])
        #expect(sockets[0].pid == 1000)
        #expect(sockets[0].uid == 501)
        #expect(sockets[1].pid == 2000)
        #expect(sockets[1].uid == nil)

        #expect(DevPortsParser.parseListeningPorts(from: Data([0x70, 0x31, 0x00, 0x0a])) == nil)
        #expect(DevPortsParser.parseListeningPorts(from: Data(repeating: 0x41, count: 32), maxBytes: 16) == nil)
    }

    @Test
    func boundedSeededFuzzParserInvariants() {
        // Fixed linear congruential generator for deterministic bounded fuzzing.
        var state: UInt64 = 0xD3F_90A7_5EED
        func next() -> UInt64 {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return state
        }
        let tokens = ["p", "c", "u", "n", "f", "x", ""]
        let payloads = [
            "123", "0", "-5", "abc", "node", "127.0.0.1:3000", "[::1]:5173", "*:8080",
            "0.0.0.0:65536", "0.0.0.0:0", "[::1]:", "bad:host:90", "127.0.0.1:4000 (LISTEN)",
        ]
        for _ in 0..<500 {
            let lineCount = Int(next() % 24)
            let lines = (0..<lineCount).map { _ in
                tokens[Int(next() % UInt64(tokens.count))] + payloads[Int(next() % UInt64(payloads.count))]
            }
            let result = DevPortsParser.parseListeningPorts(from: lines.joined(separator: "\n"))
            var seen = Set<String>()
            for socket in result {
                #expect(socket.pid > 0)
                #expect(socket.port > 0)
                #expect(seen.insert("\(socket.pid):\(socket.port)").inserted)
            }
        }
    }

    @Test
    func detectsFrameworksAndSystemListeners() {
        #expect(DevPortFrameworkDetector.detect(commandName: "node", commandLine: "node /app/node_modules/.bin/next dev") == .nextjs)
        #expect(DevPortFrameworkDetector.detect(commandName: "node", commandLine: "node /app/node_modules/.bin/vite --port 5173") == .vite)
        #expect(DevPortFrameworkDetector.detect(commandName: "node") == .node)
        #expect(DevPortFrameworkDetector.detect(commandName: "bun") == .bun)
        #expect(DevPortFrameworkDetector.detect(commandName: "deno") == .deno)
        #expect(DevPortFrameworkDetector.detect(commandName: "python3.12", commandLine: "python3 -m uvicorn app:main") == .uvicorn)
        #expect(DevPortFrameworkDetector.detect(commandName: "python3", commandLine: "python manage.py runserver") == .django)
        #expect(DevPortFrameworkDetector.detect(commandName: "python3", commandLine: "flask run") == .flask)
        #expect(DevPortFrameworkDetector.detect(commandName: "python3") == .python)
        #expect(DevPortFrameworkDetector.detect(commandName: "ruby", commandLine: "bin/rails server") == .rails)
        #expect(DevPortFrameworkDetector.detect(commandName: "ruby") == .ruby)
        #expect(DevPortFrameworkDetector.detect(commandName: "go") == .go)
        #expect(DevPortFrameworkDetector.detect(commandName: "server", commandLine: "/repo/target/debug/server") == .rust)
        #expect(DevPortFrameworkDetector.detect(commandName: "Run", commandLine: "/repo/.build/debug/Run") == .swift)
        #expect(DevPortFrameworkDetector.detect(commandName: "com.docker.backend") == .docker)
        #expect(DevPortFrameworkDetector.detect(commandName: "java") == .java)
        #expect(DevPortFrameworkDetector.detect(commandName: "php") == .php)
        #expect(DevPortFrameworkDetector.detect(commandName: "postgres") == .postgres)
        #expect(DevPortFrameworkDetector.detect(commandName: "redis-server") == .redis)
        #expect(DevPortFrameworkDetector.detect(commandName: "customd") == .generic)

        #expect(DevPortFrameworkDetector.isSystemListener(port: 80, commandName: "nginx"))
        #expect(DevPortFrameworkDetector.isSystemListener(port: 7000, commandName: "ControlCenter"))
        #expect(!DevPortFrameworkDetector.isSystemListener(port: 3000, commandName: "node"))
    }

    @Test
    func terminationGuardBlocksUnsafeTargetsAndAllowsValidUserDevServer() {
        let validIdentity = makeIdentity(pid: 4242, uid: 501, path: "/opt/homebrew/bin/node")
        let signalled = OSAllocatedUnfairLock(initialState: [pid_t]())
        let allowed = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { $0 == 3000 ? [4242] : [] },
            processIdentity: { $0 == 4242 ? validIdentity : nil },
            sendTermination: { pid in signalled.withLock { $0.append(pid) }; return true }
        )
        #expect(allowed.terminate(port: 3000, pid: 4242, commandName: "node") == .terminated)
        #expect(signalled.withLock { $0 } == [4242])

        #expect(allowed.terminate(port: 0, pid: 4242, commandName: "node") == .rejected(.invalidPort))
        #expect(allowed.terminate(port: 3000, pid: 0, commandName: "node") == .rejected(.protectedPID))
        #expect(allowed.terminate(port: 3000, pid: 1, commandName: "node") == .rejected(.protectedPID))
        #expect(allowed.terminate(port: 3000, pid: 9999, commandName: "zisla") == .rejected(.selfProcess))

        for name in ["launchd", "WindowServer", "Finder", "Dock", "loginwindow", "SystemUIServer", "ControlCenter", "kernel_task"] {
            #expect(allowed.terminate(port: 3000, pid: 4242, commandName: name) == .rejected(.protectedProcess))
            let protectedIdentity = makeIdentity(pid: 4242, uid: 501, path: "/System/\(name)")
            let guardByPath = DevPortTerminationGuard(
                currentUID: 501,
                ownPID: 9999,
                listeningPIDs: { _ in [4242] },
                processIdentity: { _ in protectedIdentity },
                sendTermination: { _ in Issue.record("Must not signal protected binary"); return true }
            )
            #expect(guardByPath.terminate(port: 3000, pid: 4242, commandName: "worker") == .rejected(.protectedProcess))
        }

        let rootUserGuard = DevPortTerminationGuard(
            currentUID: 0,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { _ in makeIdentity(pid: 4242, uid: 0, path: "/opt/homebrew/bin/node") },
            sendTermination: { _ in Issue.record("Must not signal while running as root"); return true }
        )
        #expect(rootUserGuard.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.runningAsRoot))

        for badIdentity in [
            makeIdentity(pid: 4242, uid: 0, path: "/opt/homebrew/bin/node"),
            makeIdentity(pid: 4242, uid: 502, path: "/opt/homebrew/bin/node"),
            makeIdentity(pid: 4242, uid: 501, effectiveUID: 0, path: "/opt/homebrew/bin/node"),
            makeIdentity(pid: 4242, uid: 501, savedUID: 0, path: "/opt/homebrew/bin/node"),
        ] {
            let uidGuard = DevPortTerminationGuard(
                currentUID: 501,
                ownPID: 9999,
                listeningPIDs: { _ in [4242] },
                processIdentity: { _ in badIdentity },
                sendTermination: { _ in Issue.record("Must not signal mismatched UID"); return true }
            )
            #expect(uidGuard.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.uidMismatch))
        }

        let reassigned = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [7777] },
            processIdentity: { _ in validIdentity },
            sendTermination: { _ in Issue.record("Must not signal reassigned port"); return true }
        )
        #expect(reassigned.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.portChanged))

        let replacement = makeIdentity(pid: 4242, uid: 501, startedAtMicroseconds: 99, path: "/opt/homebrew/bin/node")
        let queue = OSAllocatedUnfairLock(initialState: [replacement, validIdentity])
        let changed = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { _ in queue.withLock { $0.popLast() } },
            sendTermination: { _ in Issue.record("Must not signal reused PID"); return true }
        )
        #expect(changed.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.identityChanged))

        let failedSignal = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { _ in validIdentity },
            sendTermination: { _ in false }
        )
        #expect(failedSignal.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.signalFailed))

        let mismatchedPID = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { _ in makeIdentity(pid: 4243, uid: 501, path: "/opt/homebrew/bin/node") },
            sendTermination: { _ in Issue.record("Must not signal mismatched PID"); return true }
        )
        #expect(mismatchedPID.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.processNotFound))

        let missingStartTime = DevPortTerminationGuard(
            currentUID: 501,
            ownPID: 9999,
            listeningPIDs: { _ in [4242] },
            processIdentity: { _ in
                DevPortProcessIdentity(
                    pid: 4242,
                    realUID: 501,
                    effectiveUID: 501,
                    savedUID: 501,
                    startedAtSeconds: 0,
                    startedAtMicroseconds: 0,
                    executablePath: "/opt/homebrew/bin/node"
                )
            },
            sendTermination: { _ in Issue.record("Must not signal process without start timestamp"); return true }
        )
        #expect(missingStartTime.terminate(port: 3000, pid: 4242, commandName: "node") == .rejected(.identityChanged))
    }

    @Test
    func scannerEnrichesOnlySameUserAndFiltersEntries() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-dev-ports-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let dummyFile = root.appendingPathComponent("file.txt")
        try Data("x".utf8).write(to: dummyFile)
        defer { try? FileManager.default.removeItem(at: root) }

        #expect(DevPortsScanner.validatedDirectoryURL(for: root.path) == root.standardizedFileURL)
        #expect(DevPortsScanner.validatedDirectoryURL(for: dummyFile.path) == nil)
        #expect(DevPortsScanner.validatedDirectoryURL(for: root.appendingPathComponent("missing").path) == nil)
        #expect(DevPortsScanner.validatedDirectoryURL(for: "relative/path") == nil)

        let raw = [
            "p100", "cnode", "u501", "n127.0.0.1:3000",
            "p200", "cpython3", "u501", "n*:8000",
            "p300", "cControlCenter", "u501", "n*:7000",
            "p400", "cnginx", "u0", "n0.0.0.0:80",
        ].joined(separator: "\n")
        let inspectedOtherUID = OSAllocatedUnfairLock(initialState: false)
        let scanner = DevPortsScanner(
            currentUID: 501,
            runLsof: { Data(raw.utf8) },
            resolveExecutablePath: { pid in
                if pid == 400 { inspectedOtherUID.withLock { $0 = true } }
                return pid == 100 ? "/opt/homebrew/bin/node" : nil
            },
            resolveWorkingDirectory: { pid in pid == 100 ? root.path : nil },
            resolveCommandLine: { pid in pid == 100 ? "node /app/node_modules/.bin/vite" : nil }
        )
        let entries = try #require(scanner.scan())
        #expect(!inspectedOtherUID.withLock { $0 })
        #expect(entries.count == 4)

        let defaults = DevPortsScanner.filter(entries, settings: .default)
        #expect(defaults.map(\.port) == [3000, 8000])
        #expect(defaults[0].runtimeHint == .vite)
        #expect(defaults[0].workingDirectory == root.standardizedFileURL.path)

        let narrowed = DevPortsScanner.filter(entries, settings: DevPortsSettings(minPort: 3000, maxPort: 5000))
        #expect(narrowed.map(\.port) == [3000])

        let ignored = DevPortsScanner.filter(entries, settings: DevPortsSettings(ignoredPorts: [3000]))
        #expect(ignored.map(\.port) == [8000])

        let withSystem = DevPortsScanner.filter(entries, settings: DevPortsSettings(ignoredPorts: [8000], showSystemPorts: true))
        #expect(withSystem.map(\.port) == [80, 3000, 7000])

        let searched = DevPortsScanner.filter(entries, settings: .default, query: "vite")
        #expect(searched.map(\.port) == [3000])

        let failedScanner = DevPortsScanner(currentUID: 501, runLsof: { nil })
        #expect(failedScanner.scan() == nil)
    }

    @Test
    func collapsedBadgeNoticeStaysNonTransientAndOnlyAppearsWhenIdle() {
        let badge = IslandNotice(
            id: "\(DevPortsScanner.noticeIDPrefix)left",
            title: "本地端口",
            detail: "2",
            kind: .info,
            side: .left,
            symbolName: "network"
        )
        #expect(!SideNoticeLayoutEngine.isDismissibleCompactNotice(badge))

        var disabled = FeatureSettings.default
        #expect(SideNoticeLayoutEngine.devPortsBadgeNotice(for: [badge], settings: disabled) == nil)

        disabled.devPortsEnabled = true
        #expect(SideNoticeLayoutEngine.devPortsBadgeNotice(for: [badge], settings: disabled) == nil)

        var enabled = disabled
        enabled.devPortsSettings.showCollapsedBadge = true
        #expect(SideNoticeLayoutEngine.devPortsBadgeNotice(for: [badge], settings: enabled) == badge)
        #expect(SideNoticeLayoutEngine().compactBarSizing(for: [badge], settings: enabled) != nil)

        let media = IslandNotice(id: "media-active-left", title: "Song", side: .left)
        #expect(SideNoticeLayoutEngine.devPortsBadgeNotice(for: [badge, media], settings: enabled) == nil)
    }

    private func makeIdentity(
        pid: pid_t,
        uid: uid_t,
        effectiveUID: uid_t? = nil,
        savedUID: uid_t? = nil,
        startedAtMicroseconds: UInt64 = 10,
        path: String
    ) -> DevPortProcessIdentity {
        DevPortProcessIdentity(
            pid: pid,
            realUID: uid,
            effectiveUID: effectiveUID ?? uid,
            savedUID: savedUID ?? uid,
            startedAtSeconds: 1_800_000_000,
            startedAtMicroseconds: startedAtMicroseconds,
            executablePath: path
        )
    }
}
