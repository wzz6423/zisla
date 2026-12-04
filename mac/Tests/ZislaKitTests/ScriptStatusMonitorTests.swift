import Combine
import Foundation
import os
import Testing
import ZislaCore
@testable import ZislaKit

struct ScriptStatusMonitorTests {
    @Test(.timeLimit(.minutes(1))) @MainActor
    func followsIndependentEnableRewriteExpiryRemoveAndRestart() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-script-monitor-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let time = OSAllocatedUnfairLock(initialState: start)
        let (ticks, pulse) = AsyncStream<Void>.makeStream()
        let monitor = ScriptStatusMonitor(repository: repository, now: { time.withLock { $0 } }, waitForRefresh: {
            var tick = ticks.makeAsyncIterator()
            _ = await tick.next()
            try Task.checkCancellation()
        })
        let (updates, update) = AsyncStream<[ScriptStatusCard]>.makeStream()
        let subscription = monitor.$cards.sink { _ = update.yield($0) }
        defer {
            monitor.setEnabled(false)
            subscription.cancel()
            pulse.finish()
            update.finish()
        }
        var states = updates.makeAsyncIterator()

        let checks = ScriptStatusCard(id: "ci", title: "GitHub checks", value: "1/2", expiresAt: start.addingTimeInterval(4))
        let server = ScriptStatusCard(id: "server", title: "Local server", value: "Ready")
        try repository.upsertScriptStatusCard(checks, at: start)
        try repository.upsertScriptStatusCard(server, at: start)
        #expect(await states.next() == [])
        #expect(!(await monitor.isCurrent(checks)))

        monitor.setEnabled(true)
        #expect(await states.next() == [checks, server])
        #expect(await monitor.isCurrent(checks))

        let revised = ScriptStatusCard(id: "ci", title: "GitHub checks", value: "2/2", expiresAt: start.addingTimeInterval(5))
        try repository.upsertScriptStatusCard(revised, at: start)
        #expect(!(await monitor.isCurrent(checks)))
        pulse.yield()
        #expect(await states.next() == [revised, server])

        time.withLock { $0 = start.addingTimeInterval(5) }
        pulse.yield()
        #expect(await states.next() == [server])
        #expect(!(await monitor.isCurrent(revised)))

        #expect(try repository.removeScriptStatusCard(id: server.id))
        #expect(!(await monitor.isCurrent(server)))
        pulse.yield()
        #expect(await states.next() == [])

        try repository.upsertScriptStatusCard(server, at: start)
        pulse.yield()
        #expect(await states.next() == [server])
        monitor.setEnabled(false)
        #expect(await states.next() == [])
        #expect(!(await monitor.isCurrent(server)))
        monitor.setEnabled(true)
        #expect(await states.next() == [server])
    }
}
