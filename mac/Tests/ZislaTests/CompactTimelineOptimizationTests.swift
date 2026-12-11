import AppKit
import Foundation
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@Suite("Compact Timeline Optimizations")
struct CompactTimelineOptimizationTests {
    @MainActor
    @Test("CompactStatusBarView uses 2Hz for playback progress only and 30Hz only for active timed lyrics")
    func compactTimelineIntervalAdaptsToContent() {
        let suiteName = "zisla.perf.compact.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let settingsStore = FeatureSettingsStore(defaults: defaults)
        settingsStore.settings.islandLayoutStyle = .pill
        settingsStore.settings.mediaCompactStyle = .detailed
        settingsStore.settings.mediaShowLyricsAndInfo = true
        settingsStore.settings.collapsedProgressGlowEnabled = true

        let state = SideNoticeDisplayState()
        state.placementMode = .custom
        state.islandLayoutStyle = .pill

        let queue = SideNoticeQueue()
        queue.enqueue(IslandNotice(id: "media-active-left", title: "Track"), expiresAfter: nil)

        let media = NowPlayingService()
        let now = Date(timeIntervalSince1970: 500)
        media.publishSnapshot(NowPlayingSnapshot(
            title: "Track", artist: "Artist", album: nil, artworkData: nil,
            duration: 180, elapsedTime: 30, timestamp: now, isPlaying: true, isVideo: false, lyrics: nil
        ))

        let view = CompactStatusBarView(
            queue: queue,
            displayState: state,
            media: media,
            browserDownloads: BrowserDownloadMonitor(),
            settingsStore: settingsStore,
            resultSweep: AIResultSweepController(),
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            onStatusHidden: {}
        )

        #expect(!view.pausesCompactTimeline)
        #expect(view.compactTimelineInterval == 0.5)

        settingsStore.settings.collapsedProgressGlowEnabled = false
        #expect(view.pausesCompactTimeline, "Audio without timed lyrics should pause the compact timeline when progress glow is off")

        media.publishSnapshot(NowPlayingSnapshot(
            title: "Track", artist: "Artist", album: nil, artworkData: nil,
            duration: 180, elapsedTime: 30, timestamp: now, isPlaying: true, isVideo: false,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Hello")])
        ))
        #expect(!view.pausesCompactTimeline)
        #expect(abs(view.compactTimelineInterval - (1.0 / 30.0)) < 0.0001)
    }

    @MainActor
    @Test("CompactIconCache reuses decoded file image across repeated lookups")
    func compactIconCacheReusesFileImage() throws {
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-perf-icon-\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: tempURL) }

        let image = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { rect in
            NSColor.systemBlue.setFill()
            rect.fill()
            return true
        }
        let tiff = try #require(image.tiffRepresentation)
        let rep = try #require(NSBitmapImageRep(data: tiff))
        let png = try #require(rep.representation(using: .png, properties: [:]))
        try png.write(to: tempURL)

        let first = try #require(CompactIconCache.image(at: tempURL))
        let second = try #require(CompactIconCache.image(at: tempURL))
        #expect(first === second)
    }
}
