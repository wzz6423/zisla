import Foundation
import Testing

@testable import ZislaCore
@testable import ZislaKit

@Suite(.serialized)
struct AIAgentCLIUpdateServiceTests {
    @Test
    func reportsOnlyInstalledCLIsWithNewerSemanticVersions() async {
        let service = AIAgentCLIUpdateService { kind in
            switch kind {
            case .codex: "1.2.0"
            case .claude: "2.1.181"
            case .gemini: "0.9.0"
            case .agy: "1.6.0"
            case .grok, .kimi, .opencode, .pi, .qwen, .qoder, .copilot, .glm, .dsh: nil
            }
        }

        let updates = await service.availableUpdates(for: [
            AgentCLIStatus(kind: .codex, executablePath: "/usr/local/bin/codex", version: "1.1.0"),
            AgentCLIStatus(kind: .claude, executablePath: "/usr/local/bin/claude", version: "2.1.181 (Claude Code)"),
            AgentCLIStatus(kind: .gemini),
            AgentCLIStatus(kind: .agy, executablePath: "/fixture/.local/bin/agy", version: "agy 1.5.22"),
            AgentCLIStatus(kind: .grok, executablePath: "/usr/local/bin/grok", version: "1.0.0"),
        ])

        #expect(updates == [
            AIAgentCLIUpdate(kind: .codex, installedVersion: "1.1.0", latestVersion: "1.2.0"),
            AIAgentCLIUpdate(kind: .agy, installedVersion: "agy 1.5.22", latestVersion: "1.6.0"),
        ])
    }

    @Test
    func skipsInvalidOrNonNewerVersions() async {
        let service = AIAgentCLIUpdateService { kind in
            kind == .claude ? "2.0.0" : nil
        }

        let updates = await service.availableUpdates(for: [
            AgentCLIStatus(kind: .claude, executablePath: "/usr/local/bin/claude", version: "not-a-version"),
            AgentCLIStatus(kind: .codex, executablePath: "/usr/local/bin/codex", version: "1.0.0"),
        ])

        #expect(updates.isEmpty)
    }

    @Test
    func skipsNPMRegistryWhenCLIIsHomebrewManaged() async {
        let service = AIAgentCLIUpdateService { kind in
            kind == .opencode ? "1.18.15" : nil
        }

        let updates = await service.availableUpdates(for: [
            AgentCLIStatus(
                kind: .opencode,
                executablePath: "/opt/homebrew/Cellar/opencode/1.18.14/bin/opencode",
                version: "1.18.14"
            ),
        ])

        #expect(updates.isEmpty)
    }

    @Test
    func reportsNewerGLMCodingHelperVersions() async throws {
        let glm = try #require(AgentCLIKind(rawValue: "glm"))
        let service = AIAgentCLIUpdateService { kind in
            kind == glm ? "0.0.8" : nil
        }

        let updates = await service.availableUpdates(for: [
            AgentCLIStatus(kind: glm, executablePath: "/usr/local/bin/chelper", version: "0.0.7"),
        ])

        #expect(updates == [
            AIAgentCLIUpdate(kind: glm, installedVersion: "0.0.7", latestVersion: "0.0.8"),
        ])
    }
}
