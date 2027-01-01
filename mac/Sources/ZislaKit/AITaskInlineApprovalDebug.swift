import Foundation
import ZislaCore

/// Debug-only preview fixture controlled by `ZISLA_DEBUG_AI_INLINE_APPROVAL=1`.
public enum AITaskInlineApprovalDebug {
    public static let environmentKey = "ZISLA_DEBUG_AI_INLINE_APPROVAL"
    public static let geminiTaskID = "debug-inline-approval-gemini"
    public static let claudeTaskID = "debug-inline-approval-claude"

    public static var isEnabled: Bool {
        #if DEBUG
            isEnabled(environment: ProcessInfo.processInfo.environment, isDebugBuild: true)
        #else
            false
        #endif
    }

    public static func isEnabled(
        environment: [String: String],
        isDebugBuild: Bool
    ) -> Bool {
        isDebugBuild && environment[environmentKey] == "1"
    }

    public static func previewTasks(
        environment: [String: String],
        isDebugBuild: Bool,
        now: Date
    ) -> [AIProgressTask] {
        guard isEnabled(environment: environment, isDebugBuild: isDebugBuild) else { return [] }
        return [
            AIProgressTask(
                id: geminiTaskID,
                provider: .gemini,
                title: "Gemini",
                detail: "gemini-2.5-pro · awaiting_approval",
                progress: nil,
                status: .blocked,
                updatedAt: now,
                startedAt: now.addingTimeInterval(-42)
            ),
            AIProgressTask(
                id: claudeTaskID,
                provider: .claude,
                title: "Claude Code",
                detail: "claude-sonnet-4 · approval required",
                progress: nil,
                status: .blocked,
                updatedAt: now.addingTimeInterval(-1),
                sessionURL: URL(string: "vscode://anthropic.claude-code"),
                startedAt: now.addingTimeInterval(-18)
            ),
        ]
    }
}
