import Foundation
import Testing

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

    @Test(arguments: [(13, false), (0, true)] as [(Int32, Bool)])
    func failingOrTimedOutProcessesReturnOperationSpecificErrors(status: Int32, timedOut: Bool) async throws {
        let service = AppleShortcutService { _, _, _ in
            AIAgentProcessOutput(status: status, standardOutput: Data(), standardError: "private shortcut output", didTimeout: timedOut)
        }
        await #expect(throws: AppleShortcutService.Failure.list) { try await service.list() }
        await #expect(throws: AppleShortcutService.Failure.run) {
            try await service.run(AppleShortcut(id: id, name: "Example"))
        }
    }

    @Test
    func cancellationRemainsCancellationAndExecFailureIsLocalized() async {
        let cancelled = AppleShortcutService { _, _, _ in throw CancellationError() }
        await #expect(throws: CancellationError.self) { try await cancelled.list() }
        let unavailable = AppleShortcutService { _, _, _ in throw CocoaError(.executableNotLoadable) }
        await #expect(throws: AppleShortcutService.Failure.run) {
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
