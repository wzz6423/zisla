import Foundation
import SQLite3
import Testing
@testable import ZislaCore

struct IslandPresentationReducerTests {
    @Test
    func pointerEntryShowsIslandAndCancelsPendingCollapse() {
        var reducer = IslandPresentationReducer()

        let effects = reducer.send(.pointerEntered)

        #expect(reducer.state.visibility == .expanded)
        #expect(effects == [.cancelScheduledCollapse, .show])
    }

    @Test
    func pointerExitSchedulesCollapseAndElapsedDelayCollapses() {
        var reducer = IslandPresentationReducer()
        _ = reducer.send(.pointerEntered)

        #expect(reducer.send(.pointerExited) == [.scheduleCollapse])
        #expect(reducer.send(.collapseDelayElapsed) == [.collapse])
        #expect(reducer.state.visibility == .collapsed)
    }

    @Test
    func pointerReentryAfterTransientExitCancelsThePendingCollapse() {
        var reducer = IslandPresentationReducer()
        _ = reducer.send(.pointerEntered)

        #expect(reducer.send(.pointerExited) == [.scheduleCollapse])
        #expect(reducer.send(.pointerEntered) == [.cancelScheduledCollapse, .show])
        #expect(reducer.send(.collapseDelayElapsed).isEmpty)
        #expect(reducer.state.visibility == .expanded)
    }

    @Test
    func pinAndDragBothPreventCollapse() {
        var reducer = IslandPresentationReducer()
        _ = reducer.send(.setPinned(true))
        _ = reducer.send(.pointerExited)
        #expect(reducer.send(.collapseDelayElapsed).isEmpty)
        #expect(reducer.state.visibility == .pinned)

        _ = reducer.send(.setPinned(false))
        _ = reducer.send(.setDragging(true))
        #expect(reducer.send(.collapseDelayElapsed).isEmpty)
        #expect(reducer.state.visibility == .expanded)
        #expect(reducer.send(.setDragging(false)) == [.scheduleCollapse])
    }

    @Test
    func immediateCollapseOverridesPointerPinAndTransientInteractionHolds() {
        var reducer = IslandPresentationReducer()
        _ = reducer.send(.pointerEntered)
        _ = reducer.send(.setPinned(true))
        _ = reducer.send(.setDragging(true))

        #expect(
            reducer.send(.collapseImmediately)
                == [.cancelScheduledCollapse, .collapse]
        )
        #expect(reducer.state.visibility == .collapsed)
    }

    @Test
    func deterministicChaosEventsKeepVisibilityAndEffectsConsistent() {
        var reducer = IslandPresentationReducer()
        var seed: UInt64 = 0xD1CE_F00D

        for _ in 0..<512 {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            let action: IslandPresentationReducer.Action
            switch seed % 5 {
            case 0: action = .pointerEntered
            case 1: action = .pointerExited
            case 2: action = .collapseDelayElapsed
            case 3: action = .setPinned(seed & 1 == 0)
            default: action = .setDragging(seed & 1 == 0)
            }

            let effects = reducer.send(action)
            if effects.contains(.show) {
                #expect(reducer.state.isVisible)
            }
            if effects.contains(.collapse) {
                #expect(reducer.state.visibility == .collapsed)
            }
        }
    }
}

struct AIStateRepositoryTests {
    @Test
    func repositoryLoadsUsageSamplesFromRequestedDate() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let calendar = Calendar(identifier: .gregorian)
        let start = try #require(calendar.date(from: DateComponents(year: 2026, month: 8, day: 1)))
        let expired = try #require(calendar.date(byAdding: .day, value: -1, to: start))
        let retained = try #require(calendar.date(byAdding: .day, value: 1, to: start))

        try repository.recordUsage([
            AIUsageSample(sourceID: "expired", provider: .codex, timestamp: expired, inputTokens: 1, outputTokens: 2),
            AIUsageSample(sourceID: "retained", provider: .claude, timestamp: retained, inputTokens: 3, outputTokens: 4),
        ])

        let samples = try repository.loadUsageSamples(startingAt: start)
        #expect(samples.count == 1)
        #expect(samples.first?.inputTokens == 3)
        #expect(samples.first?.outputTokens == 4)
    }

    @Test
    func progressStatusSeparatesActiveAttentionFromTerminalFailure() {
        #expect(AIProgressStatus.queued.isActive)
        #expect(AIProgressStatus.running.isActive)
        #expect(AIProgressStatus.blocked.isActive)
        #expect(AIProgressStatus.error.isActive)
        #expect(!AIProgressStatus.succeeded.isActive)
        #expect(!AIProgressStatus.failed.isActive)
        #expect(AIProgressStatus.running.noticeKind == .info)
        #expect(AIProgressStatus.blocked.noticeKind == .warning)
        #expect(AIProgressStatus.error.noticeKind == .error)
    }

    @Test
    func legacyTaskWithoutSessionURLStillDecodes() throws {
        let data = Data(
            #"{"id":"legacy","provider":"codex","title":"Codex","progress":null,"status":"running","updatedAt":0}"#.utf8
        )

        let task = try JSONDecoder().decode(AIProgressTask.self, from: data)

        #expect(task.id == "legacy")
        #expect(task.sessionURL == nil)
        #expect(task.effort == nil)
        #expect(task.startedAt == nil)
        #expect(task.failureReason == nil)
        #expect(task.processIdentifier == nil)
    }

    @Test
    func repositoryUpsertsFinishesAndPersistsTask() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let task = AIProgressTask(
            id: "compile",
            provider: .claude,
            title: "Compile project",
            detail: "12/30",
            progress: 0.4,
            status: .running,
            updatedAt: now
        )

        try repository.upsert(task)
        try repository.finish(id: task.id, failed: false, detail: "Done", at: now.addingTimeInterval(10))

        let state = try repository.load()
        #expect(state.tasks.count == 1)
        #expect(state.tasks[0].status == .succeeded)
        #expect(state.tasks[0].progress == 1)
        #expect(state.tasks[0].detail == "Done")
    }

    @Test
    func corruptedDatabaseIsReportedAndNeverOverwritten() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let invalid = Data("not a sqlite database".utf8)
        try invalid.write(to: repository.databaseURL)

        do {
            try repository.upsert(.init(
                id: "x", provider: .grok, title: "Task", progress: nil,
                status: .running, updatedAt: .now
            ))
            Issue.record("Corrupted database should throw")
        } catch let error as AIStateRepositoryError {
            guard case .storageFailure = error else {
                Issue.record("Unexpected repository error: \(error)")
                return
            }
        }

        #expect(try Data(contentsOf: repository.databaseURL) == invalid)
    }

    @Test
    func repositoryIgnoresLegacyJSONAndCreatesEmptySQLite() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let legacy = AIState(usageSamples: [AIUsageSample(
            sourceID: "legacy-usage",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 101),
            inputTokens: 12,
            outputTokens: 3
        )])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyData = try JSONEncoder().encode(legacy)
        let legacyURL = directory.appendingPathComponent("ai-state.json")
        try legacyData.write(to: legacyURL)

        #expect(try repository.load() == .empty)
        #expect(FileManager.default.fileExists(atPath: repository.databaseURL.path))
        #expect(try Data(contentsOf: legacyURL) == legacyData)
    }

    @Test
    func repositoryWritesNewUsageOnlyToSQLiteWhenLegacyJSONExists() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let original = AIState(usageSamples: [AIUsageSample(
            sourceID: "legacy-usage",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 12,
            outputTokens: 3
        )])
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let legacyData = try JSONEncoder().encode(original)
        let legacyURL = directory.appendingPathComponent("ai-state.json")
        try legacyData.write(to: legacyURL)
        _ = try repository.load()

        let sample = AIUsageSample(
            sourceID: "new-usage",
            provider: .claude,
            timestamp: Date(timeIntervalSince1970: 200),
            inputTokens: 20,
            outputTokens: 5
        )
        try repository.recordUsage(sample)

        #expect(try Data(contentsOf: legacyURL) == legacyData)
        #expect(try repository.load().usageSamples == AIUsageAnalytics.dailyManualUsageSamples(samples: [sample]))
    }

    @Test
    func storageChangeTokenIgnoresLegacyJSONAndTracksSQLiteWrites() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let repository = AIStateRepository(directoryURL: directory)
        let initialToken = repository.storageChangeToken()

        try Data("{\"usageSamples\":[]}".utf8).write(
            to: directory.appendingPathComponent("ai-state.json")
        )
        #expect(repository.storageChangeToken() == initialToken)

        _ = try repository.recordUsage(AIUsageSample(
            sourceID: "sqlite-write",
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 1_000),
            inputTokens: 1,
            outputTokens: 1
        ))
        #expect(repository.storageChangeToken() != initialToken)
    }

    @Test
    func storageChangeTokenTracksOpenWALAppends() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let database = try AIStateDatabase(url: repository.databaseURL, maximumUsageSamples: 10)
        let initialToken = repository.storageChangeToken()

        try database.upsertTask(AIProgressTask(
            id: "wal-task",
            provider: .codex,
            title: "WAL task",
            progress: nil,
            status: .running,
            updatedAt: .now
        ))

        #expect(FileManager.default.fileExists(atPath: repository.databaseWALURL.path))
        #expect(repository.storageChangeToken() != initialToken)
        withExtendedLifetime(database) {}
    }

    @Test
    func repositoryRecordsUsageAndExternalNotice() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let sample = AIUsageSample(
            provider: .gpt,
            timestamp: Date(timeIntervalSince1970: 100),
            inputTokens: 120,
            outputTokens: 80,
            costUSD: 0.02,
            model: "gpt-5"
        )
        let notice = IslandNotice(
            id: "notice-1", title: "Build complete", detail: "All checks passed",
            kind: .success, side: .right, createdAt: Date(timeIntervalSince1970: 101)
        )

        try repository.recordUsage(sample)
        try repository.enqueueNotice(notice)

        let state = try repository.load()
        #expect(state.usageSamples == AIUsageAnalytics.dailyManualUsageSamples(samples: [sample]))
        #expect(state.notices == [notice])
    }

    @Test
    func repositoryLoadsTasksAndNoticesWithoutUsageHistory() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let task = AIProgressTask(
            id: "running-task",
            provider: .codex,
            title: "Running",
            progress: 0.5,
            status: .running,
            updatedAt: Date(timeIntervalSince1970: 100)
        )
        let notice = IslandNotice(
            id: "notice-1", title: "Finished", detail: "Done",
            kind: .success, side: .right, createdAt: Date(timeIntervalSince1970: 101)
        )
        try repository.upsert(task)
        try repository.recordUsage(AIUsageSample(
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 102),
            inputTokens: 120,
            outputTokens: 80
        ))
        try repository.enqueueNotice(notice)

        let state = try repository.load(includeUsageSamples: false)

        #expect(state.tasks == [task])
        #expect(state.usageSamples.isEmpty)
        #expect(state.notices == [notice])
    }

    @Test
    func repositoryKeepsUsageHistoryWhenRecreated() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let firstRepository = AIStateRepository(directoryURL: directory)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: Date(timeIntervalSince1970: 100), inputTokens: 120, outputTokens: 80),
            AIUsageSample(provider: .grok, timestamp: Date(timeIntervalSince1970: 200), inputTokens: 50, outputTokens: 50),
        ]

        for sample in samples {
            try firstRepository.recordUsage(sample)
        }

        let recreatedRepository = AIStateRepository(directoryURL: directory)
        try recreatedRepository.clearTasks()

        #expect(
            try recreatedRepository.load().usageSamples
                == AIUsageAnalytics.dailyManualUsageSamples(samples: samples)
        )
    }

    @Test
    func repositoryBoundsUsageHistoryToItsConfiguredCapacity() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory, maximumUsageSamples: 2)
        let firstDay = Date(timeIntervalSinceReferenceDate: 0)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: firstDay, inputTokens: 10, outputTokens: 1),
            AIUsageSample(provider: .grok, timestamp: firstDay.addingTimeInterval(86_400), inputTokens: 20, outputTokens: 2),
            AIUsageSample(provider: .codex, timestamp: firstDay.addingTimeInterval(172_800), inputTokens: 30, outputTokens: 3),
        ]

        try repository.recordUsage(samples)

        let summaries = AIUsageAnalytics.dailyManualUsageSamples(samples: samples)
        #expect(try repository.load().usageSamples == Array(summaries.suffix(2)))
    }

    @Test
    func repositoryKeepsNewestUsageWhenTrimmedSamplesAreScannedAgain() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory, maximumUsageSamples: 2)
        let firstDay = Date(timeIntervalSinceReferenceDate: 0)
        let samples = [
            AIUsageSample(
                sourceID: "old",
                provider: .claude,
                timestamp: firstDay,
                inputTokens: 10,
                outputTokens: 1
            ),
            AIUsageSample(
                sourceID: "middle",
                provider: .grok,
                timestamp: firstDay.addingTimeInterval(86_400),
                inputTokens: 20,
                outputTokens: 2
            ),
            AIUsageSample(
                sourceID: "new",
                provider: .codex,
                timestamp: firstDay.addingTimeInterval(172_800),
                inputTokens: 30,
                outputTokens: 3
            ),
        ]
        try repository.recordDetectedUsage(samples)

        try repository.recordDetectedUsage([samples[0]])

        let summaries = AIUsageAnalytics.dailyUsageSamples(samples: samples, calendar: .current)
        #expect(try repository.load().usageSamples == Array(summaries.suffix(2)))
    }

    @Test
    func repositoryUsesTimestampIndexForDetectedUsageEventDailyTotals() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)

        try repository.recordDetectedUsage([AIUsageSample(
            sourceID: "detected-event-index",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 10,
            outputTokens: 1
        )])

        let queryPlan = try sqliteQueryPlan(
            at: repository.databaseURL,
            sql: """
            SELECT input_tokens, output_tokens
            FROM detected_usage_events
            WHERE timestamp >= \(timestamp.timeIntervalSinceReferenceDate)
              AND timestamp < \(timestamp.addingTimeInterval(86_400).timeIntervalSinceReferenceDate)
            """
        )
        #expect(queryPlan.contains("detected_usage_events_timestamp"))
    }

    @Test
    func repositoryAppendsNewDetectedUsageAfterOlderSamplesAreNoLongerScanned() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let original = AIUsageSample(
            sourceID: "detected-event-a",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 100,
            outputTokens: 20
        )
        let new = AIUsageSample(
            sourceID: "detected-event-b",
            provider: .codex,
            timestamp: timestamp.addingTimeInterval(60),
            inputTokens: 30,
            outputTokens: 5
        )

        let firstRepository = AIStateRepository(directoryURL: directory)
        #expect(try firstRepository.recordDetectedUsage([original]) == 1)

        let recreatedRepository = AIStateRepository(directoryURL: directory)
        #expect(try recreatedRepository.recordDetectedUsage([new]) == 1)

        let expected = AIUsageAnalytics.dailyUsageSamples(
            samples: [original, new],
            calendar: .current
        )
        #expect(try recreatedRepository.load().usageSamples == expected)
        #expect(try recreatedRepository.recordDetectedUsage([new]) == 0)
        #expect(try recreatedRepository.load().usageSamples == expected)
    }

    @Test
    func repositoryRecordsLateDetectedUsageAcrossProvidersAndTimestamps() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let first = AIUsageSample(
            sourceID: "event-later",
            provider: .claude,
            timestamp: timestamp.addingTimeInterval(100),
            inputTokens: 100,
            outputTokens: 10
        )
        let late = AIUsageSample(
            sourceID: "event-earlier",
            provider: .grok,
            timestamp: timestamp,
            inputTokens: 50,
            outputTokens: 5
        )

        #expect(try repository.recordDetectedUsage([first]) == 1)
        #expect(try repository.recordDetectedUsage([late]) == 1)
        #expect(try repository.load().usageSamples.first?.totalTokens == 165)
    }

    @Test
    func repositoryRecordsDifferentDetectedEventsWithTheSameTimestamp() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let first = AIUsageSample(
            sourceID: "same-time-a",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 20,
            outputTokens: 2
        )
        let second = AIUsageSample(
            sourceID: "same-time-b",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 30,
            outputTokens: 3
        )

        #expect(try repository.recordDetectedUsage([first]) == 1)
        #expect(try repository.recordDetectedUsage([second]) == 1)
        #expect(try repository.load().usageSamples.first?.totalTokens == 55)
    }

    @Test
    func repositoryRecordsNormalEventAfterFutureDatedEvent() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let future = AIUsageSample(
            sourceID: "future-event",
            provider: .codex,
            timestamp: timestamp.addingTimeInterval(86_400),
            inputTokens: 40,
            outputTokens: 4
        )
        let normal = AIUsageSample(
            sourceID: "normal-event",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 20,
            outputTokens: 2
        )

        #expect(try repository.recordDetectedUsage([future]) == 1)
        #expect(try repository.recordDetectedUsage([normal]) == 1)
        #expect(try repository.load().usageSamples.map(\.totalTokens).reduce(0, +) == 66)
    }

    @Test
    func repositoryReconcilesLegacyDetectedTotalWithoutUsingDatabaseModificationDate() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()

        let cutoff = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let legacy = AIUsageSample(
            sourceID: "legacy-event",
            provider: .codex,
            timestamp: cutoff,
            inputTokens: 20,
            outputTokens: 5
        )
        for sample in AIUsageAnalytics.dailyUsageSamples(samples: [legacy], calendar: .current) {
            try insertUsageSample(sample, into: repository.databaseURL)
        }
        try createLegacyDetectedUsageTotals(at: repository.databaseURL)
        try insertLegacyDetectedUsageTotal(
            at: Calendar.current.startOfDay(for: cutoff),
            into: repository.databaseURL
        )
        try setSQLiteUserVersion(at: repository.databaseURL, to: 3)
        try setSQLiteModificationDate(cutoff.addingTimeInterval(3_600), at: repository.databaseURL)

        let late = AIUsageSample(
            sourceID: "migration-late-event",
            provider: .codex,
            timestamp: cutoff.addingTimeInterval(60),
            inputTokens: 30,
            outputTokens: 5
        )

        #expect(try repository.recordDetectedUsage([legacy, late]) == 1)
        #expect(try repository.load().usageSamples.first?.totalTokens == 60)
    }

    @Test
    func repositoryKeepsLegacyCursorUntilANonEmptyScanBuildsTheEventBaseline() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()

        let cutoff = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let day = Calendar.current.startOfDay(for: cutoff)
        try insertUsageSample(AIUsageSample(
            sourceID: "zisla-daily-total:\(day.timeIntervalSinceReferenceDate)",
            provider: .codex,
            timestamp: day,
            inputTokens: 20,
            outputTokens: 5
        ), into: repository.databaseURL)
        try insertDetectedUsageCursor(at: cutoff, into: repository.databaseURL)
        try setSQLiteUserVersion(at: repository.databaseURL, to: 5)

        let migrated = AIStateRepository(directoryURL: directory)
        #expect(try migrated.recordDetectedUsage([]) == 0)

        let alreadyCounted = AIUsageSample(
            sourceID: "legacy-event",
            provider: .codex,
            timestamp: cutoff.addingTimeInterval(-60),
            inputTokens: 20,
            outputTokens: 5
        )
        #expect(try migrated.recordDetectedUsage([alreadyCounted]) == 0)
        #expect(try migrated.load().usageSamples.first?.totalTokens == 25)

        let new = AIUsageSample(
            sourceID: "new-event",
            provider: .codex,
            timestamp: cutoff.addingTimeInterval(60),
            inputTokens: 10,
            outputTokens: 2
        )
        #expect(try migrated.recordDetectedUsage([alreadyCounted, new]) == 1)
        #expect(try migrated.load().usageSamples.first?.totalTokens == 37)
    }

    @Test
    func repositoryCompactsExistingUsageHistoryWhenItsLimitIsLowered() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let samples = (0..<4).map { index in
            AIUsageSample(
                provider: .claude,
                timestamp: Date(timeIntervalSinceReferenceDate: TimeInterval(index * 86_400)),
                inputTokens: index,
                outputTokens: index
            )
        }
        try AIStateRepository(directoryURL: directory, maximumUsageSamples: 4).recordUsage(samples)

        let compacted = AIStateRepository(directoryURL: directory, maximumUsageSamples: 2)

        let summaries = AIUsageAnalytics.dailyManualUsageSamples(samples: samples)
        #expect(try compacted.load().usageSamples == Array(summaries.suffix(2)))
        #expect(try AIStateRepository(directoryURL: directory, maximumUsageSamples: 4).load().usageSamples == Array(summaries.suffix(2)))
    }

    @Test
    func repositoryAccumulatesManualUsageIntoOneDailyTotal() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let samples = [
            AIUsageSample(provider: .codex, timestamp: timestamp, inputTokens: 10, outputTokens: 2),
            AIUsageSample(provider: .codex, timestamp: timestamp.addingTimeInterval(60), inputTokens: 20, outputTokens: 3),
        ]

        for sample in samples {
            try repository.recordUsage(sample)
        }

        let stored = try repository.load().usageSamples
        #expect(stored == AIUsageAnalytics.dailyManualUsageSamples(samples: samples))
        #expect(stored.first?.totalTokens == 35)
    }

    @Test
    func repositoryStoresOneDailyTotalAcrossProviders() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)

        try repository.recordUsage(AIUsageSample(
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 10,
            outputTokens: 2
        ))
        try repository.recordDetectedUsage([
            AIUsageSample(
                provider: .claude,
                timestamp: timestamp.addingTimeInterval(60),
                inputTokens: 20,
                outputTokens: 3
            ),
            AIUsageSample(
                provider: .grok,
                timestamp: timestamp.addingTimeInterval(120),
                inputTokens: 30,
                outputTokens: 4
            ),
        ])

        let stored = try repository.load().usageSamples

        #expect(stored.count == 1)
        #expect(stored.first?.totalTokens == 69)
    }

    @Test
    func repositoryDoesNotReduceDetectedDailyTotalWhenRescanFindsLessUsage() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let originalDetected = AIUsageSample(
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 100,
            outputTokens: 20
        )
        let correctedDetected = AIUsageSample(
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 80,
            outputTokens: 20
        )

        try repository.recordUsage(AIUsageSample(
            provider: .claude,
            timestamp: timestamp,
            inputTokens: 10,
            outputTokens: 2
        ))
        #expect(try repository.recordDetectedUsage([originalDetected]) == 1)
        #expect(try repository.recordDetectedUsage([correctedDetected]) == 0)

        let stored = try repository.load().usageSamples

        #expect(stored.count == 1)
        #expect(stored.first?.totalTokens == 132)
    }

    @Test
    func repositoryAddsOnlyPositiveTokenDeltaWhenDetectedEventGrows() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let original = AIUsageSample(
            sourceID: "growing-event",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 10,
            outputTokens: 2
        )
        let corrected = AIUsageSample(
            sourceID: "growing-event",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 15,
            outputTokens: 1
        )

        #expect(try repository.recordDetectedUsage([original]) == 1)
        #expect(try repository.recordDetectedUsage([corrected]) == 1)
        #expect(try repository.load().usageSamples.first?.totalTokens == 17)
        #expect(try repository.recordDetectedUsage([original]) == 0)
        #expect(try repository.load().usageSamples.first?.totalTokens == 17)
    }

    @Test
    func repositoryMigratesLegacyDetectedSourceIDsAcrossRestart() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let legacyCodex = AIUsageSample(
            sourceID: "codex-abc-event-legacy-root",
            provider: .codex,
            timestamp: timestamp,
            inputTokens: 100,
            outputTokens: 0
        )
        let legacyGrok = AIUsageSample(
            sourceID: "grok-abc-prompt-prompt-one",
            provider: .grok,
            timestamp: timestamp.addingTimeInterval(60),
            inputTokens: 100,
            outputTokens: 0
        )
        let firstRepository = AIStateRepository(directoryURL: directory)
        #expect(try firstRepository.recordDetectedUsage([legacyCodex, legacyGrok]) == 1)

        let stableCodex = AIUsageSample(
            sourceID: "codex-abc-event-v2-stable-event",
            provider: .codex,
            timestamp: legacyCodex.timestamp,
            inputTokens: 300,
            outputTokens: 0
        )
        let stableGrokFirst = AIUsageSample(
            sourceID: "grok-abc-prompt-prompt-one-update-v2-first",
            provider: .grok,
            timestamp: legacyGrok.timestamp,
            inputTokens: 100,
            outputTokens: 0
        )
        let stableGrokUpdate = AIUsageSample(
            sourceID: "grok-abc-prompt-prompt-one-update-v2-second",
            provider: .grok,
            timestamp: legacyGrok.timestamp.addingTimeInterval(60),
            inputTokens: 60,
            outputTokens: 0
        )
        let recreatedRepository = AIStateRepository(directoryURL: directory)
        #expect(try recreatedRepository.recordDetectedUsage([
            stableCodex,
            stableGrokFirst,
            stableGrokUpdate,
        ]) == 1)
        #expect(try recreatedRepository.load().usageSamples.first?.totalTokens == 460)
        #expect(Set(try readDetectedUsageEvents(from: recreatedRepository.databaseURL).compactMap(\.sourceID)) == Set([
            stableCodex.sourceID!,
            stableGrokFirst.sourceID!,
            stableGrokUpdate.sourceID!,
        ]))

        let restartedRepository = AIStateRepository(directoryURL: directory)
        #expect(try restartedRepository.recordDetectedUsage([
            stableCodex,
            stableGrokFirst,
            stableGrokUpdate,
        ]) == 0)
        #expect(try restartedRepository.load().usageSamples.first?.totalTokens == 460)
    }

    @Test
    func repositoryReconcilesLegacyDailyTotalWithDetectedEvents() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()
        let cutoff = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let legacyDetected = AIUsageSample(
            provider: .codex,
            timestamp: cutoff,
            inputTokens: 20,
            outputTokens: 5
        )
        let legacyTotal = AIUsageAnalytics.dailyUsageSamples(
            samples: [legacyDetected],
            calendar: .current
        )
        for sample in legacyTotal {
            try insertUsageSample(sample, into: repository.databaseURL)
        }
        try createLegacyDetectedUsageTotals(at: repository.databaseURL)
        try insertLegacyDetectedUsageTotal(
            at: Calendar.current.startOfDay(for: cutoff),
            into: repository.databaseURL
        )
        try setSQLiteUserVersion(at: repository.databaseURL, to: 3)
        try setSQLiteModificationDate(cutoff, at: repository.databaseURL)

        let new = AIUsageSample(
            provider: .codex,
            timestamp: cutoff.addingTimeInterval(60),
            inputTokens: 30,
            outputTokens: 5
        )

        #expect(try repository.recordDetectedUsage([legacyDetected, new]) == 1)
        #expect(try repository.load().usageSamples == AIUsageAnalytics.dailyUsageSamples(
            samples: [legacyDetected, new],
            calendar: .current
        ))
        #expect(try repository.recordDetectedUsage([new]) == 0)
    }

    @Test
    func repositoryMigratesProviderDailySummariesIntoOneDailyTotal() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()
        let day = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let legacyAutomaticSummaries = [
            AIUsageSample(
                sourceID: "zisla-daily-usage:codex:\(day.timeIntervalSinceReferenceDate)",
                provider: .codex,
                timestamp: day,
                inputTokens: 30,
                outputTokens: 5
            ),
            AIUsageSample(
                sourceID: "zisla-daily-usage:claude:\(day.timeIntervalSinceReferenceDate)",
                provider: .claude,
                timestamp: day,
                inputTokens: 30,
                outputTokens: 4
            ),
        ]
        let manualSample = AIUsageSample(
            sourceID: "zisla-daily-manual-usage:grok:\(day.timeIntervalSinceReferenceDate)",
            provider: .grok,
            timestamp: day,
            inputTokens: 40,
            outputTokens: 5
        )
        for sample in legacyAutomaticSummaries + [manualSample] {
            try insertUsageSample(sample, into: repository.databaseURL)
        }
        try setSQLiteUserVersion(at: repository.databaseURL, to: 2)

        let migrated = try AIStateRepository(directoryURL: directory).load().usageSamples
        let expected = AIUsageAnalytics.dailyUsageSamples(
            samples: legacyAutomaticSummaries + [manualSample],
            calendar: .current
        )

        #expect(migrated == expected)
        #expect(migrated.first?.totalTokens == 114)
        #expect(try repository.recordDetectedUsage(legacyAutomaticSummaries) == 0)
        #expect(try repository.load().usageSamples == expected)
    }

    @Test
    func repositoryMigratesLegacyManualEventsToDailySummaries() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        _ = try repository.load()
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let legacySamples = [
            AIUsageSample(provider: .grok, timestamp: timestamp, inputTokens: 10, outputTokens: 2),
            AIUsageSample(provider: .grok, timestamp: timestamp.addingTimeInterval(60), inputTokens: 20, outputTokens: 3),
        ]
        for sample in legacySamples {
            try insertLegacyManualUsage(sample, into: repository.databaseURL)
        }
        try setSQLiteUserVersion(at: repository.databaseURL, to: 1)

        let migrated = try AIStateRepository(directoryURL: directory).load().usageSamples

        #expect(migrated == AIUsageAnalytics.dailyManualUsageSamples(samples: legacySamples))
    }

    @Test
    func repositoryPreservesCostAndModelWhenUpdatingManualUsage() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let day = Calendar.current.startOfDay(for: Date(timeIntervalSinceReferenceDate: 700_000_000))
        let firstSample = AIUsageSample(
            sourceID: "zisla-daily-total:\(day.timeIntervalSinceReferenceDate)",
            provider: .claude,
            timestamp: day,
            inputTokens: 100,
            outputTokens: 50,
            costUSD: 0.05,
            model: "claude-opus-5"
        )
        let delta = AIUsageSample(
            sourceID: "zisla-daily-total:\(day.timeIntervalSinceReferenceDate)",
            provider: .claude,
            timestamp: day,
            inputTokens: 20,
            outputTokens: 10
        )

        try repository.recordUsage(firstSample)
        try repository.recordUsage(delta)

        let raw = try readUsageSamples(from: repository.databaseURL)
        let updated = try #require(raw.first { $0.sourceID == firstSample.sourceID })
        #expect(updated.inputTokens == 120)
        #expect(updated.outputTokens == 60)
        #expect(updated.costUSD == 0.05)
        #expect(updated.model == "claude-opus-5")
    }

    @Test
    func repositoryPreservesCostAndModelWhenUpdatingDetectedUsageEvents() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let firstSample = AIUsageSample(
            sourceID: "detected-cost-test",
            provider: .gpt,
            timestamp: timestamp,
            inputTokens: 200,
            outputTokens: 100,
            costUSD: 0.12,
            model: "gpt-5"
        )
        let updatedSample = AIUsageSample(
            sourceID: "detected-cost-test",
            provider: .gpt,
            timestamp: timestamp,
            inputTokens: 250,
            outputTokens: 120,
            costUSD: 0.15,
            model: "gpt-5-turbo"
        )

        #expect(try repository.recordDetectedUsage([firstSample]) == 1)
        #expect(try repository.recordDetectedUsage([updatedSample]) == 1)

        let events = try readDetectedUsageEvents(from: repository.databaseURL)
        let updated = try #require(events.first { $0.sourceID == "detected-cost-test" })
        #expect(updated.inputTokens == 250)
        #expect(updated.outputTokens == 120)
        #expect(updated.costUSD == 0.12)
        #expect(updated.model == "gpt-5")
    }

    @Test
    func repositoryAddsMissingDetectedUsageMetadataWithoutAddingTokens() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let timestamp = Date(timeIntervalSinceReferenceDate: 700_000_000)
        let sourceID = "detected-metadata-backfill"
        let original = AIUsageSample(
            sourceID: sourceID,
            provider: .gpt,
            timestamp: timestamp,
            inputTokens: 200,
            outputTokens: 100
        )
        let enriched = AIUsageSample(
            sourceID: sourceID,
            provider: .gpt,
            timestamp: timestamp,
            inputTokens: 200,
            outputTokens: 100,
            costUSD: 0.12,
            model: "gpt-5"
        )

        #expect(try repository.recordDetectedUsage([original]) == 1)
        let tokenDeltaCount = try repository.recordDetectedUsage([enriched])
        #expect(tokenDeltaCount == 0)

        let event = try #require(readDetectedUsageEvents(from: repository.databaseURL).first {
            $0.sourceID == sourceID
        })
        #expect(event.inputTokens == 200)
        #expect(event.outputTokens == 100)
        #expect(event.costUSD == 0.12)
        #expect(event.model == "gpt-5")
        #expect(try repository.load().usageSamples.first?.totalTokens == 300)
    }
}

struct CLIParserTests {
    @Test
    func providerAliasesIncludeCodexAndGemini() {
        #expect(AIProvider(token: "codex") == .codex)
        #expect(AIProvider(token: "openai-codex") == .codex)
        #expect(AIProvider(token: "gemini") == .gemini)
        #expect(AIProvider(token: "google-gemini") == .gemini)
        #expect(AIProvider(token: "claude-code") == .claude)
        #expect(AIProvider(token: "qwen-code") == .qwen)
        #expect(AIProvider(token: "qoder") == .coder)
        #expect(AIProvider(token: "QoderWork CN") == .coder)
        #expect(AIProvider(token: "qoderwork-cn") == .coder)
        #expect(AIProvider(token: "qoderwake") == .coder)
        #expect(AIProvider(token: "copilot") == .copilot)
        #expect(AIProvider(token: "github-copilot") == .copilot)
        #expect(AIProvider(token: "pi") == .pi)
        #expect(AIProvider(token: "pi-coding-agent") == .pi)
        #expect(AIProvider(token: "pi-cli") == .pi)
        #expect(AIProvider(token: "zcode") == .zcode)
        #expect(AIProvider(token: "zcode-cli") == .zcode)
        #expect(AIProvider(token: "glm-coding") == .zcode)
        #expect(AIProvider(token: "zed-agent") == .zed)
    }

    @Test
    func workBuddyProductsHaveIndependentAliasesAndStableSerialization() throws {
        #expect(AIProvider(token: "WorkBuddy") == .workbuddy)
        #expect(AIProvider(token: "workbuddy-desktop") == .workbuddy)
        #expect(AIProvider(token: "WorkBuddy AI") == .workbuddyAI)
        #expect(AIProvider(token: "workbuddy-ai") == .workbuddyAI)
        #expect(AIProvider(token: "workbuddyai") == .workbuddyAI)
        #expect(AIProvider.workbuddy.rawValue == "workbuddy")
        #expect(AIProvider.workbuddyAI.rawValue == "workbuddy-ai")
        #expect(AIProvider(token: "harnext") == .harness)
        for provider in [AIProvider.workbuddy, .workbuddyAI, .harness] {
            let encoded = try JSONEncoder().encode(provider)
            #expect(try JSONDecoder().decode(AIProvider.self, from: encoded) == provider)
        }
        #expect(try JSONDecoder().decode(AIProvider.self, from: Data(#""harness""#.utf8)) == .harness)
    }

    @Test
    func updateAcceptsPercentAndNormalizesIt() throws {
        let command = try CLIParser.parse(arguments: [
            "update", "--id", "job-1", "--provider", "qwen",
            "--title", "Indexing", "--progress", "42", "--detail", "4/10"
        ])

        guard case let .update(task) = command else {
            Issue.record("Expected update command")
            return
        }
        #expect(task.provider == .qwen)
        #expect(task.progress == 0.42)
        #expect(task.detail == "4/10")
    }

    @Test
    func updateAcceptsOptionalProcessIdentifier() throws {
        let command = try CLIParser.parse(arguments: [
            "update", "--id", "job", "--provider", "claude",
            "--title", "Indexing", "--pid", "1122",
        ])

        guard case let .update(task) = command else {
            Issue.record("Expected update command")
            return
        }
        #expect(task.processIdentifier == 1122)
    }

    @Test
    func updateRejectsInvalidProcessIdentifier() {
        #expect(throws: CLIParseError.self) {
            try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "claude",
                "--title", "Indexing", "--pid", "0",
            ])
        }
    }

    @Test
    func updateAcceptsBlockedAndErrorStatuses() throws {
        for status in [AIProgressStatus.blocked, .error] {
            let command = try CLIParser.parse(arguments: [
                "update", "--id", status.rawValue, "--provider", "codex",
                "--title", "Task", "--status", status.rawValue,
            ])
            guard case let .update(task) = command else {
                Issue.record("Expected update command")
                return
            }
            #expect(task.status == status)
        }
    }

    @Test
    func progressOutsideSupportedRangeFails() {
        do {
            _ = try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "grok",
                "--title", "Run", "--progress", "101"
            ])
            Issue.record("Invalid progress should throw")
        } catch {
            #expect(error is CLIParseError)
        }
    }

    @Test
    func commandsRejectUnknownAndPositionalArguments() {
        #expect(throws: CLIParseError.unknownOption("--faield")) {
            try CLIParser.parse(arguments: ["finish", "--id", "job", "--faield"])
        }
        #expect(throws: CLIParseError.unexpectedArgument("extra")) {
            try CLIParser.parse(arguments: ["clear", "extra"])
        }
    }

    @Test
    func usageAndNoticeCommandsParseStructuredValues() throws {
        let usage = try CLIParser.parse(arguments: [
            "usage", "--provider", "coder", "--input-tokens", "300",
            "--output-tokens", "75", "--cost", "0.04", "--model", "coder-pro"
        ])
        guard case let .usage(sample) = usage else {
            Issue.record("Expected usage command")
            return
        }
        #expect(sample.totalTokens == 375)
        #expect(sample.costUSD == 0.04)

        let notice = try CLIParser.parse(arguments: [
            "notify", "--title", "Ready", "--detail", "Open result",
            "--kind", "success", "--side", "left"
        ])
        guard case let .notify(value) = notice else {
            Issue.record("Expected notify command")
            return
        }
        #expect(value.kind == .success)
        #expect(value.side == .left)
    }

    @Test
    func usageRejectsInvalidNumericValuesAndPreservesDefaultTimestamp() throws {
        let now = Date(timeIntervalSince1970: 42)
        let command = try CLIParser.parse(arguments: [
            "usage", "--provider", "codex", "--input-tokens", "1", "--output-tokens", "2",
        ], now: now)
        guard case let .usage(sample) = command else {
            Issue.record("Expected usage command")
            return
        }
        #expect(sample.timestamp == now)

        for (option, value, otherOption) in [
            ("--input-tokens", "-1", "--output-tokens"),
            ("--output-tokens", "-1", "--input-tokens"),
        ] {
            #expect(throws: CLIParseError.invalidValue(option: option, value: value)) {
                try CLIParser.parse(arguments: [
                    "usage", "--provider", "codex", otherOption, "1", option, value,
                ])
            }
        }

        #expect(throws: CLIParseError.invalidValue(option: "--output-tokens", value: "1")) {
            try CLIParser.parse(arguments: [
                "usage", "--provider", "codex",
                "--input-tokens", "\(Int.max)", "--output-tokens", "1",
            ])
        }

        for value in ["-0.01", "nan", "inf"] {
            #expect(throws: CLIParseError.invalidValue(option: "--cost", value: value)) {
                try CLIParser.parse(arguments: [
                    "usage", "--provider", "codex", "--input-tokens", "1", "--output-tokens", "2",
                    "--cost", value,
                ])
            }
            #expect(throws: CLIParseError.invalidValue(option: "--timestamp", value: value)) {
                try CLIParser.parse(arguments: [
                    "usage", "--provider", "codex", "--input-tokens", "1", "--output-tokens", "2",
                    "--timestamp", value,
                ])
            }
        }

        for value in ["invalid", ""] {
            #expect(throws: CLIParseError.invalidValue(option: "--timestamp", value: value)) {
                try CLIParser.parse(arguments: [
                    "usage", "--provider", "codex", "--input-tokens", "1", "--output-tokens", "2",
                    "--timestamp", value,
                ])
            }
        }
    }

    @Test
    func messageRequiresAppSenderAndContent() throws {
        let command = try CLIParser.parse(arguments: [
            "message",
            "--app", "Messages",
            "--sender", "Alice",
            "--content", "Hello\nthere",
            "--app-bundle-id", "com.apple.MobileSMS",
        ], now: Date(timeIntervalSince1970: 42))

        guard case let .message(value) = command else {
            Issue.record("Expected message command")
            return
        }
        #expect(value.appName == "Messages")
        #expect(value.sender == "Alice")
        #expect(value.content == "Hello there")
        #expect(value.appBundleIdentifier == "com.apple.MobileSMS")
        #expect(value.createdAt.timeIntervalSince1970 == 42)

        do {
            _ = try CLIParser.parse(arguments: ["message", "--app", "X", "--sender", "Y"])
            Issue.record("Missing --content should fail")
        } catch let error as CLIParseError {
            #expect(error == .missingOption("--content"))
        }
    }

    @Test
    func optionValuesMayStartWithDashes() throws {
        let spaced = try CLIParser.parse(arguments: [
            "notify", "--title", "x", "--detail", "--oops",
        ])
        guard case let .notify(spacedNotice) = spaced else {
            Issue.record("Expected notify")
            return
        }
        #expect(spacedNotice.title == "x")
        #expect(spacedNotice.detail == "--oops")

        let attached = try CLIParser.parse(arguments: [
            "notify", "--title=x", "--detail=--oops",
        ])
        guard case let .notify(attachedNotice) = attached else {
            Issue.record("Expected notify")
            return
        }
        #expect(attachedNotice.title == "x")
        #expect(attachedNotice.detail == "--oops")
    }

    @Test
    func equalsFormRoundTripsSeededOptionValues() throws {
        var state: UInt64 = 0xC0FFEE
        for index in 0..<24 {
            state = state &* 6_364_136_223_846_793_005 &+ 1
            var value = "v\(index)-\(state & 0xFFFF)"
            if index.isMultiple(of: 3) { value = "--\(value)" }
            if index.isMultiple(of: 5) { value += "=tail" }
            let command = try CLIParser.parse(arguments: [
                "notify", "--title=t", "--detail=\(value)",
            ])
            guard case let .notify(notice) = command else {
                Issue.record("Expected notify")
                return
            }
            #expect(notice.detail == value)
        }
    }

    @Test
    func repeatedOptionsAreRejected() {
        #expect(throws: CLIParseError.duplicateOption("--title")) {
            try CLIParser.parse(arguments: [
                "notify", "--title", "first", "--title", "second",
            ])
        }
        #expect(throws: CLIParseError.duplicateOption("--detail")) {
            try CLIParser.parse(arguments: [
                "notify", "--title=x", "--detail=one", "--detail=two",
            ])
        }
    }

    @Test
    func flagsDoNotConsumeTheFollowingOption() throws {
        let finished = try CLIParser.parse(arguments: [
            "finish", "--failed", "--id", "job", "--detail", "done",
        ])
        guard case let .finish(id, failed, detail) = finished else {
            Issue.record("Expected finish")
            return
        }
        #expect(id == "job")
        #expect(failed)
        #expect(detail == "done")

        let disabled = try CLIParser.parse(arguments: ["finish", "--id=job", "--failed=false"])
        guard case let .finish(_, failedIsFalse, _) = disabled else {
            Issue.record("Expected finish")
            return
        }
        #expect(!failedIsFalse)

        let explicitFalse = try CLIParser.parse(arguments: ["finish", "--id", "job", "--failed", "false"])
        guard case let .finish(_, spacedFalse, _) = explicitFalse else {
            Issue.record("Expected finish")
            return
        }
        #expect(!spacedFalse)

        let queued = try CLIParser.parse(arguments: [
            "update", "--id", "job", "--provider", "codex", "--title", "Task",
            "--queued", "--detail", "waiting",
        ])
        guard case let .update(task) = queued else {
            Issue.record("Expected update")
            return
        }
        #expect(task.status == .queued)
        #expect(task.detail == "waiting")
    }

    @Test
    func valueOptionsDoNotSwallowAFlagOfTheSameCommand() throws {
        // `--detail $EMPTY --failed` in a shell script reaches the parser without the empty value.
        for arguments in [
            ["finish", "--id", "job", "--detail", "--failed"],
            ["finish", "--id", "job", "--detail", "--failed=true"],
        ] {
            let command = try CLIParser.parse(arguments: arguments)
            guard case let .finish(id, failed, detail) = command else {
                Issue.record("Expected finish for \(arguments)")
                return
            }
            #expect(id == "job")
            #expect(failed, "\(arguments)")
            #expect(detail == "", "\(arguments)")
        }

        let queued = try CLIParser.parse(arguments: [
            "update", "--id", "job", "--provider", "codex", "--title", "Task", "--detail", "--queued",
        ])
        guard case let .update(task) = queued else {
            Issue.record("Expected update")
            return
        }
        #expect(task.status == .queued)
        #expect(task.detail == "")

        let literal = try CLIParser.parse(arguments: ["finish", "--id", "job", "--detail=--failed"])
        guard case let .finish(_, literalFailed, literalDetail) = literal else {
            Issue.record("Expected finish")
            return
        }
        #expect(!literalFailed)
        #expect(literalDetail == "--failed")

        // `--failed` is not a flag of `notify`, so it stays an ordinary value there.
        let notice = try CLIParser.parse(arguments: ["notify", "--title", "x", "--detail", "--failed"])
        guard case let .notify(value) = notice else {
            Issue.record("Expected notify")
            return
        }
        #expect(value.detail == "--failed")
    }

    @Test
    func valueOptionsRequireDoubleDashPrefixBeforeMatchingFlags() throws {
        let update = try CLIParser.parse(arguments: [
            "update", "--id", "job", "--provider", "codex", "--title", "Task",
            "--detail", "enqueued=5",
        ])
        guard case let .update(task) = update else {
            Issue.record("Expected update")
            return
        }
        #expect(task.detail == "enqueued=5")
        #expect(task.status == .running)

        for value in ["onfailed=retry", "  failed=1"] {
            let finish = try CLIParser.parse(arguments: [
                "finish", "--id", "job", "--detail", value,
            ])
            guard case let .finish(id, failed, detail) = finish else {
                Issue.record("Expected finish for \(value)")
                return
            }
            #expect(id == "job")
            #expect(!failed, "\(value)")
            #expect(detail == value, "\(value)")
        }

        let prefixedFlag = try CLIParser.parse(arguments: [
            "finish", "--id", "job", "--detail", "--failed",
        ])
        guard case let .finish(id, failed, detail) = prefixedFlag else {
            Issue.record("Expected finish for prefixed flag")
            return
        }
        #expect(id == "job")
        #expect(failed)
        #expect(detail == "")
    }

    @Test
    func queuedAcceptsTheSameExplicitBooleansAsFailed() throws {
        for (arguments, expected) in [
            (["--queued"], AIProgressStatus.queued),
            (["--queued=true"], .queued),
            (["--queued", "true"], .queued),
            (["--queued=false"], .running),
            (["--queued", "false"], .running),
            ([], .running),
        ] {
            let command = try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "codex", "--title", "Task",
            ] + arguments)
            guard case let .update(task) = command else {
                Issue.record("Expected update for \(arguments)")
                return
            }
            #expect(task.status == expected, "\(arguments)")
        }
    }

    @Test
    func flagsRejectValuesOtherThanTrueOrFalse() {
        #expect(throws: CLIParseError.invalidValue(option: "--failed", value: "yes")) {
            try CLIParser.parse(arguments: ["finish", "--id", "job", "--failed=yes"])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--queued", value: "later")) {
            try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "codex", "--title", "Task", "--queued", "later",
            ])
        }
        // An explicit status wins, but a malformed `--queued` is still a usage error.
        #expect(throws: CLIParseError.invalidValue(option: "--queued", value: "0")) {
            try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "codex", "--title", "Task",
                "--status", "running", "--queued=0",
            ])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--failed", value: "")) {
            try CLIParser.parse(arguments: ["finish", "--id", "job", "--failed="])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--failed", value: "")) {
            try CLIParser.parse(arguments: ["finish", "--id", "job", "--failed", ""])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--queued", value: "")) {
            try CLIParser.parse(arguments: [
                "update", "--id", "job", "--provider", "codex", "--title", "Task", "--queued=",
            ])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--consume", value: "")) {
            try CLIParser.parse(arguments: ["response-poll", "--consume", ""])
        }
        #expect(throws: CLIParseError.invalidValue(option: "--show-in-collapsed", value: "")) {
            try CLIParser.parse(arguments: [
                "live-activity", "push", "--id", "ci-42", "--source", "ci",
                "--title", "Build", "--value", "Run", "--show-in-collapsed=",
            ])
        }
    }

    @Test
    func equalsFormReportsTheOptionNameWhenItIsUnknown() {
        #expect(throws: CLIParseError.unknownOption("--faield")) {
            try CLIParser.parse(arguments: ["finish", "--id=job", "--faield=true"])
        }
    }
}

struct LegacyAppDataMigrationModeCoreTests {
    @Test
    func applicationSupportDirectorySkipsLegacyMigrationWhenDisabled() throws {
        let root = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: root) }

        let legacyDirectory = root.appendingPathComponent("Orbit", isDirectory: true)
        let currentDirectory = root.appendingPathComponent("zisla", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDirectory, withIntermediateDirectories: true)
        try Data("legacy".utf8).write(to: legacyDirectory.appendingPathComponent("ai-state.json"))

        let directory = LegacyAppDataMigration.applicationSupportDirectory(
            baseURL: root,
            migrate: false
        )

        #expect(directory == currentDirectory)
        #expect(FileManager.default.fileExists(atPath: legacyDirectory.appendingPathComponent("ai-state.json").path))
        #expect(!FileManager.default.fileExists(atPath: currentDirectory.path))
    }

    @Test
    func fallbackApplicationSupportDirectorySkipsLegacyMigrationWhenDisabled() throws {
        let home = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: home) }

        let legacyDirectory = home.appendingPathComponent(".orbit", isDirectory: true)
        let currentDirectory = home.appendingPathComponent(".local/share/zisla", isDirectory: true)
        try FileManager.default.createDirectory(at: legacyDirectory, withIntermediateDirectories: true)
        try Data("legacy".utf8).write(to: legacyDirectory.appendingPathComponent("ai-state.json"))

        let directory = LegacyAppDataMigration.fallbackApplicationSupportDirectory(
            homeDirectory: home,
            migrate: false
        )

        #expect(directory == currentDirectory)
        #expect(FileManager.default.fileExists(atPath: legacyDirectory.appendingPathComponent("ai-state.json").path))
        #expect(!FileManager.default.fileExists(atPath: currentDirectory.path))
    }
}

struct MessageNotificationTests {
    @Test
    func normalizeContentCollapsesWhitespaceAndTruncates() {
        let raw = "  hello\n\nworld   from   zisla  "
        #expect(MessageNotification.normalizeContent(raw) == "hello world from zisla")

        let long = String(repeating: "a", count: 120)
        let normalized = MessageNotification.normalizeContent(long)
        #expect(normalized.count == MessageNotification.maxContentLength + 1) // body limit plus ellipsis
        #expect(normalized.hasSuffix("…"))
        #expect(normalized.dropLast().count == MessageNotification.maxContentLength)
    }

    @Test
    func makeNoticesProducesLeftSenderAndRightBody() {
        let message = MessageNotification(
            appName: "Messages",
            sender: "Alice",
            content: "See you at 7",
            appBundleIdentifier: "com.apple.MobileSMS",
            createdAt: Date(timeIntervalSince1970: 1_700_000_100),
            pairID: "pair-1"
        )
        let pair = message.makeNotices()

        #expect(pair.left.side == .left)
        #expect(pair.left.style == .message)
        #expect(pair.left.title == "Alice")
        #expect(pair.left.detail == "Messages")
        #expect(pair.left.appName == "Messages")
        #expect(pair.left.appBundleIdentifier == "com.apple.MobileSMS")
        #expect(pair.left.id == "message-pair-1-left")

        #expect(pair.right.side == .right)
        #expect(pair.right.style == .message)
        #expect(pair.right.title == "See you at 7")
        #expect(pair.right.detail == nil)
        #expect(pair.right.id == "message-pair-1-right")
        #expect(pair.left.createdAt == pair.right.createdAt)
    }

    @Test
    func legacyIslandNoticeJSONStillDecodesWithoutStyle() throws {
        let data = Data(
            #"{"id":"legacy-notice","title":"Hello","kind":"info","side":"right","createdAt":0}"#.utf8
        )
        let notice = try JSONDecoder().decode(IslandNotice.self, from: data)
        #expect(notice.style == .standard)
        #expect(notice.appName == nil)
        #expect(notice.appBundleIdentifier == nil)
        #expect(notice.symbolName == nil)
        #expect(notice.title == "Hello")
    }

    @Test
    func repositoryEnqueuesMessagePairAtomically() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let message = MessageNotification(
            appName: "WeChat",
            sender: "Bob",
            content: "ping",
            pairID: "atomic-1"
        )
        let pair = message.makeNotices()
        try repository.enqueueNotices([pair.left, pair.right])

        let state = try repository.load()
        #expect(state.notices.count == 2)
        #expect(state.notices.map(\.id) == ["message-atomic-1-left", "message-atomic-1-right"])
        #expect(state.notices.allSatisfy { $0.style == .message })
    }

    @Test
    func repositoryRetainsEveryEnqueuedNotice() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let repository = AIStateRepository(directoryURL: directory)
        let notices = (0..<1_005).map { index in
            IslandNotice(id: "notice-\(index)", title: "Notice \(index)")
        }

        try repository.enqueueNotices(notices)

        #expect(try repository.load().notices.map(\.id) == notices.map(\.id))
    }

    @Test
    func aiStateDatabaseProtectsMainFileAndSQLiteSidecars() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("ai-state.sqlite")
        let database = try AIStateDatabase(url: databaseURL, maximumUsageSamples: 10)

        try withExtendedLifetime(database) {
            let fileManager = FileManager.default
            let directoryPermissions = try fileManager.attributesOfItem(atPath: directory.path)[.posixPermissions]
                as? NSNumber
            #expect(directoryPermissions?.intValue == 0o700)

            let protectedFiles = [
                databaseURL,
                URL(fileURLWithPath: databaseURL.path + "-wal"),
                URL(fileURLWithPath: databaseURL.path + "-shm"),
            ]
            #expect(protectedFiles.allSatisfy { fileManager.fileExists(atPath: $0.path) })
            for file in protectedFiles {
                let permissions = try fileManager.attributesOfItem(atPath: file.path)[.posixPermissions]
                    as? NSNumber
                #expect(permissions?.intValue == 0o600)
            }
        }
    }
}

struct FileShelfTests {
    @Test
    func shelfNormalizesDuplicatesAndEvictsOldestAtCapacity() {
        var shelf = FileShelf(capacity: 2)
        let first = URL(fileURLWithPath: "/tmp/a/../a/file.txt")
        let duplicate = URL(fileURLWithPath: "/tmp/a/file.txt")
        let second = URL(fileURLWithPath: "/tmp/b.txt")
        let third = URL(fileURLWithPath: "/tmp/c.txt")

        let addedFirst = shelf.add(first)
        let addedDuplicate = shelf.add(duplicate)
        let addedSecond = shelf.add(second)
        let addedThird = shelf.add(third)
        #expect(addedFirst)
        #expect(!addedDuplicate)
        #expect(addedSecond)
        #expect(addedThird)

        #expect(shelf.urls.map(\.path) == ["/tmp/b.txt", "/tmp/c.txt"])
        let removedThird = shelf.remove(third)
        #expect(removedThird)
        #expect(shelf.urls == [second.standardizedFileURL])
    }
}

struct WeatherTests {
    @Test
    func openMeteoResponseDecodesCurrentWeather() throws {
        let json = """
        {"timezone":"Asia/Shanghai","current":{"time":"2026-07-18T12:00","temperature_2m":31.5,"apparent_temperature":35.1,"weather_code":2,"is_day":1}}
        """

        let response = try JSONDecoder().decode(OpenMeteoResponse.self, from: Data(json.utf8))

        #expect(response.current.temperature == 31.5)
        #expect(response.current.weatherCode == 2)
        #expect(WeatherCondition(code: 2, isDay: true).summary == AppLocalization.text("多云"))
        #expect(WeatherCondition(code: 2, isDay: true).symbolName == "cloud.sun.fill")
    }

    @Test
    func unknownWeatherCodeHasStableFallback() {
        let condition = WeatherCondition(code: 999, isDay: false)
        #expect(condition.summary == AppLocalization.text("天气未知"))
        #expect(condition.symbolName == "questionmark.circle")
    }
}

struct DownloadCoreTests {
    @Test
    func browserCookieSourceBuildsAStableYTDLPSpecificationAndRoundTrips() throws {
        let source = try #require(DownloadBrowserCookieSource(
            id: "quark|default",
            displayName: "Quark",
            ytDLPBrowser: "chrome",
            profile: "/Users/example/Library/Application Support/Quark/Default",
            cookieDirectory: URL(fileURLWithPath: "/Users/example/Library/Application Support/Quark/Default"),
            profileName: "Default"
        ))

        #expect(source.menuTitle == "Quark (Default)")
        #expect(source.ytDLPBrowserSpecification == "chrome:/Users/example/Library/Application Support/Quark/Default")
        #expect(try JSONDecoder().decode(
            DownloadBrowserCookieSource.self,
            from: JSONEncoder().encode(source)
        ) == source)
        #expect(try JSONDecoder().decode(
            DownloadBrowserCookieSource.self,
            from: Data(#""firefox""#.utf8)
        ) == .firefox)
    }

    @Test
    func browserCookieSourceRejectsUnsafeOrUnsupportedSpecifications() {
        #expect(DownloadBrowserCookieSource(
            id: "bad\nsource",
            displayName: "Chrome",
            ytDLPBrowser: "chrome"
        ) == nil)
        #expect(DownloadBrowserCookieSource(
            id: "chrome",
            displayName: "   ",
            ytDLPBrowser: "chrome"
        ) == nil)
        #expect(DownloadBrowserCookieSource(
            id: "unknown",
            displayName: "Unknown",
            ytDLPBrowser: "unknown"
        ) == nil)
        #expect(DownloadBrowserCookieSource(
            id: "chrome",
            displayName: "Chrome",
            ytDLPBrowser: "chrome",
            profile: "/Users/example/Profile:Injected"
        ) == nil)
        #expect(DownloadBrowserCookieSource(
            id: "chrome",
            displayName: "Chrome",
            ytDLPBrowser: "chrome",
            cookieDirectory: URL(string: "https://example.com/Cookies")
        ) == nil)
        #expect(DownloadBrowserCookieSource(rawValue: "chrome:/Users/example/Profile:Injected") == nil)
        #expect(DownloadBrowserCookieSource(rawValue: "chrome+unsupported:/Users/example/Profile") == nil)
    }

    @Test
    func browserCookieSourceRejectsInvalidDecodedData() {
        let invalid = Data(#"""
        {
            "id":"chrome",
            "displayName":"Chrome",
            "ytDLPBrowser":"chrome",
            "profile":"/Users/example/Profile:Injected"
        }
        """#.utf8)

        do {
            _ = try JSONDecoder().decode(DownloadBrowserCookieSource.self, from: invalid)
            Issue.record("Unsafe browser cookie source must not decode")
        } catch {
            #expect(error is DecodingError)
        }
    }

    @Test
    func requestUsesDownloadsDirectoryByDefault() throws {
        let request = try DownloadRequest(
            urlString: "https://example.com/video.mp4",
            mode: .video
        )

        #expect(request.outputDirectory == DownloadRequest.defaultOutputDirectory)
    }

    @Test
    func requestRejectsNonHTTPURLs() {
        do {
            _ = try DownloadRequest(
                urlString: "file:///tmp/private.mov", mode: .video,
                outputDirectory: URL(fileURLWithPath: "/tmp")
            )
            Issue.record("Non-HTTP URL should fail")
        } catch {
            #expect((error as? DownloadRequestError) == DownloadRequestError.unsupportedURL)
        }
    }

    @Test
    func requestNormalizesBareAndMarkdownWebLinks() throws {
        let outputDirectory = URL(fileURLWithPath: "/tmp")
        let cases = [
            ("cy.ncss.cn", "https://cy.ncss.cn"),
            ("[Douyin](https://v.douyin.com/example/)", "https://v.douyin.com/example/"),
            ("https://example.com/path](https://example.com/path", "https://example.com/path"),
            (
                "3.56 复制打开抖音，看看【测试】 https://v.douyin.com/example/ 11/12",
                "https://v.douyin.com/example/"
            ),
        ]

        for (source, expected) in cases {
            let request = try DownloadRequest(
                urlString: source,
                mode: .video,
                outputDirectory: outputDirectory
            )
            #expect(request.urlString == expected)
        }
    }

    @Test
    func argumentBuilderIsolatedURLAndMandatorySafetyFlags() throws {
        let url = "https://example.com/watch?v=1;$(touch%20/tmp/pwned)&name=--exec"
        let request = try DownloadRequest(
            urlString: url, mode: .video,
            outputDirectory: URL(fileURLWithPath: "/tmp/Downloads")
        )
        let taskTemporaryDirectory = URL(fileURLWithPath: "/tmp/Zisla/task-123")

        let arguments = YTDLPArgumentBuilder.arguments(
            for: request,
            capabilities: .init(hasFFmpeg: false),
            taskTemporaryDirectory: taskTemporaryDirectory
        )

        for flag in [
            "--ignore-config", "--no-plugin-dirs", "--no-exec",
            "--no-playlist", "--no-overwrites",
        ] {
            #expect(arguments.contains(flag))
        }
        #expect(arguments.contains(where: { $0.contains("b[ext=mp4]/b") }))
        #expect(arguments.last == url)
        #expect(arguments.dropLast().last == "--")
        #expect(arguments.filter { $0 == url }.count == 1)
        #expect(arguments.contains("temp:\(taskTemporaryDirectory.path)"))
        #expect(!arguments.contains("touch"))
    }

    @Test
    func selectedFormatAndBrowserCookieSourceStaySeparatedFromTheURL() throws {
        let selection = try #require(
            DownloadFormatSelection(formatID: "137", audioFormatID: "140")
        )
        let request = try DownloadRequest(
            urlString: "https://v.douyin.com/example/",
            mode: .video,
            outputDirectory: URL(fileURLWithPath: "/tmp/Downloads"),
            formatSelection: selection,
            browserCookieSource: .safari
        )

        let arguments = YTDLPArgumentBuilder.arguments(
            for: request,
            capabilities: .init(hasFFmpeg: true),
            taskTemporaryDirectory: URL(fileURLWithPath: "/tmp/Zisla/task-format")
        )

        #expect(argument(after: "-f", in: arguments) == "137+140")
        #expect(argument(after: "--cookies-from-browser", in: arguments) == "safari")
        #expect(arguments.last == request.urlString)
        #expect(arguments.dropLast().last == "--")
        #expect(DownloadFormatSelection(formatID: "--exec") == nil)
        #expect(DownloadFormatSelection(formatID: "137", audioFormatID: "bad value") == nil)
    }

    @Test
    func formatProbeParsesOnlySelectableMediaFormats() throws {
        let output = #"""
        {"title":"Example video","formats":[
          {"format_id":"137","ext":"mp4","width":1920,"height":1080,"fps":60,"vcodec":"avc1.640028","acodec":"none","tbr":4500,"filesize":123456},
          {"format_id":"140","ext":"m4a","vcodec":"none","acodec":"mp4a.40.2","abr":128,"filesize_approx":45678},
          {"format_id":"18","ext":"mp4","width":640,"height":360,"fps":30,"vcodec":"avc1.42001E","acodec":"mp4a.40.2"},
          {"format_id":"sb0","ext":"mhtml","vcodec":"none","acodec":"none"}
        ]}
        """#

        let result = try DownloadFormatProbe.result(from: output)
        let videoOptions = DownloadFormatCatalog.options(for: .video, formats: result.formats)
        let audioOptions = DownloadFormatCatalog.options(for: .audio, formats: result.formats)

        #expect(result.title == "Example video")
        #expect(result.formats.map(\.formatID) == ["137", "140", "18"])
        #expect(videoOptions.map(\.id) == ["137+140", "18"])
        #expect(audioOptions.map(\.id) == ["140"])
        #expect(videoOptions.first?.format.resolution == "1920×1080")
        #expect(videoOptions.first?.format.fps == 60)
        #expect(videoOptions.first?.format.estimatedFileSize == 123456)
    }

    @Test
    func formatProbeArgumentsUseOnlyTheSelectedCookieSource() {
        let arguments = DownloadFormatProbe.arguments(
            urlString: "https://v.douyin.com/example/",
            browserCookieSource: .firefox
        )

        #expect(arguments.contains("--dump-single-json"))
        #expect(arguments.contains("--skip-download"))
        #expect(argument(after: "--cookies-from-browser", in: arguments) == "firefox")
        #expect(arguments.last == "https://v.douyin.com/example/")
        #expect(arguments.dropLast().last == "--")
    }

    @Test
    func videoWithoutFFmpegDownloadsSeparateDASHTracksForNativeMuxing() throws {
        let request = try DownloadRequest(
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6",
            mode: .video,
            outputDirectory: URL(fileURLWithPath: "/tmp/Downloads")
        )
        let taskDirectory = URL(fileURLWithPath: "/tmp/Zisla/task-dash")

        let arguments = YTDLPArgumentBuilder.arguments(
            for: request,
            capabilities: .init(hasFFmpeg: false),
            taskTemporaryDirectory: taskDirectory
        )

        #expect(
            YTDLPArgumentBuilder.strategy(for: request, capabilities: .init(hasFFmpeg: false))
                == .nativePackaging
        )
        #expect(
            argument(after: "-f", in: arguments)
                == "(bv*[ext=mp4][vcodec^=avc1][acodec=none]/bv*[ext=mp4][acodec=none],ba[ext=m4a][vcodec=none])/b[ext=mp4]/b"
        )
        // -o must be a relative template; set directories via --paths home: to avoid yt-dlp ignoring --paths
        #expect(argument(after: "-o", in: arguments)?.hasPrefix("/") == false)
        #expect(arguments.contains("home:\(taskDirectory.path)"))
        #expect(arguments.contains("temp:\(taskDirectory.path)"))
        #expect(arguments.contains(where: { $0.contains(#""event":"component""#) }))
        #expect(arguments.contains(where: { $0.contains("%(format_id)j") }))
    }

    @Test
    func audioArgumentsUseExtractionOnlyWhenFFmpegExists() throws {
        let request = try DownloadRequest(
            urlString: "https://youtu.be/abc", mode: .audio,
            outputDirectory: URL(fileURLWithPath: "/tmp")
        )
        let withFFmpeg = YTDLPArgumentBuilder.arguments(
            for: request, capabilities: .init(hasFFmpeg: true)
        )
        let withoutFFmpeg = YTDLPArgumentBuilder.arguments(
            for: request, capabilities: .init(hasFFmpeg: false)
        )

        #expect(withFFmpeg.contains("--extract-audio"))
        #expect(withFFmpeg.contains("m4a"))
        #expect(!withoutFFmpeg.contains("--extract-audio"))
        #expect(withoutFFmpeg.contains("ba[ext=m4a]/ba"))
    }

    @Test
    func videoWithFFmpegUsesBroadMergedFormatFallback() throws {
        let request = try DownloadRequest(
            urlString: "https://youtu.be/abc",
            mode: .video,
            outputDirectory: URL(fileURLWithPath: "/tmp")
        )

        let arguments = YTDLPArgumentBuilder.arguments(
            for: request,
            capabilities: .init(hasFFmpeg: true)
        )

        #expect(argument(after: "-f", in: arguments) == "bv*+ba/b")
        #expect(arguments.contains("--merge-output-format"))
    }

    @Test
    func pathsAndOutputTemplateNeverConflict() throws {
        // Regression: yt-dlp warns "--paths is ignored since an absolute path is given in output template"
        // because -o contained an absolute path. After the fix, -o is relative only; directories come from --paths home:.
        let outputDir = URL(fileURLWithPath: "/tmp/Downloads")
        let taskDir = URL(fileURLWithPath: "/tmp/Zisla/task-conflict")

        for mode in [DownloadMode.video, DownloadMode.audio] {
            for hasFFmpeg in [false, true] {
                let request = try DownloadRequest(
                    urlString: "https://youtu.be/abc",
                    mode: mode,
                    outputDirectory: outputDir
                )
                let args = YTDLPArgumentBuilder.arguments(
                    for: request,
                    capabilities: .init(hasFFmpeg: hasFFmpeg),
                    taskTemporaryDirectory: taskDir
                )

                let outputTemplate = argument(after: "-o", in: args)
                // -o must not be absolute or yt-dlp ignores --paths
                #expect(
                    outputTemplate?.hasPrefix("/") == false,
                    "mode=\(mode) ffmpeg=\(hasFFmpeg): -o 不应为绝对路径，实际值=\(outputTemplate ?? "nil")"
                )
                let expectedHomeDirectory = YTDLPArgumentBuilder.strategy(
                    for: request,
                    capabilities: .init(hasFFmpeg: hasFFmpeg)
                ) == .direct ? outputDir : taskDir
                // Native remux lands in the task directory; direct download lands in the user-chosen directory.
                #expect(
                    args.contains("home:\(expectedHomeDirectory.path)"),
                    "mode=\(mode) ffmpeg=\(hasFFmpeg): 缺少 --paths home:\(expectedHomeDirectory.path)"
                )
                // --paths temp: isolation is still retained
                #expect(
                    args.contains("temp:\(taskDir.path)"),
                    "mode=\(mode) ffmpeg=\(hasFFmpeg): 缺少 --paths temp:\(taskDir.path)"
                )
                // URL must follow -- to prevent injection
                #expect(args.last == "https://youtu.be/abc")
                #expect(args.dropLast().last == "--")
            }
        }
    }

    @Test
    func outputParserReadsOnlyStructuredSentinelJSON() {
        let prefix = YTDLPOutputParser.sentinel
        let progress = YTDLPOutputParser.parse(
            #"\#(prefix){"event":"progress","percent":"42.5%","speed":"1.20MiB/s","eta":"00:12"}"#
        )
        let path = YTDLPOutputParser.parse(
            #"\#(prefix){"event":"completed","filepath":"/Users/me/Downloads/video.mp4"}"#
        )

        #expect(progress == .progress(fraction: 0.425, speed: "1.20MiB/s", eta: "00:12"))
        #expect(path == .completedFile(URL(fileURLWithPath: "/Users/me/Downloads/video.mp4")))
        #expect(YTDLPOutputParser.parse("[download] 42.5%") == nil)
        #expect(YTDLPOutputParser.parse("\(prefix){not-json}") == nil)
    }

    @Test
    func outputParserReadsNativePackagingComponents() {
        let line = #"\#(YTDLPOutputParser.sentinel){"event":"component","filepath":"/tmp/task/video.32.mp4","format_id":"32","vcodec":"avc1.64001F","acodec":"none"}"#

        let event = YTDLPOutputParser.parse(line)

        #expect(
            event == .completedComponent(.init(
                fileURL: URL(fileURLWithPath: "/tmp/task/video.32.mp4"),
                formatID: "32",
                kind: .video
            ))
        )
    }

    @Test
    func bilibiliHTTP412MapsToActionableRiskControlMessageBeforeFormatErrors() {
        let raw = "ERROR: Requested format is not available; HTTP Error 412: Precondition Failed"

        let message = DownloadFailureDiagnostics.actionableMessage(
            rawDiagnostic: raw,
            urlString: "https://www.bilibili.com/video/BV1d2N16KEh6"
        )

        #expect(message == AppLocalization.text(
            "B站返回 HTTP 412 风控拦截。请先在浏览器登录 B站并完成验证，稍后或更换网络重试；若仍被拦截，需要 Cookies 导入支持后再下载。"
        ))
        #expect(message.contains("HTTP 412"))
        #expect(
            DownloadFailureDiagnostics.shouldUseBilibiliNativeFallback(
                rawDiagnostic: "ERROR: Requested format is not available",
                urlString: "https://www.bilibili.com/video/BV1d2N16KEh6"
            )
        )
        #expect(
            DownloadFailureDiagnostics.actionableMessage(
                rawDiagnostic: raw,
                urlString: "https://example.com/video"
            ) == raw
        )
    }

    @Test
    func douyinCookieFailureMapsToAnActionableRetryAndIsDownloadable() {
        let raw = "ERROR: [Douyin] Failed to download web detail JSON: HTTP Error 403: Forbidden\nFresh cookies (not necessarily logged in) are needed"
        let url = "https://v.douyin.com/example/"

        let message = DownloadFailureDiagnostics.actionableMessage(
            rawDiagnostic: raw,
            urlString: url
        )

        #expect(DownloadFailureDiagnostics.isDouyinCookieFailure(rawDiagnostic: raw, urlString: url))
        #expect(DownloadFailureDiagnostics.requiresBrowserCookies(rawDiagnostic: raw, urlString: url))
        #expect(DownloadFailureDiagnostics.requiresBrowserCookies(rawDiagnostic: message, urlString: url))
        #expect(!DownloadFailureDiagnostics.requiresBrowserCookies(
            rawDiagnostic: message,
            urlString: "https://example.com/video"
        ))
        #expect(DownloadFailureDiagnostics.requiresBrowserCookies(
            rawDiagnostic: AppLocalization.string(
                "抖音返回 HTTP 403，需要近期浏览器 Cookies。请选择可用的浏览器 Cookies 后重试；无需登录。",
                language: .arabic
            ),
            urlString: url
        ))
        #expect(message == AppLocalization.text(
            "抖音返回 HTTP 403，需要近期浏览器 Cookies。请选择可用的浏览器 Cookies 后重试；无需登录。"
        ))
        #expect(DownloadURLClassifier.isLikelyDownloadable(url))
    }

    @Test
    func missingBrowserCookieDatabaseRetriesOnlyWhenACookieSourceWasChosen() {
        let missingDatabase = "ERROR: could not find chrome cookies database in \\\"/Users/me/Library/Application Support/Google/Chrome\\\""

        #expect(DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: missingDatabase,
            browserCookieSource: .chrome
        ))
        #expect(!DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: missingDatabase,
            browserCookieSource: nil
        ))
        #expect(!DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: "ERROR: Fresh cookies are needed",
            browserCookieSource: .chrome
        ))
        #expect(DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: missingDatabase,
            urlString: "https://v.douyin.com/example/"
        ))
        #expect(DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: "ERROR: Cannot decrypt cookies with the available keychain",
            urlString: "https://v.douyin.com/example/"
        ))
        #expect(DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: "ERROR: Fresh cookies are needed",
            urlString: "https://v.douyin.com/example/"
        ))
        #expect(!DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: "ERROR: Unsupported URL",
            urlString: "https://v.douyin.com/example/"
        ))
    }

    @Test(arguments: [
        "ERROR: [Errno 1] Operation not permitted: '/Users/me/Library/Cookies/Cookies.binarycookies'",
        "ERROR: [Errno 13] Permission denied: '/Users/me/Library/Application Support/Google/Chrome/Default/Cookies'",
        "ERROR: [Errno 13] Permission denied: '/Users/me/Library/Application Support/Firefox/Profiles/default/cookies.sqlite'",
        "ERROR: [Errno 2] No such file or directory: '/Users/me/Library/Cookies/Cookies.binarycookies'",
    ])
    func inaccessibleBrowserCookieFilesAllowAnotherBrowser(_ diagnostic: String) {
        #expect(DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: diagnostic,
            urlString: "https://v.douyin.com/example/"
        ))
        #expect(DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: diagnostic,
            browserCookieSource: .safari
        ))
        #expect(!DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: diagnostic,
            browserCookieSource: nil
        ))
    }

    @Test(arguments: [
        "",
        "ERROR: [Errno 1] Operation not permitted: '/Users/me/Downloads/video.mp4'",
        "ERROR: [Errno 13] Permission denied: '/Users/me/Downloads/video.mp4'",
        "ERROR: [Errno 2] No such file or directory: '/Users/me/Downloads/video.mp4'",
        "Extracted cookies from chrome\nERROR: [Errno 13] Permission denied: '/Users/me/Downloads/video.mp4'",
        "ERROR: [Errno 13] Permission denied: '/Users/me/Downloads/cookies.mp4'",
        "ERROR: cookies database is corrupted",
        "ERROR: HTTP Error 403: Forbidden",
    ])
    func unrelatedFileErrorsDoNotRetryBrowserCookies(_ diagnostic: String) {
        #expect(!DownloadFailureDiagnostics.isBrowserCookiePermissionDenied(diagnostic))
        #expect(!DownloadFailureDiagnostics.canTryAnotherBrowserCookieSource(
            rawDiagnostic: diagnostic,
            urlString: "https://v.douyin.com/example/"
        ))
        #expect(!DownloadFailureDiagnostics.shouldRetryWithoutBrowserCookies(
            rawDiagnostic: diagnostic,
            browserCookieSource: .chrome
        ))
    }

    @Test
    func completedOutputPathMustRemainInsideConfiguredDirectory() {
        let directory = URL(fileURLWithPath: "/Users/me/Downloads", isDirectory: true)
        let valid = URL(fileURLWithPath: "/Users/me/Downloads/album/../video.mp4")
        let sibling = URL(fileURLWithPath: "/Users/me/Downloads-escape/video.mp4")
        let traversal = URL(fileURLWithPath: "/Users/me/Downloads/../../private/video.mp4")

        #expect(
            DownloadOutputPathValidator.normalizedFileURL(valid, within: directory)?.path
                == "/Users/me/Downloads/video.mp4"
        )
        #expect(DownloadOutputPathValidator.normalizedFileURL(sibling, within: directory) == nil)
        #expect(DownloadOutputPathValidator.normalizedFileURL(traversal, within: directory) == nil)
    }

    @Test
    func httpURLParserNormalizesStandaloneWebLinks() {
        #expect(HTTPURLParser.url(from: "  HTTPS://Example.com/中文路径  ") != nil)
        #expect(HTTPURLParser.url(from: "http://example.com/path?q=1") != nil)
        #expect(
            HTTPURLParser.url(from: "cy.ncss.cn")?.absoluteString
                == "https://cy.ncss.cn"
        )
        #expect(
            HTTPURLParser.url(from: "www.example.com/path?q=1")?.absoluteString
                == "https://www.example.com/path?q=1"
        )
        #expect(
            HTTPURLParser.url(from: "[Example link](https://example.com/path?q=1)")?.absoluteString
                == "https://example.com/path?q=1"
        )
        #expect(
            HTTPURLParser.url(from: "[Example link](cy.ncss.cn/path)")?.absoluteString
                == "https://cy.ncss.cn/path"
        )
        #expect(
            HTTPURLParser.url(from: "<https://example.com/path>")?.absoluteString
                == "https://example.com/path"
        )
        #expect(
            HTTPURLParser.url(from: "https://example.com/path](https://example.com/path")?.absoluteString
                == "https://example.com/path"
        )
        #expect(
            HTTPURLParser.url(
                from: "✨ 3.56 复制打开抖音，看看【测试】 https://v.douyin.com/example/ 11/12 ✨"
            )?.absoluteString == "https://v.douyin.com/example/"
        )
        #expect(HTTPURLParser.url(from: "例子.公司") != nil)
        #expect(HTTPURLParser.url(from: "这是一段中文内容，用于验证语言识别。") == nil)
        #expect(HTTPURLParser.url(from: "user@example.com") == nil)
        #expect(HTTPURLParser.url(from: "/Users/example/report.pdf") == nil)
        #expect(HTTPURLParser.url(from: "not-a-url") == nil)
        #expect(HTTPURLParser.url(from: "https://") == nil)
        #expect(HTTPURLParser.url(from: "ftp://example.com") == nil)
        #expect(HTTPURLParser.url(from: "[Example link](not a url)") == nil)
        #expect(
            HTTPURLParser.url(from: "链接：https://example.com")?.absoluteString
                == "https://example.com"
        )
    }

    @Test
    func douyinJingxuanLinksNormalizeToSupportedVideoURLs() throws {
        let source = "https://www.douyin.com/jingxuan?modal_id=7654498330147310894"
        let normalized = try #require(HTTPURLParser.url(from: source))

        #expect(normalized.absoluteString == "https://www.douyin.com/video/7654498330147310894")
        #expect(try DownloadRequest(
            urlString: source,
            mode: .video
        ).urlString == normalized.absoluteString)
        #expect(
            HTTPURLParser.url(
                from: "https://www.douyin.com/jingxuan?modal_id=invalid"
            )?.absoluteString == "https://www.douyin.com/jingxuan?modal_id=invalid"
        )
        #expect(
            HTTPURLParser.url(
                from: "https://example.com/jingxuan?modal_id=7654498330147310894"
            )?.absoluteString == "https://example.com/jingxuan?modal_id=7654498330147310894"
        )
    }

    @Test
    func clipboardClassifierRecognizesSupportedAndDirectMediaLinks() {
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://www.youtube.com/watch?v=abc"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://v.qq.com/x/cover/abc.html"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://www.youku.com/video/id_X.html"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://www.iqiyi.com/v_abc.html"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://music.163.com/#/song?id=1"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://y.qq.com/n/ryqq/songDetail/abc"))
        #expect(DownloadURLClassifier.isLikelyDownloadable("https://cdn.example.com/movie.mp4"))
        #expect(!DownloadURLClassifier.isLikelyDownloadable("https://example.com/article"))
        #expect(!DownloadURLClassifier.isLikelyDownloadable("https://cy.ncss.cn/"))
        #expect(!DownloadURLClassifier.isLikelyDownloadable("not a url"))
    }

    @Test
    func clipboardDetectorRecognizesAllHTTPLinksAndDeduplicatesLinks() {
        var detector = ClipboardLinkDetector(recentCapacity: 4)
        detector.begin(atChangeCount: 10)

        #expect(detector.detect(changeCount: 10, string: "https://youtu.be/abc") == nil)
        #expect(
            detector.detect(changeCount: 11, string: "https://youtu.be/abc")?.absoluteString
                == "https://youtu.be/abc"
        )
        #expect(detector.detect(changeCount: 11, string: "https://youtu.be/other") == nil)
        #expect(detector.detect(changeCount: 12, string: "https://youtu.be/abc") == nil)
        #expect(
            detector.detect(changeCount: 13, string: "https://example.com/article")?.absoluteString
                == "https://example.com/article"
        )
        #expect(
            detector.detect(changeCount: 14, string: "https://cy.ncss.cn/")?.absoluteString
                == "https://cy.ncss.cn/"
        )
        #expect(
            detector.detect(changeCount: 15, string: "http://example.com/article")?.absoluteString
                == "http://example.com/article"
        )
    }

    @Test
    func clipboardDetectorNormalizesBareAndMarkdownLinks() {
        var detector = ClipboardLinkDetector(recentCapacity: 4)
        detector.begin(atChangeCount: 20)

        #expect(
            detector.detect(changeCount: 21, string: "cy.ncss.cn")?.absoluteString
                == "https://cy.ncss.cn"
        )
        #expect(detector.detect(changeCount: 22, string: "https://cy.ncss.cn") == nil)
        #expect(
            detector.detect(changeCount: 23, string: "[Example link](https://example.com/path)")?.absoluteString
                == "https://example.com/path"
        )
        #expect(
            detector.detect(
                changeCount: 24,
                string: "3.56 复制打开抖音，看看【测试】 https://v.douyin.com/example/ 11/12"
            )?.absoluteString == "https://v.douyin.com/example/"
        )
        #expect(
            detector.detect(
                changeCount: 25,
                string: "https://v.douyin.com/broken/](https://v.douyin.com/broken/"
            )?.absoluteString == "https://v.douyin.com/broken/"
        )
        #expect(detector.detect(changeCount: 26, string: "user@example.com") == nil)
    }
}

struct AIUsageAnalyticsTests {
    @Test
    func analyticsBuildsHourlySeriesAndWeekHeatmap() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let now = Date(timeIntervalSince1970: 7 * 24 * 3_600)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: now.addingTimeInterval(-600), inputTokens: 100, outputTokens: 50),
            AIUsageSample(provider: .grok, timestamp: now.addingTimeInterval(-1_200), inputTokens: 25, outputTokens: 25),
            AIUsageSample(provider: .gpt, timestamp: now.addingTimeInterval(-3_700), inputTokens: 20, outputTokens: 10),
            AIUsageSample(provider: .codex, timestamp: now.addingTimeInterval(600), inputTokens: 999, outputTokens: 1),
        ]

        let series = AIUsageAnalytics.hourlySeries(samples: samples, endingAt: now, hours: 2, calendar: calendar)
        let heatmap = AIUsageAnalytics.weekHeatmap(samples: samples, endingAt: now, calendar: calendar)

        #expect(series.map(\.tokens) == [30, 200])
        #expect(heatmap.count == 7)
        #expect(heatmap.allSatisfy { $0.count == 24 })
        #expect(heatmap.flatMap { $0 }.reduce(0, +) == 230)
    }

    @Test
    func contributionCalendarAggregatesAcrossMonthsAndLocatesMonthStart() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        calendar.firstWeekday = 1 // Sunday

        // endingAt = 2026-03-15 12:00 UTC
        let endingAt = try #require(calendar.date(from: DateComponents(
            year: 2026, month: 3, day: 15, hour: 12
        )))
        let feb28 = try #require(calendar.date(from: DateComponents(year: 2026, month: 2, day: 28, hour: 10)))
        let mar1 = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 9)))
        let mar1Afternoon = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 18)))
        let mar15 = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 8)))
        let mar15AfterEnd = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 15, hour: 13)))
        let future = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 16, hour: 1)))

        let samples = [
            AIUsageSample(provider: .claude, timestamp: feb28, inputTokens: 40, outputTokens: 10),
            AIUsageSample(provider: .grok, timestamp: mar1, inputTokens: 100, outputTokens: 50),
            AIUsageSample(provider: .gpt, timestamp: mar1Afternoon, inputTokens: 20, outputTokens: 30),
            AIUsageSample(provider: .claude, timestamp: mar15, inputTokens: 5, outputTokens: 5),
            AIUsageSample(provider: .codex, timestamp: mar15AfterEnd, inputTokens: 999, outputTokens: 1),
            AIUsageSample(provider: .claude, timestamp: future, inputTokens: 999, outputTokens: 1),
        ]

        let grid = AIUsageAnalytics.contributionCalendar(
            samples: samples,
            endingAt: endingAt,
            weeks: 26,
            calendar: calendar
        )

        #expect(grid.count == 26)
        #expect(grid.allSatisfy { $0.count == 7 })

        let flat = grid.flatMap { $0 }
        let present = flat.compactMap { $0 }
        #expect(present.allSatisfy { $0.date <= calendar.startOfDay(for: endingAt) })
        #expect(!present.contains(where: { calendar.isDate($0.date, inSameDayAs: future) }))

        // Cross-month: 2/28 and 3/1 aggregate separately; two entries on 3/1 merge to 200
        let feb28Cell = try #require(present.first { calendar.isDate($0.date, inSameDayAs: feb28) })
        #expect(feb28Cell.tokens == 50)

        let mar1Cell = try #require(present.first { calendar.isDate($0.date, inSameDayAs: mar1) })
        #expect(mar1Cell.tokens == 200)

        let mar15Cell = try #require(present.first { calendar.isDate($0.date, inSameDayAs: mar15) })
        #expect(mar15Cell.tokens == 10)

        // Month-start date is locatable: 3/1 appears in the grid as startOfDay
        #expect(mar1Cell.date == calendar.startOfDay(for: mar1))

        // Includes endingAt's day; slots after endingAt in the same column are nil
        let endDay = calendar.startOfDay(for: endingAt)
        #expect(present.contains { calendar.isDate($0.date, inSameDayAs: endDay) })
        let futureSlots = flat.filter { cell in
            guard let cell else { return true }
            return cell.date > endDay
        }
        #expect(futureSlots.allSatisfy { $0 == nil })
    }

    @Test
    func trendAndContributionCalendarAggregateUsageFromEveryProvider() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let endingAt = Date(timeIntervalSince1970: 7 * 86_400 + 3_600)
        let samples = AIProvider.allCases.enumerated().map { index, provider in
            AIUsageSample(
                provider: provider,
                timestamp: endingAt.addingTimeInterval(-60),
                inputTokens: index + 1,
                outputTokens: (index + 1) * 10
            )
        }
        let expectedInput = samples.map(\.inputTokens).reduce(0, +)
        let expectedOutput = samples.map(\.outputTokens).reduce(0, +)

        let trend = AIUsageAnalytics.dailyUsageSeries(
            samples: samples,
            endingAt: endingAt,
            days: 1,
            calendar: calendar
        )
        let calendarDay = try #require(AIUsageAnalytics.contributionCalendar(
            samples: samples,
            endingAt: endingAt,
            weeks: 1,
            calendar: calendar
        ).flatMap { $0 }.compactMap { $0 }.first {
            calendar.isDate($0.date, inSameDayAs: endingAt)
        })

        #expect(trend.map(\.inputTokens) == [expectedInput])
        #expect(trend.map(\.outputTokens) == [expectedOutput])
        #expect(calendarDay.tokens == expectedInput + expectedOutput)
    }

    @Test
    func contributionIntensityUsesFiveTokenThresholds() {
        #expect(ContributionIntensity.thresholds == [
            0, 50_000_000, 100_000_000, 150_000_000, 200_000_000,
        ])

        #expect(ContributionIntensity.classify(tokens: 0) == .none)
        #expect(ContributionIntensity.classify(tokens: -1) == .none)
        #expect(ContributionIntensity.classify(tokens: 1) == .level1)
        #expect(ContributionIntensity.classify(tokens: 50_000_000) == .level1)
        #expect(ContributionIntensity.classify(tokens: 50_000_001) == .level2)
        #expect(ContributionIntensity.classify(tokens: 100_000_000) == .level2)
        #expect(ContributionIntensity.classify(tokens: 100_000_001) == .level3)
        #expect(ContributionIntensity.classify(tokens: 150_000_000) == .level3)
        #expect(ContributionIntensity.classify(tokens: 150_000_001) == .level4)
        #expect(ContributionIntensity.classify(tokens: 200_000_000) == .level4)
        #expect(ContributionIntensity.classify(tokens: 500_000_000) == .level4)
    }

    @Test
    func recentUsageSeriesSortsAscendingAndPrependsZeroBaseline() {
        let end = Date(timeIntervalSince1970: 10_000)
        let t1 = Date(timeIntervalSince1970: 1_000)
        let t2 = Date(timeIntervalSince1970: 2_000)
        let t3 = Date(timeIntervalSince1970: 3_000)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: t3, inputTokens: 30, outputTokens: 0),
            AIUsageSample(provider: .grok, timestamp: t1, inputTokens: 10, outputTokens: 0),
            AIUsageSample(provider: .gpt, timestamp: t2, inputTokens: 20, outputTokens: 0),
        ]

        let series = AIUsageAnalytics.recentUsageSeries(samples: samples, endingAt: end, limit: 10)

        #expect(series.map(\.tokens) == [0, 10, 20, 30])
        #expect(series.map(\.timestamp) == [t1.addingTimeInterval(-1), t1, t2, t3])
    }

    @Test
    func recentUsageSeriesKeepsMostRecentWithinLimit() {
        let end = Date(timeIntervalSince1970: 10_000)
        let samples = (1...5).map { i in
            AIUsageSample(
                provider: .claude,
                timestamp: Date(timeIntervalSince1970: Double(i) * 1_000),
                inputTokens: i * 10,
                outputTokens: 0
            )
        }

        let series = AIUsageAnalytics.recentUsageSeries(samples: samples, endingAt: end, limit: 3)

        // Keep the latest 3 of 5 samples (t3/t4/t5); the baseline point precedes them and does not count toward limit.
        #expect(series.map(\.tokens) == [0, 30, 40, 50])
        #expect(series.first?.timestamp == Date(timeIntervalSince1970: 3_000).addingTimeInterval(-1))
    }

    @Test
    func recentUsageSeriesIgnoresFutureAndZeroSamples() {
        let end = Date(timeIntervalSince1970: 5_000)
        let past = Date(timeIntervalSince1970: 1_000)
        let zeroAt = Date(timeIntervalSince1970: 2_000)
        let future = Date(timeIntervalSince1970: 9_000)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: past, inputTokens: 40, outputTokens: 10),
            AIUsageSample(provider: .grok, timestamp: zeroAt, inputTokens: 0, outputTokens: 0),
            AIUsageSample(provider: .gpt, timestamp: future, inputTokens: 100, outputTokens: 100),
        ]

        let series = AIUsageAnalytics.recentUsageSeries(samples: samples, endingAt: end, limit: 10)

        #expect(series.map(\.tokens) == [0, 50])
        #expect(series.map(\.timestamp) == [past.addingTimeInterval(-1), past])
    }

    @Test
    func recentUsageSeriesAddsZeroBaselineForSingleSample() {
        let end = Date(timeIntervalSince1970: 5_000)
        let onlySample = Date(timeIntervalSince1970: 1_000)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: onlySample, inputTokens: 70, outputTokens: 30),
        ]

        let series = AIUsageAnalytics.recentUsageSeries(samples: samples, endingAt: end, limit: 10)

        #expect(series.count == 2)
        #expect(series.map(\.tokens) == [0, 100])
        #expect(series[0].timestamp < series[1].timestamp)
        #expect(series[1].timestamp == onlySample)
    }

    @Test
    func recentUsageSeriesReturnsEmptyWhenNoValidSamplesOrNonPositiveLimit() {
        let end = Date(timeIntervalSince1970: 5_000)
        let onlyInvalid = [
            AIUsageSample(provider: .claude, timestamp: Date(timeIntervalSince1970: 9_000), inputTokens: 10, outputTokens: 0),
            AIUsageSample(provider: .grok, timestamp: Date(timeIntervalSince1970: 1_000), inputTokens: 0, outputTokens: 0),
        ]
        let valid = [
            AIUsageSample(provider: .gpt, timestamp: Date(timeIntervalSince1970: 1_000), inputTokens: 5, outputTokens: 5),
        ]

        #expect(AIUsageAnalytics.recentUsageSeries(samples: [], endingAt: end, limit: 10).isEmpty)
        #expect(AIUsageAnalytics.recentUsageSeries(samples: onlyInvalid, endingAt: end, limit: 10).isEmpty)
        #expect(AIUsageAnalytics.recentUsageSeries(samples: valid, endingAt: end, limit: 0).isEmpty)
    }

    @Test
    func cumulativeUsageSeriesBuildsTotalHistoryAndMergesMatchingTimestamps() {
        let end = Date(timeIntervalSince1970: 1_000)
        let first = Date(timeIntervalSince1970: 100)
        let second = Date(timeIntervalSince1970: 200)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: second, inputTokens: 10, outputTokens: 5),
            AIUsageSample(provider: .grok, timestamp: first, inputTokens: 20, outputTokens: 10),
            AIUsageSample(provider: .gpt, timestamp: second, inputTokens: 3, outputTokens: 2),
            AIUsageSample(provider: .gpt, timestamp: Date(timeIntervalSince1970: 1_001), inputTokens: 99, outputTokens: 1),
            AIUsageSample(provider: .gpt, timestamp: Date(timeIntervalSince1970: 300), inputTokens: 0, outputTokens: 0),
        ]

        let series = AIUsageAnalytics.cumulativeUsageSeries(samples: samples, endingAt: end)

        #expect(series.map(\.timestamp) == [first.addingTimeInterval(-1), first, second, end])
        #expect(series.map(\.tokens) == [0, 30, 50, 50])
    }

    @Test
    func cumulativeUsageSeriesDrawsSingleRecordWithBaselineAndEndpoint() {
        let sample = Date(timeIntervalSince1970: 1_000)
        let end = Date(timeIntervalSince1970: 5_000)

        let series = AIUsageAnalytics.cumulativeUsageSeries(
            samples: [AIUsageSample(provider: .claude, timestamp: sample, inputTokens: 70, outputTokens: 30)],
            endingAt: end
        )

        // A single history sample still draws a trend: 0 baseline → sample (cumulative = total) → hold cumulative total at end.
        #expect(series.map(\.timestamp) == [sample.addingTimeInterval(-1), sample, end])
        #expect(series.map(\.tokens) == [0, 100, 100])
    }

    @Test
    func dailyUsageSeriesCentersEachValueWithinItsCalendarDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let end = Date(timeIntervalSince1970: 3 * 86_400 + 3_600)
        let sample = AIUsageSample(
            provider: .codex,
            timestamp: Date(timeIntervalSince1970: 3 * 86_400 + 30),
            inputTokens: 80,
            outputTokens: 20
        )

        let point = try #require(AIUsageAnalytics.dailyUsageSeries(
            samples: [sample],
            endingAt: end,
            days: 1,
            calendar: calendar
        ).first)

        #expect(point.timestamp == Date(timeIntervalSince1970: 3 * 86_400 + 12 * 3_600))
        #expect(point.totalTokens == 100)
    }

    @Test
    func dailyUsageSeriesCombinesInputAndOutputAndKeepsEmptyDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let end = Date(timeIntervalSince1970: 5 * 86_400 + 3_600)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: Date(timeIntervalSince1970: 3 * 86_400 + 10), inputTokens: 40, outputTokens: 10),
            AIUsageSample(provider: .grok, timestamp: Date(timeIntervalSince1970: 3 * 86_400 + 20), inputTokens: 20, outputTokens: 30),
            AIUsageSample(provider: .gpt, timestamp: Date(timeIntervalSince1970: 5 * 86_400 + 30), inputTokens: 10, outputTokens: 5),
            AIUsageSample(provider: .gpt, timestamp: Date(timeIntervalSince1970: 6 * 86_400), inputTokens: 999, outputTokens: 1),
        ]

        let series = AIUsageAnalytics.dailyUsageSeries(
            samples: samples,
            endingAt: end,
            days: 3,
            calendar: calendar
        )

        #expect(series.map(\.timestamp) == [
            Date(timeIntervalSince1970: 3 * 86_400 + 12 * 3_600),
            Date(timeIntervalSince1970: 4 * 86_400 + 12 * 3_600),
            Date(timeIntervalSince1970: 5 * 86_400 + 12 * 3_600),
        ])
        #expect(series.map(\.inputTokens) == [60, 0, 10])
        #expect(series.map(\.outputTokens) == [40, 0, 5])
        #expect(series.map(\.totalTokens) == [100, 0, 15])
    }

    @Test
    func smoothedDailyUsageSeriesSoftensSingleDaySpikesWithoutChangingDates() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let end = Date(timeIntervalSince1970: 4 * 86_400 + 3_600)
        let samples = [
            AIUsageSample(provider: .codex, timestamp: Date(timeIntervalSince1970: 2 * 86_400 + 30), inputTokens: 100, outputTokens: 20),
        ]

        let series = AIUsageAnalytics.smoothedDailyUsageSeries(
            samples: samples,
            endingAt: end,
            days: 5,
            calendar: calendar
        )

        #expect(series.map(\.timestamp) == [
            Date(timeIntervalSince1970: 12 * 3_600),
            Date(timeIntervalSince1970: 86_400 + 12 * 3_600),
            Date(timeIntervalSince1970: 2 * 86_400 + 12 * 3_600),
            Date(timeIntervalSince1970: 3 * 86_400 + 12 * 3_600),
            Date(timeIntervalSince1970: 4 * 86_400 + 12 * 3_600),
        ])
        #expect(series.map(\.inputTokens) == [6, 25, 38, 25, 6])
        #expect(series.map(\.outputTokens) == [1, 5, 8, 5, 1])
    }

    @Test
    func tokenAxisTicksExposeDailyUsageAcrossOrdersOfMagnitude() {
        #expect(
            AIUsageAnalytics.tokenAxisTicks(maximum: 3_200_000_000, desiredCount: 5)
                == [0, 10_000_000, 100_000_000, 1_000_000_000, 10_000_000_000]
        )
        #expect(AIUsageAnalytics.tokenAxisTicks(maximum: 0) == [0, 1])
    }

    /// Regression: a log axis draws 830M and 520M at nearly the same height, so days sharing an order of
    /// magnitude must get a linear axis, where plotted height tracks the token ratio.
    @Test
    func tokenAxisScaleUsesLinearTicksWhenDaysShareAMagnitude() {
        let scale = AIUsageAnalytics.tokenAxisScale(
            values: [0, 520_000_000, 830_000_000, 610_000_000, 700_000_000, 480_000_000, 900_000_000],
            desiredCount: 5
        )

        #expect(scale.kind == .linear)
        #expect(scale.ticks == [0, 250_000_000, 500_000_000, 750_000_000, 1_000_000_000])
        #expect(scale.upperBound == 1_000_000_000)

        let tall = Double(830_000_000) / Double(scale.upperBound)
        let short = Double(520_000_000) / Double(scale.upperBound)
        #expect(tall - short > 0.25)
    }

    @Test
    func tokenAxisScaleKeepsLogTicksWhenUsageSpansOrdersOfMagnitude() {
        let scale = AIUsageAnalytics.tokenAxisScale(
            values: [3_000_000, 640_000_000, 900_000_000],
            desiredCount: 5
        )

        #expect(scale.kind == .symmetricLog)
        #expect(scale.ticks == [0, 10_000_000, 100_000_000, 1_000_000_000, 10_000_000_000])

        // Idle-only history still needs a valid Chart domain.
        let idle = AIUsageAnalytics.tokenAxisScale(values: [0, 0], desiredCount: 5)
        #expect(idle.kind == .linear)
        #expect(idle.ticks == [0, 1])
        #expect(idle.upperBound == 1)
    }

    @Test
    func linearTokenAxisTicksAreEvenlySpacedAndClearTheMaximum() {
        for maximum in [1, 9, 4_096, 12_345_678, 830_000_000] {
            let ticks = AIUsageAnalytics.linearTokenAxisTicks(maximum: maximum, desiredCount: 5)
            #expect(ticks.first == 0)
            #expect((ticks.last ?? 0) > maximum)
            #expect(ticks.count >= 3)
            #expect(Set(zip(ticks, ticks.dropFirst()).map { $1 - $0 }).count == 1)
        }
        #expect(AIUsageAnalytics.linearTokenAxisTicks(maximum: 0) == [0, 1])
    }

    /// Regression: the trend series uses daily deltas; alternating high/low usage should rise and fall,
    /// not a monotonically increasing cumulative curve (AreaMark/LineMark with unit:.day would sum cumulatively).
    @Test
    func smoothedDailyUsageSeriesIsNotMonotonicallyIncreasingForVariedUsage() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        // day2=high, day4=low, day6=high — a correct delta series must not be monotonically increasing
        let base = Date(timeIntervalSince1970: 0)
        let samples = [
            AIUsageSample(provider: .claude, timestamp: base.addingTimeInterval(2 * 86_400 + 100), inputTokens: 500, outputTokens: 200),
            AIUsageSample(provider: .grok, timestamp: base.addingTimeInterval(4 * 86_400 + 100), inputTokens: 10, outputTokens: 5),
            AIUsageSample(provider: .codex, timestamp: base.addingTimeInterval(6 * 86_400 + 100), inputTokens: 600, outputTokens: 300),
        ]

        let series = AIUsageAnalytics.smoothedDailyUsageSeries(
            samples: samples,
            endingAt: base.addingTimeInterval(7 * 86_400),
            days: 7,
            calendar: calendar
        )
        let totals = series.map(\.totalTokens)

        // Alternating usage must decrease somewhere; non-negative monotonic growth means the algorithm degraded to cumulative
        let hasDecrease = zip(totals, totals.dropFirst()).contains { $0 > $1 }
        #expect(hasDecrease, "每日增量曲线在用量高低交替时不应单调递增，实际 totalTokens：\(totals)")
    }
}

struct UpdateCoreTests {
    @Test
    func updateFeedPreferenceUsesGiteeFirstForChinaAndUnknownLocations() {
        #expect(UpdateFeedPreference(countryCode: " CN\n") == .giteeFirst)
        #expect(UpdateFeedPreference(countryCode: nil) == .giteeFirst)
        #expect(UpdateFeedPreference(countryCode: "  ") == .giteeFirst)
    }

    @Test
    func updateFeedPreferenceUsesGitHubFirstOutsideChina() {
        #expect(UpdateFeedPreference(countryCode: "US") == .githubFirst)
        #expect(UpdateFeedPreference(countryCode: "de") == .githubFirst)
    }

    @Test
    func mockPrimaryAppcastFailureRetriesFallbackExactlyOnce() {
        var state = UpdateFeedFallbackState()

        state.beginCheck()
        #expect(state.source == .primary)
        let didRetryFallback = state.finishCheck(failed: true)
        #expect(didRetryFallback)
        #expect(state.source == .fallback)
        let didRetryAgain = state.finishCheck(failed: true)
        #expect(!didRetryAgain)
    }

    @Test
    func mockLoadedPrimaryAppcastDoesNotRetryFallback() {
        var state = UpdateFeedFallbackState()

        state.beginCheck()
        state.didLoadAppcast()
        let didRetryFallback = state.finishCheck(failed: true)
        #expect(!didRetryFallback)
        #expect(state.source == .primary)
    }

    @Test
    func mockPrimaryDownloadFailureRetriesFallbackAfterAppcastLoads() {
        var state = UpdateFeedFallbackState()

        state.beginCheck()
        state.didLoadAppcast()
        state.didFailDownloadingUpdate()
        let didRetryFallback = state.finishCheck(failed: true)
        #expect(didRetryFallback)
        #expect(state.source == .fallback)
    }

    @Test
    func mockNextCheckRestoresPrimaryFeed() {
        var state = UpdateFeedFallbackState()

        state.beginCheck()
        _ = state.finishCheck(failed: true)
        #expect(state.source == .fallback)

        state.beginCheck()
        #expect(state.source == .primary)
    }

    @Test
    func semanticVersionsHandlePrefixAndPrerelease() throws {
        #expect(try SemanticVersion("v1.2.3") > SemanticVersion("1.2.2"))
        #expect(try SemanticVersion("1.2.3") > SemanticVersion("1.2.3-beta.1"))
        #expect(try SemanticVersion("2.0") == SemanticVersion(major: 2, minor: 0, patch: 0))
    }

}

struct FeatureSettingsTests {
    @Test
    func clipboardAssistantDefaultsKeepSharedActionLast() throws {
        #expect(ClipboardAssistantActionOrder.defaults(for: .appCannotOpen) == [.repairAndOpenApp])
        for kind in ClipboardAssistantKind.allCases where kind != .appCannotOpen {
            #expect(ClipboardAssistantActionOrder.defaults(for: kind).last == .share)
        }
        #expect(ClipboardAssistantActionOrder.defaults(for: .math) == [
            .copyText,
            .copyFullExpression,
            .addToQuickNote,
            .sendToTeleprompter,
            .share,
        ])
        let codeIndex = try #require(ClipboardAssistantKind.allCases.firstIndex(of: .code))
        let nonCurrentLanguageTextIndex = try #require(
            ClipboardAssistantKind.allCases.firstIndex(of: .nonSystemLanguageText)
        )
        #expect(codeIndex < nonCurrentLanguageTextIndex)
        #expect(ClipboardAssistantActionKind.saveText.symbolName == "square.and.arrow.down")
    }

    @Test
    func clipboardAssistantActionOrderNormalizesSavedValues() {
        let normalized = ClipboardAssistantActionOrder.normalized(
            [.translate, .translate, .share],
            for: .text
        )
        #expect(normalized.first == .translate)
        #expect(normalized.filter { $0 == .translate }.count == 1)
        #expect(normalized.contains(.search))
        #expect(!normalized.contains(.openURL))

        for kind in [ClipboardAssistantKind.filePath, .phone] {
            let migrated = ClipboardAssistantActionOrder.normalized([.copyText], for: kind)
            #expect(!migrated.contains(.copyText))
        }
    }

    @Test
    func clipboardAssistantActionOrderAppliesAvailableActionsAndKeepsBlockingLast() throws {
        let actions: [ClipboardAssistantAction] = [
            .search("query"),
            .translate("query"),
            .share,
            .blockSourceApp(bundleIdentifier: "com.example.app", appName: "Example"),
        ]
        let ordered = ClipboardAssistantActionOrder.ordered(
            actions,
            for: .text,
            using: [.text: [.translate, .saveText, .search, .share, .addToQuickNote, .sendToTeleprompter]]
        )

        #expect(try #require(ordered.first?.kind) == .translate)
        #expect(ordered.map(\.kind) == [.translate, .search, .share, nil])
    }

    @Test
    func featureDefaults() {
        let settings = FeatureSettings.default

        #expect(settings.mediaEnabled)
        #expect(settings.fileShelfEnabled)
        #expect(settings.aiProgressEnabled)
        #expect(settings.downloaderEnabled)
        #expect(settings.calendarEnabled)
        #expect(settings.toolboxEnabled)
        #expect(settings.pdfToolsEnabled)
        #expect(settings.toolboxReminderEnabled)
        #expect(settings.focusCountdownIslandEnabled)
        #expect(settings.browserDownloadIslandEnabled)
        #expect(settings.videoDownloadIslandEnabled)
        #expect(settings.systemMonitorEnabled)
        #expect(settings.systemMonitorMenuBarMetrics == [.cpu])
        #expect(settings.menuBarAppIconEnabled)
        #expect(settings.weatherEnabled)
        #expect(settings.lockScreenInfoEnabled)
        #expect(settings.lockScreenShowsLunar)
        #expect(settings.quickNotesEnabled)
        #expect(settings.mailEnabled)
        #expect(settings.updateChecksEnabled)
        #expect(settings.automaticDownloadEnabled)
        #expect(settings.clipboardDetectionEnabled)
        #expect(settings.clipboardHistoryEnabled)
        #expect(settings.sideNoticesEnabled)
        #expect(!settings.notificationsMuted)
        #expect(settings.hoverActivationEnabled)
        #expect(settings.mediaShowLyricsAndInfo)
        #expect(settings.islandCollapsedOnTop)
        #expect(settings.voiceInputEnabled)
        #expect(settings.userCareEnabled)
        #expect(settings.dailyBriefing.enabled)
        #expect(settings.contextNotesEnabled)
        #expect(settings.windowPreviewsEnabled)
        #expect(settings.islandShowMoreInformation)
        #expect(settings.statusIconDestination == .island)
        #expect(settings.systemMonitorMenuBarLayout == .stacked)
        #expect(settings.systemMonitorMenuBarCombinedIconEnabled)
        #expect(settings.systemMonitorMenuBarCombinedIconMetric == .memory)
        #expect(settings.systemMonitorMenuBarHeadphoneOptions.replacesNetworkIcon)
        #expect(settings.recommendedToolsEnabled)
        #expect(!settings.recommendedToolsAutomaticUpdatesEnabled)
        #expect(!settings.systemBackgroundSoundEnabled)
        #expect(!settings.clipboardAssistantMouseGestureEnabled)
    }

    @Test
    func petDefaultsToEnabledChiikawaOnTheLeft() {
        let settings = FeatureSettings.default

        #expect(settings.petEnabled)
        #expect(settings.petID == "chiikawa")
        #expect(settings.petSide == .left)
    }

    @Test
    func clipboardAssistantTriggerRoundTripsAndDefaultsOnLegacyJSON() throws {
        let defaults = FeatureSettings.default
        // The additional trigger must not reserve a numbered action shortcut.
        #expect(defaults.clipboardAssistantEnabled)
        let defaultHotkey = try #require(defaults.clipboardAssistantTriggerConfiguration.hotkey)
        #expect(!defaultHotkey.isModifierOnly)
        #expect(defaultHotkey.keyCode == 45)
        #expect(defaultHotkey.carbonModifiers == 0x0100)
        #expect(defaultHotkey.keyDisplayName == "N")
        #expect(defaultHotkey.modifierSides == nil)
        #expect(defaultHotkey.displayName == "⌘ N")
        #expect(defaults.clipboardAssistantMouseButton == nil)

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var settings = defaults
        settings.clipboardAssistantEnabled = true
        let customCombo = VoiceInputHotkeyPreset(
            keyCode: 16, // Y
            carbonModifiers: 0x0800,
            keyDisplayName: "Y"
        )
        settings.clipboardAssistantTriggerConfiguration = .hotkey(customCombo)
        settings.clipboardAssistantMouseButton = 3

        let decoded = try decoder.decode(
            FeatureSettings.self,
            from: encoder.encode(settings)
        )
        #expect(decoded.clipboardAssistantEnabled)
        #expect(decoded.clipboardAssistantTriggerConfiguration == .hotkey(customCombo))
        #expect(decoded.clipboardAssistantMouseButton == 3)

        // Settings JSON written before the assistant existed falls back to defaults.
        let legacyObject = try JSONSerialization.jsonObject(with: encoder.encode(defaults))
        var legacyDictionary = try #require(legacyObject as? [String: Any])
        for key in ["clipboardAssistantEnabled", "clipboardAssistantTriggerConfiguration", "clipboardAssistantMouseButton"] {
            legacyDictionary.removeValue(forKey: key)
        }
        let legacy = try decoder.decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: legacyDictionary)
        )
        #expect(legacy.clipboardAssistantEnabled)
        #expect(legacy.clipboardAssistantTriggerConfiguration == .default)
        #expect(legacy.clipboardAssistantMouseButton == nil)

        let previousHotkey = VoiceInputHotkeyPreset(
            keyCode: 18, carbonModifiers: 0x0100, keyDisplayName: "1"
        )
        settings.clipboardAssistantTriggerConfiguration = .hotkey(previousHotkey)
        let savedPreviousHotkey = try decoder.decode(FeatureSettings.self, from: encoder.encode(settings))
        #expect(savedPreviousHotkey.clipboardAssistantTriggerConfiguration == .hotkey(previousHotkey))

        // A cleared trigger persists as .none instead of resurrecting the default hotkey.
        settings.clipboardAssistantTriggerConfiguration = .none
        settings.clipboardAssistantMouseButton = nil
        let cleared = try decoder.decode(
            FeatureSettings.self,
            from: encoder.encode(settings)
        )
        #expect(cleared.clipboardAssistantTriggerConfiguration == .none)
        #expect(cleared.clipboardAssistantTriggerConfiguration.hotkey == nil)
        #expect(cleared.clipboardAssistantMouseButton == nil)
    }

    @Test(arguments: [
        ("en_CN", ClipboardAssistantSearchEngine.yuanbao),
        ("zh_Hans_US", .google),
        ("zh_Hant_HK", .google),
        ("zh_Hant_TW", .google),
        ("en", .google),
    ])
    func clipboardAssistantSearchEngineDefaultsByRegion(_ identifier: String, _ expected: ClipboardAssistantSearchEngine) {
        #expect(ClipboardAssistantSearchEngine.regionalDefault(for: Locale(identifier: identifier)) == expected)
    }

    @Test(arguments: [ClipboardAssistantSearchEngine.baidu, .google, .yuanbao])
    func clipboardAssistantSearchEngineSelectionRoundTrips(_ engine: ClipboardAssistantSearchEngine) throws {
        let settings = FeatureSettings(clipboardAssistantSearchEngine: engine)
        let decoded = try JSONDecoder().decode(FeatureSettings.self, from: JSONEncoder().encode(settings))
        #expect(decoded.clipboardAssistantSearchEngine == engine)
    }

    @Test
    func clipboardAssistantPreferenceFieldsRoundTripAndDefaultOnLegacyJSON() throws {
        let defaults = FeatureSettings.default
        let searchEngine: ClipboardAssistantSearchEngine = Locale.current.region?.identifier == "CN" ? .yuanbao : .google
        #expect(defaults.clipboardAssistantSearchEngine == searchEngine)
        #expect(defaults.clipboardAssistantCustomSearchURL.isEmpty)
        #expect(!defaults.clipboardAssistantLightweightMode)
        #expect(defaults.clipboardAssistantDisplayDuration == .fiveSeconds)
        #expect(!defaults.clipboardAssistantPromptsForImageSaveLocation)
        #expect(!defaults.clipboardAssistantMouseGestureEnabled)

        let encoder = JSONEncoder()
        let decoder = JSONDecoder()
        var settings = defaults
        settings.clipboardAssistantSearchEngine = .custom
        settings.clipboardAssistantCustomSearchURL = "https://search.example.com/search?q={query}"
        settings.clipboardAssistantLightweightMode = true
        settings.clipboardAssistantDisplayDuration = .sevenSeconds
        settings.clipboardAssistantPromptsForImageSaveLocation = true
        settings.clipboardAssistantMouseGestureEnabled = true

        let decoded = try decoder.decode(
            FeatureSettings.self,
            from: encoder.encode(settings)
        )
        #expect(decoded.clipboardAssistantSearchEngine == .custom)
        #expect(decoded.clipboardAssistantCustomSearchURL == "https://search.example.com/search?q={query}")
        #expect(decoded.clipboardAssistantLightweightMode)
        #expect(decoded.clipboardAssistantDisplayDuration == .sevenSeconds)
        #expect(decoded.clipboardAssistantPromptsForImageSaveLocation)
        #expect(decoded.clipboardAssistantMouseGestureEnabled)

        // Settings JSON written before these fields existed falls back to defaults.
        let legacyObject = try JSONSerialization.jsonObject(with: encoder.encode(defaults))
        var legacyDictionary = try #require(legacyObject as? [String: Any])
        for key in [
            "clipboardAssistantSearchEngine",
            "clipboardAssistantCustomSearchURL",
            "clipboardAssistantLightweightMode",
            "clipboardAssistantDisplayDuration",
            "clipboardAssistantPromptsForImageSaveLocation",
            "clipboardAssistantMouseGestureEnabled",
        ] {
            legacyDictionary.removeValue(forKey: key)
        }
        let legacy = try decoder.decode(
            FeatureSettings.self,
            from: JSONSerialization.data(withJSONObject: legacyDictionary)
        )
        #expect(legacy.clipboardAssistantSearchEngine == searchEngine)
        #expect(legacy.clipboardAssistantCustomSearchURL.isEmpty)
        #expect(!legacy.clipboardAssistantLightweightMode)
        #expect(legacy.clipboardAssistantDisplayDuration == .fiveSeconds)
        #expect(!legacy.clipboardAssistantPromptsForImageSaveLocation)
        #expect(!legacy.clipboardAssistantMouseGestureEnabled)
    }

    @Test
    func clipboardAssistantDisplayDurationMapsToExpectedTimeouts() {
        #expect(ClipboardAssistantDisplayDuration.threeSeconds.expiresAfter == 3)
        #expect(ClipboardAssistantDisplayDuration.fiveSeconds.expiresAfter == 5)
        #expect(ClipboardAssistantDisplayDuration.sevenSeconds.expiresAfter == 7)
        #expect(ClipboardAssistantDisplayDuration.never.expiresAfter == nil)
    }
}

private func temporaryDirectory() -> URL {
    FileManager.default.temporaryDirectory
        .appendingPathComponent("ZislaTests-\(UUID().uuidString)", isDirectory: true)
}

private func argument(after flag: String, in arguments: [String]) -> String? {
    guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
        return nil
    }
    return arguments[index + 1]
}

private func setSQLiteUserVersion(at url: URL, to version: Int) throws {
    try executeSQLite(at: url, sql: "PRAGMA user_version = \(version)")
}

private func setSQLiteModificationDate(_ date: Date, at url: URL) throws {
    let fileManager = FileManager.default
    for candidate in [url, URL(fileURLWithPath: url.path + "-wal")]
        where fileManager.fileExists(atPath: candidate.path) {
        try fileManager.setAttributes([.modificationDate: date], ofItemAtPath: candidate.path)
    }
}

private func insertLegacyManualUsage(_ sample: AIUsageSample, into url: URL) throws {
    try insertUsageSample(sample, into: url)
}

private func createLegacyDetectedUsageTotals(at url: URL) throws {
    try executeSQLite(
        at: url,
        sql: """
        CREATE TABLE detected_usage_totals (
            timestamp REAL PRIMARY KEY,
            input_tokens INTEGER NOT NULL,
            output_tokens INTEGER NOT NULL
        )
        """
    )
}

private func insertLegacyDetectedUsageTotal(at timestamp: Date, into url: URL) throws {
    try executeSQLite(
        at: url,
        sql: """
        INSERT INTO detected_usage_totals(timestamp, input_tokens, output_tokens)
        VALUES(
            \(timestamp.timeIntervalSinceReferenceDate), 20, 5
        )
        """
    )
}

private func insertDetectedUsageCursor(at timestamp: Date, into url: URL) throws {
    try executeSQLite(
        at: url,
        sql: """
        INSERT OR REPLACE INTO detected_usage_cursor(id, timestamp)
        VALUES(1, \(timestamp.timeIntervalSinceReferenceDate))
        """
    )
}

private func insertUsageSample(_ sample: AIUsageSample, into url: URL) throws {
    let sourceID = sample.sourceID.map { "'\($0)'" } ?? "NULL"
    try executeSQLite(
        at: url,
        sql: """
        INSERT INTO usage_samples(
            source_id, provider, timestamp, input_tokens, output_tokens, cost_usd, model
        ) VALUES(
            \(sourceID), '\(sample.provider.rawValue)', \(sample.timestamp.timeIntervalSinceReferenceDate),
            \(sample.inputTokens), \(sample.outputTokens), NULL, NULL
        )
        """
    )
}

private func executeSQLite(at url: URL, sql: String) throws {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
        sqlite3_close(database)
        throw SQLiteTestError.openFailed
    }
    defer { sqlite3_close(database) }

    var errorMessage: UnsafeMutablePointer<CChar>?
    let result = sqlite3_exec(database, sql, nil, nil, &errorMessage)
    defer { sqlite3_free(errorMessage) }
    guard result == SQLITE_OK else { throw SQLiteTestError.statementFailed }
}

private func sqliteQueryPlan(at url: URL, sql: String) throws -> String {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
        sqlite3_close(database)
        throw SQLiteTestError.openFailed
    }
    defer { sqlite3_close(database) }

    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, "EXPLAIN QUERY PLAN \(sql)", -1, &statement, nil) == SQLITE_OK else {
        sqlite3_finalize(statement)
        throw SQLiteTestError.statementFailed
    }
    defer { sqlite3_finalize(statement) }

    var details: [String] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        guard let detail = sqlite3_column_text(statement, 3) else { continue }
        details.append(String(cString: detail))
    }
    return details.joined(separator: "\n")
}

private func readDetectedUsageEvents(from url: URL) throws -> [AIUsageSample] {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
        sqlite3_close(database)
        throw SQLiteTestError.openFailed
    }
    defer { sqlite3_close(database) }

    var statement: OpaquePointer?
    let sql = """
    SELECT source_id, provider, timestamp, input_tokens, output_tokens, cost_usd, model
    FROM detected_usage_events ORDER BY timestamp
    """
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
        sqlite3_finalize(statement)
        throw SQLiteTestError.statementFailed
    }
    defer { sqlite3_finalize(statement) }

    var results: [AIUsageSample] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        let sourceID = sqlite3_column_type(statement, 0) == SQLITE_NULL
            ? nil
            : String(cString: sqlite3_column_text(statement, 0))
        guard let providerText = sqlite3_column_text(statement, 1),
              let provider = AIProvider(rawValue: String(cString: providerText)) else {
            continue
        }
        let timestamp = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 2))
        let inputTokens = Int(sqlite3_column_int64(statement, 3))
        let outputTokens = Int(sqlite3_column_int64(statement, 4))
        let costUSD = sqlite3_column_type(statement, 5) == SQLITE_NULL
            ? nil
            : sqlite3_column_double(statement, 5)
        let model = sqlite3_column_type(statement, 6) == SQLITE_NULL
            ? nil
            : String(cString: sqlite3_column_text(statement, 6))

        results.append(AIUsageSample(
            sourceID: sourceID,
            provider: provider,
            timestamp: timestamp,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            costUSD: costUSD,
            model: model
        ))
    }
    return results
}

private func readUsageSamples(from url: URL) throws -> [AIUsageSample] {
    var database: OpaquePointer?
    guard sqlite3_open(url.path, &database) == SQLITE_OK, let database else {
        sqlite3_close(database)
        throw SQLiteTestError.openFailed
    }
    defer { sqlite3_close(database) }

    var statement: OpaquePointer?
    let sql = """
    SELECT source_id, provider, timestamp, input_tokens, output_tokens, cost_usd, model
    FROM usage_samples ORDER BY position
    """
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK else {
        sqlite3_finalize(statement)
        throw SQLiteTestError.statementFailed
    }
    defer { sqlite3_finalize(statement) }

    var results: [AIUsageSample] = []
    while sqlite3_step(statement) == SQLITE_ROW {
        let sourceID = sqlite3_column_type(statement, 0) == SQLITE_NULL
            ? nil
            : String(cString: sqlite3_column_text(statement, 0))
        guard let providerText = sqlite3_column_text(statement, 1),
              let provider = AIProvider(rawValue: String(cString: providerText)) else {
            continue
        }
        let timestamp = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(statement, 2))
        let inputTokens = Int(sqlite3_column_int64(statement, 3))
        let outputTokens = Int(sqlite3_column_int64(statement, 4))
        let costUSD = sqlite3_column_type(statement, 5) == SQLITE_NULL
            ? nil
            : sqlite3_column_double(statement, 5)
        let model = sqlite3_column_type(statement, 6) == SQLITE_NULL
            ? nil
            : String(cString: sqlite3_column_text(statement, 6))

        results.append(AIUsageSample(
            sourceID: sourceID,
            provider: provider,
            timestamp: timestamp,
            inputTokens: inputTokens,
            outputTokens: outputTokens,
            costUSD: costUSD,
            model: model
        ))
    }
    return results
}

private enum SQLiteTestError: Error {
    case openFailed
    case statementFailed
}
