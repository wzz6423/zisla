import AppKit
import Foundation
import Testing
import ZislaCore
import ZislaKit
@testable import Zisla

@MainActor
struct DailyBriefingLifecycleTests {
    @Test(.timeLimit(.minutes(1)))
    func wakeCatchesUpTheMissedExportBeforeWaitingForTomorrow() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 21, minute: 59)
        defer { fixture.removeFiles() }
        let controller = fixture.makeController()
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english)
        try await eventually { controller.scheduledExportDate != nil }
        let due = fixture.settings.exportDate(on: fixture.date, calendar: DailyBriefingDay.calendar)
        #expect(controller.scheduledExportDate == due)
        #expect(fixture.reads == 1)
        fixture.date = fixture.start.addingTimeInterval(30)
        await controller.suspend()
        #expect(controller.scheduledExportDate == nil)
        #expect(await fixture.sleeper.deadlines.isEmpty)
        fixture.date = due.addingTimeInterval(1_800)
        fixture.workspace.post(name: NSWorkspace.didWakeNotification, object: nil)
        try await eventually { fixture.reports.count == 1 && controller.scheduledExportDate != nil }
        #expect(fixture.reports.first?.day.activeSeconds == 30)
        #expect(controller.scheduledExportDate == DailyBriefingController.nextExportDate(after: fixture.date, settings: fixture.settings))
        let pending = try await fixture.store.pendingExports(at: fixture.date, settings: fixture.settings, calendar: DailyBriefingDay.calendar)
        #expect(pending.isEmpty)
        #expect(await controller.prepareToTerminate())
    }

    @Test(.timeLimit(.minutes(1)))
    func backgroundCalendarDayChangeReschedulesExportOnMainActor() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 23, minute: 59)
        defer { fixture.removeFiles() }
        let controller = fixture.makeController()
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english)
        let initialDue = DailyBriefingController.nextExportDate(after: fixture.date, settings: fixture.settings)
        try await eventually { controller.scheduledExportDate == initialDue }

        fixture.date = DailyBriefingDay.calendar.date(from: DateComponents(year: 2026, month: 11, day: 5, hour: 0, minute: 1))!
        let clock = fixture.clock
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInteractive).async {
                clock.post(name: .NSCalendarDayChanged, object: nil)
                continuation.resume()
            }
        }

        let nextDue = DailyBriefingController.nextExportDate(after: fixture.date, settings: fixture.settings)
        try await eventually { controller.scheduledExportDate == nextDue }
        #expect(await controller.prepareToTerminate())
    }

    @Test(.timeLimit(.minutes(1)))
    func launchingAfterTheDeadlineExportsPersistedDaysImmediately() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 9)
        defer { fixture.removeFiles() }
        try await fixture.store.observe(fixture.observation(at: fixture.date), calendar: DailyBriefingDay.calendar)
        try await fixture.store.suspend()
        fixture.date = fixture.settings.exportDate(on: fixture.date, calendar: DailyBriefingDay.calendar).addingTimeInterval(30)
        let controller = fixture.makeController()
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english)
        try await eventually { fixture.reports.count == 1 }
        #expect(fixture.reports.first?.day.key == DailyBriefingDay.dateKey(fixture.start, calendar: DailyBriefingDay.calendar))
        #expect(await controller.prepareToTerminate())
        let pending = try await DailyBriefingStore(fileURL: fixture.file).pendingExports(at: fixture.date, settings: fixture.settings, calendar: DailyBriefingDay.calendar)
        #expect(pending.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)))
    func disablingFlushesBatchedActivityKeysAndExpansionsWithoutAnExport() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 9)
        defer { fixture.removeFiles() }
        let controller = fixture.makeController()
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english, startsTimer: false)
        controller.recordActivity(.noteSaved, count: 2, at: fixture.date)
        controller.recordKeyPress(at: fixture.date)
        controller.recordExpansion(at: fixture.date)
        controller.recordExpansion(at: fixture.date)
        controller.configure(settings: .init(enabled: false), directory: fixture.directory, language: .english, startsTimer: false)
        try await eventually {
            guard FileManager.default.fileExists(atPath: fixture.file.path) else { return false }
            let day = try await DailyBriefingStore(fileURL: fixture.file).day(at: fixture.date, calendar: DailyBriefingDay.calendar)
            return day.activity?.count(for: .noteSaved) == 2 && day.expansionCount == 2
        }
        controller.recordActivity(.noteSaved, at: fixture.date)
        controller.recordExpansion(at: fixture.date)
        controller.recordKeyPress(at: fixture.date)
        #expect(await controller.prepareToTerminate())
        let day = try await DailyBriefingStore(fileURL: fixture.file).day(at: fixture.date, calendar: DailyBriefingDay.calendar)
        #expect(day.activity?.count(for: .noteSaved) == 2)
        #expect(day.expansionCount == 2)
        #expect(day.hourlyKeyPresses?.compactMap { $0 }.reduce(0, +) == 1)
        #expect(fixture.reports.isEmpty)
        #expect(await fixture.sleeper.deadlines.isEmpty)
    }

    @Test(.timeLimit(.minutes(1)), arguments: ["disable", "sleep", "cancel"])
    func lifecycleCancellationStopsAnInFlightManualExportBeforeItWrites(reason: String) async throws {
        let fixture = try BriefingLifecycleFixture(hour: 9)
        defer { fixture.removeFiles() }
        let output = fixture.directory.appendingPathComponent("cancelled.png")
        let waitingUntil = fixture.date.addingTimeInterval(3_600)
        let controller = fixture.makeController(export: { _, _, _, _ in
            try await fixture.sleeper.sleep(until: waitingUntil)
            try Task.checkCancellation()
            try Data([1]).write(to: output)
            return output
        })
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english, startsTimer: false)
        let exporting = Task { await controller.exportToday(at: fixture.date) }
        try await eventually { await fixture.sleeper.deadlines.contains(waitingUntil) }
        switch reason {
        case "disable": controller.configure(settings: .init(enabled: false), directory: fixture.directory, language: .english, startsTimer: false)
        case "sleep": await controller.suspend()
        default: exporting.cancel()
        }
        await exporting.value
        #expect(!FileManager.default.fileExists(atPath: output.path))
        #expect(controller.lastExportURL == nil)
        #expect(controller.errorMessage == nil)
        #expect(!controller.isExporting)
        #expect(await controller.prepareToTerminate())
    }

    @Test(.timeLimit(.minutes(1)))
    func inputKeepsTheSameApplicationContinuousAndIdleDoesNotFillTheGap() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 9)
        defer { fixture.removeFiles() }
        let controller = fixture.makeController()
        controller.configure(settings: fixture.settings, directory: fixture.directory, language: .english)
        try await eventually { controller.scheduledExportDate != nil }
        for offset in stride(from: 20, through: 600, by: 20) {
            fixture.date = fixture.start.addingTimeInterval(TimeInterval(offset))
            fixture.lastInput = fixture.date
            fixture.inputHandlers[0]()
        }
        fixture.date = fixture.start.addingTimeInterval(660)
        await fixture.sleeper.advance(to: fixture.date)
        try await eventually { try await fixture.store.day(at: fixture.date, calendar: DailyBriefingDay.calendar).activeSeconds == 660 }
        fixture.date = fixture.start.addingTimeInterval(3_600)
        fixture.lastInput = fixture.date
        fixture.inputHandlers[0]()
        fixture.date = fixture.start.addingTimeInterval(3_630)
        fixture.lastInput = fixture.date
        fixture.inputHandlers[0]()
        fixture.date = fixture.start.addingTimeInterval(3_690)
        await fixture.sleeper.advance(to: fixture.date)
        try await eventually { try await fixture.store.day(at: fixture.date, calendar: DailyBriefingDay.calendar).activeSeconds == 750 }
        #expect(fixture.reads < 30, "Input must throttle system observations instead of sampling every mouse event")
        #expect(await controller.prepareToTerminate())
        let day = try await DailyBriefingStore(fileURL: fixture.file).day(at: fixture.date, calendar: DailyBriefingDay.calendar)
        #expect(day.activeSeconds == 750)
        #expect(day.applications["fixture"]?.seconds == 750)
    }

    @Test(.timeLimit(.minutes(1)))
    func stoppedAndRestartedInputRejectsCallbacksFromThePreviousGeneration() async throws {
        let fixture = try BriefingLifecycleFixture(hour: 9)
        defer { fixture.removeFiles() }
        var controller: DailyBriefingController? = fixture.makeController()
        controller?.configure(settings: fixture.settings, directory: fixture.directory, language: .english)
        try await eventually { controller?.scheduledExportDate != nil }
        await controller?.suspend()
        let reads = fixture.reads
        fixture.inputHandlers[0]()
        #expect(fixture.reads == reads)
        controller?.resume()
        try await eventually { controller?.scheduledExportDate != nil }
        let restartedReads = fixture.reads
        fixture.inputHandlers[0]()
        #expect(fixture.reads == restartedReads)
        weak var retained = controller
        controller = nil
        #expect(retained == nil)
        try await eventually { await fixture.sleeper.deadlines.isEmpty }
        #expect(fixture.inputCancellations == 2)
    }

    private func eventually(_ condition: @MainActor () async throws -> Bool) async throws {
        let limit = ContinuousClock.now + .seconds(5)
        while ContinuousClock.now < limit {
            if try await condition() { return }
            await Task.yield()
        }
        try #require(try await condition())
    }
}

@MainActor
private final class BriefingLifecycleFixture {
    let directory: URL
    let file: URL
    let store: DailyBriefingStore
    let start: Date
    var date: Date
    var lastInput: Date
    let sleeper = BriefingLifecycleSleeper()
    let workspace = NotificationCenter()
    let clock = NotificationCenter()
    let settings = DailyBriefingSettings(enabled: true, minuteOfDay: 22 * 60, readsSystemScreenTime: false)
    var inputHandlers: [() -> Void] = []
    var inputCancellations = 0
    var reports: [DailyBriefingReport] = []
    var reads = 0

    init(hour: Int, minute: Int = 0) throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-briefing-lifecycle-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        file = directory.appendingPathComponent("history.json")
        store = DailyBriefingStore(fileURL: file)
        start = DailyBriefingDay.calendar.date(from: DateComponents(year: 2026, month: 11, day: 4, hour: hour, minute: minute))!
        date = start
        lastInput = start
    }

    func removeFiles() { try? FileManager.default.removeItem(at: directory) }

    func observation(at date: Date) -> DailyBriefingObservation {
        .init(date: date, applicationID: "fixture", applicationName: "Fixture", category: .work,
              isActive: date.timeIntervalSince(lastInput) < 60, isListening: nil)
    }

    func makeController(export: (@MainActor (DailyBriefingReport, DailyBriefingTemplate, AppLanguage, URL) async throws -> URL)? = nil) -> DailyBriefingController {
        DailyBriefingController(
            store: store,
            observation: { self.reads += 1; return self.observation(at: $0) },
            typing: { _ in nil }, readScreenTime: { _ in .init() },
            now: { self.date }, sleepUntil: { [sleeper] in try await sleeper.sleep(until: $0) },
            observeInput: { callback in
                self.inputHandlers.append(callback)
                return { self.inputCancellations += 1 }
            },
            idleSeconds: { self.date.timeIntervalSince(self.lastInput) },
            workspaceCenter: workspace, clockCenter: clock,
            export: export ?? { report, _, _, directory in
                self.reports.append(report)
                return directory.appendingPathComponent("fixture.png")
            }
        )
    }
}

private actor BriefingLifecycleSleeper {
    private var pending: [UUID: (Date, CheckedContinuation<Void, Error>)] = [:]
    private var advancedThrough = Date.distantPast
    var deadlines: [Date] { pending.values.map(\.0) }

    func sleep(until date: Date) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try Task.checkCancellation()
            if date <= advancedThrough { return }
            try await withCheckedThrowingContinuation { continuation in
                pending[id] = (date, continuation)
            }
        } onCancel: {
            Task { await self.cancel(id) }
        }
    }

    func advance(to date: Date) {
        advancedThrough = max(advancedThrough, date)
        let ready = pending.filter { $0.value.0 <= date }
        for (id, (_, continuation)) in ready {
            pending[id] = nil
            continuation.resume()
        }
    }

    private func cancel(_ id: UUID) {
        pending.removeValue(forKey: id)?.1.resume(throwing: CancellationError())
    }
}
