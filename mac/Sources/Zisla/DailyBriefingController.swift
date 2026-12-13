import AppKit
import Combine
import ZislaCore
import ZislaKit

@MainActor
final class DailyBriefingController: ObservableObject {
    @Published private(set) var isExporting = false
    @Published private(set) var lastExportURL: URL?
    @Published private(set) var errorMessage: String?

    private let store: DailyBriefingStore
    private let observation: (Date) -> DailyBriefingObservation
    private let typing: @MainActor (Date) async throws -> DailyBriefingTyping?
    private let aiAccountBalances: @MainActor () -> [AIAccountBalance]
    private let readScreenTime: @Sendable (DateInterval) async -> DailyBriefingScreenTimeResult
    private let readAIUsage: @Sendable (DateInterval) async throws -> AIUsageHistory
    private let export: @MainActor (DailyBriefingReport, DailyBriefingTemplate, AppLanguage, URL) async throws -> URL
    private let now: () -> Date
    private let sleepUntil: @Sendable (Date) async throws -> Void
    private let observeInput: (@escaping @MainActor @Sendable () -> Void) -> () -> Void
    private let idleSeconds: () -> TimeInterval
    private var settings = DailyBriefingSettings(enabled: false)
    private var language = AppLanguage.simplifiedChinese
    private var directory = AppPaths.downloads
    private var loopTask: Task<Void, Never>?
    private var lifecycleGeneration: UInt64 = 0
    private var startsTimer = true
    private(set) var scheduledExportDate: Date?
    private var lastObservationAt: Date?
    private var lastObservation: DailyBriefingObservation?
    private var lastInteractionAt: Date?
    private var cancelInputObservation: (() -> Void)?
    private var idleTask: Task<Void, Never>?
    private var exportTask: Task<Void, Error>?
    private var suspensionTask: Task<Void, Error>?
    private var isTicking = false
    private var isSuspended = false
    private var isScreenLocked = false
    private var pendingActivities: [String: DailyBriefingActivityBatch] = [:]
    private var pendingExpansions: [Date] = []
    private var activityFlushTask: Task<Void, Error>?
    private var activityFlushDebounceTask: Task<Void, Never>?
    private var observationTask: Task<Void, Never>?
    private var cancellables: Set<AnyCancellable> = []

    /// Injects report inputs so exports remain isolated from live monitors.
    init(
        store: DailyBriefingStore = DailyBriefingStore(),
        saveLocations: SaveLocationStore? = nil,
        observation: @escaping (Date) -> DailyBriefingObservation,
        aiAccountBalances: @escaping @MainActor () -> [AIAccountBalance] = { [] },
        typing: @escaping @MainActor (Date) async throws -> DailyBriefingTyping?,
        readScreenTime: @escaping @Sendable (DateInterval) async -> DailyBriefingScreenTimeResult = { range in
            await Task.detached(priority: .utility) { DailyBriefingScreenTimeReader().read(within: range) }.value
        },
        readAIUsage: @escaping @Sendable (DateInterval) async throws -> AIUsageHistory = { _ in AIUsageHistory() },
        now: @escaping () -> Date = Date.init,
        sleepUntil: @escaping @Sendable (Date) async throws -> Void = { date in
            try await Task.sleep(for: .seconds(max(0, date.timeIntervalSinceNow)))
        },
        observeInput: @escaping (@escaping @MainActor @Sendable () -> Void) -> () -> Void = { UserActivityObserver.shared.observe($0) },
        idleSeconds: @escaping () -> TimeInterval = { UserActivityObserver.idleSeconds() },
        workspaceCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        clockCenter: NotificationCenter = .default,
        export: @escaping @MainActor (DailyBriefingReport, DailyBriefingTemplate, AppLanguage, URL) async throws -> URL = { report, template, language, directory in
            let accessing = directory.startAccessingSecurityScopedResource()
            defer { if accessing { directory.stopAccessingSecurityScopedResource() } }
            let png = try DailyBriefingRenderer.png(report: report, template: template, language: language)
            try Task.checkCancellation()
            return try DailyBriefingPNGExport.write(png, for: report.day.date, language: language, calendar: report.calendar, directory: directory)
        }
    ) {
        self.store = store
        self.observation = observation
        self.typing = typing
        self.aiAccountBalances = aiAccountBalances
        self.readScreenTime = readScreenTime
        self.readAIUsage = readAIUsage
        self.export = export
        self.now = now
        self.sleepUntil = sleepUntil
        self.observeInput = observeInput
        self.idleSeconds = idleSeconds
        saveLocations?.$directories.sink { [weak self] directories in
            self?.directory = directories[.dailyBriefing]!
        }.store(in: &cancellables)
        let center = workspaceCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    Task { @MainActor in await self?.suspend() }
                }.store(in: &cancellables)
        }
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            center.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    Task { @MainActor in
                        guard let self else { return }
                        self.resume()
                    }
                }.store(in: &cancellables)
        }
        center.publisher(for: NSWorkspace.didActivateApplicationNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                Task { @MainActor in self?.recordObservation(force: true) }
            }.store(in: &cancellables)
        for name in [NSNotification.Name.NSSystemClockDidChange, .NSSystemTimeZoneDidChange, .NSCalendarDayChanged] {
            clockCenter.publisher(for: name)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    Task { @MainActor in
                        guard let self, self.settings.enabled else { return }
                        self.scheduleExport()
                    }
                }.store(in: &cancellables)
        }
    }

    isolated deinit {
        loopTask?.cancel()
        activityFlushDebounceTask?.cancel()
        observationTask?.cancel()
        idleTask?.cancel()
        exportTask?.cancel()
        cancelInputObservation?()
    }

    func configure(settings: DailyBriefingSettings, directory: URL, language: AppLanguage, startsTimer: Bool = true) {
        let changed = self.settings.enabled != settings.enabled || self.settings.minuteOfDay != settings.minuteOfDay
            || self.startsTimer != startsTimer
        self.settings = settings
        self.directory = directory
        self.language = language
        self.startsTimer = startsTimer
        guard changed || settings.enabled && loopTask?.isCancelled == true else { return }
        scheduleExport()
    }

    private func scheduleExport() {
        finishObservation(at: now())
        let previous = loopTask
        previous?.cancel()
        loopTask = nil
        exportTask?.cancel()
        lifecycleGeneration &+= 1
        let generation = lifecycleGeneration
        activityFlushDebounceTask?.cancel()
        activityFlushDebounceTask = nil
        idleTask?.cancel()
        idleTask = nil
        cancelInputObservation?()
        cancelInputObservation = nil
        scheduledExportDate = nil
        if !startsTimer, settings.enabled { return }
        if startsTimer, settings.enabled, !isSuspended, !isScreenLocked {
            cancelInputObservation = observeInput { [weak self] in
                guard let self, self.lifecycleGeneration == generation else { return }
                self.recordInteraction()
            }
        }
        let sleepUntil = sleepUntil
        let previousSuspension = suspensionTask
        let previousExport = exportTask
        loopTask = Task { [weak self, store] in
            _ = try? await previousSuspension?.value
            await previous?.value
            _ = try? await previousExport?.value
            var nextDeadline: Date?
            do {
                guard let self, self.isCurrent(generation) else { return }
                await self.observationTask?.value
                try await self.flushActivities()
                try await self.flushPendingExpansions()
                try await store.suspend()
                guard self.isCurrent(generation), self.startsTimer, self.settings.enabled,
                      !self.isSuspended, !self.isScreenLocked else { return }
                self.lastObservation = nil
                self.lastObservationAt = nil
                self.lastInteractionAt = nil
                await self.tick(at: self.now(), generation: generation)
                guard self.isCurrent(generation), self.settings.enabled, !self.isSuspended else { return }
                nextDeadline = Self.nextExportDate(after: self.now(), settings: self.settings)
                self.scheduledExportDate = nextDeadline
            } catch is CancellationError {
                return
            } catch {
                guard let self, self.isCurrent(generation) else { return }
                self.record(error)
                guard self.startsTimer, self.settings.enabled, !self.isSuspended, !self.isScreenLocked else { return }
                nextDeadline = Self.nextExportDate(after: self.now(), settings: self.settings)
                self.scheduledExportDate = nextDeadline
            }
            guard var deadline = nextDeadline else { return }
            while !Task.isCancelled {
                do { try await sleepUntil(deadline) } catch { return }
                guard let self, self.isCurrent(generation), self.settings.enabled, !self.isSuspended else { return }
                await self.tick(at: self.now(), generation: generation)
                guard self.isCurrent(generation), self.settings.enabled, !self.isSuspended else { return }
                deadline = Self.nextExportDate(after: max(deadline, self.now()), settings: self.settings)
                self.scheduledExportDate = deadline
            }
        }
    }

    static func nextExportDate(after date: Date, settings: DailyBriefingSettings, calendar: Calendar = DailyBriefingDay.calendar) -> Date {
        calendar.nextDate(after: date, matching: DateComponents(hour: settings.minuteOfDay / 60,
                                                                minute: settings.minuteOfDay % 60, second: 0),
                          matchingPolicy: .nextTime, repeatedTimePolicy: .first)!
    }

    func stop() {
        var disabled = settings
        disabled.enabled = false
        configure(settings: disabled, directory: directory, language: language)
    }

    func prepareToTerminate() async -> Bool {
        let wasEnabled = settings.enabled
        finishObservation(at: now())
        settings.enabled = false
        do {
            try await flushAndSuspend()
            return true
        } catch {
            record(error)
            settings.enabled = wasEnabled
            isSuspended = false
            scheduleExport()
            return false
        }
    }

    func suspend() async {
        guard settings.enabled else { return }
        finishObservation(at: now())
        isSuspended = true
        do { try await flushAndSuspend() }
        catch { record(error) }
    }

    func resume() {
        isSuspended = false
        guard settings.enabled else { return }
        scheduleExport()
    }

    func recordObservation(at date: Date? = nil, force: Bool = false) {
        guard settings.enabled, !isSuspended, !isScreenLocked else { return }
        let date = date ?? now()
        if !force, let lastObservationAt, date.timeIntervalSince(lastObservationAt) < 30 { return }
        if let lastInteractionAt, date >= lastInteractionAt.addingTimeInterval(60) {
            finishObservation(at: lastInteractionAt.addingTimeInterval(60))
        }
        lastObservationAt = date
        let snapshot = observation(date)
        enqueueObservation(snapshot, continuingPrevious: startsTimer && lastObservation != nil)
        if startsTimer, snapshot.isActive {
            let idle = idleSeconds()
            if idle.isFinite, idle >= 0, idle < 60 {
                lastInteractionAt = max(lastInteractionAt ?? .distantPast, date.addingTimeInterval(-idle))
            }
            scheduleIdleBoundary()
        }
    }

    func recordInteraction(at date: Date? = nil) {
        guard startsTimer, settings.enabled, !isSuspended, !isScreenLocked else { return }
        let date = date ?? now()
        if let lastInteractionAt, date >= lastInteractionAt.addingTimeInterval(60) {
            finishObservation(at: lastInteractionAt.addingTimeInterval(60))
        }
        lastInteractionAt = date
        recordObservation(at: date, force: lastObservation?.isActive != true)
        scheduleIdleBoundary()
    }

    private func enqueueObservation(_ snapshot: DailyBriefingObservation, continuingPrevious: Bool) {
        lastObservation = snapshot
        let previous = observationTask
        observationTask = Task { [weak self, store] in
            await previous?.value
            do {
                try await store.observe(snapshot, calendar: DailyBriefingDay.calendar, continuingPrevious: continuingPrevious)
            } catch {
                self?.record(error)
            }
        }
    }

    private func finishObservation(at date: Date) {
        if var snapshot = lastObservation, date > snapshot.date {
            snapshot.date = min(date, lastInteractionAt?.addingTimeInterval(60) ?? snapshot.date)
            snapshot.isActive = false
            snapshot.isListening = nil
            snapshot.recordsKeyPresses = false
            snapshot.hardware = nil
            enqueueObservation(snapshot, continuingPrevious: startsTimer)
        }
        lastObservation = nil
        lastObservationAt = nil
        lastInteractionAt = nil
    }

    private func scheduleIdleBoundary() {
        guard idleTask == nil, lastInteractionAt != nil else { return }
        let generation = lifecycleGeneration
        let sleepUntil = sleepUntil
        idleTask = Task { [weak self] in
            while let deadline = self?.lastInteractionAt?.addingTimeInterval(60) {
                do { try await sleepUntil(deadline) } catch { return }
                guard let self else { return }
                guard self.isCurrent(generation) else { return }
                guard let latest = self.lastInteractionAt else { break }
                if self.now() < latest.addingTimeInterval(60) { continue }
                let idle = self.idleSeconds()
                if self.now().timeIntervalSince(deadline) < 90, idle.isFinite, idle >= 0, idle < 60 {
                    self.lastInteractionAt = self.now().addingTimeInterval(-idle)
                    continue
                }
                self.finishObservation(at: latest.addingTimeInterval(60))
                self.idleTask = nil
                await self.observationTask?.value
                return
            }
            self?.idleTask = nil
        }
    }

    func recordActivity(_ activity: DailyBriefingActivity, count: Int = 1, focusSeconds: TimeInterval = 0, at date: Date = Date()) {
        guard settings.enabled else { return }
        var batch = DailyBriefingActivityBatch(date: date, calendar: DailyBriefingDay.calendar)
        guard batch.activity.record(activity, count: count, focusSeconds: focusSeconds) else { return }
        enqueue(batch)
    }

    func recordKeyPress(at date: Date) {
        guard settings.enabled else { return }
        recordInteraction(at: date)
        let calendar = DailyBriefingDay.calendar
        var batch = DailyBriefingActivityBatch(date: date, calendar: calendar)
        batch.recordKeyPress(hour: calendar.component(.hour, from: date))
        enqueue(batch)
    }

    func setScreenLocked(_ locked: Bool, at date: Date = Date()) {
        guard isScreenLocked != locked else { return }
        if locked { finishObservation(at: date) }
        if isScreenLocked, !locked { recordActivity(.unlocked, at: date) }
        isScreenLocked = locked
        if settings.enabled { scheduleExport() }
    }

    private func enqueue(_ batch: DailyBriefingActivityBatch) {
        do {
            if var combined = pendingActivities[batch.key] {
                try combined.merge(batch)
                pendingActivities[batch.key] = combined
            } else {
                pendingActivities[batch.key] = batch
            }
            scheduleActivityFlush()
        } catch { record(error) }
    }

    private func flushActivities() async throws {
        while !pendingActivities.isEmpty || activityFlushTask != nil {
            if let task = activityFlushTask {
                try await task.value
                continue
            }
            let batches = Array(pendingActivities.values)
            pendingActivities.removeAll(keepingCapacity: true)
            let task = Task { @MainActor [weak self, store] in
                do {
                    try await store.recordActivities(batches, calendar: DailyBriefingDay.calendar)
                    self?.activityFlushTask = nil
                } catch {
                    for batch in batches { self?.enqueue(batch) }
                    self?.activityFlushTask = nil
                    throw error
                }
            }
            activityFlushTask = task
            try await task.value
        }
    }

    func recordExpansion(at date: Date = Date()) {
        guard settings.enabled else { return }
        pendingExpansions.append(date)
        scheduleActivityFlush()
    }

    func tick(at now: Date) async {
        await tick(at: now, generation: lifecycleGeneration)
    }

    private func tick(at now: Date, generation: UInt64) async {
        guard isCurrent(generation), settings.enabled, !isSuspended, !isScreenLocked, !isTicking else { return }
        isTicking = true
        defer { isTicking = false }
        do {
            try await flushActivities()
            try await flushPendingExpansions()
            guard isCurrent(generation), settings.enabled, !isSuspended else { return }
            if startsTimer {
                recordObservation(at: now, force: true)
                await observationTask?.value
            } else {
                try await store.observe(observation(now), calendar: DailyBriefingDay.calendar)
            }
            guard isCurrent(generation), settings.enabled, !isSuspended else { return }
            let pending = try await store.pendingExports(at: now, settings: settings, calendar: DailyBriefingDay.calendar)
            for day in pending {
                try Task.checkCancellation()
                guard isCurrent(generation), settings.enabled, !isSuspended else { return }
                try await exportDay(day, now: now, scheduled: true, generation: generation)
            }
        } catch is CancellationError {
        } catch { record(error) }
    }

    func exportToday(at now: Date = Date()) async {
        guard settings.enabled, !isSuspended, !isScreenLocked, !isExporting else { return }
        let generation = lifecycleGeneration
        do {
            try await flushActivities()
            try await flushPendingExpansions()
            await observationTask?.value
            guard isCurrent(generation), settings.enabled else { return }
            let day = try await store.day(at: now, calendar: DailyBriefingDay.calendar)
            try await exportDay(day, now: now, scheduled: false, generation: generation)
        } catch is CancellationError {
        } catch { record(error) }
    }

    /// Exports one report snapshot; cancellation or disabled settings stop it before publication.
    private func exportDay(_ day: DailyBriefingDay, now: Date, scheduled: Bool, generation: UInt64) async throws {
        guard isCurrent(generation), settings.enabled, !isExporting else { return }
        isExporting = true
        errorMessage = nil
        let task = Task { [weak self] in
            guard let self else { throw CancellationError() }
            try await self.writeDay(day, now: now, scheduled: scheduled, generation: generation)
        }
        exportTask = task
        defer { exportTask = nil; isExporting = false }
        try await withTaskCancellationHandler { try await task.value } onCancel: { task.cancel() }
    }

    private func writeDay(_ day: DailyBriefingDay, now: Date, scheduled: Bool, generation: UInt64) async throws {
        let calendar = DailyBriefingDay.calendar
        let end = min(now, calendar.dateInterval(of: .day, for: day.date)!.end)
        let screenTime = settings.readsSystemScreenTime
            ? await readScreenTime(DateInterval(start: day.date, end: end)) : DailyBriefingScreenTimeResult()
        guard isCurrent(generation), settings.enabled else { throw CancellationError() }
        let typing = try? await typing(day.date)
        guard isCurrent(generation), settings.enabled else { throw CancellationError() }
        let aiHistory = settings.selectedContent.contains(.aiModelUsage)
            ? try await readAIUsage(DateInterval(start: day.date, end: end)) : AIUsageHistory()
        try Task.checkCancellation()
        guard isCurrent(generation), settings.enabled else { throw CancellationError() }
        var report = DailyBriefingReport(
            day: day,
            generatedAt: end,
            aiAccountBalances: aiAccountBalances(),
            typing: typing,
            allDeviceSeconds: screenTime.allDeviceSeconds,
            notificationCount: screenTime.notificationCount,
            aiUsage: AIUsageAnalytics.dailyModelUsage(history: aiHistory, endingAt: end, calendar: calendar)
                .first { calendar.isDate($0.date, inSameDayAs: day.date) },
            selectedContent: settings.selectedContent
        )
        if let intervals = screenTime.local, !intervals.isEmpty {
            Self.applySystemUsage(intervals, to: &report)
        }
        let url = try await export(report, settings.template, language, directory)
        guard isCurrent(generation), settings.enabled else { throw CancellationError() }
        if scheduled { try await store.markExported(day) }
        else { try await store.flush() }
        guard isCurrent(generation), settings.enabled else { throw CancellationError() }
        lastExportURL = url
    }

    private func isCurrent(_ generation: UInt64) -> Bool {
        generation == lifecycleGeneration && !Task.isCancelled
    }

    private func scheduleActivityFlush() {
        guard settings.enabled, !isSuspended, activityFlushDebounceTask == nil else { return }
        let generation = lifecycleGeneration
        let deadline = now().addingTimeInterval(30)
        activityFlushDebounceTask = Task { [weak self] in
            do { try await self?.sleepUntil(deadline) } catch { return }
            guard let self, self.isCurrent(generation), self.settings.enabled, !self.isSuspended else { return }
            self.activityFlushDebounceTask = nil
            do {
                try await self.flushActivities()
                try await self.flushPendingExpansions()
            } catch {
                guard self.isCurrent(generation) else { return }
                self.record(error)
            }
        }
    }

    private func flushPendingExpansions() async throws {
        guard !pendingExpansions.isEmpty else { return }
        let dates = pendingExpansions
        pendingExpansions.removeAll(keepingCapacity: true)
        do {
            try await store.recordExpansions(dates, calendar: DailyBriefingDay.calendar)
        } catch {
            pendingExpansions.insert(contentsOf: dates, at: 0)
            throw error
        }
    }

    private func flushAndSuspend() async throws {
        lifecycleGeneration &+= 1
        cancelInputObservation?()
        cancelInputObservation = nil
        idleTask?.cancel()
        idleTask = nil
        exportTask?.cancel()
        activityFlushDebounceTask?.cancel()
        activityFlushDebounceTask = nil
        loopTask?.cancel()
        let previous = loopTask
        let previousSuspension = suspensionTask
        let previousExport = exportTask
        let previousObservation = observationTask
        loopTask = nil
        scheduledExportDate = nil
        let task = Task { [weak self, store] in
            _ = try? await previousSuspension?.value
            await previous?.value
            await previousObservation?.value
            _ = try? await previousExport?.value
            guard let self else { return }
            try await self.flushActivities()
            try await self.flushPendingExpansions()
            try await store.suspend()
        }
        suspensionTask = task
        try await task.value
    }

    static func applySystemUsage(_ intervals: [ScreenTimeUsageInterval], to report: inout DailyBriefingReport) {
        report.day.hourlySeconds = Array(repeating: 0, count: 24)
        report.day.applications = [:]
        report.day.firstActivity = intervals.map(\.start).min()
        report.day.lastActivity = intervals.map(\.end).max()
        for interval in intervals {
            var cursor = interval.start
            while cursor < interval.end {
                let end = min(report.calendar.dateInterval(of: .hour, for: cursor)!.end, interval.end)
                report.day.hourlySeconds[report.calendar.component(.hour, from: cursor)] += end.timeIntervalSince(cursor)
                cursor = end
            }
            var application = report.day.applications[interval.bundleID]
            if application == nil {
                let bundle = NSWorkspace.shared.urlForApplication(withBundleIdentifier: interval.bundleID).flatMap(Bundle.init(url:))
                let name = bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                    ?? bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String ?? interval.bundleID
                application = DailyBriefingApplication(name: name,
                                                       category: DailyBriefingCategory(applicationCategory: bundle?.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String))
            }
            application!.seconds += interval.end.timeIntervalSince(interval.start)
            report.day.applications[interval.bundleID] = application
        }
    }

    private func record(_ error: Error) {
        errorMessage = AppLocalization.string("简报导出或记录失败", language: language) + " · " + error.localizedDescription
    }
}
