import Darwin
import Foundation
import IOKit.pwr_mgt
import Testing
@testable import ZislaKit

struct PowerAndLidSessionRegressionTests {
    @MainActor
    @Test
    func automaticDisableDowngradesManualLidSessionToTimedAndRestoresOnExpiry() async throws {
        let manager = RegressionPowerAssertionManager()
        let clock = RegressionExpiryScheduler()
        let session = RegressionLidSession()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)

        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        #expect(controller.keepDisplayAwake)
        #expect(session.currentMode == .manual)

        controller.setKeepDisplayAwake(false)

        #expect(!controller.keepDisplayAwake)
        #expect(controller.timedIdleSleepDeadline != nil)
        #expect(session.currentMode == .timed)
        #expect(session.setModeCalls == [.manual, .timed])

        await clock.scheduled[0].fire()

        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(!session.isActive)
        #expect(session.stopCalls == 1)
        #expect(session.cancelCalls == 0)
        #expect(manager.activeIDs.isEmpty)
    }

    @MainActor
    @Test
    func automaticDisableStillRestoresLidSleepOnExpiryWhenModeDowngradeFails() async throws {
        let manager = RegressionPowerAssertionManager()
        let clock = RegressionExpiryScheduler()
        let session = RegressionLidSession()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)

        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        session.failModeChange = true
        session.failStop = true

        controller.setKeepDisplayAwake(false)

        #expect(!controller.keepDisplayAwake)
        #expect(controller.timedIdleSleepDeadline != nil)
        #expect(session.setModeCalls == [.manual, .timed])

        await clock.scheduled[0].fire()

        #expect(session.stopCalls == 1)
        #expect(session.cancelCalls == 0)
        #expect(session.isActive)
        #expect(controller.timedIdleSleepDeadline != nil)
        #expect(controller.displayAwakeError == "无法恢复休眠设置，请重试结束计时。")

        let retry = try #require(clock.scheduled.dropFirst().first)
        session.failStop = false
        await retry.fire()

        #expect(session.stopCalls == 2)
        #expect(session.cancelCalls == 0)
        #expect(!session.isActive)
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(controller.displayAwakeError == nil)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func readSleepDisabledFailsPromptlyWhenOutputExceedsPipeBuffer() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-pipe-deadlock-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let script = directory.appendingPathComponent("oversized-pmset")
        try "#!/bin/sh\n/usr/bin/head -c 262144 /dev/zero | /usr/bin/tr '\\0' 'x'\n"
            .write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: script.path)

        let started = ContinuousClock.now
        #expect(throws: CocoaError(.fileReadCorruptFile)) {
            _ = try PMSetLidClosedDisplaySession.readSleepDisabled(pmsetPath: script.path)
        }
        #expect(started.duration(to: .now) < .seconds(2))
    }

    @Test
    func failedStartupHandshakeTerminatesHungHelperAndReleasesLock() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-hung-helper-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: directory) }

        let lockFile = directory.appendingPathComponent("system-executable")
        try Data().write(to: lockFile)
        let pidFile = directory.appendingPathComponent("helper.pid")
        defer {
            if let text = try? String(contentsOf: pidFile, encoding: .utf8),
               let pid = Int32(text),
               kill(pid, 0) == 0 {
                let exited = DispatchGroup()
                exited.enter()
                let watcher = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .global())
                watcher.setEventHandler { exited.leave() }
                watcher.activate()
                kill(pid, SIGKILL)
                _ = exited.wait(timeout: .now() + 2)
                watcher.cancel()
            }
        }

        let hungScript = """
        printf '%s' "$$" > '\(pidFile.path)'
        exec sleep 30
        """
        let hungLauncher = LidClosedDisplaySessionProcess(script: hungScript, lockPath: lockFile.path)
        #expect(throws: CocoaError.self) {
            _ = try hungLauncher.start()
        }

        let pid = try #require(Int32(String(contentsOf: pidFile, encoding: .utf8)))
        #expect(kill(pid, 0) != 0, "Failed handshake must terminate the hung helper process")

        let healthyScript = #"""
        printf 'ready\n'
        while IFS= read -r -n 1 request; do
            [ "$request" = s ] || exit 1
            printf 'restored\n'
            exit 0
        done
        """#
        let healthyLauncher = LidClosedDisplaySessionProcess(script: healthyScript, lockPath: lockFile.path)
        let session = try healthyLauncher.start()
        defer { session.cancel() }
        try session.stop()
    }

    @MainActor
    private func makeController(
        manager: RegressionPowerAssertionManager,
        session: RegressionLidSession,
        clock: RegressionExpiryScheduler
    ) -> PowerAssertionController {
        PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try session.start(mode: mode)
                return session
            },
            scheduleTimedIdleSleepExpiry: clock.schedule
        )
    }
}

@MainActor
private final class RegressionExpiryScheduler {
    struct ScheduledExpiry {
        let deadline: ContinuousClock.Instant
        let task: Task<Void, Never>
        let signal: AsyncStream<Void>.Continuation

        func fire() async {
            signal.finish()
            await task.value
        }
    }

    private(set) var scheduled: [ScheduledExpiry] = []

    func schedule(
        deadline: ContinuousClock.Instant,
        expire: @escaping @MainActor () async -> Void
    ) -> Task<Void, Never> {
        let trigger = AsyncStream<Void>.makeStream()
        let task = Task {
            for await _ in trigger.stream {}
            await expire()
        }
        scheduled.append(ScheduledExpiry(deadline: deadline, task: task, signal: trigger.continuation))
        return task
    }
}

private final class RegressionLidSession: LidClosedDisplaySession, @unchecked Sendable {
    private let lock = NSLock()
    private var mode: LidClosedDisplaySessionMode?
    private var recordedSetModeCalls: [LidClosedDisplaySessionMode] = []
    private var recordedStopCalls = 0
    private var recordedCancelCalls = 0
    var failModeChange = false
    var failStop = false

    var currentMode: LidClosedDisplaySessionMode? { lock.withLock { mode } }
    var isActive: Bool { currentMode != nil }
    var setModeCalls: [LidClosedDisplaySessionMode] { lock.withLock { recordedSetModeCalls } }
    var stopCalls: Int { lock.withLock { recordedStopCalls } }
    var cancelCalls: Int { lock.withLock { recordedCancelCalls } }

    func start(mode: LidClosedDisplaySessionMode) throws {
        lock.withLock { self.mode = mode }
    }

    func setMode(_ mode: LidClosedDisplaySessionMode) throws {
        try lock.withLock {
            recordedSetModeCalls.append(mode)
            guard self.mode != nil, !failModeChange else { throw CocoaError(.fileWriteUnknown) }
            self.mode = mode
        }
    }

    func stop() throws {
        try lock.withLock {
            recordedStopCalls += 1
            if failStop { throw CocoaError(.fileWriteUnknown) }
            mode = nil
        }
    }

    func cancel() {
        lock.withLock {
            recordedCancelCalls += 1
            mode = nil
        }
    }
}

@MainActor
private final class RegressionPowerAssertionManager: PowerAssertionManaging {
    private(set) var activeIDs: Set<IOPMAssertionID> = []
    private var nextID: IOPMAssertionID = 100

    func create(
        type _: CFString,
        name _: CFString,
        level _: IOPMAssertionLevel,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn {
        nextID += 1
        assertionID = nextID
        activeIDs.insert(nextID)
        return kIOReturnSuccess
    }

    func createTimed(
        type: CFString,
        name: CFString,
        timeout _: TimeInterval,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn {
        create(type: type, name: name, level: IOPMAssertionLevel(kIOPMAssertionLevelOn), assertionID: &assertionID)
    }

    func release(assertionID: IOPMAssertionID) -> IOReturn {
        activeIDs.remove(assertionID)
        return kIOReturnSuccess
    }
}
