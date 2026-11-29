import AppKit
import Foundation
import SQLite3
import Testing
import ZislaCore

@testable import KeyboardKit
@testable import Zisla

/// Typing statistics used to accumulate entirely inside the `-wal` sidecar: a cached `SELECT`
/// statement was left parked on `SQLITE_ROW`, so its read transaction blocked every checkpoint for
/// the whole process lifetime.
struct TypingStatsPersistenceTests {
    private static func makeBatch(now: Date) -> TypingStatsWriteBatch {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = .autoupdatingCurrent
        let localDate = TypingStatsStore.dateKey(for: now, calendar: calendar)
        let application = TypingApplicationIdentity(
            processKey: "com.example.editor",
            displayName: "Editor",
            processName: "Editor",
            bundleIdentifier: "com.example.editor"
        )
        return TypingStatsWriteBatch(
            characterAggregates: [
                TypingCharacterAggregate(
                    secondStart: Int64(now.timeIntervalSince1970),
                    localDate: localDate,
                    application: application,
                    count: 7
                )
            ],
            keyAggregates: [
                TypingKeyAggregate(localDate: localDate, keyCode: 0, count: 7)
            ]
        )
    }

    @Test
    func writesAreCheckpointableWhileTheStoreStaysOpen() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        let now = Date()
        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
        // The second write is the one that used to leak: the application id is cached by then, so
        // the parked SELECT would never be borrowed — and therefore never reset — again.
        try await store.record(Self.makeBatch(now: now))
        try await store.record(Self.makeBatch(now: now.addingTimeInterval(1)))

        var handle: OpaquePointer?
        #expect(sqlite3_open_v2(databaseURL.path, &handle, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK)
        defer { sqlite3_close_v2(handle) }
        // A freshly opened connection has not attached the WAL yet, and sqlite3_wal_checkpoint_v2
        // silently no-ops in that state. One read forces the pager to open it.
        #expect(sqlite3_exec(handle, "SELECT count(*) FROM sqlite_master;", nil, nil, nil) == SQLITE_OK)

        var walFrames: Int32 = 0
        var checkpointedFrames: Int32 = 0
        let result = sqlite3_wal_checkpoint_v2(
            handle,
            nil,
            SQLITE_CHECKPOINT_PASSIVE,
            &walFrames,
            &checkpointedFrames
        )
        // A leaked read transaction turns this into SQLITE_LOCKED and leaves the WAL untouched.
        #expect(result == SQLITE_OK)
        #expect(walFrames > 0)
        #expect(checkpointedFrames == walFrames)
    }

    @Test
    func reopeningTheStoreSeesEarlierWrites() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        let now = Date()
        let writer = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
        try await writer.record(Self.makeBatch(now: now))

        let reader = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
        let snapshot = try await reader.loadSnapshot(timelineRange: .oneHour)
        #expect(snapshot.today.characterCount == 7)
    }

    /// Keyboard data has to follow the same debug/release split as the rest of the app, otherwise a
    /// debug build and a shipped build silently share one database.
    @Test
    func keyboardDataLivesInTheSharedApplicationSupportDirectory() {
        let databaseURL = TypingStatsStore.defaultDatabaseURL()
        #expect(databaseURL.deletingLastPathComponent() == LegacyAppDataMigration.applicationSupport)
        #expect(!databaseURL.path.contains("SimuBoard"))
    }

    /// `stop()` can only fire the final flush into a detached task, so the terminate handshake is
    /// the only thing that keeps the last buffered keystrokes.
    @Test
    func appDelegateHandlesTerminationForTypingStats() {
        #expect(
            AppDelegate.instancesRespond(
                to: #selector(NSApplicationDelegate.applicationShouldTerminate(_:))
            )
        )
    }

    @Test
    func aggregateInsertAndUpdatePreserveExactDayAppAndHourMetrics() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = .autoupdatingCurrent
        let day1Base = try #require(calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: 28,
            hour: 10,
            minute: 0,
            second: 0
        )))
        let day2Base = try #require(calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: 29,
            hour: 10,
            minute: 0,
            second: 0
        )))
        let day1Key = TypingStatsStore.dateKey(for: day1Base, calendar: calendar)
        let day2Key = TypingStatsStore.dateKey(for: day2Base, calendar: calendar)
        let baseSecond = Int64(day1Base.timeIntervalSince1970)
        let day2Second = Int64(day2Base.timeIntervalSince1970)

        let appA = TypingApplicationIdentity(
            processKey: "com.example.alpha",
            displayName: "Alpha",
            processName: "Alpha",
            bundleIdentifier: "com.example.alpha"
        )
        let appB = TypingApplicationIdentity(
            processKey: "com.example.beta",
            displayName: "Beta",
            processName: "Beta",
            bundleIdentifier: "com.example.beta"
        )
        let appC = TypingApplicationIdentity(
            processKey: "com.example.gamma",
            displayName: "Gamma",
            processName: "Gamma",
            bundleIdentifier: "com.example.gamma"
        )

        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { day2Base })
        // First minute: two apps in the exact same second, more seconds in the same minute,
        // next minute, out-of-order earlier second in minute 0, next hour, and next day.
        try await store.record(TypingStatsWriteBatch(
            characterAggregates: [
                TypingCharacterAggregate(
                    secondStart: baseSecond,
                    localDate: day1Key,
                    application: appA,
                    count: 4
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond,
                    localDate: day1Key,
                    application: appB,
                    count: 6
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond + 30,
                    localDate: day1Key,
                    application: appA,
                    count: 3
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond + 59,
                    localDate: day1Key,
                    application: appC,
                    count: 5
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond + 60,
                    localDate: day1Key,
                    application: appA,
                    count: 2
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond + 15,
                    localDate: day1Key,
                    application: appB,
                    count: 11
                ),
                TypingCharacterAggregate(
                    secondStart: baseSecond + 3_600,
                    localDate: day1Key,
                    application: appA,
                    count: 7
                ),
                TypingCharacterAggregate(
                    secondStart: day2Second,
                    localDate: day2Key,
                    application: appA,
                    count: 9
                ),
            ],
            keyAggregates: []
        ))
        // Trigger ON CONFLICT DO UPDATE on an existing (SecondStartUtc, AppId) row.
        try await store.record(TypingStatsWriteBatch(
            characterAggregates: [
                TypingCharacterAggregate(
                    secondStart: baseSecond,
                    localDate: day1Key,
                    application: appA,
                    count: 8
                ),
            ],
            keyAggregates: []
        ))

        let db = try Self.openSQLite(at: databaseURL)
        defer { sqlite3_close_v2(db) }

        let day1Metrics = try Self.queryAggregateRow(
            """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM DayStat WHERE LocalDate = ?1;
            """,
            textArg: day1Key,
            in: db
        )
        #expect(day1Metrics == [46, 3, 6, 18])

        let day2Metrics = try Self.queryAggregateRow(
            """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM DayStat WHERE LocalDate = ?1;
            """,
            textArg: day2Key,
            in: db
        )
        #expect(day2Metrics == [9, 1, 1, 9])

        let appAMetrics = try Self.queryAggregateRow(
            """
            SELECT stat.CharacterCount, stat.ActiveMinuteBuckets, stat.ActiveSeconds, stat.PeakCPS
            FROM AppDayStat stat
            JOIN AppProfile ap ON ap.Id = stat.AppId
            WHERE stat.LocalDate = ?1 AND ap.ProcessKey = 'com.example.alpha';
            """,
            textArg: day1Key,
            in: db
        )
        #expect(appAMetrics == [24, 3, 4, 12])

        let appBMetrics = try Self.queryAggregateRow(
            """
            SELECT stat.CharacterCount, stat.ActiveMinuteBuckets, stat.ActiveSeconds, stat.PeakCPS
            FROM AppDayStat stat
            JOIN AppProfile ap ON ap.Id = stat.AppId
            WHERE stat.LocalDate = ?1 AND ap.ProcessKey = 'com.example.beta';
            """,
            textArg: day1Key,
            in: db
        )
        #expect(appBMetrics == [17, 1, 2, 11])

        let appCMetrics = try Self.queryAggregateRow(
            """
            SELECT stat.CharacterCount, stat.ActiveMinuteBuckets, stat.ActiveSeconds, stat.PeakCPS
            FROM AppDayStat stat
            JOIN AppProfile ap ON ap.Id = stat.AppId
            WHERE stat.LocalDate = ?1 AND ap.ProcessKey = 'com.example.gamma';
            """,
            textArg: day1Key,
            in: db
        )
        #expect(appCMetrics == [5, 1, 1, 5])

        let hour10Metrics = try Self.queryAggregateRow(
            """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM HourDayStat WHERE LocalDate = ?1 AND LocalHour = 10;
            """,
            textArg: day1Key,
            in: db
        )
        #expect(hour10Metrics == [39, 2, 5, 18])

        let hour11Metrics = try Self.queryAggregateRow(
            """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM HourDayStat WHERE LocalDate = ?1 AND LocalHour = 11;
            """,
            textArg: day1Key,
            in: db
        )
        #expect(hour11Metrics == [7, 1, 1, 7])

        try Self.assertAggregatesMatchRawTable(in: db)
    }

    @Test
    func minuteBucketTriggerMatchesSQLiteDivisionAroundZeroAndNegativeTimestamps() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        let now = Date(timeIntervalSince1970: 1_900_000_000)
        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
        _ = try await store.loadSnapshot()

        let db = try Self.openSQLite(at: databaseURL)
        defer { sqlite3_close_v2(db) }

        try Self.execSQL(
            """
            INSERT INTO AppProfile (Id, ProcessKey, ProcessName, DisplayName, BundleIdentifier, UpdatedAtUtc)
            VALUES
                (1, 'com.example.one', 'One', 'One', 'com.example.one', 1),
                (2, 'com.example.two', 'Two', 'Two', 'com.example.two', 1);
            """,
            in: db
        )

        // Exercise truncation toward zero, including the first and last representable buckets.
        let rows: [(second: Int64, appID: Int64, count: Int64)] = [
            (-120, 1, 2),
            (-119, 1, 3),
            (-60, 1, 4),
            (-60, 2, 5),
            (-59, 1, 6),
            (-1, 2, 7),
            (0, 1, 8),
            (0, 2, 9),
            (59, 1, 10),
            (60, 1, 11),
            (119, 1, 12),
            (120, 2, 13),
            (Int64.min, 1, 1),
            (Int64.min + 9, 1, 1),
            (Int64.min + 8, 1, 1),
            (Int64.max, 1, 1),
            (Int64.max - 8, 1, 1),
            (Int64.max - 7, 1, 1),
        ]
        for row in rows {
            try Self.execSQL(
                """
                INSERT INTO CharacterSecondStat (
                    SecondStartUtc, LocalDate, LocalHour, AppId, CharacterCount, UpdatedAtUtc
                ) VALUES (\(row.second), '1970-01-01', 0, \(row.appID), \(row.count), 1);
                """,
                in: db
            )
        }

        let dayMetrics = try Self.queryAggregateRow(
            """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM DayStat WHERE LocalDate = ?1;
            """,
            textArg: "1970-01-01",
            in: db
        )
        #expect(dayMetrics == [96, 9, 16, 17])

        try Self.assertAggregatesMatchRawTable(in: db)
    }

    @Test
    func openingLegacyV2DatabaseUpgradesTriggerWithoutDisturbingAggregatesAndReopenIsIdempotent() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = .autoupdatingCurrent
        let todayDate = try #require(calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: 28,
            hour: 14,
            minute: 0,
            second: 0
        )))
        let todayKey = TypingStatsStore.dateKey(for: todayDate, calendar: calendar)
        let todaySecond = Int64(todayDate.timeIntervalSince1970)
        let historicKey = "2026-09-01"

        do {
            let seedStore = TypingStatsStore(databaseURL: databaseURL, nowProvider: { todayDate })
            try await seedStore.record(Self.makeBatch(now: todayDate))
        }

        let db = try Self.openSQLite(at: databaseURL)
        defer { sqlite3_close_v2(db) }
        // Legacy v2 used division on every candidate timestamp within the day.
        try Self.execSQL(
            """
            DROP TRIGGER TR_CharacterSecondStat_AggregateInsert;
            CREATE TRIGGER IF NOT EXISTS TR_CharacterSecondStat_AggregateInsert
            AFTER INSERT ON CharacterSecondStat
            BEGIN
                INSERT INTO DayStat (
                    LocalDate, CharacterCount, ActiveMinuteBuckets, ActiveSeconds,
                    PeakCPS, LastInputUtc, UpdatedAtUtc
                ) VALUES (
                    NEW.LocalDate,
                    NEW.CharacterCount,
                    CASE WHEN (
                        SELECT COUNT(*) FROM CharacterSecondStat
                        WHERE LocalDate = NEW.LocalDate
                          AND SecondStartUtc / 60 = NEW.SecondStartUtc / 60
                    ) = 1 THEN 1 ELSE 0 END,
                    CASE WHEN (
                        SELECT COUNT(*) FROM CharacterSecondStat
                        WHERE LocalDate = NEW.LocalDate
                          AND SecondStartUtc = NEW.SecondStartUtc
                    ) = 1 THEN 1 ELSE 0 END,
                    (SELECT COALESCE(SUM(CharacterCount), 0) FROM CharacterSecondStat
                     WHERE LocalDate = NEW.LocalDate
                       AND SecondStartUtc = NEW.SecondStartUtc),
                    NEW.SecondStartUtc,
                    NEW.UpdatedAtUtc
                ) ON CONFLICT(LocalDate) DO UPDATE SET
                    CharacterCount = DayStat.CharacterCount + excluded.CharacterCount,
                    ActiveMinuteBuckets = DayStat.ActiveMinuteBuckets
                        + excluded.ActiveMinuteBuckets,
                    ActiveSeconds = DayStat.ActiveSeconds + excluded.ActiveSeconds,
                    PeakCPS = MAX(DayStat.PeakCPS, excluded.PeakCPS),
                    LastInputUtc = MAX(DayStat.LastInputUtc, excluded.LastInputUtc),
                    UpdatedAtUtc = MAX(DayStat.UpdatedAtUtc, excluded.UpdatedAtUtc);

                INSERT INTO AppDayStat (
                    LocalDate, AppId, CharacterCount, ActiveMinuteBuckets,
                    ActiveSeconds, PeakCPS, UpdatedAtUtc
                ) VALUES (
                    NEW.LocalDate,
                    NEW.AppId,
                    NEW.CharacterCount,
                    CASE WHEN (
                        SELECT COUNT(*) FROM CharacterSecondStat
                        WHERE LocalDate = NEW.LocalDate
                          AND AppId = NEW.AppId
                          AND SecondStartUtc / 60 = NEW.SecondStartUtc / 60
                    ) = 1 THEN 1 ELSE 0 END,
                    1,
                    NEW.CharacterCount,
                    NEW.UpdatedAtUtc
                ) ON CONFLICT(LocalDate, AppId) DO UPDATE SET
                    CharacterCount = AppDayStat.CharacterCount + excluded.CharacterCount,
                    ActiveMinuteBuckets = AppDayStat.ActiveMinuteBuckets
                        + excluded.ActiveMinuteBuckets,
                    ActiveSeconds = AppDayStat.ActiveSeconds + excluded.ActiveSeconds,
                    PeakCPS = MAX(AppDayStat.PeakCPS, excluded.PeakCPS),
                    UpdatedAtUtc = MAX(AppDayStat.UpdatedAtUtc, excluded.UpdatedAtUtc);

                INSERT INTO HourDayStat (
                    LocalDate, LocalHour, CharacterCount, ActiveMinuteBuckets,
                    ActiveSeconds, PeakCPS, UpdatedAtUtc
                ) VALUES (
                    NEW.LocalDate,
                    NEW.LocalHour,
                    NEW.CharacterCount,
                    CASE WHEN (
                        SELECT COUNT(*) FROM CharacterSecondStat
                        WHERE LocalDate = NEW.LocalDate
                          AND LocalHour = NEW.LocalHour
                          AND SecondStartUtc / 60 = NEW.SecondStartUtc / 60
                    ) = 1 THEN 1 ELSE 0 END,
                    CASE WHEN (
                        SELECT COUNT(*) FROM CharacterSecondStat
                        WHERE LocalDate = NEW.LocalDate
                          AND LocalHour = NEW.LocalHour
                          AND SecondStartUtc = NEW.SecondStartUtc
                    ) = 1 THEN 1 ELSE 0 END,
                    (SELECT COALESCE(SUM(CharacterCount), 0) FROM CharacterSecondStat
                     WHERE LocalDate = NEW.LocalDate
                       AND LocalHour = NEW.LocalHour
                       AND SecondStartUtc = NEW.SecondStartUtc),
                    NEW.UpdatedAtUtc
                ) ON CONFLICT(LocalDate, LocalHour) DO UPDATE SET
                    CharacterCount = HourDayStat.CharacterCount + excluded.CharacterCount,
                    ActiveMinuteBuckets = HourDayStat.ActiveMinuteBuckets
                        + excluded.ActiveMinuteBuckets,
                    ActiveSeconds = HourDayStat.ActiveSeconds + excluded.ActiveSeconds,
                    PeakCPS = MAX(HourDayStat.PeakCPS, excluded.PeakCPS),
                    UpdatedAtUtc = MAX(HourDayStat.UpdatedAtUtc, excluded.UpdatedAtUtc);
            END;
            INSERT INTO DayStat (
                LocalDate, CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS, LastInputUtc, UpdatedAtUtc
            ) VALUES ('\(historicKey)', 420, 12, 95, 14, 1788220800, 1788220800);
            INSERT INTO AppDayStat (
                LocalDate, AppId, CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS, UpdatedAtUtc
            ) SELECT '\(historicKey)', Id, 420, 12, 95, 14, 1788220800
              FROM AppProfile WHERE ProcessKey = 'com.example.editor';
            INSERT INTO HourDayStat (
                LocalDate, LocalHour, CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS, UpdatedAtUtc
            ) VALUES ('\(historicKey)', 9, 420, 12, 95, 14, 1788220800);
            """,
            in: db
        )

        let editor = TypingApplicationIdentity(
            processKey: "com.example.editor",
            displayName: "Editor",
            processName: "Editor",
            bundleIdentifier: "com.example.editor"
        )
        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { todayDate })
        let schemaVersionBeforeUpgrade = try Self.queryInt64("PRAGMA schema_version;", in: db)

        let concurrentStore = TypingStatsStore(databaseURL: databaseURL, nowProvider: { todayDate })
        async let snapshot = store.loadSnapshot()
        async let concurrentSnapshot = concurrentStore.loadSnapshot()
        let (firstRead, secondRead) = try await (snapshot, concurrentSnapshot)
        #expect(firstRead.today.characterCount == 7)
        #expect(secondRead.today.characterCount == 7)

        try await store.record(TypingStatsWriteBatch(
            characterAggregates: [
                // Same minute as seeded row -> ActiveMinuteBuckets stays 1, ActiveSeconds becomes 2.
                TypingCharacterAggregate(
                    secondStart: todaySecond + 20,
                    localDate: todayKey,
                    application: editor,
                    count: 9
                ),
                // Next minute -> ActiveMinuteBuckets becomes 2, ActiveSeconds becomes 3.
                TypingCharacterAggregate(
                    secondStart: todaySecond + 60,
                    localDate: todayKey,
                    application: editor,
                    count: 4
                ),
            ],
            keyAggregates: []
        ))

        #expect(try Self.queryInt64("PRAGMA user_version;", in: db) == 2)
        let schemaVersionAfterUpgrade = try Self.queryInt64("PRAGMA schema_version;", in: db)
        #expect(schemaVersionAfterUpgrade > schemaVersionBeforeUpgrade)

        for table in ["DayStat", "AppDayStat", "HourDayStat"] {
            let metricsSQL = """
            SELECT CharacterCount, ActiveMinuteBuckets, ActiveSeconds, PeakCPS
            FROM \(table) WHERE LocalDate = ?1;
            """
            let historicMetrics = try Self.queryAggregateRow(metricsSQL, textArg: historicKey, in: db)
            #expect(historicMetrics == [420, 12, 95, 14], "Historical metrics in \(table)")

            let todayMetrics = try Self.queryAggregateRow(metricsSQL, textArg: todayKey, in: db)
            #expect(todayMetrics == [20, 2, 3, 9], "Today's metrics in \(table)")
        }

        // Reopening an already-upgraded v2 database must not execute DDL again.
        let reopenedStore = TypingStatsStore(databaseURL: databaseURL, nowProvider: { todayDate })
        let reopenedSnapshot = try await reopenedStore.loadSnapshot()
        #expect(reopenedSnapshot.today.characterCount == 20)
        let schemaVersionAfterReopen = try Self.queryInt64("PRAGMA schema_version;", in: db)
        #expect(schemaVersionAfterReopen == schemaVersionAfterUpgrade)

        // Corrupted v2 databases missing required tables still fail with incompatibleSchema
        // before attempting any trigger upgrade.
        let corruptURL = directory.appendingPathComponent("corrupt-v2.sqlite3")
        do {
            let corruptDB = try Self.openSQLite(at: corruptURL, create: true)
            defer { sqlite3_close_v2(corruptDB) }
            try Self.execSQL("PRAGMA user_version = 2;", in: corruptDB)
        }
        let corruptStore = TypingStatsStore(databaseURL: corruptURL, nowProvider: { todayDate })
        await #expect(throws: TypingStatsStoreError.incompatibleSchema) {
            _ = try await corruptStore.loadSnapshot()
        }
    }

    @Test
    func failedTriggerUpgradeRestoresOriginalTrigger() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        do {
            let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
            try await store.record(Self.makeBatch(now: now))
        }

        let db = try Self.openSQLite(at: databaseURL)
        defer { sqlite3_close_v2(db) }
        // The replacement sees the expected columns but cannot create an AFTER trigger on a view.
        try Self.execSQL(
            """
            ALTER TABLE CharacterSecondStat RENAME TO RetainedCharacterSecondStat;
            CREATE VIEW CharacterSecondStat AS SELECT * FROM RetainedCharacterSecondStat;
            """,
            in: db
        )
        let triggerQuery = """
        SELECT sql FROM sqlite_master
        WHERE type = 'trigger' AND name = 'TR_CharacterSecondStat_AggregateInsert';
        """
        let originalTrigger = try #require(try Self.queryText(triggerQuery, in: db))
        let originalSchemaVersion = try Self.queryInt64("PRAGMA schema_version;", in: db)

        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { now })
        await #expect(throws: TypingStatsStoreError.queryFailed(
            "cannot create AFTER trigger on view: CharacterSecondStat"
        )) {
            _ = try await store.loadSnapshot()
        }
        #expect(try Self.queryText(triggerQuery, in: db) == originalTrigger)
        #expect(try Self.queryInt64("PRAGMA schema_version;", in: db) == originalSchemaVersion)
        #expect(try Self.queryInt64("PRAGMA user_version;", in: db) == 2)
        #expect(try Self.queryInt64("SELECT CharacterCount FROM DayStat;", in: db) == 7)
    }

    @Test
    func aggregateInsertCostStaysBoundedAsDayGrows() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let databaseURL = directory.appendingPathComponent("typing-stats.sqlite3")

        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = Locale(identifier: "en_US_POSIX")
        calendar.timeZone = .autoupdatingCurrent
        let baseDate = try #require(calendar.date(from: DateComponents(
            year: 2026,
            month: 11,
            day: 28,
            hour: 9,
            minute: 0,
            second: 0
        )))
        let dateKey = TypingStatsStore.dateKey(for: baseDate, calendar: calendar)
        let baseSecond = Int64(baseDate.timeIntervalSince1970)
        let appA = TypingApplicationIdentity(
            processKey: "com.example.alpha",
            displayName: "Alpha",
            processName: "Alpha",
            bundleIdentifier: "com.example.alpha"
        )
        let appB = TypingApplicationIdentity(
            processKey: "com.example.beta",
            displayName: "Beta",
            processName: "Beta",
            bundleIdentifier: "com.example.beta"
        )

        let store = TypingStatsStore(databaseURL: databaseURL, nowProvider: { baseDate })
        // Insert 2,400 distinct seconds (40 minutes) across two apps in one day.
        let batchAggregates: [TypingCharacterAggregate] = (0..<2_400).map { offset in
            TypingCharacterAggregate(
                secondStart: baseSecond + Int64(offset),
                localDate: dateKey,
                application: offset.isMultiple(of: 2) ? appA : appB,
                count: 3
            )
        }
        try await store.record(TypingStatsWriteBatch(
            characterAggregates: batchAggregates,
            keyAggregates: []
        ))

        let snapshot = try await store.loadSnapshot()
        #expect(snapshot.today.characterCount == 7_200)
        #expect(snapshot.today.activeMinuteBuckets == 40)
        #expect(snapshot.today.activeSeconds == 2_400)
        #expect(snapshot.today.peakCPS == 3)

        let db = try Self.openSQLite(at: databaseURL)
        defer { sqlite3_close_v2(db) }
        try Self.assertAggregatesMatchRawTable(in: db)

        // Count VM instructions from the actual INSERT trigger as the same-day history grows.
        let scalingURL = directory.appendingPathComponent("scaling.sqlite3")
        let scalingStore = TypingStatsStore(databaseURL: scalingURL, nowProvider: { baseDate })
        try await scalingStore.record(TypingStatsWriteBatch(
            characterAggregates: Array(batchAggregates.prefix(100)),
            keyAggregates: []
        ))
        let scalingDB = try Self.openSQLite(at: scalingURL)
        defer { sqlite3_close_v2(scalingDB) }

        let vmStepsAt100NewMinute = try Self.measureInsertVMSteps(
            secondStart: baseSecond + 10_000,
            localDate: dateKey,
            localHour: 9,
            appID: 1,
            in: scalingDB
        )
        let vmStepsAt100SameMinute = try Self.measureInsertVMSteps(
            secondStart: baseSecond + 10_001,
            localDate: dateKey,
            localHour: 9,
            appID: 1,
            in: scalingDB
        )

        try await scalingStore.record(TypingStatsWriteBatch(
            characterAggregates: Array(batchAggregates[100..<2_100]),
            keyAggregates: []
        ))

        let vmStepsAt2100NewMinute = try Self.measureInsertVMSteps(
            secondStart: baseSecond + 20_000,
            localDate: dateKey,
            localHour: 9,
            appID: 1,
            in: scalingDB
        )
        let vmStepsAt2100SameMinute = try Self.measureInsertVMSteps(
            secondStart: baseSecond + 20_001,
            localDate: dateKey,
            localHour: 9,
            appID: 1,
            in: scalingDB
        )

        #expect(vmStepsAt2100NewMinute <= vmStepsAt100NewMinute + 50)
        #expect(vmStepsAt2100SameMinute <= vmStepsAt100SameMinute + 50)
    }

    private static func openSQLite(at url: URL, create: Bool = false) throws -> OpaquePointer {
        var handle: OpaquePointer?
        let flags = create
            ? (SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE)
            : SQLITE_OPEN_READWRITE
        let result = sqlite3_open_v2(url.path, &handle, flags, nil)
        guard result == SQLITE_OK, let handle else {
            if let handle { sqlite3_close_v2(handle) }
            throw TypingStatsStoreError.cannotOpen("SQLite \(result)")
        }
        return handle
    }

    private static func execSQL(_ sql: String, in db: OpaquePointer) throws {
        let result = sqlite3_exec(db, sql, nil, nil, nil)
        guard result == SQLITE_OK else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
    }

    private static func queryInt64(_ sql: String, in db: OpaquePointer) throws -> Int64 {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        guard sqlite3_step(stmt) == SQLITE_ROW else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        return sqlite3_column_int64(stmt, 0)
    }

    private static func queryText(_ sql: String, in db: OpaquePointer) throws -> String? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        let stepResult = sqlite3_step(stmt)
        if stepResult == SQLITE_DONE { return nil }
        guard stepResult == SQLITE_ROW else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        guard let cString = sqlite3_column_text(stmt, 0) else { return nil }
        return String(cString: cString)
    }

    private static func queryAggregateRow(
        _ sql: String,
        textArg: String,
        in db: OpaquePointer
    ) throws -> [Int64] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(stmt, 1, textArg, -1, transient)
        guard sqlite3_step(stmt) == SQLITE_ROW else {
            throw TypingStatsStoreError.queryFailed("Expected aggregate row")
        }
        return (0..<4).map { sqlite3_column_int64(stmt, $0) }
    }

    private static func measureInsertVMSteps(
        secondStart: Int64,
        localDate: String,
        localHour: Int64,
        appID: Int64,
        in db: OpaquePointer
    ) throws -> Int32 {
        var stmt: OpaquePointer?
        let sql = """
        INSERT INTO CharacterSecondStat (
            SecondStartUtc, LocalDate, LocalHour, AppId, CharacterCount, UpdatedAtUtc
        ) VALUES (?1, ?2, ?3, ?4, 3, ?1);
        """
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_int64(stmt, 1, secondStart)
        sqlite3_bind_text(stmt, 2, localDate, -1, transient)
        sqlite3_bind_int64(stmt, 3, localHour)
        sqlite3_bind_int64(stmt, 4, appID)
        guard sqlite3_step(stmt) == SQLITE_DONE else {
            throw TypingStatsStoreError.queryFailed(String(cString: sqlite3_errmsg(db)))
        }
        return sqlite3_stmt_status(stmt, SQLITE_STMTSTATUS_VM_STEP, 1)
    }

    private static func assertAggregatesMatchRawTable(in db: OpaquePointer) throws {
        let dayMismatches = try queryInt64(
            """
            WITH Expected AS (
                SELECT LocalDate,
                       SUM(CharacterCount) AS CharacterCount,
                       COUNT(DISTINCT SecondStartUtc / 60) AS ActiveMinuteBuckets,
                       COUNT(DISTINCT SecondStartUtc) AS ActiveSeconds,
                       (SELECT MAX(PerSec) FROM (
                           SELECT SUM(CharacterCount) AS PerSec
                           FROM CharacterSecondStat s2
                           WHERE s2.LocalDate = s.LocalDate
                           GROUP BY s2.SecondStartUtc
                       )) AS PeakCPS
                FROM CharacterSecondStat s
                GROUP BY LocalDate
            )
            SELECT (
                SELECT COUNT(*) FROM Expected e
                LEFT JOIN DayStat d ON d.LocalDate = e.LocalDate
                WHERE d.LocalDate IS NULL
                   OR d.CharacterCount <> e.CharacterCount
                   OR d.ActiveMinuteBuckets <> e.ActiveMinuteBuckets
                   OR d.ActiveSeconds <> e.ActiveSeconds
                   OR d.PeakCPS <> e.PeakCPS
            ) + (
                SELECT COUNT(*) FROM DayStat d
                LEFT JOIN Expected e ON e.LocalDate = d.LocalDate
                WHERE e.LocalDate IS NULL
            );
            """,
            in: db
        )
        #expect(dayMismatches == 0)

        let appDayMismatches = try queryInt64(
            """
            WITH Expected AS (
                SELECT LocalDate,
                       AppId,
                       SUM(CharacterCount) AS CharacterCount,
                       COUNT(DISTINCT SecondStartUtc / 60) AS ActiveMinuteBuckets,
                       COUNT(DISTINCT SecondStartUtc) AS ActiveSeconds,
                       MAX(CharacterCount) AS PeakCPS
                FROM CharacterSecondStat
                GROUP BY LocalDate, AppId
            )
            SELECT (
                SELECT COUNT(*) FROM Expected e
                LEFT JOIN AppDayStat a ON a.LocalDate = e.LocalDate AND a.AppId = e.AppId
                WHERE a.LocalDate IS NULL
                   OR a.CharacterCount <> e.CharacterCount
                   OR a.ActiveMinuteBuckets <> e.ActiveMinuteBuckets
                   OR a.ActiveSeconds <> e.ActiveSeconds
                   OR a.PeakCPS <> e.PeakCPS
            ) + (
                SELECT COUNT(*) FROM AppDayStat a
                LEFT JOIN Expected e ON e.LocalDate = a.LocalDate AND e.AppId = a.AppId
                WHERE e.LocalDate IS NULL
            );
            """,
            in: db
        )
        #expect(appDayMismatches == 0)

        let hourDayMismatches = try queryInt64(
            """
            WITH Expected AS (
                SELECT LocalDate,
                       LocalHour,
                       SUM(CharacterCount) AS CharacterCount,
                       COUNT(DISTINCT SecondStartUtc / 60) AS ActiveMinuteBuckets,
                       COUNT(DISTINCT SecondStartUtc) AS ActiveSeconds,
                       (SELECT MAX(PerSec) FROM (
                           SELECT SUM(CharacterCount) AS PerSec
                           FROM CharacterSecondStat s2
                           WHERE s2.LocalDate = s.LocalDate
                             AND s2.LocalHour = s.LocalHour
                           GROUP BY s2.SecondStartUtc
                       )) AS PeakCPS
                FROM CharacterSecondStat s
                GROUP BY LocalDate, LocalHour
            )
            SELECT (
                SELECT COUNT(*) FROM Expected e
                LEFT JOIN HourDayStat h ON h.LocalDate = e.LocalDate AND h.LocalHour = e.LocalHour
                WHERE h.LocalDate IS NULL
                   OR h.CharacterCount <> e.CharacterCount
                   OR h.ActiveMinuteBuckets <> e.ActiveMinuteBuckets
                   OR h.ActiveSeconds <> e.ActiveSeconds
                   OR h.PeakCPS <> e.PeakCPS
            ) + (
                SELECT COUNT(*) FROM HourDayStat h
                LEFT JOIN Expected e ON e.LocalDate = h.LocalDate AND e.LocalHour = h.LocalHour
                WHERE e.LocalDate IS NULL
            );
            """,
            in: db
        )
        #expect(hourDayMismatches == 0)
    }
}
