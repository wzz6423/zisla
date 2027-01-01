import Foundation
import Testing
@testable import ZislaCore
@testable import ZislaKit

struct AIStateMonitorTaskResponseTests {
    @Test @MainActor
    func submitsValidResponsesAndRejectsInvalidRepliesWithoutSideEffects() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-monitor-response-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let repository = AIStateRepository(directoryURL: directory)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: { now })
        let task = AIProgressTask(id: "hook-task-1", provider: .claude, title: "Claude", progress: nil, status: .blocked, updatedAt: now)

        await #expect(throws: AIStateRepositoryError.corruptedState) {
            try await monitor.submitTaskResponse(for: task, decision: .reply, message: "   \n ")
        }
        #expect(monitor.pendingTaskResponses.isEmpty)
        #expect(try repository.loadTaskResponses().isEmpty)

        let submitted = try await monitor.submitTaskResponse(for: task, decision: .reply, message: "  continue with tests  ")
        #expect(monitor.pendingTaskResponses[task.id] == submitted)
        #expect(submitted.message == "continue with tests")
        #expect(try repository.loadTaskResponses(taskID: task.id) == [submitted])

        monitor.stop()
        #expect(monitor.pendingTaskResponses.isEmpty)
    }

    @Test @MainActor
    func geminiAwaitingApprovalRoundTripsThroughMonitorAndHookConsumer() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-gemini-approval-\(UUID().uuidString)", isDirectory: true)
        let chatsDirectory = directory.appendingPathComponent("proj/chats", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: chatsDirectory, withIntermediateDirectories: true)

        let sessionID = "sess-approve-1"
        let sessionFile = chatsDirectory.appendingPathComponent("session-1.jsonl")
        let record = """
        {"sessionId":"\(sessionID)","type":"gemini","model":"gemini-2.5-pro","timestamp":"2026-12-29T12:00:00Z","toolCalls":[{"name":"run_shell_command","status":"awaiting_approval"}]}
        """
        try Data((record + "\n").utf8).write(to: sessionFile)

        let now = Date(timeIntervalSince1970: 1_798_545_600)
        let detector = GeminiSessionActivityDetector(sessionsRoot: directory)
        let repository = AIStateRepository(directoryURL: directory)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [detector], now: { now })
        defer { monitor.stop() }
        monitor.reload(includeUsageSamples: false)

        let task = try #require(monitor.state.tasks.first { $0.id == GeminiSessionActivityDetector.taskID(forSessionID: sessionID) })
        #expect(task.status == .blocked)

        let response = try await monitor.submitTaskResponse(for: task, decision: .allow, message: nil)
        #expect(monitor.pendingTaskResponses[task.id] == response)

        let consumed = try repository.takeNextTaskResponse(taskID: task.id)
        #expect(consumed == response)

        monitor.reload(includeUsageSamples: false)
        #expect(monitor.pendingTaskResponses[task.id] == nil)
    }

    @Test @MainActor
    func debugEnvironmentInjectsBlockedPreviewTasksWithoutPersistingThem() async throws {
        let now = Date(timeIntervalSince1970: 1_900_000_000)
        for env in [[:], [AITaskInlineApprovalDebug.environmentKey: ""], [AITaskInlineApprovalDebug.environmentKey: "0"]] {
            #expect(!AITaskInlineApprovalDebug.isEnabled(environment: env, isDebugBuild: true))
            #expect(AITaskInlineApprovalDebug.previewTasks(environment: env, isDebugBuild: true, now: now).isEmpty)
        }
        let enabledEnv = [AITaskInlineApprovalDebug.environmentKey: "1"]
        #expect(!AITaskInlineApprovalDebug.isEnabled(environment: enabledEnv, isDebugBuild: false))
        #expect(AITaskInlineApprovalDebug.previewTasks(environment: enabledEnv, isDebugBuild: false, now: now).isEmpty)
        #expect(AITaskInlineApprovalDebug.isEnabled(environment: enabledEnv, isDebugBuild: true))

        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-debug-inline-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let monitor = AIStateMonitor(
            directoryURL: directory,
            activityDetectors: [],
            availableProviders: [],
            environment: enabledEnv,
            now: { now }
        )
        defer { monitor.stop() }
        monitor.reload(includeUsageSamples: false)

        let gemini = try #require(monitor.state.tasks.first { $0.id == AITaskInlineApprovalDebug.geminiTaskID })
        let claude = try #require(monitor.state.tasks.first { $0.id == AITaskInlineApprovalDebug.claudeTaskID })
        #expect(gemini.status == .blocked && gemini.provider == .gemini)
        #expect(claude.status == .blocked && claude.provider == .claude && claude.sessionURL != nil)
        #expect(try repository.load().tasks.isEmpty)

        let response = try await monitor.submitTaskResponse(for: gemini, decision: .allow, message: "ok")
        #expect(try repository.takeNextTaskResponse(taskID: gemini.id) == response)
    }
}
