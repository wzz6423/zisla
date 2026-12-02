import Foundation
import Testing
import ZislaCore

@testable import ZislaKit

@MainActor
struct CommandPaletteCLITests {
    @Test
    func cancelledPaletteRelayDoesNotActivateOrPenalizeAConfiguredProfile() async throws {
        try await withProfile(script: "exit 91") { workspace, store, account, root in
            let completion = Task {
                withUnsafeCurrentTask { $0?.cancel() }
                return try await workspace.completeWithCLIProfile(
                    accountID: account.id, systemPrompt: "test", messages: [], model: ""
                )
            }
            await #expect(throws: CancellationError.self) { try await completion.value }
            #expect(store.state.activeCLIProfileAccountID == nil)
            #expect(store.account(id: account.id)?.consecutiveFailures == 0)
            #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("config.toml").path))
            #expect(!FileManager.default.fileExists(atPath: root.appendingPathComponent("auth.json").path))
        }
    }

    @Test(arguments: [0, 9])
    func configuredCLIReceivesThePromptOnStdinAndReportsFailures(exitCode: Int) async throws {
        let script = """
        printf '%s\\n' "$@" > "$PALETTE_ARGS"
        /bin/cat
        exit \(exitCode)
        """
        try await withProfile(script: script) { workspace, store, account, root in
            let prompt = #"An example with --config, spaces and "quotes""#
            let operation = {
                try await workspace.completeWithCLIProfile(
                    accountID: account.id, systemPrompt: "return text",
                    messages: [AIOutboundMessage(role: .user, content: prompt)], model: ""
                )
            }
            if exitCode == 0 {
                let response = try await operation()
                #expect(response.contains(prompt))
                #expect(store.account(id: account.id)?.consecutiveFailures == 0)
            } else {
                await #expect(throws: AIAgentCLIRelayError.self) { try await operation() }
                #expect(store.account(id: account.id)?.consecutiveFailures == 1)
            }
            let arguments = try String(contentsOf: root.appendingPathComponent("arguments.txt"), encoding: .utf8)
            #expect(arguments.contains("--sandbox\nread-only\n"))
            #expect(!arguments.contains(prompt))
            #expect(store.state.activeCLIProfileAccountID == account.id)
        }
    }

    @Test
    func cancellingAStartedCLIProcessDoesNotMarkItsAccountAsFailed() async throws {
        let script = """
        printf started > "$PALETTE_STARTED"
        exec /bin/sleep 10
        """
        try await withProfile(script: script) { workspace, store, account, root in
            let completion = Task {
                try await workspace.completeWithCLIProfile(
                    accountID: account.id, systemPrompt: "test", messages: [], model: ""
                )
            }
            defer { completion.cancel() }
            let marker = root.appendingPathComponent("started.txt")
            let deadline = ContinuousClock.now + .seconds(3)
            while !FileManager.default.fileExists(atPath: marker.path), ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            try #require(FileManager.default.fileExists(atPath: marker.path))
            completion.cancel()
            await #expect(throws: CancellationError.self) { try await completion.value }
            #expect(store.account(id: account.id)?.consecutiveFailures == 0)
        }
    }

    private func withProfile(
        script: String,
        assertions: (AIAgentWorkspace, AIAgentStore, AgentAccount, URL) async throws -> Void
    ) async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-palette-relay-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let config = root.appendingPathComponent("config.toml")
        let authentication = root.appendingPathComponent("auth.json")
        let executable = root.appendingPathComponent("codex")
        try Data("#!/bin/sh\n\(script)\n".utf8).write(to: executable)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: executable.path)
        let profile = AgentCLIProfile(cliKind: .codex, configurationFilePath: config.path,
                                      authenticationFilePath: authentication.path)
        let account = AgentAccount(name: "Fixture", provider: "Codex", credentialKind: .cliProfile, cliProfile: profile)
        let secrets = DatabaseAIAgentSecretStore(storageURL: root.appendingPathComponent("secrets.sqlite"))
        let store = AIAgentStore(storageURL: root.appendingPathComponent("state.json"), secretStore: secrets)
        defer { store.flushPendingChanges() }
        try store.upsertAccount(account)
        try store.replaceCLIProfile(configuration: Data("fixture".utf8), authentication: Data("{}".utf8), for: account.id)
        let environment = [
            "PATH": root.path,
            "PALETTE_ARGS": root.appendingPathComponent("arguments.txt").path,
            "PALETTE_STARTED": root.appendingPathComponent("started.txt").path,
        ]
        let service = AIAgentCLIService(environment: environment, homeDirectory: root)
        try #require(service.executableURL(for: .codex) == executable.resolvingSymlinksInPath())
        let workspace = AIAgentWorkspace(store: store, cliService: service)
        try await assertions(workspace, store, account, root)
    }
}
