import AppKit
import Combine
import Foundation
import os
import Testing

@testable import ZislaKit

@MainActor
struct NowPlayingMetadataStalenessTests {
    enum IconRecoverySource: CaseIterable {
        case remote, pidOnly, frameworkPID, audioFallback
    }

    @Test(arguments: IconRecoverySource.allCases)
    func iconRecoveryUpdatesOnlyTheCurrentMediaWithoutAnotherRemoteEvent(sourceKind: IconRecoverySource) async throws {
        let clock = ApplicationIconRetryClock()
        let availableIcon = OSAllocatedUnfairLock<NSImage?>(uncheckedState: nil)
        let cache = ApplicationIconDataCache(
            genericIcons: [],
            waitForRetry: { try await clock.wait() },
            applicationURL: { _ in URL(fileURLWithPath: "/test/player.app") },
            fileIcon: { _ in availableIcon.withLockUnchecked { $0 } },
            runningApplication: { _ in ("com.example.player", availableIcon.withLockUnchecked { $0 }) }
        )
        let bundleIdentifier = sourceKind == .pidOnly || sourceKind == .frameworkPID
            ? nil : "com.example.player"
        _ = cache.data(
            forApplication: bundleIdentifier ?? "pid:2000101",
            bundleIdentifier: bundleIdentifier,
            processIdentifier: 2_000_101
        )
        let remote = snapshot(
            sourceBundleIdentifier: bundleIdentifier,
            sourcePID: sourceKind == .frameworkPID ? nil : 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: sourceKind == .audioFallback ? nil : remote,
            initialRemotePID: sourceKind == .frameworkPID ? 2_000_101 : nil,
            systemAudioIsAudible: sourceKind == .audioFallback,
            iconCache: cache
        )
        defer { service.stop() }
        let sources = sourceKind == .audioFallback
            ? [audioSource(id: "player", pid: 2_000_101, icon: nil)] : []
        service.registerApplicationIconObserver(from: sources)
        service.resolveSnapshot(from: sources)
        let previous = try #require(service.snapshot)
        await clock.scheduled(1)
        let notifications = NotificationCenter.default.notifications(
            named: ApplicationIconDataCache.didCacheIconNotification,
            object: cache
        ).makeAsyncIterator()

        let nextIcon = iconImage()
        availableIcon.withLockUnchecked { $0 = nextIcon }
        try clock.advance()
        _ = try #require(await notifications.next())
        let icon = try #require(cache.data(
            forApplication: bundleIdentifier ?? "pid:2000101",
            bundleIdentifier: bundleIdentifier,
            processIdentifier: 2_000_101
        ))

        var updated = try #require(service.snapshot)
        #expect(updated.sourceIconData == icon)
        #expect(updated.sourceIconData != previous.sourceIconData)
        updated.sourceIconData = previous.sourceIconData
        #expect(updated == previous)
    }

    @Test
    func iconNotificationsIgnoreUnrelatedSourcesMalformedKeysAndPausedMedia() throws {
        let cache = emptyIconCache()
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: cache
        )
        defer { service.stop() }
        service.publishSnapshot(remote)
        service.registerApplicationIconObserver(from: [])
        var updates: [NowPlayingSnapshot?] = []
        let observation = service.$snapshot.dropFirst().sink { updates.append($0) }
        defer { observation.cancel() }

        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            userInfo: ["cacheKey": "com.example.other"]
        )
        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache
        )
        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: emptyIconCache(),
            userInfo: ["cacheKey": "com.example.player"]
        )
        #expect(service.snapshot == remote)
        #expect(updates.isEmpty)

        let paused = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"同一首歌","artist":"同一位歌手","playing":false,
         "processIdentifier":2000101,"bundleIdentifier":"com.example.player"}
        """.utf8)))
        service.consumeAdapterPayload(paused, from: [])
        updates.removeAll()
        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            userInfo: ["cacheKey": "com.example.player"]
        )

        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(updates.isEmpty)
    }

    @Test
    func iconNotificationsFromPreviousSourcesOrClearedMediaCannotRestoreOldMetadata() throws {
        let cache = emptyIconCache()
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: cache
        )
        defer { service.stop() }
        service.publishSnapshot(remote)
        service.registerApplicationIconObserver(from: [])
        let resumed = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"重新播放的新曲目","artist":"新歌手","playing":true,
         "processIdentifier":2000102,"bundleIdentifier":"com.example.browser"}
        """.utf8)))
        service.consumeAdapterPayload(resumed, from: [])
        let previous = service.snapshot
        var updates: [NowPlayingSnapshot?] = []
        let observation = service.$snapshot.dropFirst().sink { updates.append($0) }
        defer { observation.cancel() }

        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            userInfo: ["cacheKey": "com.example.player"]
        )

        #expect(service.snapshot == previous)
        #expect(updates.isEmpty)
        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            userInfo: ["cacheKey": "com.example.browser"]
        )
        #expect(updates.count == 1)
        #expect(service.snapshot == previous)

        let empty = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("{}".utf8)))
        service.consumeAdapterPayload(empty, from: [])
        updates.removeAll()
        NotificationCenter.default.post(
            name: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            userInfo: ["cacheKey": "com.example.browser"]
        )
        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(updates.isEmpty)
    }

    enum MediaClearAction: CaseIterable {
        case stop, pause, emptyPayload
    }

    @Test(arguments: MediaClearAction.allCases)
    func clearingMediaCancelsPendingIconRecoveryEvenWhenTheDependencyCompletesLate(action: MediaClearAction) async throws {
        let clock = ApplicationIconRetryClock(honorsCancellation: false)
        let availableIcon = OSAllocatedUnfairLock<NSImage?>(uncheckedState: nil)
        let cache = ApplicationIconDataCache(
            genericIcons: [],
            waitForRetry: { try await clock.wait() },
            applicationURL: { _ in URL(fileURLWithPath: "/test/player.app") },
            fileIcon: { _ in availableIcon.withLockUnchecked { $0 } },
            runningApplication: { _ in nil }
        )
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: nil,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: cache
        )
        defer { service.stop() }
        var notifications: [String] = []
        let observer = NotificationCenter.default.addObserver(
            forName: ApplicationIconDataCache.didCacheIconNotification,
            object: cache,
            queue: .main
        ) { notification in
            let key = notification.userInfo?["cacheKey"] as? String
            MainActor.assumeIsolated {
                if let key { notifications.append(key) }
            }
        }
        defer { NotificationCenter.default.removeObserver(observer) }
        service.registerApplicationIconObserver(from: [])
        service.resolveSnapshot(from: [])
        await clock.scheduled(1)

        switch action {
        case .stop:
            service.stop()
        case .pause:
            var paused = remote
            paused.isPlaying = false
            service.publishSnapshot(paused)
        case .emptyPayload:
            let empty = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("{}".utf8)))
            service.consumeAdapterPayload(empty, from: [])
        }
        let nextIcon = iconImage()
        availableIcon.withLockUnchecked { $0 = nextIcon }
        try clock.advance()
        await clock.completed(1)

        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(notifications.isEmpty)
    }

    @Test
    func delayedEmptyPlaybackRefreshDoesNotClearMediaThatHasBecomeAudibleAgain() throws {
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            systemAudioIsAudible: true,
            iconCache: emptyIconCache()
        )
        service.publishSnapshot(remote)
        let empty = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("{}".utf8)))

        service.consumePlaybackRefresh(empty, from: [])

        #expect(service.snapshot == remote)
        #expect(service.resolvedLyrics == remote.lyrics)
    }

    @Test
    func anEmptyPlaybackRefreshClearsPreviousMediaAndCanRecover() throws {
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: emptyIconCache()
        )
        service.publishSnapshot(remote)
        let empty = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("{}".utf8)))

        service.consumePlaybackRefresh(empty, from: [])
        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
        service.resolveSnapshot(from: [])
        #expect(service.snapshot == nil)

        let resumed = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"新曲目","artist":"新歌手","playing":true,
         "processIdentifier":2000101,"bundleIdentifier":"com.example.player"}
        """.utf8)))
        service.consumeAdapterPayload(resumed, from: [])

        #expect(service.snapshot?.title == "新曲目")
        #expect(service.snapshot?.artist == "新歌手")
        #expect(service.snapshot?.sourceIconData == nil)
        #expect(service.snapshot?.artworkData == nil)
        #expect(service.snapshot?.lyrics == nil)
        #expect(service.resolvedLyrics == nil)
    }

    @Test
    func playbackRefreshReadFailureDoesNotClearAValidPlayingTrack() {
        let remote = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: emptyIconCache()
        )
        service.publishSnapshot(remote)

        service.consumePlaybackRefresh(nil, from: [])
        service.resolveSnapshot(from: [])

        #expect(service.snapshot == remote)
        #expect(service.resolvedLyrics == remote.lyrics)
    }

    @Test(arguments: [false, true])
    func conflictingAudioSourceDiscardsTheEntireRemoteTrack(isAudible: Bool) {
        let oldLyrics = SyncedLyrics(lines: [.init(time: 0, text: "上一首歌词")])
        let old = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01]),
            lyrics: oldLyrics
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: old,
            systemAudioIsAudible: isAudible,
            iconCache: emptyIconCache()
        )
        service.publishSnapshot(old)
        let current = audioSource(id: "browser", pid: 2_000_102, icon: Data([0x03]))

        service.resolveSnapshot(from: [current])
        service.resolveSnapshot(from: [current])

        if isAudible {
            #expect(service.snapshot?.title == current.applicationName)
            #expect(service.snapshot?.artist != old.artist)
            #expect(service.snapshot?.sourceBundleIdentifier == current.bundleIdentifier)
            #expect(service.snapshot?.sourceIconData == current.iconData)
            #expect(service.snapshot?.supportsControls == false)
            #expect(service.snapshot?.artworkData == nil)
            #expect(service.snapshot?.album == nil)
            #expect(service.snapshot?.duration == nil)
            #expect(service.snapshot?.elapsedTime == nil)
            #expect(service.snapshot?.lyrics == nil)
        } else {
            #expect(service.snapshot == nil)
        }
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
        service.resolveSnapshot(from: [])
        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
    }

    @Test(arguments: [false, true])
    func remoteTrackNeverBorrowsUnrelatedAudioSourceIdentity(hasRemoteIdentity: Bool) {
        let remote = snapshot(
            sourceBundleIdentifier: hasRemoteIdentity ? "com.example.player" : nil,
            sourcePID: hasRemoteIdentity ? 2_000_101 : nil,
            sourceIconData: nil,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: emptyIconCache()
        )
        let frontmost = audioSource(id: "browser", pid: 2_000_102, icon: Data([0x03]))
        let background = audioSource(id: "meeting", pid: 2_000_103, icon: Data([0x04]))

        service.resolveSnapshot(from: [frontmost, background])

        #expect(service.snapshot?.title == remote.title)
        #expect(service.snapshot?.artist == remote.artist)
        #expect(service.snapshot?.sourceApplication == nil)
        #expect(service.snapshot?.sourceBundleIdentifier == remote.sourceBundleIdentifier)
        #expect(service.snapshot?.sourcePID == remote.sourcePID)
        #expect(service.snapshot?.sourceIconData == nil)
        #expect(service.snapshot?.artworkData == remote.artworkData)
        #expect(service.snapshot?.lyrics == remote.lyrics)
    }

    @Test
    func matchingAudioSourceDecoratesTheRemoteTrackWithoutChangingMetadata() {
        let source = audioSource(id: "player", pid: 2_000_101, icon: Data([0x03]))
        let remote = snapshot(
            sourceBundleIdentifier: source.bundleIdentifier,
            sourcePID: 2_000_101,
            sourceIconData: nil,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: emptyIconCache()
        )

        service.resolveSnapshot(from: [source])

        #expect(service.snapshot?.title == remote.title)
        #expect(service.snapshot?.artist == remote.artist)
        #expect(service.snapshot?.sourceApplication == source.applicationName)
        #expect(service.snapshot?.sourceIconData == source.iconData)
        #expect(service.snapshot?.artworkData == remote.artworkData)
        #expect(service.snapshot?.lyrics == remote.lyrics)
    }

    @Test
    func sameTrackFromAnotherApplicationDoesNotReusePreviousIcon() {
        let previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: Data([0x01])
        )
        let update = snapshot(
            sourceBundleIdentifier: "com.apple.Music",
            sourcePID: 2,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(update, previous: previous)

        #expect(merged.sourceBundleIdentifier == "com.apple.Music")
        #expect(merged.sourceIconData == nil)
    }

    @Test
    func sameTrackFromAnotherApplicationDoesNotReusePreviousArtwork() {
        let previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: Data([0x01])
        )
        let update = NowPlayingSnapshot(
            title: previous.title,
            artist: previous.artist,
            album: nil,
            artworkData: nil,
            duration: previous.duration,
            elapsedTime: 10,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.Music",
            sourcePID: 2,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(update, previous: previous)

        #expect(merged.artworkData == nil)
        #expect(merged.sourceIconData == nil)
    }

    @Test
    func updateWithoutSourceIdentityDoesNotReusePreviousArtwork() {
        let previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: Data([0x01])
        )
        let update = NowPlayingSnapshot(
            title: previous.title,
            artist: previous.artist,
            album: nil,
            artworkData: nil,
            duration: previous.duration,
            elapsedTime: 10,
            isPlaying: true,
            sourceBundleIdentifier: nil,
            sourcePID: nil,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(update, previous: previous)

        #expect(merged.artworkData == nil)
        #expect(merged.sourceIconData == nil)
    }

    @Test
    func sameApplicationWithReplacementProcessDoesNotReuseMetadata() {
        let previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: Data([0x01])
        )
        let update = NowPlayingSnapshot(
            title: previous.title,
            artist: previous.artist,
            album: nil,
            artworkData: nil,
            duration: previous.duration,
            elapsedTime: 10,
            isPlaying: true,
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 2,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(update, previous: previous)

        #expect(merged.artworkData == nil)
        #expect(merged.sourceIconData == nil)
    }

    @Test
    func artworkRefreshRejectsAResponseWithAStaleOrMissingSource() {
        let expected = NowPlayingService.ArtworkRefreshIdentity(
            snapshot(
                sourceBundleIdentifier: "com.tencent.QQMusicMac",
                sourcePID: 1,
                sourceIconData: nil
            )
        )
        let missingSource = NowPlayingService.ArtworkRefreshIdentity(
            snapshot(
                sourceBundleIdentifier: nil,
                sourcePID: nil,
                sourceIconData: nil
            )
        )

        #expect(!expected.matches(
            NowPlayingSnapshot(
                title: "同一首歌",
                artist: "同一位歌手",
                album: nil,
                artworkData: Data([0x03]),
                duration: 180,
                elapsedTime: 10,
                isPlaying: true,
                sourceBundleIdentifier: nil,
                sourcePID: nil
            )
        ))
        #expect(!expected.matches(
            NowPlayingSnapshot(
                title: "同一首歌",
                artist: "同一位歌手",
                album: nil,
                artworkData: Data([0x03]),
                duration: 180,
                elapsedTime: 10,
                isPlaying: true,
                sourceBundleIdentifier: "com.apple.Music",
                sourcePID: 2
            )
        ))
        #expect(missingSource.matches(
            NowPlayingSnapshot(
                title: "同一首歌",
                artist: "同一位歌手",
                album: nil,
                artworkData: Data([0x03]),
                duration: 180,
                elapsedTime: 10,
                isPlaying: true
            )
        ))
    }

    @Test
    func sameTrackRefreshFromSameApplicationKeepsPreviousIcon() {
        let icon = Data([0x01])
        let previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: icon
        )
        let update = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(update, previous: previous)

        #expect(merged.sourceIconData == icon)
    }

    @Test
    func mediaWithoutLyricsIdentityClearsPreviouslyResolvedLyrics() {
        let service = NowPlayingService()
        let lyrics = SyncedLyrics(lines: [.init(time: 0, text: "上一首歌词")])
        var previous = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 1,
            sourceIconData: nil,
            lyrics: lyrics
        )
        service.applyLyrics(to: &previous)

        var current = NowPlayingSnapshot(
            title: "计算机考研 操作系统",
            artist: "",
            album: nil,
            artworkData: Data([0x02]),
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            sourceBundleIdentifier: "com.apple.podcasts"
        )
        service.applyLyrics(to: &current)

        #expect(service.resolvedLyrics == nil)
        #expect(current.lyrics == nil)
    }

    @Test
    func audioFallbackDoesNotReusePreviouslyResolvedLyrics() {
        let service = NowPlayingService()
        let lyrics = SyncedLyrics(lines: [.init(time: 0, text: "上一首歌词")])
        var previous = NowPlayingSnapshot(
            title: "芒果TV",
            artist: "正在播放音频",
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            sourceBundleIdentifier: "com.hunantv.imgo",
            lyrics: lyrics
        )
        service.applyLyrics(to: &previous)
        #expect(service.resolvedLyrics == lyrics)

        var fallback = NowPlayingSnapshot(
            title: "芒果TV",
            artist: "正在播放音频",
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            sourceBundleIdentifier: "com.hunantv.imgo",
            supportsControls: false
        )
        service.applyLyrics(to: &fallback)

        #expect(service.resolvedLyrics == nil)
        #expect(fallback.lyrics == nil)
    }

    @Test
    func publishingAudioFallbackClearsLyricsBeforeNotifyingObservers() {
        let service = NowPlayingService()
        let lyrics = SyncedLyrics(lines: [.init(time: 0, text: "上一首歌词")])
        var previous = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 1,
            sourceIconData: nil,
            lyrics: lyrics
        )
        service.applyLyrics(to: &previous)
        service.publishSnapshot(previous)
        var lyricsWhenPublished: [SyncedLyrics?] = []
        let observation = service.$snapshot.dropFirst().sink { _ in
            lyricsWhenPublished.append(service.resolvedLyrics)
        }
        defer { observation.cancel() }

        service.publishSnapshot(audioFallback())

        #expect(service.snapshot?.title == "Google Chrome")
        #expect(service.snapshot?.supportsControls == false)
        #expect(service.snapshot?.lyrics == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(lyricsWhenPublished == [nil])
    }

    @Test
    func publishingNoMediaClearsPreviouslyResolvedLyrics() {
        let service = NowPlayingService()
        var previous = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 1,
            sourceIconData: nil,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "上一首歌词")])
        )
        service.applyLyrics(to: &previous)
        service.publishSnapshot(previous)

        service.publishSnapshot(nil)

        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
    }

    @Test
    func publishingPausedTrackClearsAllMediaBeforeNotifyingObserversAndCanResume() {
        let service = NowPlayingService()
        let lyrics = SyncedLyrics(lines: [.init(time: 0, text: "当前歌词")])
        var current = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 1,
            sourceIconData: nil,
            lyrics: lyrics
        )
        service.applyLyrics(to: &current)
        service.publishSnapshot(current)
        var lyricsWhenPublished: [SyncedLyrics?] = []
        let observation = service.$snapshot.dropFirst().sink { _ in
            lyricsWhenPublished.append(service.resolvedLyrics)
        }
        defer { observation.cancel() }

        current.isPlaying = false
        service.publishSnapshot(current)
        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
        #expect(lyricsWhenPublished == [nil])

        current.isPlaying = true
        service.publishSnapshot(current)
        #expect(service.snapshot?.lyrics == lyrics)
        #expect(service.snapshot?.isPlaying == true)
    }

    @Test(arguments: [false, true])
    func lateLyricsResponseCannotRestorePausedMedia(hasLyrics: Bool) async throws {
        let provider = DeferredLyricsProvider()
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            await provider.load()
        })
        var current = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 2_000_101,
            sourceIconData: Data([0x01])
        )
        service.publishSnapshot(current)
        let request = try #require(service.lyricsTask)
        await provider.waitForRequest()

        current.isPlaying = false
        service.publishSnapshot(current)
        #expect(request.isCancelled)
        await provider.complete(with: LyricsSearchResult(
            lyrics: hasLyrics ? SyncedLyrics(lines: [.init(time: 0, text: "延迟返回的旧歌词")]) : nil,
            artistName: hasLyrics ? "上一首歌手" : nil
        ))
        await request.value

        #expect(service.snapshot == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
    }

    @Test(arguments: [false, true])
    func publishingMediaWithoutLyricsIdentityDiscardsEmbeddedLyrics(supportsControls: Bool) {
        let service = NowPlayingService()
        var invalid = audioFallback()
        invalid.supportsControls = supportsControls
        invalid.artist = supportsControls ? "" : invalid.artist
        invalid.lyrics = SyncedLyrics(lines: [.init(time: 0, text: "不属于当前媒体的歌词")])

        service.publishSnapshot(invalid)

        #expect(service.snapshot?.lyrics == nil)
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
    }

    @Test(arguments: [false, true], [false, true])
    func lateLyricsResponseCannotRestoreLyricsAfterMediaChanges(noMedia: Bool, hasLyrics: Bool) async throws {
        let provider = DeferredLyricsProvider()
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            await provider.load()
        })
        var previous = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 1,
            sourceIconData: nil
        )
        service.applyLyrics(to: &previous)
        service.publishSnapshot(previous)
        let request = try #require(service.lyricsTask)
        await provider.waitForRequest()

        service.publishSnapshot(noMedia ? nil : audioFallback())
        let expected = service.snapshot
        #expect(request.isCancelled)
        await provider.complete(with: LyricsSearchResult(
            lyrics: hasLyrics ? SyncedLyrics(lines: [.init(time: 0, text: "延迟返回的旧歌词")]) : nil,
            artistName: hasLyrics ? "上一首歌手" : nil
        ))
        await request.value

        #expect(service.snapshot == expected)
        #expect(service.resolvedLyrics == nil)
        #expect(service.lyricsTask == nil)
    }

    @Test
    func publishingAnotherSongAfterAudioFallbackUsesItsOwnLyrics() {
        let service = NowPlayingService()
        service.publishSnapshot(audioFallback())
        let lyrics = SyncedLyrics(lines: [.init(time: 0, text: "新歌曲歌词")])
        let current = snapshot(
            sourceBundleIdentifier: "com.example.player",
            sourcePID: 1,
            sourceIconData: nil,
            lyrics: lyrics
        )

        service.publishSnapshot(current)

        #expect(service.snapshot?.lyrics == lyrics)
        #expect(service.resolvedLyrics == lyrics)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, Double(Int.max) / 1_000, 0, -1])
    func invalidMediaDurationKeepsResolvedLyricsOnRefresh(duration: Double) async throws {
        let current = try #require(NowPlayingService.parse([
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoDuration": NSNumber(value: duration),
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
        ]))
        let lyrics = SyncedLyrics(lines: [.init(time: 1, text: "Line")])
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: lyrics, artistName: "Artist, Guest")
        }, initialRemoteSnapshot: current, iconCache: emptyIconCache())
        defer { service.stop() }

        service.resolveSnapshot(from: [])
        let published = try #require(service.snapshot)
        #expect(published.duration == nil)
        let request = try #require(service.lyricsTask)
        await request.value
        #expect(service.snapshot?.duration == nil)
        #expect(service.snapshot?.lyrics == lyrics)
        #expect(service.snapshot?.artist == "Artist, Guest")

        var refresh = current
        refresh.duration = nil
        service.publishSnapshot(refresh)
        #expect(service.lyricsTask == nil)
        #expect(service.snapshot?.lyrics == lyrics)

        refresh.duration = 180.375
        service.publishSnapshot(refresh)
        #expect(service.snapshot?.duration == 180.375)
        #expect(service.lyricsTask != nil)
        #expect(service.snapshot?.lyrics == nil)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, Double(Int.max) / 1_000, 0, -1])
    func favoriteOverrideSurvivesRefreshWithInvalidRemoteDuration(duration: Double) {
        let remote = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: duration,
            elapsedTime: nil,
            isPlaying: true,
            isFavorite: false,
            favoriteControl: .wishList
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: remote,
            iconCache: emptyIconCache(),
            sendCommand: { _, _ in true }
        )
        defer { service.stop() }

        service.resolveSnapshot()
        #expect(service.snapshot?.duration == nil)
        #expect(service.snapshot?.isFavorite == false)
        #expect(service.toggleFavorite())
        #expect(service.snapshot?.isFavorite == true)
        service.resolveSnapshot()
        #expect(service.snapshot?.isFavorite == true)
        #expect(service.toggleFavorite())
        #expect(service.snapshot?.isFavorite == false)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, .greatestFiniteMagnitude, Double(Int.max) / 1_000, -1])
    func publishedPlaybackProgressRejectsInvalidSeconds(elapsedTime: Double) throws {
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            Issue.record("Embedded lyrics should not trigger a lookup")
            return LyricsSearchResult(lyrics: nil, artistName: nil)
        }, iconCache: emptyIconCache())
        defer { service.stop() }
        var current = try #require(NowPlayingService.parse([
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoElapsedTime": NSNumber(value: elapsedTime),
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
            "kMRMediaRemoteNowPlayingInfoLyrics": "[00:01]Line",
        ]))
        service.publishSnapshot(current)
        let published = try #require(service.snapshot)
        #expect(published.elapsedTime == nil)
        #expect(published.elapsedTime(at: .distantPast) == nil)
        #expect(published.lyrics?.currentLine(at: 1) == "Line")

        for valid in [0, 12.345_678_9] {
            current.elapsedTime = valid
            service.publishSnapshot(current)
            #expect(service.snapshot?.elapsedTime == valid)
        }
    }

    @Test
    func adapterPublishesSafeTimesWithoutLosingValidSubseconds() throws {
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: nil)
        }, iconCache: emptyIconCache())
        defer { service.stop() }
        var payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data(
            #"{"title":"Track","playing":true,"duration":1e100,"elapsedTime":1e100}"#.utf8
        )))
        service.consumeAdapterPayload(payload, from: [])
        let published = try #require(service.snapshot)
        #expect(published.duration == nil)
        #expect(published.elapsedTime == nil)
        #expect(!service.seek(to: 12))

        payload.duration = 123.456_789
        payload.elapsedTime = 0.000_001
        service.consumeAdapterPayload(payload, from: [])
        #expect(service.snapshot?.duration == 123.456_789)
        #expect(service.snapshot?.elapsedTime == 0.000_001)
    }

    @Test
    func publishesResolvedFullArtistEvenWhenLyricsAreUnavailable() async throws {
        var current = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 2_000_101,
            sourceIconData: nil
        )
        current.title = "遗书 (Live)"
        current.artist = "张碧晨"
        current.duration = 277
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: "张碧晨, 周震南")
        }, initialRemoteSnapshot: current, iconCache: emptyIconCache())
        defer { service.stop() }

        service.resolveSnapshot(from: [])
        let request = try #require(service.lyricsTask)
        await request.value

        #expect(service.snapshot?.artist == "张碧晨, 周震南")
        #expect(service.snapshot?.lyrics == nil)
    }

    @Test
    func switchingTracksClearsPreviousResolvedArtistAndLyricsImmediatelyAndLoadsNextTrack() async throws {
        var first = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 2_000_101,
            sourceIconData: nil
        )
        first.title = "遗书 (Live)"
        first.artist = "张碧晨"
        first.duration = 277
        let service = NowPlayingService(loadLyrics: { title, _, _ in
            if title == "遗书 (Live)" {
                return LyricsSearchResult(
                    lyrics: SyncedLyrics(lines: [.init(time: 24, text: "平常不过的夜晚")]),
                    artistName: "张碧晨, 周震南"
                )
            }
            return LyricsSearchResult(
                lyrics: SyncedLyrics(lines: [.init(time: 10, text: "新歌曲歌词")]),
                artistName: "新歌手A, 新歌手B"
            )
        }, initialRemoteSnapshot: first, iconCache: emptyIconCache())
        defer { service.stop() }

        service.resolveSnapshot(from: [])
        let firstTask = try #require(service.lyricsTask)
        await firstTask.value
        #expect(service.snapshot?.artist == "张碧晨, 周震南")
        #expect(service.snapshot?.lyrics?.currentLine(at: 25) == "平常不过的夜晚")

        let next = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"下一首","artist":"新歌手A","duration":210,"playing":true,
         "processIdentifier":2000101,"bundleIdentifier":"com.tencent.QQMusicMac"}
        """.utf8)))
        service.consumeAdapterPayload(next, from: [])

        #expect(service.snapshot?.title == "下一首")
        #expect(service.snapshot?.artist == "新歌手A")
        #expect(service.snapshot?.lyrics == nil)

        let nextTask = try #require(service.lyricsTask)
        await nextTask.value
        #expect(service.snapshot?.artist == "新歌手A, 新歌手B")
        #expect(service.snapshot?.lyrics?.currentLine(at: 12) == "新歌曲歌词")
    }

    @Test
    func switchingToEmbeddedLyricsClearsPreviousResolvedArtist() async throws {
        var first = snapshot(
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 2_000_101,
            sourceIconData: nil
        )
        first.title = "遗书 (Live)"
        first.artist = "张碧晨"
        first.duration = 277
        let service = NowPlayingService(loadLyrics: { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: "张碧晨, 周震南")
        }, initialRemoteSnapshot: first, iconCache: emptyIconCache())
        defer { service.stop() }

        service.resolveSnapshot(from: [])
        let firstTask = try #require(service.lyricsTask)
        await firstTask.value
        #expect(service.snapshot?.artist == "张碧晨, 周震南")

        var embeddedTrack = snapshot(
            sourceBundleIdentifier: "com.apple.Music",
            sourcePID: 2_000_102,
            sourceIconData: nil,
            lyrics: SyncedLyrics(lines: [.init(time: 0, text: "内嵌歌词")])
        )
        embeddedTrack.title = "本地曲目"
        embeddedTrack.artist = "本地歌手"
        service.applyLyrics(to: &embeddedTrack)

        var sameTrackWithoutEmbedded = embeddedTrack
        sameTrackWithoutEmbedded.lyrics = nil
        service.applyLyrics(to: &sameTrackWithoutEmbedded)

        #expect(sameTrackWithoutEmbedded.artist == "本地歌手")
        #expect(sameTrackWithoutEmbedded.lyrics?.currentLine(at: 1) == "内嵌歌词")
    }

    @Test
    func bundleFallbackQueriesContentTitleWhileGlobalPlayerIsPaused() async throws {
        let harness = BundleMetadataTestHarness()
        let pausedQQMusic = NowPlayingSnapshot(
            title: "Paused Song",
            artist: "Singer",
            album: nil,
            artworkData: Data([0x01]),
            duration: 240,
            elapsedTime: 50,
            isPlaying: false,
            sourceApplication: "QQ音乐",
            sourceBundleIdentifier: "com.tencent.QQMusicMac",
            sourcePID: 100
        )
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: Data([0x09]),
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: pausedQQMusic,
            initialRemotePID: 100,
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [bilibili])
        #expect(service.snapshot?.title == "哔哩哔哩")
        #expect(service.snapshot?.artist == "正在播放音频")
        #expect(service.snapshot?.supportsControls == false)

        let request = try await harness.nextFetch()
        #expect(request.bundleID == "com.bilibili.bilibiliPC")
        await harness.completeFetch(request.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第1话 喵",
                artist: "",
                duration: 305,
                elapsedTime: 80.6,
                timestamp: "2027-01-01T06:25:16Z",
                playing: true,
                playbackRate: 1,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])

        _ = try await harness.nextSleep()
        #expect(service.snapshot?.title == "第1话 喵")
        #expect(service.snapshot?.artist == "")
        #expect(service.snapshot?.supportsControls == false)
        #expect(service.snapshot?.sourceApplication == "哔哩哔哩")
        #expect(service.snapshot?.sourceBundleIdentifier == "com.bilibili.bilibiliPC")
        #expect(service.snapshot?.sourcePID == 89445)
        #expect(service.snapshot?.sourceIconData == bilibili.iconData)
        #expect(service.snapshot?.lyrics == nil)
    }

    @Test
    func bundleFallbackRefreshesEpisodesRetainsArtworkDedupesAndRevertsOnPause() async throws {
        let harness = BundleMetadataTestHarness()
        let artwork = Data([0xAA, 0xBB])
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataRefreshInterval: .seconds(3),
            bundleMetadataEmptyInterval: .seconds(10),
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        var published: [NowPlayingSnapshot?] = []
        let cancellable = service.$snapshot.dropFirst().sink { published.append($0) }
        defer { cancellable.cancel() }

        service.resolveSnapshot(from: [bilibili])
        let first = try await harness.nextFetch()
        await harness.completeFetch(first.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第1话 喵",
                artist: "",
                artworkData: artwork.base64EncodedString(),
                duration: 305,
                elapsedTime: 10,
                timestamp: "2027-01-01T06:25:00Z",
                playing: true,
                playbackRate: 1,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        let firstSleep = try await harness.nextSleep()
        #expect(firstSleep.duration == .seconds(3))
        #expect(service.snapshot?.title == "第1话 喵")
        #expect(service.snapshot?.artworkData == artwork)
        let countAfterFirst = published.count

        await harness.releaseSleep(firstSleep.id)
        let second = try await harness.nextFetch()
        await harness.completeFetch(second.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第1话 喵",
                artist: "",
                artworkData: nil,
                duration: 305,
                elapsedTime: 13,
                timestamp: "2027-01-01T06:25:03Z",
                playing: true,
                playbackRate: 1,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        let secondSleep = try await harness.nextSleep()
        #expect(secondSleep.duration == .seconds(3))
        #expect(published.count == countAfterFirst)
        #expect(service.snapshot?.artworkData == artwork)

        await harness.releaseSleep(secondSleep.id)
        let third = try await harness.nextFetch()
        await harness.completeFetch(third.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第2话 汪",
                artist: "",
                duration: 310,
                elapsedTime: 1,
                timestamp: "2027-01-01T06:25:06Z",
                playing: true,
                playbackRate: 1,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        let thirdSleep = try await harness.nextSleep()
        #expect(thirdSleep.duration == .seconds(3))
        #expect(service.snapshot?.title == "第2话 汪")
        #expect(service.snapshot?.artworkData == nil)

        await harness.releaseSleep(thirdSleep.id)
        let fourth = try await harness.nextFetch()
        await harness.completeFetch(fourth.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第2话 汪",
                artist: "",
                playing: false,
                playbackRate: 0,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        let fourthSleep = try await harness.nextSleep()
        #expect(fourthSleep.duration == .seconds(10))
        #expect(service.snapshot?.title == "哔哩哔哩")
        #expect(service.snapshot?.artist == "正在播放音频")
    }

    @Test
    func bundleFallbackEmptyResponseBacksOffUsingEmptyInterval() async throws {
        let harness = BundleMetadataTestHarness()
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataRefreshInterval: .seconds(3),
            bundleMetadataEmptyInterval: .seconds(10),
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [bilibili])
        let request = try await harness.nextFetch()
        await harness.completeFetch(request.id, payloads: [])

        let sleep = try await harness.nextSleep()
        #expect(sleep.duration == .seconds(10))
        #expect(service.snapshot?.title == "哔哩哔哩")
        #expect(service.snapshot?.artist == "正在播放音频")
    }

    @Test
    func bundleFallbackSwitchingAppsCancelsPreviousTaskAndDiscardsLateResponse() async throws {
        let harness = BundleMetadataTestHarness()
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [101],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let chrome = AudioPlaybackSource(
            id: "chrome",
            processIdentifiers: [202],
            bundleIdentifier: "com.google.Chrome",
            applicationName: "Google Chrome",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [bilibili])
        let first = try await harness.nextFetch()
        #expect(first.bundleID == "com.bilibili.bilibiliPC")

        service.resolveSnapshot(from: [chrome])
        let second = try await harness.nextFetch()
        #expect(second.bundleID == "com.google.Chrome")

        await harness.completeFetch(second.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "Chrome Video",
                playing: true,
                processIdentifier: 202,
                bundleIdentifier: "com.google.Chrome"
            ),
        ])
        _ = try await harness.nextSleep()
        #expect(service.snapshot?.title == "Chrome Video")

        await harness.completeFetch(first.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "Stale Bilibili",
                playing: true,
                processIdentifier: 101,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        await Task.yield()
        #expect(service.snapshot?.title == "Chrome Video")
        #expect(service.snapshot?.sourceBundleIdentifier == "com.google.Chrome")
    }

    enum BundleCancellationTrigger: CaseIterable {
        case globalResume, playbackStopped, serviceStop
    }

    @Test(arguments: BundleCancellationTrigger.allCases)
    func bundleFallbackCancelsAndIgnoresLateResponse(trigger: BundleCancellationTrigger) async throws {
        let harness = BundleMetadataTestHarness()
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [bilibili])
        let request = try await harness.nextFetch()

        switch trigger {
        case .globalResume:
            let qqMusic = AudioPlaybackSource(
                id: "qqmusic",
                processIdentifiers: [300],
                bundleIdentifier: "com.tencent.QQMusicMac",
                applicationName: "QQ音乐",
                iconData: nil,
                isFrontmost: true
            )
            let payload = MediaRemoteAdapterPayload(
                title: "QQ Song",
                artist: "Artist",
                playing: true,
                processIdentifier: 300,
                bundleIdentifier: "com.tencent.QQMusicMac"
            )
            service.consumeAdapterPayload(payload, from: [qqMusic])
            #expect(service.snapshot?.title == "QQ Song")
        case .playbackStopped:
            service.resolveSnapshot(from: [])
            #expect(service.snapshot == nil)
        case .serviceStop:
            service.stop()
            #expect(service.snapshot == nil)
        }

        await harness.completeFetch(request.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "Late Bilibili",
                playing: true,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        await Task.yield()

        switch trigger {
        case .globalResume:
            #expect(service.snapshot?.title == "QQ Song")
        case .playbackStopped, .serviceStop:
            #expect(service.snapshot == nil)
        }
    }

    @Test
    func bundleFallbackFailedFetcherDegradesWithoutHanging() async throws {
        let harness = BundleMetadataTestHarness()
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { _, _ in false },
            bundleMetadataRefreshInterval: .seconds(3),
            bundleMetadataEmptyInterval: .seconds(10),
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [bilibili])
        let sleep = try await harness.nextSleep()
        #expect(sleep.duration == .seconds(10))
        #expect(service.snapshot?.title == "哔哩哔哩")
        #expect(service.snapshot?.artist == "正在播放音频")
    }

    @Test
    func bundleFallbackProcessIdentifierChangeTriggersImmediateRequery() async throws {
        let harness = BundleMetadataTestHarness()
        let initial = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [100],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let updated = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [200],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        service.resolveSnapshot(from: [initial])
        let first = try await harness.nextFetch()
        await harness.completeFetch(first.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "PID 100 Video",
                playing: true,
                processIdentifier: 100,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        _ = try await harness.nextSleep()
        #expect(service.snapshot?.title == "PID 100 Video")

        service.resolveSnapshot(from: [updated])
        let second = try await harness.nextFetch()
        await harness.completeFetch(second.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "PID 200 Video",
                playing: true,
                processIdentifier: 200,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        _ = try await harness.nextSleep()
        #expect(service.snapshot?.title == "PID 200 Video")
        #expect(service.snapshot?.sourcePID == 200)
    }

    @Test
    func emptyAdapterPayloadAllowsBilibiliFallbackWhileExplicitPauseWithoutPIDBlocksIt() async throws {
        let harness = BundleMetadataTestHarness()
        let bilibili = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: Data([0x09]),
            isFrontmost: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            systemAudioIsAudible: true,
            iconCache: emptyIconCache(),
            fetchBundleNowPlayingInfo: { bundleID, completion in
                Task { await harness.enqueueFetch(bundleID: bundleID, completion: completion) }
                return true
            },
            bundleMetadataSleep: { duration in
                try await harness.sleep(duration)
            }
        )
        defer { service.stop() }

        let empty = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("{}".utf8)))
        service.consumeAdapterPayload(empty, from: [bilibili])
        let fallback = try #require(service.snapshot)
        #expect(fallback.title == "哔哩哔哩")
        #expect(fallback.artist == "正在播放音频")
        #expect(fallback.supportsControls == false)

        let request = try await harness.nextFetch()
        #expect(request.bundleID == "com.bilibili.bilibiliPC")
        await harness.completeFetch(request.id, payloads: [
            MediaRemoteAdapterPayload(
                title: "第1话 喵",
                artist: "",
                playing: true,
                playbackRate: 1,
                processIdentifier: 89445,
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ),
        ])
        _ = try await harness.nextSleep()
        #expect(service.snapshot?.title == "第1话 喵")
        #expect(service.snapshot?.supportsControls == false)

        let pausedWithoutPID = try #require(
            MediaRemoteAdapterClient.decodeNowPlayingInfo(Data(#"{"playing":false}"#.utf8))
        )
        service.consumeAdapterPayload(pausedWithoutPID, from: [bilibili])
        #expect(service.snapshot == nil)

        let pausedOtherPID = try #require(
            MediaRemoteAdapterClient.decodeNowPlayingInfo(Data(#"{"playing":false,"processIdentifier":100}"#.utf8))
        )
        service.consumeAdapterPayload(pausedOtherPID, from: [bilibili])
        #expect(service.snapshot?.sourcePID == 89445)
    }

    @Test
    func artworkRefreshAwaitsThirdAttemptAndAppliesDelayedArtwork() async throws {
        let artwork = Data([0x10, 0x20, 0x30])
        let harness = ArtworkRefreshTestHarness()
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            iconCache: emptyIconCache(),
            usesAdapter: true,
            fetchArtworkNowPlayingInfo: { completion in
                Task { await harness.enqueueFetch(completion: completion) }
                return true
            },
            artworkRefreshSleep: { duration in
                await harness.recordSleep(duration)
            }
        )
        defer { service.stop() }

        let initial = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"Track","artist":"Artist","duration":180,"playing":true,
         "processIdentifier":2000101,"bundleIdentifier":"com.tencent.QQMusicMac"}
        """.utf8)))
        service.consumeAdapterPayload(initial, from: [])
        #expect(service.snapshot?.artworkData == nil)
        let refreshTask = try #require(service.artworkRefreshTask)

        let first = try await harness.nextFetch()
        await harness.completeFetch(first, payload: nil)

        let second = try await harness.nextFetch()
        await harness.completeFetch(second, payload: nil)

        let third = try await harness.nextFetch()
        #expect(service.artworkRefreshTask != nil)
        #expect(!refreshTask.isCancelled)
        let delayedPayload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(Data("""
        {"title":"Track","artist":"Artist","duration":180,"playing":true,
         "artworkData":"\(artwork.base64EncodedString())",
         "processIdentifier":2000101,"bundleIdentifier":"com.tencent.QQMusicMac"}
        """.utf8)))
        await harness.completeFetch(third, payload: delayedPayload)
        await refreshTask.value

        #expect(await harness.recordedSleeps() == [.milliseconds(250), .milliseconds(700), .seconds(1)])
        #expect(service.snapshot?.artworkData == artwork)
        #expect(service.artworkRefreshTask == nil)
    }

    private func audioFallback() -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            title: "Google Chrome",
            artist: "正在播放音频",
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true,
            sourceBundleIdentifier: "com.google.Chrome",
            supportsControls: false
        )
    }

    private func audioSource(id: String, pid: pid_t, icon: Data?) -> AudioPlaybackSource {
        AudioPlaybackSource(
            id: id,
            processIdentifiers: [pid],
            bundleIdentifier: "com.example.\(id)",
            applicationName: id,
            iconData: icon,
            isFrontmost: true
        )
    }

    private func emptyIconCache() -> ApplicationIconDataCache {
        ApplicationIconDataCache(
            genericIcons: [],
            waitForRetry: { throw CancellationError() },
            applicationURL: { _ in nil },
            fileIcon: { _ in nil },
            runningApplication: { _ in nil }
        )
    }

    private func iconImage() -> NSImage {
        NSImage(size: NSSize(width: 64, height: 64), flipped: false) { rect in
            NSColor(deviceRed: 0, green: 0, blue: 1, alpha: 1).setFill()
            rect.fill()
            return true
        }
    }

    private func snapshot(
        sourceBundleIdentifier: String?,
        sourcePID: pid_t?,
        sourceIconData: Data?,
        lyrics: SyncedLyrics? = nil
    ) -> NowPlayingSnapshot {
        NowPlayingSnapshot(
            title: "同一首歌",
            artist: "同一位歌手",
            album: nil,
            artworkData: Data([0x02]),
            duration: 180,
            elapsedTime: 10,
            isPlaying: true,
            sourceBundleIdentifier: sourceBundleIdentifier,
            sourcePID: sourcePID,
            sourceIconData: sourceIconData,
            lyrics: lyrics
        )
    }
}

private actor DeferredLyricsProvider {
    private var response: CheckedContinuation<LyricsSearchResult, Never>?
    private var requestWaiter: CheckedContinuation<Void, Never>?

    func load() async -> LyricsSearchResult {
        await withCheckedContinuation { continuation in
            response = continuation
            requestWaiter?.resume()
            requestWaiter = nil
        }
    }

    func waitForRequest() async {
        if response != nil { return }
        await withCheckedContinuation { requestWaiter = $0 }
    }

    func complete(with result: LyricsSearchResult) {
        response?.resume(returning: result)
        response = nil
    }
}

private actor BundleMetadataTestHarness {
    struct FetchRequest: Sendable {
        let id: UUID
        let bundleID: String
    }

    struct SleepRequest: Sendable {
        let id: UUID
        let duration: Duration
    }

    private var fetchQueue: [FetchRequest] = []
    private var fetchCompletions: [UUID: @MainActor ([MediaRemoteAdapterPayload]) -> Void] = [:]
    private var fetchWaiters: [CheckedContinuation<FetchRequest, any Error>] = []
    private var sleepQueue: [SleepRequest] = []
    private var sleepContinuations: [UUID: CheckedContinuation<Void, any Error>] = [:]
    private var cancelledSleepIDs: Set<UUID> = []
    private var sleepWaiters: [CheckedContinuation<SleepRequest, any Error>] = []

    func enqueueFetch(
        bundleID: String,
        completion: @escaping @MainActor ([MediaRemoteAdapterPayload]) -> Void
    ) {
        let request = FetchRequest(id: UUID(), bundleID: bundleID)
        fetchCompletions[request.id] = completion
        if !fetchWaiters.isEmpty {
            fetchWaiters.removeFirst().resume(returning: request)
        } else {
            fetchQueue.append(request)
        }
    }

    func nextFetch() async throws -> FetchRequest {
        if !fetchQueue.isEmpty {
            return fetchQueue.removeFirst()
        }
        return try await withCheckedThrowingContinuation { continuation in
            fetchWaiters.append(continuation)
        }
    }

    func completeFetch(_ id: UUID, payloads: [MediaRemoteAdapterPayload]) async {
        guard let completion = fetchCompletions.removeValue(forKey: id) else { return }
        await MainActor.run {
            completion(payloads)
        }
    }

    func sleep(_ duration: Duration) async throws {
        let id = UUID()
        let request = SleepRequest(id: id, duration: duration)
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                self.registerSleep(request: request, continuation: continuation)
            }
        } onCancel: {
            Task { await self.cancelSleep(id) }
        }
    }

    private func registerSleep(
        request: SleepRequest,
        continuation: CheckedContinuation<Void, any Error>
    ) {
        if Task.isCancelled || cancelledSleepIDs.remove(request.id) != nil {
            continuation.resume(throwing: CancellationError())
            return
        }
        sleepContinuations[request.id] = continuation
        if !sleepWaiters.isEmpty {
            sleepWaiters.removeFirst().resume(returning: request)
        } else {
            sleepQueue.append(request)
        }
    }

    func nextSleep() async throws -> SleepRequest {
        if !sleepQueue.isEmpty {
            return sleepQueue.removeFirst()
        }
        return try await withCheckedThrowingContinuation { continuation in
            sleepWaiters.append(continuation)
        }
    }

    func releaseSleep(_ id: UUID) {
        sleepContinuations.removeValue(forKey: id)?.resume()
    }

    private func cancelSleep(_ id: UUID) {
        if let continuation = sleepContinuations.removeValue(forKey: id) {
            continuation.resume(throwing: CancellationError())
        } else {
            cancelledSleepIDs.insert(id)
        }
    }
}

private actor ArtworkRefreshTestHarness {
    private var fetchQueue: [UUID] = []
    private var fetchCompletions: [UUID: @MainActor (MediaRemoteAdapterPayload?) -> Void] = [:]
    private var fetchWaiters: [CheckedContinuation<UUID, any Error>] = []
    private var sleeps: [Duration] = []

    func enqueueFetch(completion: @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void) {
        let id = UUID()
        fetchCompletions[id] = completion
        if !fetchWaiters.isEmpty {
            fetchWaiters.removeFirst().resume(returning: id)
        } else {
            fetchQueue.append(id)
        }
    }

    func nextFetch() async throws -> UUID {
        if !fetchQueue.isEmpty {
            return fetchQueue.removeFirst()
        }
        return try await withCheckedThrowingContinuation { continuation in
            fetchWaiters.append(continuation)
        }
    }

    func completeFetch(_ id: UUID, payload: MediaRemoteAdapterPayload?) async {
        guard let completion = fetchCompletions.removeValue(forKey: id) else { return }
        await MainActor.run {
            completion(payload)
        }
    }

    func recordSleep(_ duration: Duration) {
        sleeps.append(duration)
    }

    func recordedSleeps() -> [Duration] {
        sleeps
    }
}
