import Foundation
import Testing
@testable import ZislaKit

struct MediaPolishTests {
    @Test
    func supportedBrowserDetectionMatchesExactWhitelistOnly() {
        let supported = [
            "com.apple.Safari",
            "com.google.Chrome",
            "com.microsoft.edgemac",
            "com.brave.Browser",
            "company.thebrowser.Browser",
            "com.vivaldi.Vivaldi",
        ]
        for bundleID in supported {
            #expect(BrowserPlaybackRateSupport.isSupportedBrowser(bundleIdentifier: bundleID))
            #expect(BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: bundleID))
        }
        let knownApps = [
            "com.apple.podcasts",
            "com.apple.QuickTimePlayerX",
            "com.colliderli.iina",
        ]
        for bundleID in knownApps {
            #expect(!BrowserPlaybackRateSupport.isSupportedBrowser(bundleIdentifier: bundleID))
            #expect(BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: bundleID))
        }
        #expect(BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: "com.example.player", isVideo: true))
        #expect(BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: "com.example.player", reportedRate: 1.5))
        #expect(!BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: "com.example.player", reportedRate: 1.0))

        let unsupported: [String?] = [
            nil,
            "",
            "com.apple.Music",
            "com.spotify.client",
            "com.google.Chrome\"; do shell script \"id",
            "com.apple.Safari.evil",
        ]
        for bundleID in unsupported {
            #expect(!BrowserPlaybackRateSupport.isSupportedBrowser(bundleIdentifier: bundleID))
            #expect(!BrowserPlaybackRateSupport.supportsPlaybackRateControl(for: bundleID))
        }
    }

    @Test
    func playbackRateValidatorAndFormatterHandlePresetAndCustomRates() {
        #expect(BrowserPlaybackRate.adapterSupportedCases == [.x1, .x2])
        for expected in BrowserPlaybackRate.allCases {
            #expect(BrowserPlaybackRateSupport.validatedRate(expected.rawValue) == expected)
            #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: expected.rawValue) == expected.displayLabel)
            if BrowserPlaybackRate.adapterSupportedCases.contains(expected) {
                #expect(BrowserPlaybackRateSupport.adapterArguments(for: expected.rawValue) == ["speed", expected.adapterArgument])
            } else {
                #expect(BrowserPlaybackRateSupport.adapterArguments(for: expected.rawValue) == nil)
            }
        }
        #expect(BrowserPlaybackRateSupport.validatedRate(1.2504) == .x1_25)
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: 1.75) == "1.75x")
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: 1.333) == "1.33x")
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: .nan) == "1x")

        let invalid: [Double] = [.nan, .infinity, -.infinity, 0, -1, 0.5, 1.1, 1.75, 2.5, 100]
        for value in invalid {
            #expect(BrowserPlaybackRateSupport.validatedRate(value) == nil)
            #expect(BrowserPlaybackRateSupport.adapterArguments(for: value) == nil)
        }
    }

    @Test
    func elapsedTimeScalesByReportedPlaybackRate() {
        let start = Date(timeIntervalSince1970: 1_000)
        let snapshot = NowPlayingSnapshot(
            title: "Video",
            artist: "Channel",
            album: nil,
            artworkData: nil,
            duration: 120,
            elapsedTime: 10,
            timestamp: start,
            isPlaying: true,
            isVideo: true,
            playbackRate: 2.0
        )
        #expect(snapshot.elapsedTime(at: start.addingTimeInterval(5)) == 20)

        var invalidRate = snapshot
        invalidRate.playbackRate = .nan
        #expect(invalidRate.elapsedTime(at: start.addingTimeInterval(5)) == 15)
    }

    @Test @MainActor
    func shuffleAndRepeatStatesParseAndQueueSerializedAdapterCommands() throws {
        let payload = MediaRemoteAdapterPayload(
            title: "Track A",
            artist: "Artist",
            playing: true,
            playbackRate: 1.25,
            bundleIdentifier: "com.apple.Music",
            repeatMode: 1,
            shuffleMode: 1
        )
        let snapshot = try #require(NowPlayingService.parseAdapter(payload))
        #expect(snapshot.repeatMode == .off)
        #expect(snapshot.shuffleMode == .off)
        #expect(snapshot.playbackRate == 1.25)

        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(service.toggleShuffle())
        #expect(adapter.recordedSequences.last == [["shuffle", "3"]])
        #expect(service.snapshot?.shuffleMode == .items)

        #expect(service.toggleShuffle())
        #expect(adapter.recordedSequences.last == [["shuffle", "1"]])
        #expect(service.snapshot?.shuffleMode == .off)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedSequences.last == [["repeat", "3"]])
        #expect(service.snapshot?.repeatMode == .all)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedSequences.last == [["repeat", "2"]])
        #expect(service.snapshot?.repeatMode == .one)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedSequences.last == [["repeat", "1"]])
        #expect(service.snapshot?.repeatMode == .off)
    }

    @Test @MainActor
    func unsupportedShuffleAndRepeatFieldsFailClosedWithoutCommands() {
        let snapshot = NowPlayingSnapshot(
            title: "Stream",
            artist: "Station",
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            sourceBundleIdentifier: "com.example.radio",
            supportsControls: true,
            playbackMode: nil,
            repeatMode: nil,
            shuffleMode: nil
        )
        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(!service.toggleShuffle())
        #expect(!service.cycleRepeatMode())
        #expect(adapter.recordedSequences.isEmpty)
    }

    @Test @MainActor
    func browserPlaybackRateVerifiesAdapterExitAndReportedRate() async {
        let snapshot = NowPlayingSnapshot(
            title: "Video",
            artist: "Channel",
            album: nil,
            artworkData: nil,
            duration: 120,
            elapsedTime: 10,
            timestamp: .now,
            isPlaying: true,
            isVideo: true,
            sourceBundleIdentifier: "com.google.Chrome",
            supportsControls: true,
            playbackRate: 1.0
        )

        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(service.availablePlaybackRates == [.x1, .x2])

        // Adapter only accepts integer speeds; fractional presets and arbitrary floats are rejected before invoking the adapter.
        for unsupported in [0.75, 1.25, 1.33, 1.5] {
            #expect(await !service.setPlaybackRate(unsupported))
        }
        #expect(adapter.recordedSequences.isEmpty)

        // Every rate exposed on the adapter path must succeed against the integer-only adapter contract.
        for preset in service.availablePlaybackRates.reversed() {
            adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: preset.rawValue)
            #expect(await service.setPlaybackRate(preset.rawValue))
            #expect(adapter.recordedSequences.last == [["speed", preset.adapterArgument]])
            #expect(service.snapshot?.playbackRate == preset.rawValue)
        }

        // Exit 0 without the browser actually reporting the new rate must not be treated as success.
        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.0)
        #expect(await !service.setPlaybackRate(2.0))
        #expect(service.snapshot?.playbackRate == 1.0)

        adapter.nextSequenceResult = false
        #expect(await !service.setPlaybackRate(2.0))
        #expect(service.snapshot?.playbackRate == 1.0)
    }

    @Test @MainActor
    func overlappingPlaybackRateSelectionsDoNotFailSupersededRequestOrClobberNewerRate() async {
        let snapshot = NowPlayingSnapshot(
            title: "Lecture",
            artist: "Channel",
            album: nil,
            artworkData: nil,
            duration: 600,
            elapsedTime: 30,
            timestamp: .now,
            isPlaying: true,
            isVideo: true,
            sourceBundleIdentifier: "com.google.Chrome",
            supportsControls: true,
            playbackRate: 1.0
        )

        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        // Case 1: first request succeeds on `speed 2` and suspends during `get` readback;
        // second request sets `1x` before the first readback finishes.
        adapter.deferNextFetch = true
        let firstTask = Task { await service.setPlaybackRate(2.0) }
        while adapter.deferredFetches.isEmpty {
            await Task.yield()
        }

        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.0)
        let secondApplied = await service.setPlaybackRate(1.0)
        #expect(secondApplied)
        #expect(service.snapshot?.playbackRate == 1.0)

        // First readback now observes 1.0 (from the newer request); it must NOT report a false unsupported-player failure.
        adapter.completeNextDeferredFetch(with: MediaRemoteAdapterPayload(playbackRate: 1.0))
        #expect(await firstTask.value)
        #expect(service.snapshot?.playbackRate == 1.0)

        // Case 2: stale readback returning 2.0 after a newer 1.0 selection must not clobber the newer rate.
        adapter.deferNextFetch = true
        let staleTask = Task { await service.setPlaybackRate(2.0) }
        while adapter.deferredFetches.isEmpty {
            await Task.yield()
        }
        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.0)
        #expect(await service.setPlaybackRate(1.0))
        adapter.completeNextDeferredFetch(with: MediaRemoteAdapterPayload(playbackRate: 2.0))
        #expect(await staleTask.value)
        #expect(service.snapshot?.playbackRate == 1.0)

        // Case 3: first request is still running `speed 2` when second request supersedes it.
        adapter.deferNextSequence = true
        let inFlightTask = Task { await service.setPlaybackRate(2.0) }
        while adapter.deferredSequences.isEmpty {
            await Task.yield()
        }
        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.0)
        #expect(await service.setPlaybackRate(1.0))
        let fetchCountBeforeResume = adapter.fetchCount
        adapter.completeNextDeferredSequence(with: true)
        #expect(await inFlightTask.value)
        #expect(adapter.fetchCount == fetchCountBeforeResume)
        #expect(service.snapshot?.playbackRate == 1.0)
    }

    @Test @MainActor
    func directMediaRemotePlaybackRateSendsCommand19WithOptionKey() async {
        RecordedDirectCommand.reset()
        RecordedDirectCommand.nextResult = true
        let podcast = NowPlayingSnapshot(
            title: "Episode 1",
            artist: "Show",
            album: nil,
            artworkData: nil,
            duration: 1_800,
            elapsedTime: 120,
            timestamp: .now,
            isPlaying: true,
            isVideo: false,
            sourceBundleIdentifier: "com.apple.podcasts",
            supportsControls: true,
            playbackRate: 1.0
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: podcast,
            sendCommand: { command, options in
                RecordedDirectCommand.record(command: command, options: options)
            },
            usesAdapter: false
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(service.availablePlaybackRates == BrowserPlaybackRate.allCases)
        #expect(await service.setPlaybackRate(1.25))
        #expect(RecordedDirectCommand.calls.count == 1)
        #expect(RecordedDirectCommand.calls[0].command == 19)
        #expect(RecordedDirectCommand.calls[0].rate == 1.25)
        #expect(service.snapshot?.playbackRate == 1.25)

        RecordedDirectCommand.nextResult = false
        #expect(await !service.setPlaybackRate(2.0))
        #expect(RecordedDirectCommand.calls.count == 2)
        #expect(service.snapshot?.playbackRate == 1.25)
    }

    @Test @MainActor
    func browserPlaybackRateAbortsIfTrackChangesDuringAsyncCommand() async {
        let initial = NowPlayingSnapshot(
            title: "Video 1",
            artist: "Channel",
            album: nil,
            artworkData: nil,
            duration: 120,
            elapsedTime: 10,
            isPlaying: true,
            isVideo: true,
            sourceBundleIdentifier: "com.google.Chrome",
            supportsControls: true,
            playbackRate: 1.0
        )
        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: initial,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        adapter.beforeSequenceCompletion = {
            service.publishSnapshot(NowPlayingSnapshot(
                title: "Video 2",
                artist: "Other",
                album: nil,
                artworkData: nil,
                duration: 60,
                elapsedTime: 0,
                isPlaying: true,
                isVideo: true,
                sourceBundleIdentifier: "com.google.Chrome",
                supportsControls: true,
                playbackRate: 1.0
            ))
        }
        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 2.0)

        #expect(await !service.setPlaybackRate(2.0))
        #expect(service.snapshot?.title == "Video 2")
        #expect(service.snapshot?.playbackRate == 1.0)
    }

    @Test @MainActor
    func playbackRateRejectsUnsupportedSources() async {
        let music = NowPlayingSnapshot(
            title: "Song",
            artist: "Singer",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 5,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.Music",
            supportsControls: true,
            playbackRate: 1.0
        )
        let adapter = MockMediaRemoteAdapter()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: music,
            adapterClient: adapter,
            usesAdapter: true
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(await !service.setPlaybackRate(1.25))
        #expect(adapter.recordedSequences.isEmpty)
    }
}

@MainActor
private final class MockMediaRemoteAdapter: MediaRemoteAdapterControlling {
    var isListening = false
    var nextSequenceResult = true
    var fetchedPayload: MediaRemoteAdapterPayload?
    var beforeSequenceCompletion: (() -> Void)?
    var recordedSequences: [[[String]]] = []
    var deferNextFetch = false
    var deferredFetches: [@MainActor (MediaRemoteAdapterPayload?) -> Void] = []
    var deferNextSequence = false
    var deferredSequences: [@MainActor (Bool) -> Void] = []
    var fetchCount = 0

    func start(
        onEvent _: @escaping @MainActor (MediaRemoteAdapterEvent) -> Void,
        onTermination _: @escaping @MainActor () -> Void
    ) -> Bool {
        isListening = true
        return true
    }

    func stop() {
        isListening = false
    }

    func run(_: [String]) -> Bool {
        false
    }

    func fetchNowPlayingInfo(
        completion: @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void
    ) -> Bool {
        fetchCount += 1
        if deferNextFetch {
            deferNextFetch = false
            deferredFetches.append(completion)
            return true
        }
        completion(fetchedPayload)
        return true
    }

    func fetchNowPlayingInfo(
        bundleIdentifier _: String,
        completion _: @escaping @MainActor ([MediaRemoteAdapterPayload]) -> Void
    ) -> Bool {
        false
    }

    func completeNextDeferredFetch(with payload: MediaRemoteAdapterPayload?) {
        guard !deferredFetches.isEmpty else { return }
        let completion = deferredFetches.removeFirst()
        completion(payload)
    }

    func completeNextDeferredSequence(with succeeded: Bool) {
        guard !deferredSequences.isEmpty else { return }
        let completion = deferredSequences.removeFirst()
        completion(succeeded)
    }

    func runSequence(
        _ commands: [[String]],
        completion: @escaping @MainActor (Bool) -> Void
    ) -> Bool {
        recordedSequences.append(commands)
        // Mirror MediaRemoteAdapter's `adapter_speed(int)` parser: reject any non-integer speed argument.
        for arguments in commands where arguments.first == "speed" {
            guard arguments.count == 2,
                  let speed = Int(arguments[1]),
                  speed >= 0
            else {
                completion(false)
                return true
            }
        }
        if deferNextSequence {
            deferNextSequence = false
            deferredSequences.append(completion)
            return true
        }
        beforeSequenceCompletion?()
        beforeSequenceCompletion = nil
        completion(nextSequenceResult)
        return true
    }
}

private enum RecordedDirectCommand {
    struct Entry: Equatable {
        let command: Int
        let rate: Double?
    }

    nonisolated(unsafe) static var nextResult = true
    nonisolated(unsafe) static var calls: [Entry] = []

    static func reset() {
        nextResult = true
        calls.removeAll()
    }

    static func record(command: Int, options: NSDictionary?) -> Bool {
        let rate = options?["kMRMediaRemoteOptionPlaybackRate"] as? Double
        calls.append(Entry(command: command, rate: rate))
        return nextResult
    }
}
