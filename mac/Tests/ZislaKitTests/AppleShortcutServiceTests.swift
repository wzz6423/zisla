import Darwin
import Foundation
import Testing
import ZislaCore

@testable import ZislaKit

struct AppleShortcutServiceTests {
    private let id = UUID(uuid: (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16))

    @Test
    func listKeepsDistinctIdentifiersAndPassesOnlyTheSelectedIdentityToRun() async throws {
        let other = UUID(uuid: (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 17))
        let name = #"--input-path (Work) ; "$HOME""#
        let list = """
        List header
        \(name) (\(id))
        Duplicate identifier (\(id))
        \(name) (\(other))
         (\(UUID()))
        Invalid (0000)
        Truncated (\(UUID())
        """
        let calls = Calls()
        let service = AppleShortcutService { arguments, timeout, outputLimit in
            await calls.append(arguments)
            if arguments.first == "list" {
                #expect(timeout == 5)
                #expect(outputLimit > 0)
                return AIAgentProcessOutput(status: 0, standardOutput: Data(list.utf8), standardError: "", didTimeout: false)
            }
            #expect(timeout == 300)
            #expect(outputLimit == 0)
            return AIAgentProcessOutput(status: 0, standardOutput: Data(), standardError: "", didTimeout: false)
        }

        let shortcuts = try await service.list()
        #expect(shortcuts.map(\.id) == [id, other])
        #expect(shortcuts.map(\.name) == [name, name])
        #expect(await calls.arguments == [["list", "--show-identifiers"]])
        try await service.run(try #require(shortcuts.last))
        #expect(await calls.arguments == [["list", "--show-identifiers"], ["run", other.uuidString]])
    }

    @Test
    func failingProcessesSurfaceStderrWhileTimeoutsDiscardIt() async throws {
        let failing = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(status: 13, standardOutput: Data(), standardError: "  shortcut failed  ", didTimeout: false)
        }
        await #expect(throws: AppleShortcutService.Failure.list(detail: "shortcut failed")) {
            try await failing.list()
        }
        await #expect(throws: AppleShortcutService.Failure.run(detail: "shortcut failed")) {
            try await failing.run(AppleShortcut(id: id, name: "Example"))
        }

        let timedOut = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(status: 0, standardOutput: Data(), standardError: "partial stderr", didTimeout: true)
        }
        await #expect(throws: AppleShortcutService.Failure.list()) { try await timedOut.list() }
        await #expect(throws: AppleShortcutService.Failure.run()) {
            try await timedOut.run(AppleShortcut(id: id, name: "Example"))
        }
    }

    @Test
    func stderrIsTrimmedSanitizedTruncatedAndFallsBackWhenBlank() async throws {
        #expect(AppleShortcutService.maximumErrorBytes == 4096)

        let blank = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(status: 1, standardOutput: Data(), standardError: " \n\t\u{0007}\u{001B} ", didTimeout: false)
        }
        await #expect(throws: AppleShortcutService.Failure.run()) {
            try await blank.run(AppleShortcut(id: id, name: "Example"))
        }
        #expect(AppleShortcutService.Failure.run().errorDescription == AppLocalization.text("无法运行 Apple 快捷指令"))

        let noisy = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(
                status: 2,
                standardOutput: Data(),
                standardError: "  \u{0007}First line\n\n\tSecond\u{0000} line  ",
                didTimeout: false
            )
        }
        await #expect(throws: AppleShortcutService.Failure.list(detail: "First line Second line")) {
            try await noisy.list()
        }
        #expect(
            AppleShortcutService.Failure.list(detail: "First line Second line").errorDescription
                == "\(AppLocalization.text("无法读取 Apple 快捷指令")): First line Second line"
        )

        let longError = String(repeating: "x", count: AppleShortcutService.maximumErrorMessageLength + 50)
        let truncatedExpected = String(repeating: "x", count: AppleShortcutService.maximumErrorMessageLength) + "…"
        let tooLong = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(status: 3, standardOutput: Data(), standardError: longError, didTimeout: false)
        }
        await #expect(throws: AppleShortcutService.Failure.run(detail: truncatedExpected)) {
            try await tooLong.run(AppleShortcut(id: id, name: "Example"))
        }
    }

    @Test
    func cancellationRemainsCancellationAndExecFailureIsLocalized() async {
        let cancelled = AppleShortcutService { _, _, _ in throw CancellationError() }
        await #expect(throws: CancellationError.self) { try await cancelled.list() }
        let unavailable = AppleShortcutService { _, _, _ in throw CocoaError(.executableNotLoadable) }
        await #expect(throws: AppleShortcutService.Failure.run()) {
            try await unavailable.run(AppleShortcut(id: id, name: "Example"))
        }
    }

    @Test
    func ptyRunnerAttachesTTYToStdinAndStdoutAndClosesDescriptors() async throws {
        let recorder = FDRecorder()
        let output = try await AppleShortcutService.runWithPTY(
            executableURL: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "test -t 0 && test -t 1"],
            timeout: 5,
            openPTY: {
                var master: Int32 = -1
                var slave: Int32 = -1
                guard openpty(&master, &slave, nil, nil, nil) == 0 else {
                    return .failure(POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO))
                }
                recorder.record(master: master, slave: slave)
                return .success((master, slave))
            },
            closeDescriptor: { fd in
                recorder.recordClosed(fd)
                return Darwin.close(fd)
            }
        )
        #expect(output.status == 0)
        #expect(!output.didTimeout)
        let snapshot = recorder.take()
        #expect(snapshot.master >= 0)
        #expect(snapshot.slave >= 0)
        // All 6 descriptors (PTY master/slave, stderr pipe, stop pipe) must be closed exactly once.
        #expect(snapshot.closed.count == 6)
        #expect(Set(snapshot.closed).count == 6)
        #expect(snapshot.closed.contains(snapshot.master))
        #expect(snapshot.closed.contains(snapshot.slave))
    }

    @Test
    func ptyRunnerCapturesStderrAndSanitizesFailureThroughService() async throws {
        let output = try await AppleShortcutService.runWithPTY(
            executableURL: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "echo '  pty boom  ' >&2; exit 17"],
            timeout: 5
        )
        #expect(output.status == 17)
        #expect(!output.didTimeout)
        #expect(output.standardError == "pty boom")

        let service = AppleShortcutService(
            listRunner: { _, _, _ in
                AIAgentProcessOutput(status: 0, standardOutput: Data(), standardError: "", didTimeout: false)
            },
            runRunner: { _, _, _ in output }
        )
        await #expect(throws: AppleShortcutService.Failure.run(detail: "pty boom")) {
            try await service.run(AppleShortcut(id: id, name: "Example"))
        }
    }

    @Test
    func ptyRunnerDrainsLargeStdoutWithoutDeadlock() async throws {
        let output = try await AppleShortcutService.runWithPTY(
            executableURL: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "yes x | head -n 5000"],
            timeout: 5
        )
        #expect(output.status == 0)
        #expect(!output.didTimeout)
    }

    @Test
    func ptyRunnerTerminatesOnTimeout() async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let output = try await AppleShortcutService.runWithPTY(
            executableURL: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "sleep 10"],
            timeout: 0.25
        )
        let elapsed = start.duration(to: clock.now)
        #expect(output.didTimeout)
        #expect(elapsed < .seconds(3))
    }

    @Test
    func ptyRunnerTerminatesOnTaskCancellation() async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let task = Task {
            try await AppleShortcutService.runWithPTY(
                executableURL: URL(fileURLWithPath: "/bin/sh"),
                arguments: ["-c", "sleep 10"],
                timeout: 30
            )
        }
        try await Task.sleep(for: .milliseconds(100))
        task.cancel()
        await #expect(throws: CancellationError.self) {
            try await task.value
        }
        #expect(start.duration(to: clock.now) < .seconds(3))
    }

    @Test
    func ptyRunnerUnblocksWhenDescendantKeepsPTYOpen() async throws {
        let clock = ContinuousClock()
        let start = clock.now
        let output = try await AppleShortcutService.runWithPTY(
            executableURL: URL(fileURLWithPath: "/bin/sh"),
            arguments: ["-c", "sleep 2 & echo started; exit 0"],
            timeout: 5
        )
        #expect(output.status == 0)
        #expect(!output.didTimeout)
        #expect(start.duration(to: clock.now) < .milliseconds(1200))
    }

    @Test
    func ptyRunnerSurfacesOpenPTYFailureCleanly() async {
        let recorder = FDRecorder()
        let expectedDetail = "openpty failed (\(String(cString: strerror(EMFILE))))"
        let service = AppleShortcutService(
            listRunner: { _, _, _ in
                AIAgentProcessOutput(status: 0, standardOutput: Data(), standardError: "", didTimeout: false)
            },
            runRunner: { arguments, timeout, _ in
                try await AppleShortcutService.runWithPTY(
                    executableURL: URL(fileURLWithPath: "/bin/sh"),
                    arguments: arguments,
                    timeout: timeout,
                    openPTY: { .failure(POSIXError(.EMFILE)) },
                    closeDescriptor: { fd in
                        recorder.recordClosed(fd)
                        return Darwin.close(fd)
                    }
                )
            }
        )
        await #expect(throws: AppleShortcutService.Failure.run(detail: expectedDetail)) {
            try await service.run(AppleShortcut(id: id, name: "Example"))
        }
        #expect(recorder.take().closed.isEmpty)
    }

    private final class FDRecorder: @unchecked Sendable {
        private let lock = NSLock()
        private var master: Int32 = -1
        private var slave: Int32 = -1
        private var closed: [Int32] = []

        func record(master: Int32, slave: Int32) {
            lock.withLock {
                self.master = master
                self.slave = slave
            }
        }

        func recordClosed(_ fd: Int32) {
            lock.withLock {
                closed.append(fd)
            }
        }

        func take() -> (master: Int32, slave: Int32, closed: [Int32]) {
            lock.withLock { (master, slave, closed) }
        }
    }

    private actor Calls {
        var arguments: [[String]] = []

        func append(_ arguments: [String]) {
            self.arguments.append(arguments)
        }
    }
}
