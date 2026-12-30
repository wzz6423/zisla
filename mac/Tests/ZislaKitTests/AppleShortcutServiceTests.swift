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

    private actor Calls {
        var arguments: [[String]] = []

        func append(_ arguments: [String]) {
            self.arguments.append(arguments)
        }
    }
}
