import AVFoundation
import Combine
import Foundation
import IOKit.pwr_mgt
import Testing
import UserNotifications
import ZislaCore
@testable import ZislaKit

struct PomodoroEngineTests {
    @Test(arguments: [PomodoroMode.focus, .rest])
    func progressUsesTheConfiguredDurationAndFreezesUntilResumed(mode: PomodoroMode) {
        let start = Date(timeIntervalSince1970: 10_000)
        var engine = PomodoroEngine(mode: mode, focusDuration: 100, restDuration: 40)
        let duration = engine.duration(for: mode)
        #expect(engine.progress(at: start) == 0)
        engine.start(at: start)
        #expect(engine.progress(at: start.addingTimeInterval(duration / 4)) == 0.25)
        engine.pause(at: start.addingTimeInterval(duration / 2))
        let resumedAt = start.addingTimeInterval(10_000)
        #expect(engine.progress(at: resumedAt) == 0.5)
        engine.start(at: resumedAt)
        #expect(engine.progress(at: resumedAt.addingTimeInterval(duration / 4)) == 0.75)
        #expect(engine.progress(at: resumedAt.addingTimeInterval(duration)) == 1)
        engine.completeIfNeeded(at: resumedAt.addingTimeInterval(duration))
        #expect(engine.mode == mode.next && engine.progress(at: resumedAt) == 0)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, -1, 0, 100_000])
    func progressStaysFiniteAndBoundedForInvalidDurationsAndRemainingTime(value: Double) {
        let date = Date(timeIntervalSince1970: 10_000)
        var engine = PomodoroEngine(phase: .paused, remainingWhenPaused: value,
                                    focusDuration: value, restDuration: value)
        #expect((0...1).contains(engine.progress(at: date)))
        engine.startWithRemaining(value, at: date)
        #expect((0...1).contains(engine.progress(at: date)))
        engine.startWithRemaining(2000, at: date)
        engine.focusDuration = 100
        #expect(engine.progress(at: date) == 0)
        engine.reset()
        #expect(engine.progress(at: date) == 0)
    }

    @Test
    func startTransitionsIdleToRunningWithDeadline() {
        var engine = PomodoroEngine()
        let now = Date(timeIntervalSince1970: 1_000_000)

        engine.start(at: now)

        #expect(engine.phase == .running)
        #expect(engine.mode == .focus)
        #expect(engine.deadline == now.addingTimeInterval(25 * 60))
        #expect(abs(engine.remaining(at: now) - 25 * 60) < 0.001)
    }

    @Test
    func pauseDoesNotAdvanceRemaining() {
        var engine = PomodoroEngine()
        let t0 = Date(timeIntervalSince1970: 2_000_000)
        engine.start(at: t0)

        let t1 = t0.addingTimeInterval(90)
        engine.pause(at: t1)
        let remainingAtPause = engine.remaining(at: t1)

        let t2 = t1.addingTimeInterval(120)
        #expect(engine.phase == .paused)
        #expect(abs(engine.remaining(at: t2) - remainingAtPause) < 0.001)
        #expect(abs(remainingAtPause - (25 * 60 - 90)) < 0.001)
    }

    @Test
    func completionSwitchesToNextModeIdle() {
        var engine = PomodoroEngine()
        let now = Date(timeIntervalSince1970: 3_000_000)
        engine.startWithRemaining(1, at: now)

        let completed = engine.completeIfNeeded(at: now.addingTimeInterval(1.1))
        #expect(completed)
        #expect(engine.mode == .rest)
        #expect(engine.phase == .idle)
        #expect(abs(engine.remaining(at: now) - 5 * 60) < 0.001)

        engine.startWithRemaining(0.5, at: now)
        let completedRest = engine.completeIfNeeded(at: now.addingTimeInterval(1))
        #expect(completedRest)
        #expect(engine.mode == .focus)
        #expect(engine.phase == .idle)
    }

    @Test
    func resetKeepsModeAndRestoresDuration() {
        var engine = PomodoroEngine(mode: .rest, phase: .paused, remainingWhenPaused: 12)
        engine.reset()
        #expect(engine.phase == .idle)
        #expect(engine.mode == .rest)
        #expect(engine.remaining() == 5 * 60)
    }

    @Test
    func formatMMSSUsesMinutesAndSecondsBelowOneHour() {
        var engine = PomodoroEngine()
        let now = Date(timeIntervalSince1970: 4_000_000)
        engine.startWithRemaining(61.2, at: now)
        #expect(PomodoroEngine.formatMMSS(at: now, engine: engine).count == 5)
    }

    @Test
    func formatMMSSIncludesAllComponentsForCustomLongDuration() {
        let engine = PomodoroEngine(focusDuration: 3_723)
        let now = Date(timeIntervalSince1970: 5_000_000)

        #expect(PomodoroEngine.formatMMSS(at: now, engine: engine) == "01:02:03")
    }

    @Test
    func formatHHMMSSIncludesZeroHourComponent() {
        let engine = PomodoroEngine(focusDuration: 29 * 60 + 28)
        let now = Date(timeIntervalSince1970: 6_000_000)

        #expect(PomodoroEngine.formatHHMMSS(at: now, engine: engine) == "00:29:28")
    }

    @Test
    func formatHHMMSSKeepsHoursForLongDurations() {
        let engine = PomodoroEngine(focusDuration: 3_723)
        let now = Date(timeIntervalSince1970: 7_000_000)
        #expect(PomodoroEngine.formatHHMMSS(at: now, engine: engine) == "01:02:03")
    }

    @Test
    func formatHHMMSSReflectsPausedRemaining() {
        var engine = PomodoroEngine()
        let t0 = Date(timeIntervalSince1970: 8_000_000)
        engine.startWithRemaining(90, at: t0)
        engine.pause(at: t0.addingTimeInterval(30))
        let later = t0.addingTimeInterval(300)
        #expect(PomodoroEngine.formatHHMMSS(at: later, engine: engine) == "00:01:00")
    }

    @Test
    func formatMMSSUnchangedBelowOneHourWhenHHMMSSPadsHours() {
        var engine = PomodoroEngine()
        let now = Date(timeIntervalSince1970: 9_000_000)
        engine.startWithRemaining(29 * 60 + 28, at: now)
        #expect(PomodoroEngine.formatMMSS(at: now, engine: engine) == "29:28")
        #expect(PomodoroEngine.formatHHMMSS(at: now, engine: engine) == "00:29:28")
    }

    @Test
    func invalidAndOversizedDurationsAreNormalizedBeforeFormatting() {
        let invalid = PomodoroEngine(focusDuration: .nan, restDuration: -Double.infinity)
        #expect(invalid.focusDuration == PomodoroMode.focus.duration)
        #expect(invalid.restDuration == PomodoroMode.rest.duration)

        let oversized = PomodoroEngine(focusDuration: .greatestFiniteMagnitude)
        #expect(oversized.focusDuration == PomodoroEngine.maximumDuration)
        #expect(!PomodoroEngine.formatMMSS(engine: oversized).isEmpty)
    }
}

@MainActor
struct PomodoroServiceTests {
    @Test(arguments: AppLanguage.allCases)
    func countdownNoticesShareTheClockProgressAndLanguageAcrossBothSides(language: AppLanguage) throws {
        let suiteName = "PomodoroCountdownNotices.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var now = Date(timeIntervalSince1970: 10_000)
        var notifications = 0
        var sounds = 0
        let service = PomodoroService(notificationRequestHandler: { _ in notifications += 1 },
                                      defaults: defaults, completionSoundHandler: { sounds += 1 }, language: { language }, now: { now })
        defer { service.stop() }
        service.setFocusDuration(100)
        service.setRestDuration(40)
        for mode in [PomodoroMode.focus, .rest] {
            service.start()
            let duration = service.engine.duration(for: mode)
            now += duration / 4
            service.tick()
            for side in [NoticeSide.left, .right] {
                let notice = service.focusCountdownNotice(for: side)
                #expect(notice.id == service.focusCountdownNoticeID(for: side))
                #expect(notice.title == AppLocalization.string(mode.title, language: language))
                #expect(notice.detail == service.displayClockWithHours)
                #expect(notice.progress == 0.25 && notice.createdAt == now && notice.side == side)
            }
            service.pause()
            let paused = service.focusCountdownNotice(for: .left)
            now += 10_000
            #expect(service.focusCountdownNotice(for: .left).detail == paused.detail)
            #expect(service.focusCountdownNotice(for: .left).progress == paused.progress)
            #expect(notifications == (mode == .focus ? 0 : 1) && sounds == notifications)
            service.start()
            now += duration * 0.75
            service.tick()
            #expect(service.mode == mode.next && service.phase == .idle)
            #expect(service.focusCountdownNotice(for: .left).progress == 0)
        }
        #expect(notifications == 2 && sounds == 2)
    }

    @Test
    func restartedFocusSessionUsesNewCountdownPresentationIDs() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = PomodoroService(
            notificationRequestHandler: { _ in },
            defaults: defaults
        )

        service.start()
        let firstLeftID = service.focusCountdownNoticeID(for: .left)
        let firstRightID = service.focusCountdownNoticeID(for: .right)

        service.start()
        #expect(service.focusCountdownNoticeID(for: .left) == firstLeftID)
        #expect(service.focusCountdownNoticeID(for: .right) == firstRightID)

        service.reset()
        service.start()
        let secondLeftID = service.focusCountdownNoticeID(for: .left)
        let secondRightID = service.focusCountdownNoticeID(for: .right)

        #expect(firstLeftID.hasPrefix(PomodoroService.focusCountdownNoticeIDPrefix))
        #expect(firstRightID.hasPrefix(PomodoroService.focusCountdownNoticeIDPrefix))
        #expect(firstLeftID != secondLeftID)
        #expect(firstRightID != secondRightID)
    }

    @Test
    func bundledCompletionMelodyLastsFiveToSixSeconds() throws {
        let url = try #require(PomodoroCompletionSound.resourceURL())
        let player = try AVAudioPlayer(contentsOf: url)

        #expect(player.numberOfChannels == 2)
        #expect((5...6).contains(player.duration))
    }

    @Test
    func completionSoundsOnceForEachModeWithoutASecondNotificationSound() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var now = Date(timeIntervalSince1970: 10_000_000)
        var sounds = 0
        var requests: [UNNotificationRequest] = []
        let service = PomodoroService(
            notificationRequestHandler: { requests.append($0) },
            defaults: defaults,
            completionSoundHandler: { sounds += 1 },
            now: { now }
        )
        service.setFocusDuration(1)
        service.setRestDuration(1)
        service.start()

        now = now.addingTimeInterval(1)
        service.tick()

        #expect(service.phase == .idle)
        #expect(service.mode == .rest)
        #expect(requests.count == 1)
        #expect(requests[0].content.sound == nil)
        #expect(sounds == 1)

        service.tick()
        #expect(sounds == 1)
        #expect(requests.count == 1)

        service.start()
        now = now.addingTimeInterval(1)
        service.tick()
        #expect(service.mode == .focus)
        #expect(sounds == 2)
        #expect(requests.count == 2)
    }

    @Test
    func mutedCompletionDoesNotSoundOrSendANotification() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var now = Date(timeIntervalSince1970: 10_000_000)
        var sounds = 0
        var notifications = 0
        let service = PomodoroService(
            notificationRequestHandler: { _ in notifications += 1 },
            defaults: defaults,
            completionSoundHandler: { sounds += 1 },
            now: { now }
        )
        service.notificationsMuted = true
        service.setFocusDuration(1)
        service.start()

        now = now.addingTimeInterval(1)
        service.tick()

        #expect(service.phase == .idle)
        #expect(sounds == 0)
        #expect(notifications == 0)
    }

    @Test
    func pauseResetAndStopDoNotSound() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        var now = Date(timeIntervalSince1970: 10_000_000)
        var sounds = 0
        let service = PomodoroService(
            notificationRequestHandler: { _ in },
            defaults: defaults,
            completionSoundHandler: { sounds += 1 },
            now: { now }
        )
        service.setFocusDuration(1)

        service.start()
        service.pause()
        now = now.addingTimeInterval(2)
        service.tick()
        #expect(sounds == 0)

        service.start()
        service.reset()
        service.tick()
        #expect(sounds == 0)

        service.start()
        service.stop()
        service.tick()
        #expect(sounds == 0)
    }

    @Test
    func simultaneousCountdownChangesPublishOneConsistentSnapshotPerBatch() throws {
        let suite = "PomodoroServiceTests.\(UUID())"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var now = Date(timeIntervalSince1970: 10_000)
        var completed: [String] = []
        var sounds = 0
        let service = PomodoroService(
            notificationRequestHandler: { completed.append($0.content.title) }, defaults: defaults,
            completionSoundHandler: { sounds += 1 }, language: { .english }, now: { now }
        )
        defer { service.stop() }
        let expiring = service.addCountdown(name: "Toast", duration: 2)
        let first = service.addCountdown(name: "Tea", duration: 3)
        let later = service.addCountdown(name: "Meeting", duration: 20)
        let second = service.addCountdown(name: "Coffee", duration: 3)
        for id in [first, later, second] { service.toggleCountdown(id: id) }
        let group = try #require(service.countdownNotices(for: .left).first?.metadata?["timerIDs"])
            .components(separatedBy: ",")
        service.toggleCountdown(id: expiring)
        var snapshots: [[CountdownTimer]] = []
        let observation = service.$countdowns.dropFirst().sink { snapshots.append($0) }
        defer { observation.cancel() }

        now += 0.25
        service.tick()
        #expect(snapshots.isEmpty)
        now += 0.75
        service.tick()
        #expect(snapshots.count == 1)
        #expect(snapshots.last?.map(\.displayClock) == ["00:01", "00:02", "00:19", "00:02"])

        for phase in [PomodoroPhase.paused, .running] {
            snapshots.removeAll()
            now += 1
            service.toggleCountdownGroup(group)
            #expect(snapshots.count == 1)
            #expect(snapshots.last?.map(\.engine.phase) == [phase, .running, phase])
            #expect(snapshots.last?.map(\.displayClock) == ["00:01", phase == .paused ? "00:18" : "00:17", "00:01"])
            #expect(completed == ["Toast"] && sounds == 1)
        }

        snapshots.removeAll()
        now += 1
        service.toggleCountdownGroup(group)
        service.tick()
        service.tick()
        #expect(snapshots.count == 1)
        #expect(snapshots.last?.map(\.id) == [later])
        #expect(snapshots.last?.first?.displayClock == "00:16")
        #expect(completed == ["Toast", "Tea", "Coffee"] && sounds == 3)
    }

    @Test
    func refreshDisplayPublishesOnlyWhenClockTextChanges() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let service = PomodoroService(defaults: defaults)
        var clocks: [String] = []
        let observation = service.$displayClock
            .dropFirst()
            .sink { clocks.append($0) }

        service.refreshDisplay()
        #expect(clocks.isEmpty)

        service.setFocusDuration(26 * 60)
        #expect(clocks == ["26:00"])
        withExtendedLifetime(observation) {}
    }

    @Test
    func corruptedStoredDurationsFallBackToDefaultsAndStaySafe() {
        let suiteName = "PomodoroServiceTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(-1.0, forKey: "zisla.pomodoro.focusDuration")
        defaults.set(Double.nan, forKey: "zisla.pomodoro.restDuration")

        let service = PomodoroService(defaults: defaults)

        #expect(service.focusDuration == PomodoroMode.focus.duration)
        #expect(service.restDuration == PomodoroMode.rest.duration)
        #expect(service.displayClock == "25:00")
        #expect(defaults.double(forKey: "zisla.pomodoro.focusDuration") == PomodoroMode.focus.duration)
        #expect(defaults.double(forKey: "zisla.pomodoro.restDuration") == PomodoroMode.rest.duration)

        service.setFocusDuration(.greatestFiniteMagnitude)
        #expect(service.focusDuration == PomodoroEngine.maximumDuration)
        #expect(!service.displayClock.isEmpty)
    }
}

@MainActor
struct PowerAssertionControllerTests {
    private static let displayType = kIOPMAssertPreventUserIdleDisplaySleep as String
    private static let idleSystemType = kIOPMAssertPreventUserIdleSystemSleep as String

    @Test(arguments: [1.0, 1_800.0, UserCareInterval.maximumSeconds])
    func timedKeepAwakePreventsLidSleepAndRestoresItAtExpiry(duration: TimeInterval) async throws {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        controller.setAIActivityActive(true)
        let before = ContinuousClock.now

        #expect(await controller.startTimedIdleSleepPrevention(for: duration))
        let deadline = try #require(controller.timedIdleSleepDeadline)
        #expect(deadline >= before.advanced(by: .seconds(duration)))
        #expect(deadline <= ContinuousClock.now.advanced(by: .seconds(duration)))
        #expect(clock.scheduled.first?.deadline == deadline)
        #expect(manager.createdTypes == [Self.idleSystemType, Self.displayType])
        #expect(manager.timedIdleSleepTimeouts == [duration, duration])
        #expect(manager.activeIDs.count == 2)
        #expect(session.isActive, "The timer must also prevent lid-close sleep")
        #expect(session.currentMode == .timed)
        #expect(!controller.keepDisplayAwake)
        #expect(!controller.preventIdleSystemSleep)

        await clock.scheduled[0].fire()

        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs.isEmpty)
        #expect(!session.isActive)
    }

    @Test
    func disabledAndInvalidTimedIdleSleepRequestsDoNotAcquireAssertions() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session)

        #expect(await !controller.startTimedIdleSleepPrevention(for: 1_800))
        controller.setTimedIdleSleepPreventionEnabled(true)
        for invalid in [0, -1, .nan, .infinity, UserCareInterval.maximumSeconds + 1] {
            #expect(await !controller.startTimedIdleSleepPrevention(for: invalid))
        }
        #expect(manager.timedIdleSleepTimeouts.isEmpty)
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(session.starts == 0)
    }

    @Test(arguments: [false, true])
    func timedKeepAwakeStartRollsBackPartialFailureAndAllowsRetry(failDisplay: Bool) async {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setKeepDisplayAwake(true)
        controller.setPreventIdleSystemSleep(true)
        controller.setAIActivityActive(true)
        let otherIDs = manager.activeIDs
        manager.failingTypes = [failDisplay ? Self.displayType : Self.idleSystemType]
        controller.setTimedIdleSleepPreventionEnabled(true)

        #expect(await !controller.startTimedIdleSleepPrevention(for: 1_800))
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs == otherIDs)
        #expect(manager.releaseCallCount == (failDisplay ? 1 : 0))
        #expect(clock.scheduled.isEmpty)
        #expect(!session.isActive)
        manager.failingTypes = []
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        #expect(manager.activeIDs.subtracting(otherIDs).count == 2)
        controller.releaseAll()
        #expect(!session.isActive)
    }

    @Test
    func deniedTimedAuthorizationDoesNotStartAndCanBeRetried() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session)
        controller.setTimedIdleSleepPreventionEnabled(true)
        session.failStart = true

        #expect(await !controller.startTimedIdleSleepPrevention(for: 1_800))
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs.isEmpty)
        session.failStart = false

        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        #expect(session.currentMode == .timed)
        await controller.cancelTimedIdleSleepPrevention()
    }

    @Test(arguments: [false, true])
    func disablingOrCancellingDuringAuthorizationRejectsLateTimedStartup(disableSetting: Bool) async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let gate = DisplayAuthorizationGate()
        let controller = PowerAssertionController(manager: manager, startLidClosedSession: { mode in
            await gate.wait()
            try session.start(mode: mode)
            return session
        })
        controller.setTimedIdleSleepPreventionEnabled(true)
        let pending = Task { await controller.startTimedIdleSleepPrevention(for: 1_800) }
        for await _ in gate.started.stream { break }

        #expect(await !controller.startTimedIdleSleepPrevention(for: 3_600))
        if disableSetting {
            controller.setTimedIdleSleepPreventionEnabled(false)
            controller.setTimedIdleSleepPreventionEnabled(true)
        } else {
            await controller.cancelTimedIdleSleepPrevention()
        }
        gate.resume()

        #expect(await !pending.value)
        #expect(!session.isActive)
        #expect(manager.activeIDs.isEmpty)
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(!controller.isChangingDisplayAwake)
    }

    @Test
    func failedTimedRestoreKeepsTheTimerAvailableForRetry() async throws {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let clock = ManualTimedIdleSleepScheduler()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let deadline = try #require(controller.timedIdleSleepDeadline)
        session.failStop = true

        await clock.scheduled[0].fire()

        #expect(controller.timedIdleSleepDeadline == deadline)
        #expect(session.isActive)
        #expect(controller.displayAwakeError == "无法恢复休眠设置，请重试结束计时。")
        session.failStop = false
        await controller.cancelTimedIdleSleepPrevention()
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(!session.isActive)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test(arguments: [false, true])
    func failedTimedStopRetriesAfterExpiryWithoutAnotherClick(expireDuringStop: Bool) async throws {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let clock = ManualTimedIdleSleepScheduler()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        session.failStop = true

        if expireDuringStop {
            let started = AsyncStream<Void>.makeStream()
            let resume = DispatchSemaphore(value: 0)
            session.beforeStop = {
                started.continuation.yield(())
                started.continuation.finish()
                _ = resume.wait(timeout: .now() + 2)
            }
            let ending = Task { await controller.cancelTimedIdleSleepPrevention() }
            for await _ in started.stream { break }
            await clock.scheduled[0].fire()
            resume.signal()
            await ending.value
            session.beforeStop = nil
        } else {
            await clock.scheduled[0].fire()
        }

        let retry = try #require(clock.scheduled.dropFirst().first)
        await retry.fire()
        let secondRetry = try #require(clock.scheduled.dropFirst(2).first)
        #expect(secondRetry.deadline > retry.deadline, "A failed retry must back off")
        session.failStop = false
        await secondRetry.fire()

        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(controller.displayAwakeError == nil)
        #expect(!session.isActive)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func tearingDownCancelsAQueuedRestoreForTheOldTimer() async throws {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let clock = ManualTimedIdleSleepScheduler()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        session.failStop = true
        await clock.scheduled[0].fire()
        let retry = try #require(clock.scheduled.dropFirst().first)

        controller.releaseAll()
        session.failStop = false
        #expect(await controller.startTimedIdleSleepPrevention(for: 3_600))
        let deadline = controller.timedIdleSleepDeadline
        await retry.fire()

        #expect(controller.timedIdleSleepDeadline == deadline)
        #expect(session.isActive)
        #expect(manager.activeIDs.count == 2)
    }

    @Test
    func queuedManualPromotionCommitsBeforeTeardownCanObserveIt() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))

        let sent = AsyncStream<Void>.makeStream()
        let resume = DispatchSemaphore(value: 0)
        session.afterModeChange = {
            sent.continuation.yield(())
            sent.continuation.finish()
            if !Thread.isMainThread { _ = resume.wait(timeout: .now() + 2) }
        }
        let promotion = Task { await controller.setKeepDisplayAwakeIncludingLidClose(true) }
        for await _ in sent.stream { break }

        #expect(controller.keepDisplayAwake, "The helper must never be in manual mode before the controller has committed")
        controller.releaseAll()
        resume.signal()
        await promotion.value

        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func earlyCancellationAndLateExpiryCannotAffectASecondRequest() async throws {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let controller = makeController(manager: manager, session: FakeLidClosedDisplaySession(), clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let firstDeadline = try #require(controller.timedIdleSleepDeadline)
        #expect(await !controller.startTimedIdleSleepPrevention(for: 3_600))
        #expect(controller.timedIdleSleepDeadline == firstDeadline)
        #expect(manager.timedIdleSleepTimeouts == [1_800, 1_800])

        await controller.cancelTimedIdleSleepPrevention()
        await controller.cancelTimedIdleSleepPrevention()
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(manager.activeIDs.isEmpty)
        #expect(manager.releaseCallCount == 2)

        #expect(await controller.startTimedIdleSleepPrevention(for: 3_600))
        let nextDeadline = try #require(controller.timedIdleSleepDeadline)
        let nextIDs = manager.activeIDs
        await clock.scheduled[0].fire()
        #expect(controller.timedIdleSleepDeadline == nextDeadline)
        #expect(manager.activeIDs == nextIDs)
        #expect(manager.releaseCallCount == 2)
        controller.releaseAll()
        await clock.scheduled[1].fire()
        #expect(manager.releaseCallCount == 4)
    }

    @Test(arguments: [false, true])
    func timedIdleSleepExpiryKeepsConcurrentPowerRequests(withLidOverride: Bool) async throws {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let timedIDs = manager.activeIDs
        if withLidOverride {
            await controller.setKeepDisplayAwakeIncludingLidClose(true)
        } else {
            // Screen and keyboard cleaning use the non-privileged display and idle requests.
            controller.setKeepDisplayAwake(true)
        }
        controller.setPreventIdleSystemSleep(true)
        controller.setAIActivityActive(true)
        let otherIDs = manager.activeIDs.subtracting(timedIDs)
        #expect(otherIDs.count == 3)

        await clock.scheduled[0].fire()

        #expect(manager.activeIDs == otherIDs)
        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(controller.keepDisplayAwake && controller.preventIdleSystemSleep)
        #expect(!session.isActive)
        #expect(session.starts == 1)
        #expect(session.currentMode == nil)
        if withLidOverride {
            await controller.setKeepDisplayAwakeIncludingLidClose(false)
            #expect(policy.calls == [false])
            #expect(!controller.keepDisplayAwake)
        }
    }

    @Test
    func disablingExistingPowerTogglesLeavesTheTimedPairActive() async throws {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        controller.setPreventIdleSystemSleep(true)
        controller.setAIActivityActive(true)
        let otherIDs = manager.activeIDs
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let deadline = try #require(controller.timedIdleSleepDeadline)
        #expect(session.currentMode == .manual)
        let timedIDs = manager.activeIDs.subtracting(otherIDs)
        #expect(timedIDs.count == 2)

        await controller.setKeepDisplayAwakeIncludingLidClose(false)
        controller.setPreventIdleSystemSleep(false)

        #expect(session.currentMode == .timed)
        #expect(session.starts == 1)
        #expect(!controller.keepDisplayAwake && !controller.preventIdleSystemSleep)
        #expect(controller.timedIdleSleepDeadline == deadline)
        #expect(manager.activeIDs == timedIDs)
        await controller.cancelTimedIdleSleepPrevention()
        #expect(manager.activeIDs.isEmpty)
        #expect(!session.isActive)
    }

    @Test
    func timedIdleSleepIsReleasedOnControllerTeardown() async {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let session = FakeLidClosedDisplaySession()
        var controller: PowerAssertionController? = makeController(
            manager: manager, session: session, clock: clock
        )
        controller?.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller?.startTimedIdleSleepPrevention(for: 1_800) == true)
        weak var releasedController = controller

        controller = nil
        await clock.scheduled[0].fire()

        #expect(releasedController == nil)
        #expect(!session.isActive)
        #expect(manager.activeIDs.isEmpty)
        #expect(manager.releaseCallCount == 2)
    }

    @Test
    func manualKeepAwakeAppliesOneShotCommandsAndPersistsAcrossExit() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy)

        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(session.starts == 0, "Manual keep-awake must not hold a persistent helper session")
        #expect(policy.calls == [true])
        #expect(policy.sleepDisabled)
        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)
        #expect(!controller.preventIdleSystemSleep)

        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(policy.calls == [true, false])
        #expect(!policy.sleepDisabled)
        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
        #expect(controller.displayAwakeError == nil)

        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        controller.releaseAll()
        #expect(policy.calls == [true, false, true], "Exiting zisla must not cancel manual keep-awake")
        #expect(policy.sleepDisabled)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test(arguments: [false, true])
    func deniedAuthorizationPreservesEarlierDisplayState(wasAwake: Bool) async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        policy.failEnable = true
        let controller = makeController(manager: manager, session: session, policy: policy)
        controller.setKeepDisplayAwake(wasAwake)

        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(!policy.sleepDisabled)
        #expect(controller.keepDisplayAwake == wasAwake)
        #expect(manager.activeIDs.count == (wasAwake ? 1 : 0))
        #expect(controller.displayAwakeError != nil)
        #expect(!controller.isChangingDisplayAwake)
    }

    @Test
    func failedDisplayAssertionDoesNotChangeLidSleepPolicy() async {
        let manager = FakePowerAssertionManager()
        manager.failingTypes = [Self.displayType]
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy)

        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(policy.calls.isEmpty)
        #expect(!controller.keepDisplayAwake)
        #expect(controller.displayAwakeError != nil)
    }

    @Test
    func repeatedEnableIssuesOneShotEnableAndExitPreservesState() async {
        let session = FakeLidClosedDisplaySession()
        let manager = FakePowerAssertionManager()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy)

        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(session.starts == 0)
        #expect(policy.calls == [true, true])
        #expect(manager.activeIDs.count == 1)
        controller.releaseAll()
        #expect(policy.sleepDisabled)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func failedRestoreKeepsToggleOnAndCanBeRetried() async {
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: FakePowerAssertionManager(), session: session, policy: policy)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        policy.failDisable = true

        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(policy.sleepDisabled)
        #expect(controller.keepDisplayAwake)
        #expect(controller.displayAwakeError != nil)
        policy.failDisable = false

        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(!policy.sleepDisabled)
        #expect(!controller.keepDisplayAwake)
        #expect(controller.displayAwakeError == nil)
    }

    @Test
    func teardownPreservesManualSleepOverrideAndReleasesLocalAssertions() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        var controller: PowerAssertionController? = makeController(manager: manager, session: session, policy: policy)
        await controller?.setKeepDisplayAwakeIncludingLidClose(true)

        controller = nil

        #expect(policy.sleepDisabled)
        #expect(policy.calls == [true])
        #expect(manager.activeIDs.isEmpty)
    }

    @Test(arguments: [false, true])
    func releaseAllDuringAuthorizationRejectsLateResultsAndDuplicateRequests(failStart: Bool) async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let gate = DisplayAuthorizationGate()
        let controller = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try session.start(mode: mode)
                return session
            },
            applyManualLidSleep: { disabled in
                await gate.wait()
                if failStart { throw CocoaError(.userCancelled) }
                _ = disabled
            }
        )
        let pending = Task { await controller.setKeepDisplayAwakeIncludingLidClose(true) }
        for await _ in gate.started.stream { break }
        #expect(controller.isChangingDisplayAwake)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        controller.releaseAll()
        gate.resume()
        await pending.value

        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
        #expect(!controller.isChangingDisplayAwake)
        #expect(controller.displayAwakeError == nil)
    }

    @Test
    func manualPersistenceSurvivesRestartAndDisablesDirectlyWithOneCommand() async throws {
        let fixture = try SleepPolicyFixture(initiallyDisabled: false)
        defer { fixture.remove() }
        let manager = FakePowerAssertionManager()
        let launcher = fixture.launcher
        var controller: PowerAssertionController? = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try await Task.detached { try launcher.start(mode: mode) }.value
            },
            applyManualLidSleep: { disabled in
                try await Task.detached { try launcher.applyManual(disabled: disabled) }.value
            },
            readSystemSleepDisabled: {
                try await Task.detached { try PMSetLidClosedDisplaySession.readSleepDisabled(pmsetPath: fixture.pmsetPath) }.value
            }
        )
        await controller?.setKeepDisplayAwakeIncludingLidClose(true)
        #expect(controller?.keepDisplayAwake == true)
        #expect(try fixture.sleepDisabled())
        controller?.releaseAll()
        controller = nil
        #expect(try fixture.sleepDisabled(), "SleepDisabled must stay 1 after zisla exits")

        let reopened = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try await Task.detached { try launcher.start(mode: mode) }.value
            },
            applyManualLidSleep: { disabled in
                try await Task.detached { try launcher.applyManual(disabled: disabled) }.value
            },
            readSystemSleepDisabled: {
                try await Task.detached { try PMSetLidClosedDisplaySession.readSleepDisabled(pmsetPath: fixture.pmsetPath) }.value
            }
        )
        await reopened.refreshManualKeepDisplayAwakeState()
        #expect(reopened.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)

        await reopened.setKeepDisplayAwakeIncludingLidClose(false)
        #expect(!reopened.keepDisplayAwake)
        #expect(try !fixture.sleepDisabled())
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func refreshManualStatePreservesNonPrivilegedDisplayAssertionWhenSystemSleepIsEnabled() async {
        let manager = FakePowerAssertionManager()
        let policy = FakeManualSleepPolicy()
        policy.sleepDisabled = false
        let controller = makeController(manager: manager, session: FakeLidClosedDisplaySession(), policy: policy)
        controller.setKeepDisplayAwake(true)

        await controller.refreshManualKeepDisplayAwakeState()
        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)

        policy.sleepDisabled = true
        await controller.refreshManualKeepDisplayAwakeState()
        #expect(controller.keepDisplayAwake)

        policy.sleepDisabled = false
        await controller.refreshManualKeepDisplayAwakeState()
        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func timedExpiryWhileManualIsOnClosesTimedHelperAndPreservesManualOverride() async throws {
        let manager = FakePowerAssertionManager()
        let clock = ManualTimedIdleSleepScheduler()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        #expect(session.currentMode == .manual)

        await clock.scheduled[0].fire()

        #expect(controller.timedIdleSleepDeadline == nil)
        #expect(controller.keepDisplayAwake)
        #expect(!session.isActive, "Timed helper must be closed so one-shot disable does not hit its lock")
        await controller.setKeepDisplayAwakeIncludingLidClose(false)
        #expect(policy.calls == [false])
        #expect(!controller.keepDisplayAwake)
    }

    @Test
    func failedManualPromotionPreservesAnExistingTimedSession() async throws {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let clock = ManualTimedIdleSleepScheduler()
        let controller = makeController(manager: manager, session: session, clock: clock)
        controller.setTimedIdleSleepPreventionEnabled(true)
        #expect(await controller.startTimedIdleSleepPrevention(for: 1_800))
        let deadline = try #require(controller.timedIdleSleepDeadline)
        let originalIDs = manager.activeIDs
        session.failModeChange = true

        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        #expect(session.currentMode == .timed)
        #expect(!controller.keepDisplayAwake)
        #expect(controller.timedIdleSleepDeadline == deadline)
        #expect(manager.activeIDs == originalIDs)
        #expect(controller.displayAwakeError != nil)
        await controller.cancelTimedIdleSleepPrevention()
        #expect(!session.isActive)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test(arguments: [false, true])
    func lateRestoreCannotOverwriteANewerAutomaticDisplayRequest(failStop: Bool) async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let gate = DisplayAuthorizationGate()
        let controller = PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try session.start(mode: mode)
                return session
            },
            applyManualLidSleep: { disabled in
                if !disabled {
                    await gate.wait()
                    if failStop { throw CocoaError(.fileWriteNoPermission) }
                }
                try policy.apply(disabled: disabled)
            },
            readSystemSleepDisabled: { policy.sleepDisabled }
        )
        await controller.setKeepDisplayAwakeIncludingLidClose(true)
        let pending = Task { await controller.setKeepDisplayAwakeIncludingLidClose(false) }
        for await _ in gate.started.stream { break }
        controller.releaseAll()
        controller.setKeepDisplayAwake(true)
        gate.resume()
        await pending.value

        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)
        #expect(controller.displayAwakeError == nil)
        #expect(!controller.isChangingDisplayAwake)
    }

    @Test
    func automaticDisableCancelsTheManualLidOverride() async {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let policy = FakeManualSleepPolicy()
        let controller = makeController(manager: manager, session: session, policy: policy)
        await controller.setKeepDisplayAwakeIncludingLidClose(true)

        controller.setKeepDisplayAwake(false)

        #expect(!session.isActive)
        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func manualDisableAlsoReleasesAnAutomaticDisplayAssertion() async {
        let manager = FakePowerAssertionManager()
        let controller = makeController(manager: manager, session: FakeLidClosedDisplaySession())
        controller.setKeepDisplayAwake(true)

        await controller.setKeepDisplayAwakeIncludingLidClose(false)

        #expect(!controller.keepDisplayAwake)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func automaticDisplayRequestsDoNotRequestLidSleepAuthorization() {
        let manager = FakePowerAssertionManager()
        let session = FakeLidClosedDisplaySession()
        let controller = makeController(manager: manager, session: session)
        controller.setKeepDisplayAwake(true)
        controller.setPreventIdleSystemSleep(true)
        controller.setAIActivityActive(true)

        #expect(controller.keepDisplayAwake)
        #expect(!session.isActive)
        #expect(session.starts == 0)
        controller.releaseAll()
        #expect(manager.activeIDs.isEmpty)
    }

    private func makeController(
        manager: FakePowerAssertionManager,
        session: FakeLidClosedDisplaySession,
        policy: FakeManualSleepPolicy = FakeManualSleepPolicy()
    ) -> PowerAssertionController {
        PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try session.start(mode: mode)
                return session
            },
            applyManualLidSleep: { disabled in
                try policy.apply(disabled: disabled)
            },
            readSystemSleepDisabled: { policy.sleepDisabled }
        )
    }

    private func makeController(
        manager: FakePowerAssertionManager,
        session: FakeLidClosedDisplaySession,
        policy: FakeManualSleepPolicy = FakeManualSleepPolicy(),
        clock: ManualTimedIdleSleepScheduler
    ) -> PowerAssertionController {
        PowerAssertionController(
            manager: manager,
            startLidClosedSession: { mode in
                try session.start(mode: mode)
                return session
            },
            applyManualLidSleep: { disabled in
                try policy.apply(disabled: disabled)
            },
            readSystemSleepDisabled: { policy.sleepDisabled },
            scheduleTimedIdleSleepExpiry: clock.schedule
        )
    }

    @Test
    func lifecycleCreatesAndReleasesAssertions() {
        let manager = FakePowerAssertionManager()
        let controller = PowerAssertionController(manager: manager)

        controller.setKeepDisplayAwake(true)
        #expect(controller.keepDisplayAwake)
        #expect(manager.createCallCount == 1)
        #expect(manager.activeIDs.count == 1)

        controller.setPreventIdleSystemSleep(true)
        #expect(controller.preventIdleSystemSleep)
        #expect(manager.createCallCount == 2)
        #expect(manager.activeIDs.count == 2)
        #expect(manager.createdTypes == [Self.displayType, Self.idleSystemType])
        #expect(manager.createdLevels == [
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
        ])

        controller.releaseAll()
        #expect(controller.keepDisplayAwake == false)
        #expect(controller.preventIdleSystemSleep == false)
        #expect(manager.activeIDs.isEmpty)
        #expect(manager.releaseCallCount == 2)
    }

    @Test
    func disablingToggleReleasesMatchingAssertion() {
        let manager = FakePowerAssertionManager()
        let controller = PowerAssertionController(manager: manager)

        controller.setKeepDisplayAwake(true)
        controller.setKeepDisplayAwake(false)
        #expect(controller.keepDisplayAwake == false)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func activeAIKeepsDisplayAwakeWhenIdleSystemSleepPreventionIsEnabled() {
        let manager = FakePowerAssertionManager()
        let controller = PowerAssertionController(manager: manager)

        controller.setAIActivityActive(true)
        #expect(manager.createCallCount == 0)

        controller.setPreventIdleSystemSleep(true)
        #expect(controller.preventIdleSystemSleep)
        #expect(manager.createCallCount == 2)
        #expect(manager.activeIDs.count == 2)
        #expect(manager.createdTypes == [Self.idleSystemType, Self.displayType])

        controller.setAIActivityActive(false)
        #expect(manager.activeIDs.count == 1)
        #expect(manager.releaseCallCount == 1)

        controller.setPreventIdleSystemSleep(false)
        #expect(manager.activeIDs.isEmpty)
        #expect(manager.releaseCallCount == 2)
    }

    @Test
    func endingAIActivityDoesNotReleaseManualDisplayAssertion() {
        let manager = FakePowerAssertionManager()
        let controller = PowerAssertionController(manager: manager)

        controller.setKeepDisplayAwake(true)
        controller.setPreventIdleSystemSleep(true)
        controller.setAIActivityActive(true)
        #expect(manager.activeIDs.count == 3)

        controller.setAIActivityActive(false)
        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 2)

        controller.setPreventIdleSystemSleep(false)
        #expect(controller.keepDisplayAwake)
        #expect(manager.activeIDs.count == 1)
        controller.setKeepDisplayAwake(false)
        #expect(manager.activeIDs.isEmpty)
    }

    @Test
    func failedCreateDoesNotEnableToggleOrRetainAnAssertionID() {
        let manager = FakePowerAssertionManager()
        manager.failingTypes = [Self.displayType, Self.idleSystemType]
        let controller = PowerAssertionController(manager: manager)

        controller.setKeepDisplayAwake(true)
        controller.setPreventIdleSystemSleep(true)

        #expect(controller.keepDisplayAwake == false)
        #expect(controller.preventIdleSystemSleep == false)
        #expect(manager.releaseCallCount == 0)
        #expect(manager.activeIDs.isEmpty)
    }
}

@MainActor
private final class ManualTimedIdleSleepScheduler {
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

    func schedule(deadline: ContinuousClock.Instant, expire: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let trigger = AsyncStream<Void>.makeStream()
        let task = Task {
            for await _ in trigger.stream {}
            await expire()
        }
        scheduled.append(ScheduledExpiry(deadline: deadline, task: task, signal: trigger.continuation))
        return task
    }
}

@MainActor
private final class DisplayAuthorizationGate {
    let started = AsyncStream<Void>.makeStream()
    private var continuation: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { pending in
            continuation = pending
            started.continuation.yield(())
            started.continuation.finish()
        }
    }

    func resume() {
        continuation?.resume()
        continuation = nil
    }
}

private final class FakeLidClosedDisplaySession: LidClosedDisplaySession, @unchecked Sendable {
    private let lock = NSLock()
    private var mode: LidClosedDisplaySessionMode?
    private var startCount = 0
    var failStart = false
    var failModeChange = false
    var failStop = false
    var beforeStop: (@Sendable () -> Void)?
    var afterModeChange: (@Sendable () -> Void)?

    var currentMode: LidClosedDisplaySessionMode? { lock.withLock { mode } }
    var isActive: Bool { currentMode != nil }
    var starts: Int { lock.withLock { startCount } }

    func start(mode: LidClosedDisplaySessionMode) throws {
        try lock.withLock {
            if failStart { throw CocoaError(.userCancelled) }
            startCount += 1
            self.mode = mode
        }
    }

    func setMode(_ mode: LidClosedDisplaySessionMode) throws {
        try lock.withLock {
            guard self.mode != nil, !failModeChange else { throw CocoaError(.fileWriteUnknown) }
            self.mode = mode
        }
        afterModeChange?()
    }

    func stop() throws {
        beforeStop?()
        try lock.withLock {
            if failStop { throw CocoaError(.fileWriteUnknown) }
            mode = nil
        }
    }

    func cancel() {
        lock.withLock { mode = nil }
    }
}

private final class FakeManualSleepPolicy: @unchecked Sendable {
    private let lock = NSLock()
    private var _calls: [Bool] = []
    private var _sleepDisabled = false
    private var _failEnable = false
    private var _failDisable = false

    var calls: [Bool] { lock.withLock { _calls } }
    var sleepDisabled: Bool {
        get { lock.withLock { _sleepDisabled } }
        set { lock.withLock { _sleepDisabled = newValue } }
    }
    var failEnable: Bool {
        get { lock.withLock { _failEnable } }
        set { lock.withLock { _failEnable = newValue } }
    }
    var failDisable: Bool {
        get { lock.withLock { _failDisable } }
        set { lock.withLock { _failDisable = newValue } }
    }

    func apply(disabled: Bool) throws {
        try lock.withLock {
            _calls.append(disabled)
            if disabled && _failEnable { throw CocoaError(.userCancelled) }
            if !disabled && _failDisable { throw CocoaError(.fileWriteUnknown) }
            _sleepDisabled = disabled
        }
    }
}

private struct SleepPolicyFixture {
    let directory: URL
    let pmsetPath: String
    let state: URL
    let launcher: LidClosedDisplaySessionProcess

    init(initiallyDisabled: Bool) throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-sleep-policy-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false)
        let pmset = directory.appendingPathComponent("pmset")
        pmsetPath = pmset.path
        state = pmset.appendingPathExtension("state")
        try Data((initiallyDisabled ? "1" : "0").utf8).write(to: state)
        let commands = #"""
        #!/bin/sh
        case "$*" in
            '-g') printf 'System-wide power settings:\n SleepDisabled %s\nCurrently in use:\n' "$(/bin/cat "$0.state")" ;;
            '-a disablesleep 0') printf 0 > "$0.state" ;;
            '-a disablesleep 1') printf 1 > "$0.state" ;;
            *) exit 1 ;;
        esac
        """#
        try Data(commands.utf8).write(to: pmset)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: pmset.path)
        let script = PMSetLidClosedDisplaySession.script
            .replacingOccurrences(of: "/usr/bin/sudo -n -- ", with: "")
            .replacingOccurrences(of: "/usr/bin/pmset", with: "'\(pmset.path)'")
        let manualScript = PMSetLidClosedDisplaySession.manualScript
            .replacingOccurrences(of: "/usr/bin/sudo -n -- ", with: "")
            .replacingOccurrences(of: "/usr/bin/pmset", with: "'\(pmset.path)'")
        try #require(!script.contains("/usr/bin/sudo") && !script.contains("/usr/bin/pmset"))
        try #require(!manualScript.contains("/usr/bin/sudo") && !manualScript.contains("/usr/bin/pmset"))
        let lock = directory.appendingPathComponent("system-executable")
        try Data().write(to: lock)
        launcher = LidClosedDisplaySessionProcess(script: script, manualScript: manualScript, lockPath: lock.path)
    }

    func sleepDisabled() throws -> Bool {
        let value = try String(contentsOf: state, encoding: .utf8)
        try #require(value == "0" || value == "1")
        return value == "1"
    }

    func remove() { try? FileManager.default.removeItem(at: directory) }
}

@MainActor
private final class FakePowerAssertionManager: PowerAssertionManaging {
    private(set) var createCallCount = 0
    private(set) var releaseCallCount = 0
    private(set) var activeIDs: Set<IOPMAssertionID> = []
    private(set) var createdTypes: [String] = []
    private(set) var createdLevels: [IOPMAssertionLevel] = []
    private(set) var timedIdleSleepTimeouts: [TimeInterval] = []
    var failingTypes: Set<String> = []
    private var nextID: IOPMAssertionID = 100

    func create(
        type: CFString,
        name: CFString,
        level: IOPMAssertionLevel,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn {
        createCallCount += 1
        guard !failingTypes.contains(type as String) else {
            return kIOReturnNotPermitted
        }
        createdTypes.append(type as String)
        createdLevels.append(level)
        nextID += 1
        assertionID = nextID
        activeIDs.insert(nextID)
        return kIOReturnSuccess
    }

    func release(assertionID: IOPMAssertionID) -> IOReturn {
        releaseCallCount += 1
        activeIDs.remove(assertionID)
        return kIOReturnSuccess
    }

    func createTimed(type: CFString, name: CFString, timeout: TimeInterval, assertionID: inout IOPMAssertionID) -> IOReturn {
        timedIdleSleepTimeouts.append(timeout)
        return create(type: type, name: name, level: IOPMAssertionLevel(kIOPMAssertionLevelOn), assertionID: &assertionID)
    }
}
