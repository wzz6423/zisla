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
    func playbackRateValidatorAcceptsOnlyWhitelistedFiniteRates() {
        for expected in BrowserPlaybackRate.allCases {
            #expect(BrowserPlaybackRateSupport.validatedRate(expected.rawValue) == expected)
            #expect(BrowserPlaybackRateSupport.adapterArguments(for: expected.rawValue) == ["speed", expected.adapterArgument])
        }
        #expect(BrowserPlaybackRateSupport.validatedRate(1.2504) == .x1_25)

        let invalid: [Double] = [.nan, .infinity, -.infinity, 0, -1, 0.5, 1.1, 1.75, 2.5, 100]
        for value in invalid {
            #expect(BrowserPlaybackRateSupport.validatedRate(value) == nil)
            #expect(BrowserPlaybackRateSupport.adapterArguments(for: value) == nil)
            #expect(BrowserPlaybackRateSupport.appleScript(for: "com.google.Chrome", rate: value) == nil)
        }
    }

    @Test
    func staticAppleScriptUsesBrowserSpecificAPIWithoutUntrustedInterpolation() throws {
        let safari = try #require(BrowserPlaybackRateSupport.appleScript(for: "com.apple.Safari", rate: 1.5))
        #expect(safari.contains("application id \"com.apple.Safari\""))
        #expect(safari.contains("do JavaScript"))
        #expect(safari.contains("v.playbackRate=1.5"))

        let chrome = try #require(BrowserPlaybackRateSupport.appleScript(for: "com.google.Chrome", rate: 2.0))
        #expect(chrome.contains("application id \"com.google.Chrome\""))
        #expect(chrome.contains("execute active tab of front window javascript"))
        #expect(chrome.contains("v.playbackRate=2"))
    }

    @Test @MainActor
    func shuffleAndRepeatStatesParseAndSendAdapterCommands() throws {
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
        #expect(adapter.recordedCommands.last == ["shuffle", "3"])
        #expect(service.snapshot?.shuffleMode == .items)

        #expect(service.toggleShuffle())
        #expect(adapter.recordedCommands.last == ["shuffle", "1"])
        #expect(service.snapshot?.shuffleMode == .off)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedCommands.last == ["repeat", "3"])
        #expect(service.snapshot?.repeatMode == .all)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedCommands.last == ["repeat", "2"])
        #expect(service.snapshot?.repeatMode == .one)

        #expect(service.cycleRepeatMode())
        #expect(adapter.recordedCommands.last == ["repeat", "1"])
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
        #expect(adapter.recordedCommands.isEmpty)
    }

    @Test @MainActor
    func browserPlaybackRateUsesAdapterAndGatesAppleScriptFallbackExplicitly() {
        let snapshot = NowPlayingSnapshot(
            title: "Video",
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
        let serviceWithAdapter = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: snapshot,
            adapterClient: adapter,
            usesAdapter: true,
            appleScriptRunner: { script in
                scriptBox.append(script)
                return true
            }
        )
        defer { serviceWithAdapter.stop() }
        serviceWithAdapter.resolveSnapshot(from: [])

        #expect(!serviceWithAdapter.setPlaybackRate(1.33))
        #expect(adapter.recordedCommands.isEmpty)
        #expect(scriptBox.scripts.isEmpty)

        #expect(serviceWithAdapter.setPlaybackRate(1.5))
        #expect(adapter.recordedCommands == [["speed", "1.5"]])
        #expect(serviceWithAdapter.snapshot?.playbackRate == 1.5)
        #expect(scriptBox.scripts.isEmpty)

        adapter.nextRunResult = false
        #expect(!serviceWithAdapter.setPlaybackRate(2.0))
        #expect(scriptBox.scripts.isEmpty)

        #expect(serviceWithAdapter.setPlaybackRate(2.0, allowAppleScriptFallback: true))
        #expect(scriptBox.scripts.count == 1)
        #expect(scriptBox.scripts[0].contains("v.playbackRate=2"))
        #expect(serviceWithAdapter.snapshot?.playbackRate == 2.0)

        serviceWithAdapter.browserAppleScriptFallbackEnabled = true
        #expect(serviceWithAdapter.setPlaybackRate(0.75))
        #expect(scriptBox.scripts.count == 2)
        #expect(scriptBox.scripts[1].contains("v.playbackRate=0.75"))
        #expect(serviceWithAdapter.snapshot?.playbackRate == 0.75)
    }

    @Test @MainActor
    func browserPlaybackRateRejectsNonBrowserSourcesEvenWithAppleScriptFallback() {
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

        #expect(!service.setPlaybackRate(1.25, allowAppleScriptFallback: true))
        #expect(adapter.recordedCommands.isEmpty)
        #expect(scriptBox.scripts.isEmpty)
    }
}

@MainActor
private final class MockMediaRemoteAdapter: MediaRemoteAdapterControlling {
    var isListening = false
    var nextRunResult = true
    var recordedCommands: [[String]] = []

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

    func run(_ arguments: [String]) -> Bool {
        recordedCommands.append(arguments)
        return nextRunResult
    }

    func fetchNowPlayingInfo(
        completion _: @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void
    ) -> Bool {
        false
    }

    func runSequence(
        _ commands: [[String]],
        completion: @escaping @MainActor (Bool) -> Void
    ) -> Bool {
        recordedCommands.append(contentsOf: commands)
        completion(nextRunResult)
        return nextRunResult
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
