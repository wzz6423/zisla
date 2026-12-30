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
        }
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
            #expect(BrowserPlaybackRateSupport.appleScript(for: bundleID, rate: 1.5) == nil)
        }
    }

    @Test
    func playbackRateValidatorAndFormatterHandlePresetAndCustomRates() {
        for expected in BrowserPlaybackRate.allCases {
            #expect(BrowserPlaybackRateSupport.validatedRate(expected.rawValue) == expected)
            #expect(BrowserPlaybackRateSupport.adapterArguments(for: expected.rawValue) == ["speed", expected.adapterArgument])
            #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: expected.rawValue) == expected.displayLabel)
        }
        #expect(BrowserPlaybackRateSupport.validatedRate(1.2504) == .x1_25)
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: 1.75) == "1.75x")
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: 1.333) == "1.33x")
        #expect(BrowserPlaybackRateSupport.formatDisplayLabel(for: .nan) == "1x")

        let invalid: [Double] = [.nan, .infinity, -.infinity, 0, -1, 0.5, 1.1, 1.75, 2.5, 100]
        for value in invalid {
            #expect(BrowserPlaybackRateSupport.validatedRate(value) == nil)
            #expect(BrowserPlaybackRateSupport.adapterArguments(for: value) == nil)
            #expect(BrowserPlaybackRateSupport.appleScript(for: "com.google.Chrome", rate: value) == nil)
        }
    }

    @Test
    func staticAppleScriptTargetsUniquePlayingTabWithoutMutatingFrontTabBlindly() throws {
        let safari = try #require(BrowserPlaybackRateSupport.appleScript(for: "com.apple.Safari", rate: 1.5))
        #expect(safari.contains("application id \"com.apple.Safari\""))
        #expect(safari.contains("repeat with w in windows"))
        #expect(safari.contains("repeat with t in tabs of w"))
        #expect(safari.contains("if totalPlaying is 1 and targetTab is not missing value then"))
        #expect(safari.contains("vs[0].playbackRate=1.5"))
        #expect(!safari.contains("current tab of front window"))

        let chrome = try #require(BrowserPlaybackRateSupport.appleScript(for: "com.google.Chrome", rate: 2.0))
        #expect(chrome.contains("application id \"com.google.Chrome\""))
        #expect(chrome.contains("repeat with w in windows"))
        #expect(chrome.contains("repeat with t in tabs of w"))
        #expect(chrome.contains("if totalPlaying is 1 and targetTab is not missing value then"))
        #expect(chrome.contains("vs[0].playbackRate=2"))
        #expect(!chrome.contains("active tab of front window"))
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
    func browserPlaybackRateVerifiesAdapterExitAndReportedRateBeforeFallback() async {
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
        let scriptBox = RecordedScriptsBox()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true,
            appleScriptRunner: { script in
                scriptBox.append(script)
                return true
            }
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(await !service.setPlaybackRate(1.33))
        #expect(adapter.recordedSequences.isEmpty)
        #expect(scriptBox.scripts.isEmpty)

        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.5)
        #expect(await service.setPlaybackRate(1.5))
        #expect(adapter.recordedSequences == [[["speed", "1.5"]]])
        #expect(service.snapshot?.playbackRate == 1.5)
        #expect(scriptBox.scripts.isEmpty)

        // Exit 0 without the browser actually reporting the new rate must not be treated as success.
        adapter.fetchedPayload = MediaRemoteAdapterPayload(playbackRate: 1.0)
        #expect(await !service.setPlaybackRate(2.0))
        #expect(scriptBox.scripts.isEmpty)

        // With explicit fallback enabled, an unapplied adapter command falls back to static AppleScript.
        #expect(await service.setPlaybackRate(2.0, allowAppleScriptFallback: true))
        #expect(scriptBox.scripts.count == 1)
        #expect(scriptBox.scripts[0].contains("vs[0].playbackRate=2"))
        #expect(service.snapshot?.playbackRate == 2.0)

        adapter.nextSequenceResult = false
        service.browserAppleScriptFallbackEnabled = true
        #expect(await service.setPlaybackRate(0.75))
        #expect(scriptBox.scripts.count == 2)
        #expect(scriptBox.scripts[1].contains("vs[0].playbackRate=0.75"))
        #expect(service.snapshot?.playbackRate == 0.75)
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
        let scriptBox = RecordedScriptsBox()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: initial,
            adapterClient: adapter,
            usesAdapter: true,
            appleScriptRunner: { script in
                scriptBox.append(script)
                return true
            }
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
        adapter.nextSequenceResult = false

        #expect(await !service.setPlaybackRate(1.5, allowAppleScriptFallback: true))
        #expect(scriptBox.scripts.isEmpty)
        #expect(service.snapshot?.title == "Video 2")
        #expect(service.snapshot?.playbackRate == 1.0)
    }

    @Test @MainActor
    func browserPlaybackRateRejectsNonBrowserSourcesEvenWithAppleScriptFallback() async {
        let music = NowPlayingSnapshot(
            title: "Song",
            artist: "Singer",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 5,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.Music",
            supportsControls: true
        )
        let adapter = MockMediaRemoteAdapter()
        let scriptBox = RecordedScriptsBox()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: music,
            adapterClient: adapter,
            usesAdapter: true,
            appleScriptRunner: { script in
                scriptBox.append(script)
                return true
            }
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        #expect(await !service.setPlaybackRate(1.25, allowAppleScriptFallback: true))
        #expect(adapter.recordedSequences.isEmpty)
        #expect(scriptBox.scripts.isEmpty)
    }
}

@MainActor
private final class MockMediaRemoteAdapter: MediaRemoteAdapterControlling {
    var isListening = false
    var nextSequenceResult = true
    var fetchedPayload: MediaRemoteAdapterPayload?
    var beforeSequenceCompletion: (() -> Void)?
    var recordedSequences: [[[String]]] = []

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
        completion(fetchedPayload)
        return true
    }

    func runSequence(
        _ commands: [[String]],
        completion: @escaping @MainActor (Bool) -> Void
    ) -> Bool {
        recordedSequences.append(commands)
        beforeSequenceCompletion?()
        beforeSequenceCompletion = nil
        completion(nextSequenceResult)
        return true
    }
}

private final class RecordedScriptsBox: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: [String] = []

    var scripts: [String] {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func append(_ script: String) {
        lock.lock()
        storage.append(script)
        lock.unlock()
    }
}
