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

    @Test(.timeLimit(.minutes(1))) @MainActor
    func pushSupersedesInFlightPollWithoutTransientOverwriteAndReloadsOnNextTick() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-script-monitor-race-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let time = OSAllocatedUnfairLock(initialState: start)

        let oldRecord = LiveActivityRecord(
            payload: LiveActivityPayload(id: "job", source: "ci", title: "Build", value: "10%", ttlSeconds: 10),
            now: start
        )
        let newRecord = LiveActivityRecord(
            payload: LiveActivityPayload(id: "job", source: "ci", title: "Build", value: "100%", ttlSeconds: 10),
            now: start.addingTimeInterval(1)
        )
        _ = try repository.pushLiveActivity(oldRecord.payload, at: start)

        let (pollEnteredStream, pollEnteredContinuation) = AsyncStream<Void>.makeStream()
        let releaseFirstPoll = DispatchSemaphore(value: 0)
        let pollAttempts = OSAllocatedUnfairLock(initialState: 0)
        let (ticks, pulse) = AsyncStream<Void>.makeStream()
        let monitor = ScriptStatusMonitor(
            repository: repository,
            now: { time.withLock { $0 } },
            waitForRefresh: {
                var tick = ticks.makeAsyncIterator()
                _ = await tick.next()
                try Task.checkCancellation()
            },
            loadLiveActivities: { date in
                let attempt = pollAttempts.withLock { count -> Int in
                    count += 1
                    return count
                }
                if attempt == 1 {
                    pollEnteredContinuation.yield()
                    _ = releaseFirstPoll.wait(timeout: .now() + 5)
                    return [oldRecord]
                }
                return try repository.loadLiveActivities(at: date)
            }
        )

        var observed: [[LiveActivityRecord]] = []
        let subscription = monitor.$liveActivities.sink { observed.append($0) }
        defer {
            releaseFirstPoll.signal()
            monitor.setEnabled(false)
            subscription.cancel()
            pollEnteredContinuation.finish()
            pulse.finish()
        }

        monitor.setEnabled(true)
        var enteredIterator = pollEnteredStream.makeAsyncIterator()
        #expect(await enteredIterator.next() != nil)

        // Socket push writes the newer record and applies it directly on the main actor.
        _ = try repository.pushLiveActivity(newRecord.payload, at: newRecord.updatedAt)
        monitor.applyLiveActivities([newRecord])
        #expect(monitor.liveActivities == [newRecord])

        // Release the older in-flight poll; it must not revert liveActivities to oldRecord.
        releaseFirstPoll.signal()
        for _ in 0..<10 {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(!observed.contains([oldRecord]))
        #expect(monitor.liveActivities == [newRecord])

        // Next poll reloads because storageToken was invalidated, so expiry still takes effect.
        time.withLock { $0 = start.addingTimeInterval(20) }
        pulse.yield()
        for _ in 0..<20 where !monitor.liveActivities.isEmpty {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(monitor.liveActivities.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) @MainActor
    func disablingLiveActivitiesClearsRecordsWithoutAffectingCardsAndReenableReloads() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-monitor-toggle-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let now = Date(timeIntervalSince1970: 1_760_000_000)
        let repository = AIStateRepository(directoryURL: directory)
        let card = ScriptStatusCard(id: "card-1", title: "Deploy", value: "OK")
        let payload = LiveActivityPayload(
            id: "live-1",
            source: "ci",
            title: "Build",
            value: "50%",
            progress: 0.5,
            tone: .info,
            ttlSeconds: 120
        )
        try repository.upsertScriptStatusCard(card, at: now)
        let record = try repository.pushLiveActivity(payload, at: now)

        let (ticks, pulse) = AsyncStream<Void>.makeStream()
        let monitor = ScriptStatusMonitor(
            repository: repository,
            now: { now },
            waitForRefresh: {
                var tick = ticks.makeAsyncIterator()
                _ = await tick.next()
                try Task.checkCancellation()
            }
        )
        defer {
            monitor.setEnabled(false)
            pulse.finish()
        }

        monitor.setEnabled(true)
        for _ in 0..<20 where monitor.cards != [card] || monitor.liveActivities != [record] {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(monitor.cards == [card])
        #expect(monitor.liveActivities == [record])

        monitor.setLiveActivitiesEnabled(false)
        #expect(monitor.liveActivities.isEmpty)
        #expect(monitor.cards == [card])

        // Direct socket pushes are ignored while live activities are disabled.
        monitor.applyLiveActivities([record])
        #expect(monitor.liveActivities.isEmpty)

        // Writing while disabled advances storageToken on the next poll; liveActivities stay empty while cards update.
        let card2 = ScriptStatusCard(id: "card-2", title: "Release", value: "Queued")
        let payload2 = LiveActivityPayload(
            id: "live-2",
            source: "ci",
            title: "Deploy",
            value: "10%",
            progress: 0.1,
            tone: .info,
            ttlSeconds: 120
        )
        try repository.upsertScriptStatusCard(card2, at: now)
        _ = try repository.pushLiveActivity(payload2, at: now)
        pulse.yield()
        for _ in 0..<20 where Set(monitor.cards.map(\.id)) != ["card-1", "card-2"] {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(monitor.liveActivities.isEmpty)
        #expect(Set(monitor.cards.map(\.id)) == ["card-1", "card-2"])

        // Re-enabling reloads persisted non-expired records even without a further storage token change.
        monitor.setLiveActivitiesEnabled(true)
        pulse.yield()
        for _ in 0..<20 where Set(monitor.liveActivities.map(\.id)) != ["live-1", "live-2"] {
            await Task.yield()
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(Set(monitor.liveActivities.map(\.id)) == ["live-1", "live-2"])
    }
}
