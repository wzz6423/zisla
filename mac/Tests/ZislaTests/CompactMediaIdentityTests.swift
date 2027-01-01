import AppKit
import SwiftUI
import Testing
import ZislaCore
@testable import ZislaKit
@testable import Zisla

@MainActor
@Suite(.serialized)
struct CompactMediaIdentityTests {
    private let date = Date(timeIntervalSince1970: 100)

    @Test(arguments: IslandEdge.allCases)
    func unavailableLyricsLeaveTheDetailedTextRegionEmpty(edge: IslandEdge) throws {
        let settings = settings(edge: edge, style: .detailed, visualization: .glow)
        let syncedPresentation = try presentation(settings: settings, hasSyncedLyrics: true)
        let introItem = snapshot(lyrics: SyncedLyrics(lines: [.init(time: 10, text: "Later")]))
        #expect(syncedPresentation.showsMediaIdentity)
        #expect(CompactPillStatusContent.displayText(for: syncedPresentation, settings: settings,
                                                     item: introItem, at: date).isEmpty,
                "An intro with synced lyrics keeps detailed identity while the lyric region stays empty")
        for lyrics in [nil, SyncedLyrics(lines: [])] {
            let item = snapshot(lyrics: lyrics)
            let text = CompactPillStatusContent.displayText(for: syncedPresentation, settings: settings,
                                                            item: item, at: date)
            #expect(text.isEmpty)
        }
    }

    @Test(arguments: [MediaCompactStyle.compact, .detailed], [false, true])
    func mediaIdentityRespectsTheInformationSettingAndUnavailableMetadata(
        style: MediaCompactStyle, informationEnabled: Bool
    ) throws {
        var settings = settings(edge: .left, style: style, visualization: .glow)
        settings.mediaShowLyricsAndInfo = informationEnabled
        let presentation = try presentation(settings: settings, hasSyncedLyrics: true)
        let showsIdentity = style == .detailed && informationEnabled
        #expect(presentation.showsMediaIdentity == showsIdentity)
        let introLyrics = SyncedLyrics(lines: [.init(time: 10, text: "Later")])
        var item = snapshot(lyrics: introLyrics)
        item.title = "1234"
        item.artist = ""
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: item)
            == (showsIdentity ? 14 : 0),
            "A missing artist must leave the full column width available to the track title")
        item.lyrics = nil
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: item) == 0)
        item.lyrics = SyncedLyrics(lines: [])
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: item) == 0)
        item.lyrics = introLyrics
        item.isVideo = true
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: item) == 0,
                "Video playback must preserve its existing compact presentation")
        item.isVideo = false
        item.title = ""
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: item) == 0)
        #expect(presentation.mediaIdentityLength(thickness: 32, edge: .left, text: "", item: nil) == 0)
    }

    @Test(arguments: IslandEdge.allCases, [CGFloat(1), 2])
    func detailedMusicRendersTheTitleAndArtistOnlyWhenSyncedLyricsExist(edge: IslandEdge, scale: CGFloat) async throws {
        let settings = settings(edge: edge, style: .detailed, visualization: .glow)
        for lyrics in [
            SyncedLyrics(lines: [.init(time: 10, text: "Later")]),
            SyncedLyrics(lines: [.init(time: 0, text: String(repeating: "春", count: 40))]),
        ] {
            let original = snapshot(lyrics: lyrics)
            let baseline = try await render(original, settings: settings, edge: edge, scale: scale)
            var renamed = original
            renamed.title = "Different title"
            let changedTitle = try await render(renamed, settings: settings, edge: edge, scale: scale)
            #expect(try differences(baseline, changedTitle) > 20,
                    "Changing the song title must change the visible detailed island when synced lyrics exist")
            renamed = original
            renamed.artist = "Different artist"
            let changedArtist = try await render(renamed, settings: settings, edge: edge, scale: scale)
            #expect(try differences(baseline, changedArtist) > 20,
                    "Changing the artist must change the visible detailed island when synced lyrics exist")
        }
    }

    @Test(arguments: IslandEdge.allCases, [MediaVisualizationStyle.glow, .waveform])
    func detailedMediaFallsBackToCompactWithoutSyncedLyricsOrForVideo(
        edge: IslandEdge, visualization: MediaVisualizationStyle
    ) async throws {
        let settings = settings(edge: edge, style: .detailed, visualization: visualization)
        let syncedLyrics = SyncedLyrics(lines: [.init(time: 0, text: "A synchronized lyric")])
        let cases: [(SyncedLyrics?, Bool)] = [
            (nil, false),
            (SyncedLyrics(lines: []), false),
            (nil, true),
            (syncedLyrics, true),
        ]
        let expectedLength: CGFloat = visualization == .waveform ? 78 : 48
        for (lyrics, isVideo) in cases {
            var item = snapshot(lyrics: lyrics)
            item.isVideo = isVideo
            let resolved = try #require(SideNoticeLayoutEngine().compactBarSizing(
                for: [IslandNotice(id: "media-active-fixture", title: "Music",
                                   metadata: [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"])],
                settings: settings,
                mediaItem: item
            )?.customPillPresentation)
            #expect(!resolved.showsMediaIdentity)
            #expect(resolved.mediaIdentityLength(thickness: 32, edge: edge, text: "", item: item) == 0)
            #expect(CompactPillStatusContent.displayText(for: resolved, settings: settings, item: item, at: date) == "")
            #expect(resolved.length(thickness: 32, edge: edge, item: item) == expectedLength)
            let baseline = try await render(item, settings: settings, edge: edge, scale: 2)
            var renamed = item
            renamed.title = "Different title"
            renamed.artist = "Different artist"
            let changed = try await render(renamed, settings: settings, edge: edge, scale: 2)
            #expect(try differences(baseline, changed) == 0)
            #expect(settings.mediaCompactStyle == .detailed)
        }
    }

    @Test
    func notchDetailedMediaRendersCompactWingsWithoutSyncedLyricsOrForVideo() async throws {
        var videoWithLyrics = snapshot(lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Subtitle")]))
        videoWithLyrics.isVideo = true
        for item in [snapshot(lyrics: nil), snapshot(lyrics: SyncedLyrics(lines: [])), videoWithLyrics] {
            var renamed = item
            renamed.title = "Different Title"
            renamed.artist = "Different Artist"
            let first = try await renderNotch(item)
            let second = try await renderNotch(renamed)
            #expect(try differences(first, second) == 0,
                    "Notch detailed mode must render compact wings without synced lyrics or for video")
        }
    }

    private func renderNotch(_ item: NowPlayingSnapshot) async throws -> NSBitmapImageRep {
        let suiteName = "Zisla.CompactNotchFallback.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.islandLayoutStyle = .notch
        store.settings.islandNotchBackground = .black
        store.settings.mediaCompactStyle = .detailed
        store.settings.mediaShowLyricsAndInfo = true
        store.settings.mediaVisualizationStyle = .glow
        store.settings.collapsedProgressGlowEnabled = false
        let media = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: nil)
        }, initialRemoteSnapshot: item)
        media.publishSnapshot(item)
        let queue = SideNoticeQueue()
        queue.enqueue(IslandNotice(id: "media-active-fixture", title: "Music"), expiresAfter: nil)
        let sweep = AIResultSweepController()
        defer {
            queue.removeAll()
            sweep.cancel()
            store.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }
        let state = SideNoticeDisplayState()
        state.islandLayoutStyle = .notch
        state.placementMode = .camera
        state.islandEdge = .top
        state.compactWingHeight = 32
        state.compactBarCenterInset = 0
        let view = CompactStatusBarView(
            queue: queue, displayState: state, media: media,
            browserDownloads: BrowserDownloadMonitor(), settingsStore: store,
            resultSweep: sweep,
            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
            onStatusHidden: {}
        )
        let size = CGSize(width: 240, height: 32)
        let host = NSHostingView(rootView: view
            .frame(width: size.width, height: size.height)
            .background(.black)
            .environment(\._accessibilityReduceMotion, true)
            .transaction { $0.disablesAnimations = true })
        host.sizingOptions = []
        let window = RasterPanel(contentRect: CGRect(origin: CGPoint(x: 20_000, y: 0), size: size),
                                 styleMask: .borderless, backing: .buffered, defer: false)
        window.renderScale = 2
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        for _ in 0..<16 {
            host.layoutSubtreeIfNeeded()
            host.cacheDisplay(in: host.bounds, to: bitmap)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        #expect(!window.isVisible)
        let converted = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        converted.size = size
        return converted
    }

    @Test(arguments: IslandEdge.allCases, [MediaVisualizationStyle.glow, .waveform])
    func compactMusicKeepsOnlyItsArtworkAndSelectedVisualization(
        edge: IslandEdge, visualization: MediaVisualizationStyle
    ) async throws {
        let settings = settings(edge: edge, style: .compact, visualization: visualization)
        let presentation = try presentation(settings: settings)
        #expect(presentation.text.isEmpty)
        #expect(!presentation.showsMediaIdentity)
        #expect(presentation.length(thickness: 32, edge: edge) == (visualization == .waveform ? 78 : 48))
        let original = snapshot(lyrics: nil)
        var changed = original
        changed.title = "A different title"
        changed.artist = "A different artist"
        changed.lyrics = SyncedLyrics(lines: [.init(time: 0, text: "A synchronized lyric")])
        let first = try await render(original, settings: settings, edge: edge, scale: 2)
        let next = try await render(changed, settings: settings, edge: edge, scale: 2)
        #expect(try differences(first, next) == 0,
                "Compact mode must reserve no text region for a title, artist or lyric")
    }

    @Test(arguments: IslandEdge.allCases, [MediaVisualizationStyle.glow, .waveform])
    func detailedMusicKeepsTheExistingMaximumTextBudget(
        edge: IslandEdge, visualization: MediaVisualizationStyle
    ) throws {
        let settings = settings(edge: edge, style: .detailed, visualization: visualization)
        let notice = IslandNotice(id: "media-active-fixture", title: "Music",
                                  metadata: ["compactLyric": String(repeating: "春", count: 100)])
        let presentation = try #require(SideNoticeLayoutEngine().compactBarSizing(
            for: [notice], settings: settings
        )?.customPillPresentation)
        #expect(presentation.showsMediaIdentity)
        #expect(presentation.length(thickness: 32, edge: edge) == (visualization == .waveform ? 252 : 222),
                "Track identity and lyrics must share the existing bounded compact island")
    }

    @Test(arguments: IslandEdge.allCases)
    func aMissingLiveSnapshotKeepsTheAvailableNoticeText(edge: IslandEdge) throws {
        let settings = settings(edge: edge, style: .detailed, visualization: .glow)
        let notice = IslandNotice(id: "media-active-fixture", title: "Music",
                                  detail: "Stored track", metadata: ["compactLyric": "Stored lyric"])
        let presentation = try #require(SideNoticeLayoutEngine().compactBarSizing(
            for: [notice], settings: settings
        )?.customPillPresentation)
        #expect(CompactPillStatusContent.displayText(for: presentation, settings: settings,
                                                     item: nil, at: date) == "Stored lyric",
                "A snapshot transition must preserve the text already carried by the visible notice")
        let legacy = CompactPillStatusPresentation(priority: .media, notice: notice, text: "Stored lyric")
        #expect(!legacy.showsMediaIdentity)
        #expect(legacy.length(thickness: 32, edge: edge, item: snapshot(lyrics: nil))
            == legacy.length(thickness: 32, edge: edge),
            "A manually constructed compact presentation must retain its original text budget")
    }

    @Test
    func compactFallbackAccessibilityDescriptionPrefersContentTitleOverAppName() throws {
        let compactSettings = settings(edge: .top, style: .compact, visualization: .waveform)
        let notice = IslandNotice(id: "media-active-fixture", title: "哔哩哔哩", detail: "第1话 喵")
        let mediaPresentation = try #require(SideNoticeLayoutEngine().compactBarSizing(
            for: [notice], settings: compactSettings
        )?.customPillPresentation)

        var fallbackItem = snapshot(lyrics: nil)
        fallbackItem.title = "  第2话 汪  "
        fallbackItem.artist = ""
        fallbackItem.supportsControls = false
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: mediaPresentation, item: fallbackItem, text: "", showsDismissButton: false
            ) == "第2话 汪"
        )

        fallbackItem.title = "   "
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: mediaPresentation, item: fallbackItem, text: "", showsDismissButton: false
            ) == "第1话 喵"
        )
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: mediaPresentation, item: nil, text: "", showsDismissButton: false
            ) == "第1话 喵"
        )

        let appOnlyNotice = IslandNotice(id: "media-active-fixture", title: "哔哩哔哩", detail: "  ")
        let appOnlyPresentation = try #require(SideNoticeLayoutEngine().compactBarSizing(
            for: [appOnlyNotice], settings: compactSettings
        )?.customPillPresentation)
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: appOnlyPresentation, item: nil, text: "", showsDismissButton: false
            ) == "哔哩哔哩"
        )

        let detailedSettings = settings(edge: .top, style: .detailed, visualization: .glow)
        let syncedPresentation = try presentation(settings: detailedSettings, hasSyncedLyrics: true)
        let syncedItem = snapshot(lyrics: SyncedLyrics(lines: [.init(time: 0, text: "Lyric")]))
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: syncedPresentation, item: syncedItem, text: "Lyric", showsDismissButton: false
            ) == "\(MediaTextFormatting.titleArtistText(syncedItem)) Lyric"
        )

        let nonMedia = CompactPillStatusPresentation(
            priority: .mail,
            notice: IslandNotice(id: "mail-1", title: "Mail", detail: "Subject"),
            text: ""
        )
        #expect(
            CompactPillStatusContent.accessibilityDescription(
                for: nonMedia, item: fallbackItem, text: "", showsDismissButton: false
            ) == "Mail"
        )
    }

    @Test(arguments: IslandEdge.allCases, [MediaVisualizationStyle.glow, .waveform])
    func thePresenterMeasuresTheVisibleTrackIdentityWithinTheExistingLimit(
        edge: IslandEdge, visualization: MediaVisualizationStyle
    ) throws {
        let suiteName = "Zisla.CompactMediaSizing.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings = settings(edge: edge, style: .detailed, visualization: visualization)
        store.settings.islandShowMoreInformation = false
        let media = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: nil)
        }, initialRemoteSnapshot: snapshot(lyrics: nil))
        let queue = SideNoticeQueue()
        let sweep = AIResultSweepController()
        let presenter = SideNoticePresenter(queue: queue, resultSweep: sweep, media: media,
                                            pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults),
                                            browserDownloads: BrowserDownloadMonitor(), settingsStore: store,
                                            languageStore: AppLanguageStore(defaults: defaults), isScreenLocked: true,
                                            now: { date }, reduceMotion: { true }, screenSnapshotProvider: { [] })
        defer {
            presenter.stop()
            queue.removeAll()
            sweep.cancel()
            store.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }
        let notices = [IslandNotice(id: "media-active-fixture", title: "Music")]
        let introLyrics = SyncedLyrics(lines: [.init(time: 10, text: "Later")])
        media.publishSnapshot(snapshot(lyrics: introLyrics))
        let short = try #require(presenter.compactConfiguration(for: notices, at: date).compactStatusLength)
        var longer = snapshot(lyrics: introLyrics)
        longer.title = String(repeating: "Long track title ", count: 20)
        longer.artist = String(repeating: "Long artist ", count: 20)
        media.publishSnapshot(longer)
        let long = try #require(presenter.compactConfiguration(for: notices, at: date).compactStatusLength)
        #expect(long > short, "The native panel must measure the visible track identity before it is presented")
        #expect(long == (visualization == .waveform ? 252 : 222),
                "During an intro with synced lyrics, long metadata must use the complete existing text budget")
        let compactLength: CGFloat = visualization == .waveform ? 78 : 48
        var noLyricsTrack = longer
        noLyricsTrack.title = String(repeating: "Other long title ", count: 20)
        noLyricsTrack.lyrics = nil
        media.publishSnapshot(noLyricsTrack)
        #expect(presenter.compactConfiguration(for: notices, at: date).compactStatusLength == compactLength)
        longer.lyrics = SyncedLyrics(lines: [])
        media.publishSnapshot(longer)
        #expect(presenter.compactConfiguration(for: notices, at: date).compactStatusLength == compactLength)
        longer.lyrics = introLyrics
        longer.isVideo = true
        media.publishSnapshot(longer)
        #expect(presenter.compactConfiguration(for: notices, at: date).compactStatusLength == compactLength)
    }

    @Test(arguments: IslandEdge.allCases, [LayoutDirection.leftToRight, .rightToLeft])
    func detailedWaveformsSeparateTrackIdentityFromTheLyricViewport(
        edge: IslandEdge, direction: LayoutDirection
    ) async throws {
        let settings = settings(edge: edge, style: .detailed, visualization: .waveform)
        var original = snapshot(lyrics: SyncedLyrics(lines: [.init(time: 0, text: String(repeating: "春", count: 40))]))
        original.artworkData = try artwork()
        let first = try await render(original, settings: settings, edge: edge, scale: 2, direction: direction)
        let regions = try textRegions(aroundWaveform: first, edge: edge, direction: direction)
        var changed = original
        changed.title = "Different title"
        let changedTitle = try await render(changed, settings: settings, edge: edge, scale: 2, direction: direction)
        #expect(try differences(first, changedTitle, in: regions.identity) > 20,
                "The song title must be visible before the waveform in the reading direction")
        changed = original
        changed.artist = "Different artist"
        let changedArtist = try await render(changed, settings: settings, edge: edge, scale: 2, direction: direction)
        #expect(try differences(first, changedArtist, in: regions.identity) > 20,
                "The artist must share the identity region before the waveform")
        changed = original
        changed.lyrics = SyncedLyrics(lines: [.init(time: 0, text: String(repeating: "江", count: 40))])
        let changedLyric = try await render(changed, settings: settings, edge: edge, scale: 2, direction: direction)
        #expect(try differences(first, changedLyric, in: regions.identity) == 0)
        #expect(try differences(first, changedLyric, in: regions.lyric) > 20,
                "The synchronized lyric must remain visible after the waveform while the identity stays fixed")
        var longIdentity = original
        longIdentity.title = String(repeating: "Long title ", count: 40)
        longIdentity.artist = String(repeating: "Long artist ", count: 40)
        let longFirst = try await render(longIdentity, settings: settings, edge: edge, scale: 2, direction: direction)
        let longRegions = try textRegions(aroundWaveform: longFirst, edge: edge, direction: direction)
        longIdentity.lyrics = changed.lyrics
        let longNext = try await render(longIdentity, settings: settings, edge: edge, scale: 2, direction: direction)
        #expect(try differences(longFirst, longNext, in: longRegions.lyric) > 20,
                "Long titles and artists must leave a visible lyric viewport inside the same maximum length")
    }

    @Test(arguments: [IslandEdge.top, .bottom], [LayoutDirection.leftToRight, .rightToLeft])
    func detailedLyricsFollowPlaybackAndRestartWithoutMovingTheTrackIdentity(
        edge: IslandEdge, direction: LayoutDirection
    ) async throws {
        let settings = settings(edge: edge, style: .detailed, visualization: .waveform)
        let firstLine = "春江潮水连海平海上明月共潮生滟滟随波千万里何处春江无月明"
        let secondLine = "江天一色无纤尘皎皎空中孤月轮江畔何人初见月江月何年初照人"
        var item = snapshot(lyrics: SyncedLyrics(lines: [
            .init(time: 0, text: firstLine), .init(time: 20, text: secondLine)
        ]))
        item.isPlaying = true
        item.artworkData = try artwork()
        for scale in [CGFloat(1), 2] {
            let first = try await render(item, settings: settings, edge: edge, scale: scale, direction: direction)
            let regions = try textRegions(aroundWaveform: first, edge: edge, direction: direction)
            var previous = first
            for elapsed in [10.0, 19.9, 20.0, 30.0] {
                let next = try await render(item, settings: settings, edge: edge, scale: scale,
                                            sampledDate: date.addingTimeInterval(elapsed), direction: direction)
                #expect(try differences(first, next, in: regions.identity) == 0,
                        "Advancing or changing the lyric must preserve the visible title and artist")
                #expect(try differences(previous, next, in: regions.lyric) > 20,
                        "The bounded lyric viewport must advance through the line and restart at the next timestamp")
                previous = next
            }
        }
    }

    private func settings(edge: IslandEdge, style: MediaCompactStyle,
                          visualization: MediaVisualizationStyle) -> FeatureSettings {
        var settings = FeatureSettings(islandLayoutStyle: .pill,
                                       islandPlacement: IslandPlacement(mode: .custom, edge: edge))
        settings.mediaCompactStyle = style
        settings.mediaShowLyricsAndInfo = true
        settings.mediaVisualizationStyle = visualization
        return settings
    }

    private func presentation(settings: FeatureSettings, hasSyncedLyrics: Bool = false) throws -> CompactPillStatusPresentation {
        let metadata = hasSyncedLyrics ? [SideNoticeLayoutEngine.mediaSyncedLyricsMetadataKey: "1"] : nil
        return try #require(SideNoticeLayoutEngine().compactBarSizing(
            for: [IslandNotice(id: "media-active-fixture", title: "Music", metadata: metadata)], settings: settings
        )?.customPillPresentation)
    }

    private func snapshot(lyrics: SyncedLyrics?) -> NowPlayingSnapshot {
        NowPlayingSnapshot(title: "Track", artist: "Artist", album: nil, artworkData: nil,
                           duration: 40, elapsedTime: 0, timestamp: date, isPlaying: true, lyrics: lyrics)
    }

    private func render(_ item: NowPlayingSnapshot, settings: FeatureSettings, edge: IslandEdge,
                        scale: CGFloat, sampledDate: Date? = nil,
                        direction: LayoutDirection = .leftToRight) async throws -> NSBitmapImageRep {
        let presentation = try presentation(settings: settings, hasSyncedLyrics: item.hasSyncedLyrics)
        let suiteName = "Zisla.CompactMediaIdentity.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let store = FeatureSettingsStore(defaults: defaults)
        store.settings = settings
        store.settings.islandNotchBackground = .black
        store.settings.collapsedProgressGlowEnabled = false
        var sampledItem = item
        sampledItem.elapsedTime = item.elapsedTime(at: sampledDate ?? date)
        sampledItem.timestamp = nil
        let media = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: nil)
        }, initialRemoteSnapshot: sampledItem)
        media.publishSnapshot(sampledItem)
        let queue = SideNoticeQueue()
        queue.enqueue(IslandNotice(id: "media-active-fixture", title: "Music"), expiresAfter: nil)
        let sweep = AIResultSweepController()
        defer {
            queue.removeAll()
            sweep.cancel()
            store.flushPendingChanges()
            defaults.removePersistentDomain(forName: suiteName)
        }
        let state = SideNoticeDisplayState()
        state.placementMode = .custom
        state.islandEdge = edge
        state.compactWingHeight = 32
        let view = CompactStatusBarView(queue: queue, displayState: state, media: media,
                                        browserDownloads: BrowserDownloadMonitor(), settingsStore: store, resultSweep: sweep, pomodoro: PomodoroService(notificationRequestHandler: { _ in }, defaults: defaults), onStatusHidden: {})
        let length: CGFloat = presentation.showsWaveform ? 252 : 222
        let size = edge.isVertical ? CGSize(width: 32, height: length) : CGSize(width: length, height: 32)
        let host = NSHostingView(rootView: view
            .frame(width: size.width, height: size.height)
            .background(.black)
            .environment(\._accessibilityReduceMotion, true)
            .environment(\.layoutDirection, direction)
            .transaction { $0.disablesAnimations = true })
        host.sizingOptions = []
        let window = RasterPanel(contentRect: CGRect(origin: CGPoint(x: 20_000, y: 0), size: size),
                                 styleMask: .borderless, backing: .buffered, defer: false)
        window.renderScale = scale
        window.isReleasedWhenClosed = false
        window.contentView = host
        defer { window.contentView = nil; window.close() }
        host.layoutSubtreeIfNeeded()
        let bitmap = try #require(host.bitmapImageRepForCachingDisplay(in: host.bounds))
        for _ in 0..<16 {
            host.layoutSubtreeIfNeeded()
            host.cacheDisplay(in: host.bounds, to: bitmap)
            await withCheckedContinuation { continuation in
                DispatchQueue.main.async { continuation.resume() }
            }
        }
        #expect(!window.isVisible)
        let converted = try #require(bitmap.converting(to: .sRGB, renderingIntent: .default))
        converted.size = size
        return converted
    }

    private func differences(_ first: NSBitmapImageRep, _ second: NSBitmapImageRep,
                             in rect: CGRect? = nil) throws -> Int {
        #expect(first.pixelsWide == second.pixelsWide && first.pixelsHigh == second.pixelsHigh)
        var count = 0
        let scale = CGFloat(first.pixelsWide) / first.size.width
        let xs = rect.map { Int($0.minX * scale)..<Int($0.maxX * scale) } ?? 0..<first.pixelsWide
        let ys = rect.map { Int($0.minY * scale)..<Int($0.maxY * scale) } ?? 0..<first.pixelsHigh
        for y in ys {
            for x in xs {
                let firstColor = try #require(first.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                let secondColor = try #require(second.colorAt(x: x, y: y)?.usingColorSpace(.sRGB))
                if abs(firstColor.redComponent - secondColor.redComponent) > 0.02 { count += 1 }
            }
        }
        return count
    }

    private func artwork() throws -> Data {
        let image = NSImage(size: CGSize(width: 24, height: 24), flipped: false) { rect in
            NSColor.red.setFill()
            rect.fill()
            return true
        }
        return try #require(image.tiffRepresentation)
    }

    private func textRegions(aroundWaveform bitmap: NSBitmapImageRep, edge: IslandEdge,
                             direction: LayoutDirection) throws -> (identity: CGRect, lyric: CGRect) {
        let scale = CGFloat(bitmap.pixelsWide) / bitmap.size.width
        let length = edge.isVertical ? bitmap.size.height : bitmap.size.width
        let crossPixels = edge.isVertical ? bitmap.pixelsWide : bitmap.pixelsHigh
        var positions: [CGFloat] = []
        for axis in Int(42 * scale)..<Int((length - 42) * scale) {
            for cross in 0..<crossPixels {
                let color = try #require(bitmap.colorAt(x: edge.isVertical ? cross : axis,
                                                        y: edge.isVertical ? axis : cross)?.usingColorSpace(.sRGB))
                if color.redComponent > 0.4 && color.greenComponent < 0.2 && color.blueComponent < 0.2 {
                    positions.append(CGFloat(axis) / scale)
                    break
                }
            }
        }
        let start = try #require(positions.first, "The selected waveform must appear between the identity and lyric regions")
        let end = try #require(positions.last) + 1
        func region(from start: CGFloat, to end: CGFloat) -> CGRect {
            edge.isVertical ? CGRect(x: 0, y: start, width: 32, height: max(0, end - start))
                : CGRect(x: start, y: 0, width: max(0, end - start), height: 32)
        }
        if edge.isVertical || direction == .leftToRight {
            return (region(from: 42, to: start), region(from: end, to: length - 12))
        }
        return (region(from: end, to: length - 42), region(from: 12, to: start))
    }

    private final class RasterPanel: NSPanel {
        var renderScale: CGFloat = 1
        override var backingScaleFactor: CGFloat { renderScale }
    }
}
