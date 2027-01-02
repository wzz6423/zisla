import Foundation
import os
import SQLite3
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

    @Test @MainActor
    func submitTaskResponseDoesNotRestoreConsumedOrStoppedPendingState() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-monitor-race-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let timestamp = Date(timeIntervalSince1970: 1_900_000_000)
        let repository = AIStateRepository(directoryURL: directory)
        let task = AIProgressTask(id: "hook-race-1", provider: .claude, title: "Claude", progress: nil, status: .blocked, updatedAt: timestamp)
        try repository.upsert(task)

        let armed = OSAllocatedUnfairLock(initialState: false)
        let nowCalled = OSAllocatedUnfairLock(initialState: false)
        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: {
            if armed.withLock({ $0 }) {
                nowCalled.withLock { $0 = true }
            }
            return timestamp
        })
        monitor.reload(includeUsageSamples: false)

        // Hold a SQLite write lock so the continuation cannot resume until MainActor runs the interleaved steps.
        var locker: OpaquePointer? = try openWriteLock(at: repository.databaseURL)
        defer { releaseWriteLock(&locker) }

        armed.withLock { $0 = true }
        let submitTask = Task { @MainActor in
            try await monitor.submitTaskResponse(for: task, decision: .allow)
        }
        while !nowCalled.withLock({ $0 }) {
            await Task.yield()
        }
        releaseWriteLock(&locker)

        // Stay synchronously on MainActor so submitTaskResponse resumes only after reload -> consume -> reload.
        let deadline = ContinuousClock.now.advanced(by: .seconds(2))
        while (try repository.loadTaskResponses(taskID: task.id)).isEmpty {
            guard ContinuousClock.now < deadline else {
                Issue.record("Timed out waiting for enqueued task response")
                break
            }
            usleep(1_000)
        }
        monitor.reload(includeUsageSamples: false)
        #expect(monitor.pendingTaskResponses[task.id]?.decision == .allow)
        let consumed = try repository.takeNextTaskResponse(taskID: task.id)
        #expect(consumed?.decision == .allow)
        monitor.reload(includeUsageSamples: false)
        #expect(monitor.pendingTaskResponses[task.id] == nil)

        let submitted = try await submitTask.value
        #expect(submitted == consumed)
        #expect(monitor.pendingTaskResponses[task.id] == nil)

        // Stopping while submitTaskResponse is in flight must not repopulate pendingTaskResponses.
        // Use a fresh monitor with no persistedStorageChangeToken so only refreshGeneration blocks the stale write.
        let freshNowCalled = OSAllocatedUnfairLock(initialState: false)
        let freshMonitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: {
            freshNowCalled.withLock { $0 = true }
            return timestamp
        })
        locker = try openWriteLock(at: repository.databaseURL)
        let stoppedSubmitTask = Task { @MainActor in
            try await freshMonitor.submitTaskResponse(for: task, decision: .deny)
        }
        while !freshNowCalled.withLock({ $0 }) {
            await Task.yield()
        }
        freshMonitor.stop()
        releaseWriteLock(&locker)

        let stoppedResponse = try await stoppedSubmitTask.value
        #expect(stoppedResponse.decision == .deny)
        #expect(freshMonitor.pendingTaskResponses.isEmpty)
    }

    @Test @MainActor
    func rapidDirectoryEventsDoNotStarveBlockedTaskReload() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-monitor-starve-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let timestamp = Date(timeIntervalSince1970: 1_900_000_000)
        let repository = AIStateRepository(directoryURL: directory)
        let sentinel = AIProgressTask(id: "sentinel", provider: .claude, title: "Sentinel", progress: nil, status: .running, updatedAt: timestamp)
        try repository.upsert(sentinel)

        let monitor = AIStateMonitor(directoryURL: directory, activityDetectors: [], now: { timestamp })
        monitor.start()
        defer { monitor.stop() }

        let startupDeadline = ContinuousClock.now.advanced(by: .seconds(2))
        while !monitor.state.tasks.contains(where: { $0.id == sentinel.id }), ContinuousClock.now < startupDeadline {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(monitor.state.tasks.contains(where: { $0.id == sentinel.id }))

        let blocked = AIProgressTask(id: "blocked-during-burst", provider: .gemini, title: "Gemini", progress: nil, status: .blocked, updatedAt: timestamp)
        try repository.upsert(blocked)

        // Emit directory events every 40ms across 360ms (< 100ms debounce) with no quiet gap.
        let touchFile = directory.appendingPathComponent("watcher-churn")
        var loadedDuringBurst = false
        for iteration in 0..<9 {
            if iteration % 2 == 0 {
                try Data([UInt8(iteration)]).write(to: touchFile)
            } else {
                try? FileManager.default.removeItem(at: touchFile)
            }
            try await Task.sleep(for: .milliseconds(40))
            if monitor.state.tasks.contains(where: { $0.id == blocked.id && $0.status == .blocked }) {
                loadedDuringBurst = true
                break
            }
        }
        #expect(loadedDuringBurst)
    }

    private func openWriteLock(at url: URL) throws -> OpaquePointer {
        var database: OpaquePointer?
        try #require(sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        let handle = try #require(database)
        guard sqlite3_exec(handle, "BEGIN IMMEDIATE", nil, nil, nil) == SQLITE_OK else {
            sqlite3_close(handle)
            throw AIStateRepositoryError.storageFailure("failed to acquire test write lock")
        }
        return handle
    }

    private func releaseWriteLock(_ database: inout OpaquePointer?) {
        guard let handle = database else { return }
        sqlite3_exec(handle, "COMMIT", nil, nil, nil)
        sqlite3_close(handle)
        database = nil
    }
}
