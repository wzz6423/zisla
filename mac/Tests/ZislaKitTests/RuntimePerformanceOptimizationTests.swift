import Combine
import Foundation
import Testing
@testable import ZislaKit

@Suite("Runtime Performance Optimizations")
struct RuntimePerformanceOptimizationTests {
    @MainActor
    @Test("BatteryMonitor skips redundant objectWillChange emissions and sets timer tolerance")
    func batteryMonitorDeduplicatesAndSetsTolerance() {
        let suiteName = "zisla.perf.battery.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var current = BatterySnapshot(
            level: 0.72,
            isCharging: false,
            isPluggedIn: false,
            isCharged: false,
            timeRemainingMinutes: 180
        )
        var capturedTimers: [Timer] = []
        let monitor = BatteryMonitor(
            defaults: defaults,
            now: { Date(timeIntervalSince1970: 1_000) },
            notificationCenter: NotificationCenter(),
            snapshotProvider: { current },
            runLoopSourceFactory: { _ in nil },
            workspaceNotificationCenter: NotificationCenter(),
            timerFactory: { interval, block in
                let timer = Timer(timeInterval: interval, repeats: true, block: block)
                capturedTimers.append(timer)
                return timer
            }
        )
        defer { monitor.stop() }

        var changeCount = 0
        let cancellable = monitor.objectWillChange.sink { changeCount += 1 }
        defer { cancellable.cancel() }

        monitor.start()
        let countAfterStart = changeCount
        #expect(countAfterStart >= 1)
        #expect(capturedTimers.count == 1)
        #expect(capturedTimers[0].tolerance > 0)

        monitor.refresh()
        #expect(changeCount == countAfterStart, "Unchanged battery snapshots must not emit objectWillChange")

        current = BatterySnapshot(
            level: 0.71,
            isCharging: false,
            isPluggedIn: false,
            isCharged: false,
            timeRemainingMinutes: 175
        )
        monitor.refresh()
        #expect(changeCount == countAfterStart + 1)
    }

    @MainActor
    @Test("SignificantEnergyMonitor skips redundant objectWillChange emissions when state is unchanged")
    func significantEnergyMonitorDeduplicatesUnchangedState() async {
        let process = SignificantEnergyProcess(
            bundleIdentifier: "com.example.worker",
            responsibleBundleIdentifier: "com.example.worker",
            displayName: "Worker"
        )
        let monitor = SignificantEnergyMonitor(
            reader: { [process] },
            refreshEvents: Empty<Date, Never>().eraseToAnyPublisher()
        )

        var changeCount = 0
        let cancellable = monitor.objectWillChange.sink { changeCount += 1 }
        defer { cancellable.cancel() }

        await monitor.refresh().value
        let countAfterFirstLoad = changeCount
        #expect(monitor.state == SignificantEnergyState.available([process]))

        await monitor.refresh().value
        #expect(changeCount == countAfterFirstLoad, "Identical energy results must not emit objectWillChange")
    }

    @Test("NowPlayingSnapshot.hasActiveTimedLyrics requires active playback with timed lyric lines")
    func activeTimedLyricsGate() {
        let timedLyrics = SyncedLyrics(lines: [.init(time: 0, text: "Line 1")])
        let playingWithLyrics = NowPlayingSnapshot(
            title: "Track", artist: "Artist", album: nil, artworkData: nil,
            duration: 180, elapsedTime: 10, isPlaying: true, isVideo: false, lyrics: timedLyrics
        )
        #expect(playingWithLyrics.hasActiveTimedLyrics)

        var paused = playingWithLyrics
        paused.isPlaying = false
        #expect(!paused.hasActiveTimedLyrics)

        var videoWithLyrics = playingWithLyrics
        videoWithLyrics.isVideo = true
        #expect(videoWithLyrics.hasActiveTimedLyrics)

        var videoWithoutLyrics = videoWithLyrics
        videoWithoutLyrics.lyrics = nil
        #expect(!videoWithoutLyrics.hasActiveTimedLyrics)

        var noLyrics = playingWithLyrics
        noLyrics.lyrics = nil
        #expect(!noLyrics.hasActiveTimedLyrics)

        var emptyLyrics = playingWithLyrics
        emptyLyrics.lyrics = SyncedLyrics(lines: [])
        #expect(!emptyLyrics.hasActiveTimedLyrics)
    }
}
