import AppKit
import CoreGraphics
import Foundation
import Testing
import XCTest

@testable import ZislaCore
@testable import ZislaKit

struct NowPlayingServiceTests {
    enum LiveQQMusicScenario: String, CaseIterable, Sendable {
        case minimized
        case otherAppFrontmost
        case otherPlaylist
        case anotherTrackPlaying
    }

    private static func liveQQMusicAXValue(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        _ = AXUIElementCopyAttributeValue(element, attribute as CFString, &value)
        return value
    }

    private static func liveQQMusicAXElement(_ element: AXUIElement, _ attribute: String) -> AXUIElement? {
        guard let value = liveQQMusicAXValue(element, attribute) else { return nil }
        return unsafeDowncast(value, to: AXUIElement.self)
    }

    private static func liveQQMusicAXLabels(_ element: AXUIElement) -> [String] {
        ["AXTitle", "AXValue", "AXDescription", "AXHelp"].compactMap {
            liveQQMusicAXValue(element, $0) as? String
        }
    }

    private static func liveQQMusicFrame(_ element: AXUIElement) -> CGRect? {
        guard let positionRef = liveQQMusicAXValue(element, kAXPositionAttribute as String),
              let sizeRef = liveQQMusicAXValue(element, kAXSizeAttribute as String) else { return nil }
        let position = positionRef as! AXValue
        let size = sizeRef as! AXValue
        var origin = CGPoint.zero
        var extent = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &origin), AXValueGetValue(size, .cgSize, &extent) else { return nil }
        return CGRect(origin: origin, size: extent)
    }

    private static func liveQQMusicApplication(_ pid: pid_t) -> AXUIElement {
        let application = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(application, 0.2)
        return application
    }

    private static func liveQQMusicFindLabel(
        pid: pid_t,
        matching labels: [String]
    ) -> AXUIElement? {
        let application = liveQQMusicApplication(pid)
        let windows = [
            liveQQMusicAXElement(application, kAXMainWindowAttribute as String),
            liveQQMusicAXElement(application, kAXFocusedWindowAttribute as String),
        ].compactMap { $0 }
            + (liveQQMusicAXValue(application, kAXWindowsAttribute as String) as? [AXUIElement] ?? [])
        let uniqueWindows = windows.reduce(into: [AXUIElement]()) { result, candidate in
            if !result.contains(where: { CFEqual($0, candidate) }) { result.append(candidate) }
        }
        for window in uniqueWindows {
            var outlineQueue: [AXUIElement] = [window]
            var outlineHead = 0
            var outlineBudget = 180
            while outlineHead < outlineQueue.count, outlineBudget > 0 {
                let node = outlineQueue[outlineHead]
                outlineHead += 1
                outlineBudget -= 1
                if liveQQMusicAXValue(node, kAXRoleAttribute as String) as? String == kAXOutlineRole {
                    let rows = (liveQQMusicAXValue(node, kAXVisibleRowsAttribute as String) as? [AXUIElement] ?? [])
                        + (liveQQMusicAXValue(node, kAXRowsAttribute as String) as? [AXUIElement] ?? [])
                    for row in rows {
                        var rowQueue: [AXUIElement] = [row]
                        var rowHead = 0
                        var rowBudget = 48
                        while rowHead < rowQueue.count, rowBudget > 0 {
                            let candidate = rowQueue[rowHead]
                            rowHead += 1
                            rowBudget -= 1
                            if liveQQMusicAXLabels(candidate).contains(where: { value in labels.contains(where: { value.contains($0) }) }) {
                                return row
                            }
                            rowQueue.append(contentsOf: (liveQQMusicAXValue(candidate, kAXChildrenAttribute as String) as? [AXUIElement] ?? []).prefix(16))
                        }
                    }
                }
                outlineQueue.append(contentsOf: (liveQQMusicAXValue(node, kAXChildrenAttribute as String) as? [AXUIElement] ?? []).prefix(32))
            }
        }
        var queue = uniqueWindows.map { (element: $0, depth: 0) }
        var head = 0
        var budget = 2_000
        while head < queue.count, budget > 0 {
            let item = queue[head]
            head += 1
            budget -= 1
            let values = liveQQMusicAXLabels(item.element)
            if values.contains(where: { value in labels.contains(where: { value.contains($0) }) }) { return item.element }
            let role = liveQQMusicAXValue(item.element, kAXRoleAttribute as String) as? String
            if role == kAXOutlineRole {
                for attribute in [kAXVisibleRowsAttribute as String, kAXRowsAttribute as String] {
                    if let rows = liveQQMusicAXValue(item.element, attribute) as? [AXUIElement] {
                        queue.append(contentsOf: rows.map { (element: $0, depth: item.depth + 1) })
                    }
                }
            }
            guard item.depth < 14 else { continue }
            let children = liveQQMusicAXValue(item.element, "AXChildren") as? [AXUIElement] ?? []
            queue.append(contentsOf: children.prefix(40).map { (element: $0, depth: item.depth + 1) })
        }
        return nil
    }

    private static func liveQQMusicPressLabel(pid: pid_t, labels: [String]) async -> Bool {
        let previousFrontmostPID = await MainActor.run { NSWorkspace.shared.frontmostApplication?.processIdentifier }
        let activated = await MainActor.run {
            guard let app = NSRunningApplication(processIdentifier: pid), !app.isTerminated else { return false }
            if app.isActive { return true }
            _ = app.unhide()
            return app.activate(options: [.activateAllWindows])
        }
        guard activated else {
            print("QQ Music activation request failed frontmost=\(previousFrontmostPID.map(String.init) ?? "nil")")
            return false
        }
        if await MainActor.run(body: { NSWorkspace.shared.frontmostApplication?.processIdentifier != pid }) {
            try? await Task.sleep(for: .milliseconds(150))
        }
        guard let element = liveQQMusicFindLabel(pid: pid, matching: labels) else {
            Issue.record("QQ Music accessibility tree did not contain the requested sidebar label")
            await MainActor.run {
                if previousFrontmostPID != pid,
                   NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                   let app = previousFrontmostPID.flatMap(NSRunningApplication.init(processIdentifier:)) {
                    _ = app.activate(options: [])
                }
            }
            return false
        }
        let row = MediaAppSpecialist.qqMusicSidebarRow(around: element)
        let target = row ?? element
        let clicked = await MediaAppSpecialist.postVerifiedForegroundClick(
            on: row ?? element, pid: pid, eventTag: 0x5A474C494445
        )
        let isSelected = liveQQMusicAXValue(target, kAXSelectedAttribute as String) as? Bool ?? false
        print("QQ Music sidebar row scenario labels=\(labels.joined(separator: ",")) row=\(row != nil) frame=\(liveQQMusicFrame(target).map(NSStringFromRect) ?? "nil") clicked=\(clicked) selected=\(isSelected)")
        try? await Task.sleep(for: .milliseconds(80))
        await MainActor.run {
            if previousFrontmostPID != pid,
               NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
               let app = previousFrontmostPID.flatMap(NSRunningApplication.init(processIdentifier:)) {
                _ = app.activate(options: [])
            }
        }
        return clicked
    }

    private static func liveQQMusicSetMinimized(pid: pid_t, _ minimized: Bool) -> Bool {
        let application = liveQQMusicApplication(pid)
        guard let window = Self.liveQQMusicAXElement(application, kAXMainWindowAttribute as String)
            ?? Self.liveQQMusicAXElement(application, kAXFocusedWindowAttribute as String)
            ?? (Self.liveQQMusicAXValue(application, kAXWindowsAttribute as String) as? [AXUIElement])?.first else {
            return false
        }
        return AXUIElementSetAttributeValue(
            window,
            kAXMinimizedAttribute as CFString,
            minimized ? kCFBooleanTrue : kCFBooleanFalse
        ) == .success
    }

    @Test(.serialized, arguments: LiveQQMusicScenario.allCases)
    @MainActor
    func liveQQMusicFavoritesScenarios(_ scenario: LiveQQMusicScenario) async throws {
        guard ProcessInfo.processInfo.environment["ZISLA_LIVE_QQ_MUSIC_SCENARIOS"] == "1" else { return }
        if let selected = ProcessInfo.processInfo.environment["ZISLA_LIVE_QQ_MUSIC_SCENARIO"],
           selected != scenario.rawValue { return }
        let initialIdle = min(
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
        )
        guard initialIdle > 180 else {
            print("Skipped live QQ Music scenario because the desktop was active")
            return
        }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.tencent.QQMusicMac").first else {
            print("Skipped live QQ Music scenario because QQ Music is not running")
            return
        }
        guard !app.isActive,
              let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              frontmostPID != app.processIdentifier else {
            print("Skipped live QQ Music scenario because QQ Music is already the active app")
            return
        }
        guard !AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier) else {
            print("Skipped live QQ Music scenario because QQ Music is already playing")
            return
        }

        let application = Self.liveQQMusicApplication(app.processIdentifier)
        let window = (Self.liveQQMusicAXValue(application, "AXWindows") as? [AXUIElement])?.first
        let wasMinimized = window.flatMap { Self.liveQQMusicAXValue($0, "AXMinimized") as? Bool } ?? true
        let cursorBefore = NSEvent.mouseLocation
        let setMinimized = { (value: Bool) in
            _ = Self.liveQQMusicSetMinimized(pid: app.processIdentifier, value)
        }
        defer {
            _ = MediaAppSpecialist.pressQQMusicMenuItem(pid: app.processIdentifier, labels: ["暂停"])
            setMinimized(wasMinimized)
        }

        switch scenario {
        case .minimized:
            setMinimized(true)
        case .otherAppFrontmost:
            setMinimized(false)
        case .otherPlaylist:
            setMinimized(false)
            try await Task.sleep(for: .milliseconds(300))
            guard await Self.liveQQMusicPressLabel(pid: app.processIdentifier, labels: ["最近·N", "最近"]) else {
                Issue.record("The Recent sidebar row must open before Favorites playback starts")
                setMinimized(wasMinimized)
                return
            }
            try await Task.sleep(for: .milliseconds(500))
            setMinimized(true)
        case .anotherTrackPlaying:
            setMinimized(false)
            try await Task.sleep(for: .milliseconds(300))
            guard MediaAppSpecialist.pressQQMusicMenuItem(pid: app.processIdentifier, labels: ["播放", "继续播放"]) else {
                Issue.record("QQ Music must start its current track before switching playlists")
                setMinimized(wasMinimized)
                return
            }
            try await Task.sleep(for: .milliseconds(700))
            guard MediaAppSpecialist.pressQQMusicMenuItem(pid: app.processIdentifier, labels: ["下一首", "下一曲", "下一首歌"]) else {
                Issue.record("QQ Music must advance to another track before Favorites playback starts")
                setMinimized(wasMinimized)
                return
            }
            try await Task.sleep(for: .milliseconds(700))
            setMinimized(true)
        }

        var state = MediaAppSpecialist.DailyMixState()
        let deadline = ContinuousClock.now + .seconds(15)
        while !AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier), ContinuousClock.now < deadline {
            guard CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 2,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID,
                  NSEvent.mouseLocation == cursorBefore else {
                print("Skipped live QQ Music scenario because desktop input or focus changed")
                return
            }
            await MediaAppSpecialist.stepQQMusicFavorites(
                pid: app.processIdentifier, state: &state, eventTag: 0x5A474C494445
            )
            try await Task.sleep(for: .milliseconds(200))
        }

        #expect(state.playPressCount == 1)
        #expect(AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier))
        #expect(NSEvent.mouseLocation == cursorBefore)
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID)
    }

    @Test
    func favoriteChecksCurrentStateAndNeverTogglesTwice() async throws {
        for initial: Bool? in [true, false, nil] {
            var state = initial
            var writes = 0
            let done = try await MediaAppSpecialist.ensureFavorite(read: { state }, add: {
                writes += 1
                state = true
                return true
            }, sleep: { _ in })
            #expect(done == (initial != nil))
            #expect(writes == (initial == false ? 1 : 0))
        }
        var writes = 0
        let stale = try await MediaAppSpecialist.ensureFavorite(read: { false }, add: {
            writes += 1
            return true
        }, sleep: { _ in })
        #expect(!stale && writes == 1)
    }

    @Test
    func adapterStreamOmitsArtworkUntilTheDedicatedMetadataRefresh() {
        let arguments = MediaRemoteAdapterClient.streamArguments()

        #expect(arguments == ["stream", "--no-diff", "--debounce=80", "--no-artwork"])
    }

    @Test
    func mediaRemoteDictionaryParsesMetadataAndPlaybackClock() throws {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let artwork = Data([0x01, 0x02, 0x03])
        let dictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoAlbum": "Album",
            "kMRMediaRemoteNowPlayingInfoDuration": NSNumber(value: 120),
            "kMRMediaRemoteNowPlayingInfoElapsedTime": NSNumber(value: 30),
            "kMRMediaRemoteNowPlayingInfoTimestamp": timestamp,
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
            "kMRMediaRemoteNowPlayingInfoArtworkData": artwork,
            "kMRMediaRemoteNowPlayingInfoRepeatMode": NSNumber(value: 2),
            "kMRMediaRemoteNowPlayingInfoShuffleMode": NSNumber(value: 1),
            "kMRMediaRemoteNowPlayingInfoIsInWishList": NSNumber(value: true),
        ]

        let snapshot = try #require(NowPlayingService.parse(dictionary))

        #expect(snapshot.title == "Track")
        #expect(snapshot.artist == "Artist")
        #expect(snapshot.isPlaying)
        #expect(snapshot.artworkData == artwork)
        #expect(snapshot.elapsedTime(at: timestamp.addingTimeInterval(12)) == 42)
        #expect(snapshot.playbackMode == .repeatOne)
        #expect(snapshot.supportsPlaybackModeControl)
        #expect(snapshot.isFavorite == true)
        #expect(snapshot.favoriteControl == .wishList)
    }

    @Test
    func mediaRemoteDictionaryWithoutPlaybackRateKeepsTheFallbackState() throws {
        let dictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
        ]

        let snapshot = try #require(
            NowPlayingService.parse(dictionary, fallbackIsPlaying: true)
        )

        #expect(snapshot.isPlaying)
    }

    @Test
    func adapterPayloadParsesSystemNowPlayingMetadata() throws {
        let artwork = Data([0x01, 0x02, 0x03])
        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "国际孤独等级",
                "artist": "Gareth.T",
                "album": "国际孤独等级",
                "artworkData": "\(artwork.base64EncodedString())",
                "duration": 193,
                "elapsedTime": 67,
                "timestamp": "2026-07-20T23:22:03Z",
                "playing": true,
                "processIdentifier": 1339,
                "bundleIdentifier": "com.tencent.QQMusicMac",
                "repeatMode": 2,
                "shuffleMode": 1
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)

        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))

        #expect(snapshot.title == "国际孤独等级")
        #expect(snapshot.artist == "Gareth.T")
        #expect(snapshot.artworkData == artwork)
        #expect(snapshot.isPlaying)
        #expect(snapshot.sourcePID == 1339)
        #expect(snapshot.sourceBundleIdentifier == "com.tencent.QQMusicMac")
        #expect(snapshot.playbackMode == .repeatOne)
        #expect(snapshot.supportsPlaybackModeControl)
    }

    @Test
    func adapterPayloadTreatsBlankSourceIdentityAsMissing() throws {
        let data = try #require(
            """
            {
              "title": "Track",
              "artist": "Artist",
              "bundleIdentifier": "   "
            }
            """.data(using: .utf8)
        )

        let payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(data))

        #expect(payload.bundleIdentifier == "   ")
        #expect(NowPlayingService.parseAdapter(payload)?.sourceBundleIdentifier == nil)
    }

    @Test
    func adapterPayloadWithoutPlaybackFieldsKeepsThePreviousPlaybackState() throws {
        let payload = MediaRemoteAdapterPayload(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 30,
            timestamp: nil,
            playing: nil,
            playbackRate: nil,
            processIdentifier: 1339,
            bundleIdentifier: "com.tencent.QQMusicMac",
            parentApplicationBundleIdentifier: nil,
            mediaType: nil,
            isVideosApp: nil,
            repeatMode: nil,
            shuffleMode: nil,
            isInWishList: nil,
            isLiked: nil,
            supportsWishlisting: nil,
            supportsIsLiked: nil
        )

        let snapshot = try #require(
            NowPlayingService.parseAdapter(payload, fallbackIsPlaying: true)
        )

        #expect(snapshot.isPlaying)
    }

    @Test
    func adapterPlaybackRateOverridesFallbackPlaybackState() throws {
        let payload = MediaRemoteAdapterPayload(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 30,
            timestamp: nil,
            playing: nil,
            playbackRate: 0,
            processIdentifier: 1339,
            bundleIdentifier: "com.tencent.QQMusicMac",
            parentApplicationBundleIdentifier: nil,
            mediaType: nil,
            isVideosApp: nil,
            repeatMode: nil,
            shuffleMode: nil,
            isInWishList: nil,
            isLiked: nil,
            supportsWishlisting: nil,
            supportsIsLiked: nil
        )

        let snapshot = NowPlayingService.parseAdapter(
            payload,
            fallbackIsPlaying: true
        )

        #expect(snapshot?.isPlaying == false)
    }

    @Test
    func adapterGetResponseDecodesArtworkPayload() throws {
        let artwork = Data([0x04, 0x05, 0x06])
        let data = try #require(
            """
            {
              "title": "自动切换后的曲目",
              "artist": "Artist",
              "artworkData": "\(artwork.base64EncodedString())",
              "duration": 180,
              "playing": true
            }
            """.data(using: .utf8)
        )

        let payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(data))

        #expect(payload.title == "自动切换后的曲目")
        #expect(Data(base64Encoded: try #require(payload.artworkData)) == artwork)
    }

    @Test
    func mediaRemoteUsesAlbumAsPodcastAttributionWhenArtistIsMissing() throws {
        let dictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "本期节目",
            "kMRMediaRemoteNowPlayingInfoAlbum": "节目名称",
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
        ]

        let snapshot = try #require(NowPlayingService.parse(dictionary))

        #expect(snapshot.title == "本期节目")
        #expect(snapshot.artist == "节目名称")
    }

    @Test
    func sameTrackMetadataRefreshRetainsExistingArtwork() throws {
        let artwork = Data([0x01, 0x02, 0x03])
        let previous = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: "Album",
            artworkData: artwork,
            duration: 120,
            elapsedTime: 20,
            isPlaying: true
        )
        let refresh = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: "Album",
            artworkData: nil,
            duration: 120,
            elapsedTime: 21,
            isPlaying: true
        )

        let merged = NowPlayingService.mergingMetadata(refresh, previous: previous)

        #expect(merged.artworkData == artwork)
    }

    @Test
    func adapterVideoMediaTypeDecodesActorsFromArtist() throws {
        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "某部电影",
                "artist": "张三 / 李四",
                "album": "电影原声",
                "duration": 7200,
                "elapsedTime": 120,
                "playing": true,
                "processIdentifier": 4242,
                "bundleIdentifier": "com.apple.TV",
                "mediaType": "kMRMediaRemoteNowPlayingInfoTypeVideo"
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))

        #expect(snapshot.isVideo)
        #expect(snapshot.title == "某部电影")
        #expect(snapshot.artist == "张三 / 李四")
        #expect(snapshot.sourceBundleIdentifier == "com.apple.TV")
    }

    @Test
    func videoAlbumIsNotUsedAsActorWhenArtistIsMissing() throws {
        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "某部电影",
                "album": "系列名称",
                "playing": true,
                "bundleIdentifier": "com.tencent.tenvideo",
                "mediaType": "kMRMediaRemoteNowPlayingInfoTypeVideo"
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))

        #expect(snapshot.isVideo)
        #expect(snapshot.artist.isEmpty)
        #expect(snapshot.album == "系列名称")
    }

    @Test
    func appIdentityAloneIsNotTreatedAsVideo() throws {
        #expect(
            !NowPlayingService.isVideoMedia(
                mediaType: nil,
                isVideosApp: nil
            )
        )
        #expect(
            !NowPlayingService.isVideoMedia(
                mediaType: "",
                isVideosApp: false
            )
        )

        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "某剧集",
                "artist": "主演甲",
                "playing": true,
                "bundleIdentifier": "com.tencent.tenvideo"
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))
        #expect(!snapshot.isVideo)
        #expect(snapshot.artist == "主演甲")
    }

    @Test
    func adapterIsVideosAppMarksVideoWithoutMediaType() throws {
        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "某剧集",
                "artist": "主演甲",
                "album": "节目名",
                "playing": true,
                "bundleIdentifier": "com.tencent.tenvideo",
                "isVideosApp": true
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))
        #expect(snapshot.isVideo)
        #expect(snapshot.artist == "主演甲")
        #expect(snapshot.album == "节目名")
    }

    @Test
    func musicPayloadIsNotTreatedAsVideo() throws {
        #expect(
            !NowPlayingService.isVideoMedia(
                mediaType: "kMRMediaRemoteNowPlayingInfoTypeMusic",
                isVideosApp: nil
            )
        )
        #expect(
            !NowPlayingService.isVideoMedia(
                mediaType: nil,
                isVideosApp: false
            )
        )

        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "国际孤独等级",
                "artist": "Gareth.T",
                "playing": true,
                "bundleIdentifier": "com.tencent.QQMusicMac",
                "mediaType": "Music"
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))
        #expect(!snapshot.isVideo)
        #expect(snapshot.artist == "Gareth.T")
        #expect(!snapshot.supportsPlaybackModeControl)
    }

    @Test
    func mediaRemoteDictionaryParsesVideoMediaTypeAndIsVideosApp() throws {
        let videoType: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "剧集",
            "kMRMediaRemoteNowPlayingInfoArtist": "演员A",
            "kMRMediaRemoteNowPlayingInfoMediaType": "kMRMediaRemoteNowPlayingInfoTypeVideo",
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
        ]
        let typed = try #require(NowPlayingService.parse(videoType))
        #expect(typed.isVideo)
        #expect(typed.artist == "演员A")

        let videosApp: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "剧集",
            "kMRMediaRemoteNowPlayingInfoArtist": "演员B",
            "kMRMediaRemoteNowPlayingInfoIsVideosApp": NSNumber(value: true),
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
        ]
        let flagged = try #require(NowPlayingService.parse(videosApp))
        #expect(flagged.isVideo)
    }

    @Test
    func sameTrackMetadataRefreshRetainsSourceIconAndVideoFlag() {
        let icon = Data([0x0A, 0x0B])
        let previous = NowPlayingSnapshot(
            title: "剧集",
            artist: "演员",
            album: nil,
            artworkData: Data([0x01]),
            duration: 3600,
            elapsedTime: 10,
            isPlaying: true,
            isVideo: true,
            sourceIconData: icon
        )
        let refresh = NowPlayingSnapshot(
            title: "剧集",
            artist: "演员",
            album: nil,
            artworkData: nil,
            duration: 3600,
            elapsedTime: 12,
            isPlaying: false,
            isVideo: false,
            sourceIconData: nil
        )

        let merged = NowPlayingService.mergingMetadata(refresh, previous: previous)

        #expect(merged.sourceIconData == icon)
        #expect(merged.isVideo)
        #expect(merged.artworkData == Data([0x01]))
    }

    @Test
    func newTrackDoesNotReusePreviousArtwork() {
        let previous = NowPlayingSnapshot(
            title: "First",
            artist: "Artist",
            album: nil,
            artworkData: Data([0x01]),
            duration: 120,
            elapsedTime: 20,
            isPlaying: true
        )
        let refresh = NowPlayingSnapshot(
            title: "Second",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 0,
            isPlaying: true
        )

        let merged = NowPlayingService.mergingMetadata(refresh, previous: previous)

        #expect(merged.artworkData == nil)
    }

    @Test
    func sameTrackMetadataRefreshMergesLaterArtwork() {
        let artwork = Data([0x04, 0x05, 0x06])
        let previous = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: "Album",
            artworkData: nil,
            duration: 120,
            elapsedTime: 20,
            isPlaying: true
        )
        let refresh = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: "Album",
            artworkData: artwork,
            duration: 120,
            elapsedTime: 21,
            isPlaying: true
        )

        let merged = NowPlayingService.mergingMetadata(refresh, previous: previous)

        #expect(merged.artworkData == artwork)
    }

    @Test
    func playbackModesMapToVerifiedMediaRemoteValues() {
        #expect(NowPlayingPlaybackMode.sequential.mediaRemoteRepeatMode == 1)
        #expect(NowPlayingPlaybackMode.sequential.mediaRemoteShuffleMode == 1)
        #expect(NowPlayingPlaybackMode.repeatOne.mediaRemoteRepeatMode == 2)
        #expect(NowPlayingPlaybackMode.repeatOne.mediaRemoteShuffleMode == 1)
        #expect(NowPlayingPlaybackMode.random.mediaRemoteRepeatMode == 1)
        #expect(NowPlayingPlaybackMode.random.mediaRemoteShuffleMode == 3)
        #expect(NowPlayingService.playbackMode(repeatMode: 3, shuffleMode: 3) == .random)
    }

    @Test
    func adapterPlaybackModeCacheOnlySurvivesForTheSameTrack() {
        #expect(
            NowPlayingService.resolvedAdapterPlaybackMode(
                incoming: .random,
                cached: .sequential,
                cachedIdentityMatches: true
            ) == .random
        )
        #expect(
            NowPlayingService.resolvedAdapterPlaybackMode(
                incoming: nil,
                cached: .repeatOne,
                cachedIdentityMatches: true
            ) == .repeatOne
        )
        #expect(
            NowPlayingService.resolvedAdapterPlaybackMode(
                incoming: nil,
                cached: .repeatOne,
                cachedIdentityMatches: false
            ) == nil
        )
    }

    @Test
    func approximatePlaybackModeCycleKeepsTheExpectedOrder() {
        let first = NowPlayingService.nextPlaybackMode(after: .sequential)
        let second = NowPlayingService.nextPlaybackMode(after: first)
        let third = NowPlayingService.nextPlaybackMode(after: second)

        #expect(first == .repeatOne)
        #expect(second == .random)
        #expect(third == .sequential)
    }

    @Test
    func qqMusicCycleNeedsAnObservedOrCachedModeBeforeChoosingATarget() {
        #expect(
            MediaAppSpecialist.cycleTargetMode(observedMode: .repeatOne, fallback: .sequential)
                == .random
        )
        #expect(
            MediaAppSpecialist.cycleTargetMode(observedMode: nil, fallback: .random)
                == .sequential
        )
        #expect(
            MediaAppSpecialist.cycleTargetMode(observedMode: nil, fallback: nil) == nil
        )
    }

    @Test
    func qqMusicModeControlFallsBackToCoordinatesWithoutAnAccessibilityPressAction() throws {
        let resolution = try #require(
            MediaAppSpecialist.playbackModeControlResolution(
                for: ["播放模式（单曲循环）", "单曲循环"],
                hasPressableTarget: false
            )
        )

        #expect(resolution.mode == .repeatOne)
        #expect(resolution.usesCoordinateClick)
    }

    @Test
    func cachedPlaybackModeDoesNotInventControlCapability() {
        var snapshot = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 120,
            elapsedTime: 30,
            isPlaying: true
        )

        snapshot.playbackMode = .random

        #expect(!snapshot.supportsPlaybackModeControl)
    }

    @Test
    func playbackModeAdapterCommandsMatchMediaRemoteModeValues() {
        #expect(
            NowPlayingService.playbackModeAdapterCommands(.sequential)
                == [["shuffle", "1"], ["repeat", "1"]]
        )
        #expect(
            NowPlayingService.playbackModeAdapterCommands(.repeatOne)
                == [["shuffle", "1"], ["repeat", "2"]]
        )
        #expect(
            NowPlayingService.playbackModeAdapterCommands(.random)
                == [["repeat", "1"], ["shuffle", "3"]]
        )

        for mode in NowPlayingPlaybackMode.allCases {
            let commands = NowPlayingService.playbackModeAdapterCommands(mode)
            #expect(commands.contains(where: { $0.first == "shuffle" }))
            #expect(commands.contains(where: { $0.first == "repeat" }))
            #expect(
                commands.contains {
                    $0 == ["shuffle", "\(mode.mediaRemoteShuffleMode)"]
                }
            )
            #expect(
                commands.contains {
                    $0 == ["repeat", "\(mode.mediaRemoteRepeatMode)"]
                }
            )
        }
    }

    @Test
    func favoriteCommandsSupportAddingAndRemovingWishListItems() {
        #expect(
            NowPlayingService.favoriteCommand(isFavorite: false, control: .wishList)
                == .addTrackToWishList
        )
        #expect(
            NowPlayingService.favoriteCommand(isFavorite: true, control: .wishList)
                == .removeTrackFromWishList
        )
        #expect(
            NowPlayingService.favoriteCommand(isFavorite: true, control: .like) == .likeTrack
        )
    }

    @Test
    func staleFavoriteStateDoesNotConfirmAnOptimisticOverride() {
        #expect(
            !NowPlayingService.favoriteStateConfirmsOverride(observed: true, expected: false)
        )
        #expect(
            NowPlayingService.favoriteStateConfirmsOverride(observed: false, expected: false)
        )
        #expect(
            !NowPlayingService.favoriteStateConfirmsOverride(observed: nil, expected: false)
        )
        #expect(
            NowPlayingService.favoriteStateConfirmsOverride(observed: true, expected: nil)
        )
    }

    @Test
    func advertisedFavoriteCapabilityIsAvailableBeforeItsStateArrives() throws {
        let data = try #require(
            """
            {
              "type": "data",
              "diff": false,
              "payload": {
                "title": "Track",
                "artist": "Artist",
                "playing": true,
                "supportsIsLiked": true
              }
            }
            """.data(using: .utf8)
        )
        let event = try JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: data)
        let snapshot = try #require(NowPlayingService.parseAdapter(event.payload))

        #expect(snapshot.favoriteControl == .like)
        #expect(snapshot.isFavorite == nil)
    }

    @Test @MainActor
    func qqMusicAccessibilityLabelsExposeTheRealFavoriteState() {
        #expect(MediaAppSpecialist.favoriteState(for: ["从我喜欢删除"]) == true)
        #expect(MediaAppSpecialist.favoriteState(for: ["添加到我喜欢"]) == false)
        #expect(MediaAppSpecialist.favoriteState(for: ["取消收藏此歌曲"]) == true)
        #expect(MediaAppSpecialist.favoriteState(for: ["添加到收藏"]) == false)
        // Observed favorite-menu label in the QQ Music 11.7 menu bar playback controls.
        #expect(MediaAppSpecialist.favoriteState(for: ["取消喜欢"]) == true)
        #expect(MediaAppSpecialist.favoriteState(for: ["喜欢歌曲"]) == false)
        #expect(MediaAppSpecialist.favoriteState(for: ["播放", "下一首"]) == nil)
    }

    @Test @MainActor
    func qqMusicAccessibilityPermissionIsOnlyPromptedOncePerLaunch() {
        #expect(
            MediaAppSpecialist.shouldRequestAccessibilityPrompt(
                isTrusted: false,
                hasRequestedInCurrentLaunch: false
            )
        )
        #expect(
            !MediaAppSpecialist.shouldRequestAccessibilityPrompt(
                isTrusted: false,
                hasRequestedInCurrentLaunch: true
            )
        )
        #expect(
            !MediaAppSpecialist.shouldRequestAccessibilityPrompt(
                isTrusted: true,
                hasRequestedInCurrentLaunch: false
            )
        )
    }

    @Test @MainActor
    func qqMusicClickPointUsesFrameCenterAndRejectsInvalidSize() {
        let point = MediaAppSpecialist.clickPoint(
            position: CGPoint(x: 100, y: 200),
            size: CGSize(width: 40, height: 20)
        )
        #expect(point == CGPoint(x: 120, y: 210))

        #expect(
            MediaAppSpecialist.clickPoint(
                position: CGPoint(x: 0, y: 0),
                size: CGSize(width: 0, height: 20)
            ) == nil
        )
        #expect(
            MediaAppSpecialist.clickPoint(
                position: CGPoint(x: 0, y: 0),
                size: CGSize(width: 20, height: -4)
            ) == nil
        )
        #expect(
            MediaAppSpecialist.clickPoint(
                position: CGPoint(x: CGFloat.nan, y: 0),
                size: CGSize(width: 10, height: 10)
            ) == nil
        )
    }

    @Test @MainActor
    func qqMusicPlayModeAndFavoriteLabelMatchingUsesAccessibilityCopy() {
        #expect(
            MediaAppSpecialist.matchesPlayModeLabels(["播放模式（顺序播放）"])
        )
        #expect(MediaAppSpecialist.matchesPlayModeLabels(["随机播放"]))
        #expect(MediaAppSpecialist.matchesPlayModeLabels(["列表循环"]))
        #expect(!MediaAppSpecialist.matchesPlayModeLabels(["播放", "下一首"]))
        #expect(!MediaAppSpecialist.matchesPlayModeLabels(["", "   "]))

        #expect(MediaAppSpecialist.matchesFavoriteLabels(["从我喜欢删除"]))
        #expect(MediaAppSpecialist.matchesFavoriteLabels(["添加到我喜欢"]))
        #expect(MediaAppSpecialist.favoriteState(for: ["喜欢歌曲", "从我喜欢删除"]) == true)
        #expect(MediaAppSpecialist.favoriteState(for: ["喜欢歌曲", "添加到我喜欢"]) == false)
        #expect(!MediaAppSpecialist.matchesFavoriteLabels(["播放模式（顺序播放）"]))
        #expect(!MediaAppSpecialist.matchesFavoriteLabels(["播放", "暂停"]))
    }

    @Test @MainActor
    func qqMusicMenuMappingsTargetPressableItems() {
        #expect(
            MediaAppSpecialist.qqMusicMenuLabels(for: .next)?.contains("下一首") == true
        )
        #expect(
            MediaAppSpecialist.qqMusicMenuLabels(for: .previous)?.contains("上一首") == true
        )
        #expect(
            MediaAppSpecialist.qqMusicFavoriteMenuLabels.contains("喜欢")
        )
        #expect(
            MediaAppSpecialist.qqMusicFavoriteMenuLabels.contains("取消喜欢")
        )
        #expect(
            MediaAppSpecialist.qqMusicFavoriteMenuLabels.contains("喜欢歌曲")
        )
        #expect(
            MediaAppSpecialist.qqMusicPlaybackModeMenuLabels(after: .sequential) == ["单曲循环"]
        )
        #expect(
            MediaAppSpecialist.qqMusicPlaybackModeMenuLabels(after: .repeatOne) == ["随机播放"]
        )
        #expect(
            MediaAppSpecialist.qqMusicPlaybackModeMenuLabels(after: .random) == ["顺序播放"]
        )
    }

    private static let loadedDailyMix = MediaAppSpecialist.DailyMixPage.dailyPlaylist(playLinks: 1, groupSizes: [1, 4, 30])

    @Test
    func qqMusicDailyMixRequiresAnUnambiguousLoadedPlaylistBeforePlaying() {
        var state = MediaAppSpecialist.DailyMixState()
        let start = ContinuousClock.now
        func next(_ page: MediaAppSpecialist.DailyMixPage, after seconds: Int) -> MediaAppSpecialist.DailyMixAction {
            let time = start + .seconds(seconds)
            return MediaAppSpecialist.nextDailyMixAction(for: page, state: &state, now: time)
        }
        let other = MediaAppSpecialist.DailyMixPage.other(hasRecommendationsTab: true)
        #expect(next(.other(hasRecommendationsTab: false), after: 0) == .wait)
        #expect(next(other, after: 0) == .selectRecommendations)
        #expect(next(other, after: 1) == .wait)
        #expect(next(other, after: 2) == .selectRecommendations)
        #expect(next(.recommendationsCard, after: 2) == .openCard)
        #expect(next(other, after: 3) == .wait)
        #expect(next(.dailyPlaylist(playLinks: 1, groupSizes: [1, 4, 10]), after: 3) == .wait)
        #expect(next(.dailyPlaylist(playLinks: 0, groupSizes: [30]), after: 3) == .wait)
        #expect(next(.dailyPlaylist(playLinks: 2, groupSizes: [30]), after: 3) == .wait)
        #expect(next(Self.loadedDailyMix, after: 3) == .pressPlay(coordinateFallback: false))
        #expect(next(.recommendationsCard, after: 5) == .wait)
        #expect(next(other, after: 5) == .wait)
        #expect(!state.shouldScan(at: start + .seconds(4)))
        #expect(next(Self.loadedDailyMix, after: 5) == .pressPlay(coordinateFallback: true))
        #expect(!state.shouldScan(at: start + .seconds(8)))
    }

    @Test @MainActor
    func qqMusicDailyLoopWaitsForPlaylistPlayRequestBeforeAcceptingAudio() async throws {
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) }
        )

        var clock = ContinuousClock.now
        var steps = 0
        var playing = false
        let playedAfterRequest = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (playing, nil) },
            step: { state in
                steps += 1
                let page: MediaAppSpecialist.DailyMixPage = steps == 1
                    ? .recommendationsCard
                    : Self.loadedDailyMix
                if steps == 2 { playing = true }
                _ = MediaAppSpecialist.nextDailyMixAction(for: page, state: &state, now: clock)
            },
            now: { clock },
            sleep: { clock += $0 },
            timeout: .seconds(2)
        )
        #expect(playedAfterRequest)
        #expect(steps == 2)

        var scans = 0
        let unchangedAudio = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, nil) },
            step: { state in
                scans += 1
                _ = MediaAppSpecialist.nextDailyMixAction(for: Self.loadedDailyMix, state: &state, now: clock)
            },
            now: { clock },
            sleep: { clock += $0 },
            timeout: .seconds(5)
        )
        #expect(scans == 2, "Do not scan the accessibility tree while waiting for playback")
        #expect(!unchangedAudio, "A previous track can keep playing even when the playlist button does nothing")

        var active = false
        let changedBeforePress = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { active },
            playback: { (active, nil) },
            step: { state in
                #expect(active)
                _ = MediaAppSpecialist.nextDailyMixAction(for: Self.loadedDailyMix, state: &state, now: clock)
            },
            now: { clock },
            sleep: { clock += $0; active = true },
            timeout: .milliseconds(600)
        )
        #expect(!changedBeforePress, "Restoring the previous queue during a cold launch must not confirm the playlist")

        var track = NowPlayingSnapshot(
            title: "Previous", artist: "Artist", album: nil, artworkData: nil, duration: 180, elapsedTime: 1, isPlaying: true
        )
        let changedTrack = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, track) },
            step: { state in
                _ = MediaAppSpecialist.nextDailyMixAction(for: Self.loadedDailyMix, state: &state, now: clock)
            },
            now: { clock },
            sleep: {
                clock += $0
                if track.elapsedTime == 2 { track.title = "Daily" }
                track.elapsedTime = 2
            },
            timeout: .milliseconds(600)
        )
        #expect(changedTrack && track.title == "Daily")

        var sameTrack = NowPlayingSnapshot(
            title: "Same", artist: "Artist", album: nil, artworkData: nil, duration: 180, elapsedTime: 45, isPlaying: true
        )
        let restartedSameTrack = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, sameTrack) },
            step: { state in
                _ = MediaAppSpecialist.nextDailyMixAction(for: Self.loadedDailyMix, state: &state, now: clock)
            },
            now: { clock },
            sleep: {
                clock += $0
                sameTrack.elapsedTime = 1
            },
            timeout: .milliseconds(600)
        )
        #expect(restartedSameTrack)

        var advancingTrack = NowPlayingSnapshot(
            title: "Same", artist: "Artist", album: nil, artworkData: nil, duration: 180, elapsedTime: 45, isPlaying: true
        )
        let stillAdvancing = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, advancingTrack) },
            step: { state in
                _ = MediaAppSpecialist.nextDailyMixAction(for: Self.loadedDailyMix, state: &state, now: clock)
            },
            now: { clock },
            sleep: {
                clock += $0
                advancingTrack.elapsedTime = (advancingTrack.elapsedTime ?? 45) + 1
            },
            timeout: .milliseconds(600)
        )
        #expect(!stillAdvancing)
    }

    @Test
    func qqMusicFavoritesStateMachineNavigatesThrottlesAndCapsRetries() {
        var state = MediaAppSpecialist.DailyMixState()
        let start = ContinuousClock.now
        func next(_ page: MediaAppSpecialist.FavoritesPage, after seconds: Int) -> MediaAppSpecialist.FavoritesAction {
            MediaAppSpecialist.nextFavoritesAction(for: page, state: &state, now: start + .seconds(seconds))
        }
        #expect(next(.other(hasFavoritesTab: false), after: 0) == .wait)
        #expect(next(.other(hasFavoritesTab: true), after: 0) == .selectFavorites)
        #expect(next(.other(hasFavoritesTab: true), after: 1) == .wait)
        #expect(next(.other(hasFavoritesTab: true), after: 2) == .selectFavorites)
        #expect(next(.favoritesPlaylist(playButtons: 0), after: 2) == .wait)
        #expect(next(.favoritesPlaylist(playButtons: 2), after: 2) == .wait)
        #expect(next(.favoritesPlaylist(playButtons: 1), after: 2) == .pressPlay(coordinateFallback: false))
        #expect(next(.other(hasFavoritesTab: true), after: 5) == .wait)
        #expect(next(.favoritesPlaylist(playButtons: 1), after: 3) == .wait)
        #expect(next(.favoritesPlaylist(playButtons: 1), after: 4) == .pressPlay(coordinateFallback: true))
        #expect(!state.shouldScan(at: start + .seconds(10)))
    }

    @Test
    func qqMusicFavoritesHelpersMatchLabelsWindowsAndDeduplicateTargets() {
        #expect(MediaAppSpecialist.isQQMusicPlayAllLabel(["播放全部"]))
        #expect(MediaAppSpecialist.isQQMusicPlayAllLabel(["全部播放"]))
        #expect(MediaAppSpecialist.isQQMusicPlayAllLabel(["播放全部 128"]))
        #expect(MediaAppSpecialist.isQQMusicPlayAllLabel(["播放全部(128)"]))
        #expect(!MediaAppSpecialist.isQQMusicPlayAllLabel(["播放"]))
        #expect(!MediaAppSpecialist.isQQMusicPlayAllLabel(["播放控制栏"]))
        #expect(!MediaAppSpecialist.isQQMusicPlayAllLabel(["播放模式"]))
        #expect(!MediaAppSpecialist.isQQMusicPlayAllLabel(["全部下载"]))

        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["我喜欢"]) == 2)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["我喜欢(99)"]) == 1)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["我喜欢歌曲 50首歌曲"]) == 1)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["我喜欢歌曲 50首歌曲", "我喜欢"]) == 2)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["添加到我喜欢"]) == 0)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["从我喜欢删除"]) == 0)
        #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank(["取消喜欢"]) == 0)

        #expect(MediaAppSpecialist.isAllowedParentHitRole("AXGroup"))
        #expect(MediaAppSpecialist.isAllowedParentHitRole("AXCell"))
        #expect(MediaAppSpecialist.isAllowedParentHitRole("AXRow"))
        #expect(MediaAppSpecialist.isAllowedParentHitRole("AXButton"))
        #expect(MediaAppSpecialist.isAllowedParentHitRole("AXStaticText"))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole(nil))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole("AXWindow"))
        #expect(MediaAppSpecialist.acceptsWindowHitForTarget("AXWindow", targetIsDescendant: true, isControlBar: false))
        #expect(!MediaAppSpecialist.acceptsWindowHitForTarget("AXWindow", targetIsDescendant: false, isControlBar: false))
        #expect(!MediaAppSpecialist.acceptsWindowHitForTarget("AXWindow", targetIsDescendant: true, isControlBar: true))
        #expect(!MediaAppSpecialist.acceptsWindowHitForTarget("AXButton", targetIsDescendant: true, isControlBar: false))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole("AXSheet"))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole("AXDialog"))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole("AXPopover"))
        #expect(!MediaAppSpecialist.isAllowedParentHitRole("AXScrollArea"))

        let selected = MediaAppSpecialist.selectPrimaryWindowIndex(from: [
            (rect: CGRect(x: 0, y: 0, width: 1512, height: 33), isMain: false, isFocused: false, isStandard: false),
            (rect: CGRect(x: 0, y: 482, width: 500, height: 500), isMain: false, isFocused: false, isStandard: false),
            (rect: CGRect(x: 162, y: 122, width: 1180, height: 722), isMain: false, isFocused: false, isStandard: true),
        ])
        #expect(selected == 2)

        let deduped = MediaAppSpecialist.deduplicateClickTargets([
            (element: "staticText", center: CGPoint(x: 420, y: 240), priority: 1),
            (element: "button", center: CGPoint(x: 432, y: 244), priority: 3),
            (element: "otherButton", center: CGPoint(x: 560, y: 244), priority: 3),
        ])
        #expect(deduped == ["button", "otherButton"])
    }

    @Test
    @MainActor
    func liveQQMusicFavoritesClickRunsWithoutChangingTheUserPointerOrFocus() async throws {
        guard ProcessInfo.processInfo.environment["ZISLA_LIVE_QQ_MUSIC_CLICK"] == "1" else { return }
        let initialIdle = min(
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown),
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .leftMouseDown)
        )
        guard initialIdle > 180 else { throw XCTSkip("Desktop input was active") }
        guard let app = NSRunningApplication.runningApplications(withBundleIdentifier: "com.tencent.QQMusicMac").first else {
            throw XCTSkip("QQ Music is not running")
        }
        guard !app.isActive,
              let frontmostPID = NSWorkspace.shared.frontmostApplication?.processIdentifier,
              frontmostPID != app.processIdentifier else { throw XCTSkip("QQ Music is active") }
        guard !AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier) else {
            throw XCTSkip("QQ Music is already playing")
        }

        let cursorBefore = NSEvent.mouseLocation
        var state = MediaAppSpecialist.DailyMixState()
        let deadline = ContinuousClock.now + .seconds(15)
        while !AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier), ContinuousClock.now < deadline {
            let idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
            guard idle > 2,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID,
                  NSEvent.mouseLocation == cursorBefore else { throw XCTSkip("Desktop input or focus changed") }
            await MediaAppSpecialist.stepQQMusicFavorites(
                pid: app.processIdentifier, state: &state, eventTag: 0x5A474C494445
            )
            try await Task.sleep(for: .milliseconds(200))
        }
        #expect(state.playPressCount == 1)
        #expect(AudioPlaybackMonitor.isPlayingAudio(pid: app.processIdentifier))
        #expect(NSEvent.mouseLocation == cursorBefore)
        #expect(NSWorkspace.shared.frontmostApplication?.processIdentifier == frontmostPID)
    }

    @Test
    func qqMusicBackgroundClickTargetsItsWindowWithoutMovingTheSystemPointer() {
        let frame = CGRect(x: 100, y: 200, width: 900, height: 600)
        let point = CGPoint(x: 300, y: 450)
        let cursor = CGPoint(x: 720, y: 520)
        var locations: [CGPoint] = []
        var delivered: [(CGEvent, pid_t)] = []
        let sent = MediaAppSpecialist.postQQMusicWindowClick(
            at: point,
            pid: 1234,
            windowID: 56,
            frame: frame,
            eventTag: 77,
            hasAccess: { true },
            setWindowLocation: { _, location in
                locations.append(location)
                return true
            },
            cursorPosition: { cursor },
            postEvent: { event, pid in delivered.append((event, pid)) }
        )
        #expect(sent)
        #expect(locations == [CGPoint(x: 200, y: 250), CGPoint(x: 200, y: 250)])
        #expect(delivered.map(\.0.type) == [.leftMouseDown, .leftMouseUp])
        #expect(delivered.allSatisfy { delivery in
            delivery.1 == 1234
                && delivery.0.getIntegerValueField(.eventSourceUserData) == 77
                && [UInt32(51), 91, 92].allSatisfy { field in
                    delivery.0.getIntegerValueField(CGEventField(rawValue: field)!) == 56
                }
                && delivery.0.location == cursor
        })
        #expect(!MediaAppSpecialist.postQQMusicWindowClick(
            at: point,
            pid: 1234,
            windowID: 56,
            frame: frame,
            eventTag: 77,
            hasAccess: { true },
            setWindowLocation: { _, _ in true },
            cursorPosition: { nil },
            postEvent: { _, _ in Issue.record("A click without a system cursor position must not be delivered") }
        ))
        #expect(!MediaAppSpecialist.postQQMusicWindowClick(
            at: CGPoint(x: frame.maxX + 1, y: point.y),
            pid: 1234,
            windowID: 56,
            frame: frame,
            eventTag: 77,
            hasAccess: { true },
            setWindowLocation: { _, _ in true },
            postEvent: { _, _ in Issue.record("An out-of-window click must not be delivered") }
        ))
    }

    @Test
    func qqMusicBackgroundClickRejectsAnotherProcessWindow() {
        let frame = CGRect(x: 100, y: 200, width: 900, height: 600)
        func window(pid: Int, id: Int, layer: Int = 0, frame: CGRect = frame) -> [String: Any] {
            [
                kCGWindowOwnerPID as String: NSNumber(value: pid),
                kCGWindowLayer as String: NSNumber(value: layer),
                kCGWindowNumber as String: NSNumber(value: id),
                kCGWindowAlpha as String: NSNumber(value: 1),
                kCGWindowBounds as String: frame.dictionaryRepresentation,
            ]
        }
        #expect(MediaAppSpecialist.qqMusicWindowID(pid: 1234, frame: frame, windows: [window(pid: 1234, id: 56)]) == 56)
        #expect(MediaAppSpecialist.qqMusicWindowID(pid: 1234, frame: frame, windows: [window(pid: 4321, id: 56)]) == nil)
        #expect(MediaAppSpecialist.qqMusicWindowID(pid: 1234, frame: frame, windows: [window(pid: 1234, id: 56, layer: 1)]) == nil)
        #expect(MediaAppSpecialist.qqMusicWindowID(
            pid: 1234, frame: frame, windows: [window(pid: 1234, id: 56, frame: frame.offsetBy(dx: 1, dy: 0))]
        ) == nil)
    }

    @Test
    func qqMusicForegroundClickMovesAndRestoresThePointerWithTaggedMouseEvents() {
        let frame = CGRect(x: 100, y: 200, width: 900, height: 600)
        let point = CGPoint(x: 300, y: 450)
        let cursor = CGPoint(x: 720, y: 520)
        var events: [CGEvent] = []
        var warped: [CGPoint] = []
        var waits: [TimeInterval] = []
        let sent = MediaAppSpecialist.postQQMusicForegroundClick(
            at: point, windowFrame: frame, eventTag: 77,
            hasAccess: { true }, cursorPosition: { cursor },
            warpCursor: { warped.append($0); return true },
            postEvent: { events.append($0) }, wait: { waits.append($0) }
        )

        #expect(sent)
        #expect(events.map { $0.type } == [.mouseMoved, .leftMouseDown, .leftMouseUp, .mouseMoved])
        #expect(events.map { $0.location } == [point, point, point, cursor])
        #expect(events.allSatisfy { $0.getIntegerValueField(.eventSourceUserData) == 77 })
        #expect(warped == [point, cursor])
        #expect(waits == [0.015, 0.015, 0.03])
        #expect(!MediaAppSpecialist.postQQMusicForegroundClick(
            at: CGPoint(x: frame.maxX + 1, y: point.y), windowFrame: frame, eventTag: 77,
            hasAccess: { true }, cursorPosition: { cursor },
            warpCursor: { _ in Issue.record("An out-of-window target must not move the pointer"); return true },
            postEvent: { _ in Issue.record("An out-of-window foreground click must not be delivered") }
        ))
    }

    @Test @MainActor
    func qqMusicDailyLoopDetectsRestartFromLiveElapsedAndFreshTimestamp() async throws {
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) }
        )

        var clock = ContinuousClock.now
        let startWall = Date(timeIntervalSince1970: 1_000)
        var wall = startWall
        var liveTrack = NowPlayingSnapshot(
            title: "Same",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 0,
            timestamp: startWall.addingTimeInterval(-10),
            isPlaying: true
        )
        let restartedFromLiveElapsed = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, liveTrack) },
            step: { state in
                _ = MediaAppSpecialist.nextFavoritesAction(for: .favoritesPlaylist(playButtons: 1), state: &state, now: clock)
            },
            now: { clock },
            wallClock: { wall },
            sleep: {
                clock += $0
                wall = wall.addingTimeInterval(0.2)
                liveTrack.elapsedTime = 0
                liveTrack.timestamp = wall
            },
            timeout: .milliseconds(600)
        )
        #expect(restartedFromLiveElapsed)

        var tsClock = ContinuousClock.now
        let tsWall = Date(timeIntervalSince1970: 2_000)
        var freshTrack = NowPlayingSnapshot(
            title: "Same",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 0.5,
            timestamp: tsWall,
            isPlaying: true
        )
        let restartedWithFreshTimestamp = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, freshTrack) },
            step: { state in
                _ = MediaAppSpecialist.nextFavoritesAction(for: .favoritesPlaylist(playButtons: 1), state: &state, now: tsClock)
            },
            now: { tsClock },
            wallClock: { tsWall.addingTimeInterval(0.5) },
            sleep: {
                tsClock += $0
                freshTrack.elapsedTime = 0.2
                freshTrack.timestamp = tsWall.addingTimeInterval(1)
            },
            timeout: .milliseconds(600)
        )
        #expect(restartedWithFreshTimestamp)
    }

    @Test @MainActor
    func qqMusicDailyLoopStopsForInvalidTerminatedTimedOutAndCancelledPlayers() async throws {
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) }
        )
        var clock = ContinuousClock.now
        let invalidPlayer = try await service.runQQMusicDailyLoop(
            isValidPlayer: false,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (true, nil) },
            step: { _ in Issue.record("Invalid player must fail before stepping") },
            now: { clock },
            sleep: { clock += $0 }
        )
        #expect(!invalidPlayer)

        var terminated = false
        let stoppedWhenTerminated = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { terminated },
            isReadyAndActive: { true },
            playback: { (false, nil) },
            step: { _ in terminated = true },
            now: { clock },
            sleep: { clock += $0 }
        )
        #expect(!stoppedWhenTerminated)

        var timeoutClock = ContinuousClock.now
        let timedOut = try await service.runQQMusicDailyLoop(
            isValidPlayer: true,
            isTerminated: { false },
            isReadyAndActive: { true },
            playback: { (false, nil) },
            step: { _ in },
            now: { timeoutClock },
            sleep: { timeoutClock += $0 },
            timeout: .milliseconds(600)
        )
        #expect(!timedOut)

        let cancelledTask = Task { @MainActor in
            try await service.runQQMusicDailyLoop(
                isValidPlayer: true,
                isTerminated: { false },
                isReadyAndActive: { true },
                playback: { (false, nil) },
                step: { _ in }
            )
        }
        cancelledTask.cancel()
        await #expect(throws: CancellationError.self) {
            _ = try await cancelledTask.value
        }
    }

    @Test
    func playbackCommandsProduceImmediateOptimisticState() {
        #expect(NowPlayingService.optimisticPlaybackValue(after: .play, current: false) == true)
        #expect(NowPlayingService.optimisticPlaybackValue(after: .pause, current: true) == false)
        #expect(
            NowPlayingService.optimisticPlaybackValue(after: .togglePlayPause, current: true)
                == false
        )
        #expect(NowPlayingService.optimisticPlaybackValue(after: .next, current: true) == nil)
    }

    @Test @MainActor
    func qqMusicPauseKeepsTheMainThreadResponsive() async {
        let release = DispatchSemaphore(value: 0)
        let service = qqMusicPlaybackService(sendCommand: { _, _ in
            Issue.record("A successful Accessibility command must not toggle playback a second time")
            return false
        }) { command, pid, bundleIdentifier in
            #expect(command == .togglePlayPause)
            #expect(pid == 2_000_101)
            #expect(bundleIdentifier == "com.tencent.QQMusicMac")
            return {
                DispatchQueue.main.async { release.signal() }
                let result = release.wait(timeout: .now() + 2)
                #expect(result == .success, "The main thread must respond while QQ Music is handling the pause")
                return true
            }
        }

        #expect(service.send(.togglePlayPause))
        await service.qqMusicPlaybackTask?.value
        #expect(service.snapshot == nil)
    }

    @Test(arguments: [true, false], [true, false]) @MainActor
    func qqMusicPauseUsesRemoteFallbackWhenAccessibilityIsUnavailable(canPrepare: Bool, remoteAccepts: Bool) async {
        let acceptPause: NowPlayingService.SendCommandFunction = { command, _ in
            command == NowPlayingService.Command.togglePlayPause.rawValue
        }
        let reject: NowPlayingService.SendCommandFunction = { _, _ in false }
        let service = qqMusicPlaybackService(sendCommand: remoteAccepts ? acceptPause : reject) { _, _, _ in
            guard canPrepare else { return nil }
            return { false }
        }

        #expect(service.send(.togglePlayPause) == (canPrepare || remoteAccepts))
        await service.qqMusicPlaybackTask?.value
        #expect((service.snapshot == nil) == remoteAccepts)
    }

    enum PendingQQMusicChange: CaseIterable {
        case track, playerProcess, sourcePreference, serviceStop
    }

    @Test(arguments: PendingQQMusicChange.allCases, [true, false]) @MainActor
    func lateQQMusicPauseLeavesTheCurrentPlaybackAlone(change: PendingQQMusicChange, accessibilitySucceeds: Bool) async throws {
        let entered = AsyncStream<Void>.makeStream()
        let release = DispatchSemaphore(value: 0)
        defer { release.signal(); entered.continuation.finish() }
        let service = qqMusicPlaybackService(sendCommand: { _, _ in
            Issue.record("A late failure must not send a global command to the current player")
            return false
        }) { _, _, _ in
            {
                entered.continuation.yield(())
                #expect(release.wait(timeout: .now() + 2) == .success)
                return accessibilitySucceeds
            }
        }
        #expect(service.send(.togglePlayPause))
        let pending = try #require(service.qqMusicPlaybackTask)
        for await _ in entered.stream { break }

        switch change {
        case .track, .playerProcess:
            service.consumeAdapterPayload(MediaRemoteAdapterPayload(
                title: change == .track ? "New track" : "Track", artist: "Artist", playing: true,
                processIdentifier: change == .playerProcess ? 2_000_102 : 2_000_101, bundleIdentifier: "com.tencent.QQMusicMac"
            ), from: [])
        case .sourcePreference:
            service.setPreferredSource(.spotify)
            service.setPreferredSource(.automatic)
        case .serviceStop:
            service.stop()
            service.consumeAdapterPayload(MediaRemoteAdapterPayload(
                title: "Track", artist: "Artist", playing: true,
                processIdentifier: 2_000_101, bundleIdentifier: "com.tencent.QQMusicMac"
            ), from: [])
        }
        release.signal()
        await pending.value
        #expect(service.snapshot?.isPlaying == true)
    }

    @Test @MainActor
    func queuedQQMusicCommandsDoNotOvertakeOrResumeAPausedPlayer() async {
        let commands = AsyncStream<NowPlayingService.Command>.makeStream()
        let service = qqMusicPlaybackService { command, _, _ in
            {
                commands.continuation.yield(command)
                return true
            }
        }

        #expect(service.send(.next))
        #expect(service.send(.previous))
        #expect(service.send(.togglePlayPause))
        #expect(service.send(.togglePlayPause))
        await service.qqMusicPlaybackTask?.value
        commands.continuation.finish()
        var received: [NowPlayingService.Command] = []
        for await command in commands.stream { received.append(command) }
        #expect(received == [.next, .previous, .togglePlayPause])
        #expect(service.snapshot == nil)
    }

    @Test @MainActor
    func queuedQQMusicPauseSkipsAPlayerThatIsNoLongerSelected() async throws {
        let service = qqMusicPlaybackService { _, _, _ in
            {
                Issue.record("A queued pause must not press a control in the previous player")
                return true
            }
        }
        #expect(service.send(.togglePlayPause))
        let pending = try #require(service.qqMusicPlaybackTask)
        service.consumeAdapterPayload(MediaRemoteAdapterPayload(
            title: "Track", artist: "Artist", playing: true,
            processIdentifier: 2_000_102, bundleIdentifier: "com.spotify.client"
        ), from: [])
        await pending.value
        #expect(service.snapshot?.sourceBundleIdentifier == "com.spotify.client")
    }

    @MainActor
    private func qqMusicPlaybackService(
        sendCommand: NowPlayingService.SendCommandFunction? = nil,
        prepare: @escaping NowPlayingService.PrepareQQMusicPlaybackCommand
    ) -> NowPlayingService {
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            sendCommand: sendCommand,
            prepareQQMusicPlaybackCommand: prepare
        )
        service.consumeAdapterPayload(MediaRemoteAdapterPayload(
            title: "Track", artist: "Artist", playing: true,
            processIdentifier: 2_000_101, bundleIdentifier: "com.tencent.QQMusicMac"
        ), from: [])
        return service
    }

    @Test
    func favoriteStateMatchesTheSelectedRemoteControl() throws {
        let likedDictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoIsLiked": NSNumber(value: true),
            "kMRMediaRemoteNowPlayingInfoSupportsWishlisting": NSNumber(value: true),
        ]
        let liked = try #require(NowPlayingService.parse(likedDictionary))
        #expect(liked.favoriteControl == .like)
        #expect(liked.isFavorite == true)

        let wishListDictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoIsInWishList": NSNumber(value: false),
            "kMRMediaRemoteNowPlayingInfoIsLiked": NSNumber(value: true),
        ]
        let wishList = try #require(NowPlayingService.parse(wishListDictionary))
        #expect(wishList.favoriteControl == .like)
        #expect(wishList.isFavorite == true)

        #expect(
            MediaAppSpecialist.playbackMode(for: ["播放模式（单曲循环）"]) == .repeatOne
        )
        #expect(MediaAppSpecialist.playbackMode(for: ["播放模式（随机播放）"]) == .random)
        #expect(MediaAppSpecialist.playbackMode(for: ["播放模式（顺序播放）"]) == .sequential)
        #expect(MediaAppSpecialist.playbackMode(for: ["播放模式"]) == nil)
    }

    @Test
    func unknownFavoriteCapabilityDoesNotInventALikeControl() throws {
        let dictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
        ]

        let snapshot = try #require(NowPlayingService.parse(dictionary))

        #expect(snapshot.favoriteControl == nil)
        #expect(snapshot.isFavorite == nil)
    }

    @Test @MainActor
    func playerProfilesUseTheSupportedControlPathForEachApplication() throws {
        let specialist = MediaAppSpecialist.shared
        let appleMusic = try #require(specialist.profile(for: "com.apple.Music"))
        #expect(appleMusic.supportsFavorite)
        #expect(appleMusic.supportsFavoriteStateRead)
        #expect(appleMusic.supportsPlaybackControls)
        #expect(appleMusic.supportsPlaybackModeSet)
        #expect(!appleMusic.supportsPlaybackModeCycle)

        let spotify = try #require(specialist.profile(for: "com.spotify.client"))
        #expect(!spotify.supportsFavorite)
        #expect(spotify.supportsPlaybackControls)
        #expect(!spotify.supportsPlaybackModeSet)
        #expect(!spotify.supportsPlaybackModeCycle)

        let qqMusic = try #require(specialist.profile(for: "com.tencent.QQMusicMac"))
        #expect(qqMusic.supportsFavorite)
        #expect(qqMusic.supportsPlaybackModeCycle)
        #expect(!qqMusic.supportsPlaybackModeSet)
    }

    @Test @MainActor
    func appleMusicScriptsUseDocumentedFavoriteAndModeProperties() {
        let repeatOne = MediaAppSpecialist.appleMusicModeScript(for: .repeatOne)
        #expect(repeatOne.contains("shuffle enabled"))
        #expect(repeatOne.contains("song repeat"))
        #expect(repeatOne.contains("one"))
    }

    @Test
    func mediaSourcePreferenceFiltersOnlyTheSelectedPlayer() {
        #expect(NowPlayingService.matchesPreferredSource(nil, preference: .automatic))
        #expect(
            NowPlayingService.matchesPreferredSource(
                "com.apple.Music",
                preference: .appleMusic
            )
        )
        #expect(
            !NowPlayingService.matchesPreferredSource(
                "com.spotify.client",
                preference: .appleMusic
            )
        )
        #expect(
            NowPlayingService.matchesPreferredSource(
                "sh.cider.genten",
                preference: .cider
            )
        )
    }

    @Test
    func seekTimeIsClampedToTrackBounds() {
        #expect(NowPlayingService.clampedSeekTime(-4, duration: 180) == 0)
        #expect(NowPlayingService.clampedSeekTime(42, duration: 180) == 42)
        #expect(NowPlayingService.clampedSeekTime(240, duration: 180) == 180)
    }

    @Test
    func seekRejectsNonfiniteInputsAndUnrepresentableMicroseconds() {
        for invalid in [Double.nan, .infinity, -.infinity] {
            let target: Double? = NowPlayingService.clampedSeekTime(invalid, duration: 180)
            #expect(target == nil)
        }
        #expect(NowPlayingService.clampedSeekTime(12, duration: 0) == nil)
        #expect(NowPlayingService.clampedSeekTime(12, duration: -5) == nil)
        #expect(NowPlayingService.clampedSeekTime(12, duration: .infinity) == nil)
        #expect(NowPlayingService.clampedSeekTime(12, duration: .nan) == nil)
        #expect(NowPlayingService.clampedSeekTime(12.345_678_9, duration: 180) == 12.345_678_9)
        #expect(NowPlayingService.adapterSeekMicroseconds(12.345_678_9) == 12_345_679)
        #expect(NowPlayingService.adapterSeekMicroseconds(0) == 0)
        #expect(NowPlayingService.adapterSeekMicroseconds(Double(Int64.max) / 1_000_000) == nil)
    }

    @Test
    func relativeSeekTargetClampsAndRejectsInvalidInputs() {
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 40, delta: 15, duration: 180) == 55)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 40, delta: -15, duration: 180) == 25)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 5, delta: -15, duration: 180) == 0)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 170, delta: 15, duration: 180) == 180)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: nil, delta: 15, duration: 180) == nil)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 40, delta: 15, duration: nil) == nil)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 40, delta: 0, duration: 180) == nil)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: 40, delta: .nan, duration: 180) == nil)
        #expect(NowPlayingService.relativeSeekTarget(currentElapsed: .infinity, delta: 15, duration: 180) == nil)
    }

    @Test
    func snapshotSupportsSeekRequiresControlsFinitePositiveDurationAndElapsedTime() {
        func makeSnapshot(
            duration: Double?,
            elapsed: Double?,
            supportsControls: Bool = true
        ) -> NowPlayingSnapshot {
            NowPlayingSnapshot(
                title: "Episode",
                artist: "Podcast",
                album: nil,
                artworkData: nil,
                duration: duration,
                elapsedTime: elapsed,
                isPlaying: true,
                supportsControls: supportsControls
            )
        }

        #expect(makeSnapshot(duration: 180, elapsed: 30).supportsSeek)
        #expect(makeSnapshot(duration: 180, elapsed: 0).supportsSeek)
        #expect(!makeSnapshot(duration: 180, elapsed: 30, supportsControls: false).supportsSeek)
        #expect(!makeSnapshot(duration: nil, elapsed: 30).supportsSeek)
        #expect(!makeSnapshot(duration: 0, elapsed: 0).supportsSeek)
        #expect(!makeSnapshot(duration: -10, elapsed: 0).supportsSeek)
        #expect(!makeSnapshot(duration: .infinity, elapsed: 10).supportsSeek)
        #expect(!makeSnapshot(duration: .nan, elapsed: 10).supportsSeek)
        #expect(!makeSnapshot(duration: 180, elapsed: nil).supportsSeek)
        #expect(!makeSnapshot(duration: 180, elapsed: .infinity).supportsSeek)
        #expect(!makeSnapshot(duration: 180, elapsed: .nan).supportsSeek)
    }

    @Test @MainActor
    func relativeSeekAdvancesFromLiveElapsedTimeChainsAndClamps() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var seeked: [Double] = []
        let initial = NowPlayingSnapshot(
            title: "Lecture",
            artist: "Course",
            album: nil,
            artworkData: nil,
            duration: 100,
            elapsedTime: 20,
            timestamp: start,
            isPlaying: true,
            supportsControls: true
        )
        let service = NowPlayingService(
            loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
            initialRemoteSnapshot: initial,
            iconCache: ApplicationIconDataCache(
                genericIcons: [],
                waitForRetry: { throw CancellationError() },
                applicationURL: { _ in nil },
                fileIcon: { _ in nil },
                runningApplication: { _ in nil }
            ),
            setElapsedTime: { seeked.append($0) }
        )
        defer { service.stop() }
        service.resolveSnapshot(from: [])

        let firstSeekDate = start.addingTimeInterval(10)
        #expect(service.seek(by: 15, at: firstSeekDate))
        #expect(seeked == [45])
        #expect(service.snapshot?.elapsedTime == 45)
        #expect(service.snapshot?.timestamp == firstSeekDate)

        // Advance another 5s from the updated seek timestamp before stepping forward again.
        let secondSeekDate = firstSeekDate.addingTimeInterval(5)
        #expect(service.seek(by: 15, at: secondSeekDate))
        #expect(seeked == [45, 65])
        #expect(service.snapshot?.elapsedTime == 65)
        #expect(service.snapshot?.timestamp == secondSeekDate)

        #expect(service.seek(by: 60, at: secondSeekDate))
        #expect(seeked == [45, 65, 100])
        #expect(service.snapshot?.elapsedTime == 100)

        #expect(service.seek(by: -150, at: secondSeekDate))
        #expect(seeked == [45, 65, 100, 0])
        #expect(service.snapshot?.elapsedTime == 0)
    }

    @Test @MainActor
    func relativeSeekRejectsUnsupportedItemsAndMissingBackendWithoutMutatingSnapshot() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let cases: [(NowPlayingSnapshot, Double, Bool)] = [
            (
                NowPlayingSnapshot(
                    title: "Live",
                    artist: "Radio",
                    album: nil,
                    artworkData: nil,
                    duration: nil,
                    elapsedTime: 12,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: true
                ),
                15,
                true
            ),
            (
                NowPlayingSnapshot(
                    title: "No Elapsed",
                    artist: "Artist",
                    album: nil,
                    artworkData: nil,
                    duration: 120,
                    elapsedTime: nil,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: true
                ),
                15,
                true
            ),
            (
                NowPlayingSnapshot(
                    title: "Read Only",
                    artist: "Artist",
                    album: nil,
                    artworkData: nil,
                    duration: 120,
                    elapsedTime: 30,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: false
                ),
                15,
                true
            ),
            (
                NowPlayingSnapshot(
                    title: "Zero Delta",
                    artist: "Artist",
                    album: nil,
                    artworkData: nil,
                    duration: 120,
                    elapsedTime: 30,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: true
                ),
                0,
                true
            ),
            (
                NowPlayingSnapshot(
                    title: "Nonfinite",
                    artist: "Artist",
                    album: nil,
                    artworkData: nil,
                    duration: 120,
                    elapsedTime: 30,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: true
                ),
                .nan,
                true
            ),
            (
                NowPlayingSnapshot(
                    title: "No Backend",
                    artist: "Artist",
                    album: nil,
                    artworkData: nil,
                    duration: 120,
                    elapsedTime: 30,
                    timestamp: now,
                    isPlaying: true,
                    supportsControls: true
                ),
                15,
                false
            ),
        ]

        for (item, delta, hasBackend) in cases {
            var calls = 0
            let handler: ((Double) -> Void)? = hasBackend ? { _ in calls += 1 } : nil
            let service = NowPlayingService(
                loadLyrics: { _, _, _ in LyricsSearchResult(lyrics: nil, artistName: nil) },
                initialRemoteSnapshot: item,
                iconCache: ApplicationIconDataCache(
                    genericIcons: [],
                    waitForRetry: { throw CancellationError() },
                    applicationURL: { _ in nil },
                    fileIcon: { _ in nil },
                    runningApplication: { _ in nil }
                ),
                setElapsedTime: handler
            )
            defer { service.stop() }
            service.resolveSnapshot(from: [])
            let before = service.snapshot

            #expect(!service.seek(by: delta, at: now), "Expected rejection for \(item.title)")
            #expect(calls == 0, "Rejected seek must not invoke backend for \(item.title)")
            #expect(service.snapshot == before, "Rejected seek must not mutate snapshot for \(item.title)")
        }
    }

    @Test
    func sourceApplicationSelectionPrefersPIDThenFallsBackToBundleIdentifier() {
        let candidates: [(pid: pid_t, bundleIdentifier: String?)] = [
            (pid: 77, bundleIdentifier: "com.example.music"),
            (pid: 1339, bundleIdentifier: "com.example.helper"),
        ]

        #expect(
            NowPlayingService.sourceApplicationIndex(
                sourcePID: 1339,
                sourceBundleIdentifier: "com.example.music",
                candidates: candidates
            ) == 1
        )
        #expect(
            NowPlayingService.sourceApplicationIndex(
                sourcePID: 404,
                sourceBundleIdentifier: "com.example.music",
                candidates: candidates
            ) == 0
        )
        #expect(
            NowPlayingService.sourceApplicationIndex(
                sourcePID: nil,
                sourceBundleIdentifier: nil,
                candidates: candidates
            ) == nil
        )
    }

    @Test
    func activeRemotePIDWinsOverFrontmostFallback() throws {
        let frontmost = source(id: "front", pid: 10, isFrontmost: true)
        let remote = source(id: "remote", pid: 20, isFrontmost: false)

        let selected = try #require(
            NowPlayingService.preferredSource(from: [frontmost, remote], remotePID: 20)
        )

        #expect(selected.id == "remote")
    }

    @Test
    func remoteBundleIdentifierSelectsTheMatchingSourceWhenPIDIsMissing() throws {
        let stale = source(id: "stale", pid: 10, isFrontmost: true)
        let current = source(id: "current", pid: 20, isFrontmost: false)

        let selected = try #require(
            NowPlayingService.preferredSource(
                from: [stale, current],
                remotePID: nil,
                remoteBundleIdentifier: "test.current"
            )
        )

        #expect(selected.id == "current")
    }

    @Test
    func remoteWithoutIdentityDoesNotSelectAnUnrelatedAudioSource() {
        let background = source(id: "background", pid: 10, isFrontmost: false)
        let frontmost = source(id: "front", pid: 20, isFrontmost: true)

        #expect(
            NowPlayingService.preferredSource(from: [background, frontmost], remotePID: nil) == nil
        )
    }

    @Test
    func conflictingPIDCannotOverrideTheRemoteBundleIdentity() throws {
        let unrelated = source(id: "front", pid: 10, isFrontmost: true)
        let remote = source(id: "remote", pid: 20, isFrontmost: false)

        let selected = try #require(
            NowPlayingService.preferredSource(
                from: [unrelated, remote],
                remotePID: 10,
                remoteBundleIdentifier: "test.remote"
            )
        )

        #expect(selected.id == "remote")
    }

    @Test
    func mediaRemoteBundleWinsWhenPIDIsUnavailable() throws {
        let frontmost = source(id: "front", pid: 10, isFrontmost: true)
        let remote = source(id: "remote", pid: 20, isFrontmost: false)

        let selected = try #require(
            NowPlayingService.preferredSource(
                from: [frontmost, remote],
                remotePID: nil,
                remoteBundleIdentifier: "test.remote"
            )
        )

        #expect(selected.id == "remote")
    }

    @Test
    func soleCoreAudioSourceCorrectsConflictingMediaRemoteAttribution() throws {
        let bilibili = source(id: "bilibili", pid: 42, isFrontmost: true)

        let selected = try #require(
            NowPlayingService.audioSourceCorrectingRemoteAttribution(
                from: [bilibili],
                remotePID: 1339,
                remoteBundleIdentifier: "com.tencent.QQMusicMac"
            )
        )

        #expect(selected.id == "bilibili")
        #expect(
            NowPlayingService.audioSourceCorrectingRemoteAttribution(
                from: [bilibili],
                remotePID: 42,
                remoteBundleIdentifier: "test.bilibili"
            ) == nil
        )
    }

    @Test
    func multipleCoreAudioSourcesDoNotGuessRemoteAttribution() {
        let bilibili = source(id: "bilibili", pid: 42, isFrontmost: true)
        let qqMusic = source(id: "qqmusic", pid: 1339, isFrontmost: false)

        #expect(
            NowPlayingService.audioSourceCorrectingRemoteAttribution(
                from: [bilibili, qqMusic],
                remotePID: 1339,
                remoteBundleIdentifier: "com.tencent.QQMusicMac"
            ) == nil
        )
    }

    @Test
    func pausedRemoteSnapshotIsNotTreatedAsPlayingByAudioFallback() {
        let paused = NowPlayingSnapshot(
            title: "暂停的曲目",
            artist: "播放器",
            album: nil,
            artworkData: nil,
            duration: 120,
            elapsedTime: 30,
            isPlaying: false
        )

        #expect(
            !NowPlayingService.remotePlaybackIsActive(
                snapshot: paused,
                playbackState: .paused
            )
        )
    }

    @Test
    func metadataWithoutPlaybackQueryCanStillUsePlayingFlag() {
        let playing = NowPlayingSnapshot(
            title: "未接入控制的曲目",
            artist: "播放器",
            album: nil,
            artworkData: nil,
            duration: nil,
            elapsedTime: nil,
            isPlaying: true
        )

        #expect(
            NowPlayingService.remotePlaybackIsActive(
                snapshot: playing,
                playbackState: .unavailable
            )
        )
    }

    @Test
    func pendingRemoteQueryDoesNotFlashAudioFallback() {
        let source = source(id: "player", pid: 20, isFrontmost: true)

        #expect(
            !NowPlayingService.audioFallbackIsAllowed(
                source: source,
                remotePID: nil,
                playbackState: .pending,
                remotePIDPending: true
            )
        )
    }

    @Test
    func activeRemoteWithoutMetadataCanUseAudioFallback() {
        let source = source(id: "player", pid: 20, isFrontmost: true)

        #expect(
            NowPlayingService.audioFallbackIsAllowed(
                source: source,
                remotePID: 20,
                playbackState: .playing,
                remotePIDPending: false
            )
        )
    }

    @Test
    func pausedRemotePIDCannotReturnThroughAudioFallback() {
        let source = source(id: "player", pid: 20, isFrontmost: true)

        #expect(
            !NowPlayingService.audioFallbackIsAllowed(
                source: source,
                remotePID: 20,
                playbackState: .paused,
                remotePIDPending: false
            )
        )
    }

    @Test
    func pausedRemoteWithoutPIDCannotUseAmbiguousAudioFallback() {
        let source = source(id: "player", pid: 20, isFrontmost: true)

        #expect(
            !NowPlayingService.audioFallbackIsAllowed(
                source: source,
                remotePID: nil,
                playbackState: .paused,
                remotePIDPending: false
            )
        )
    }

    @Test
    func pausedPlayerRetainsMetadataWhenRemoteInfoBrieflyBecomesEmpty() {
        #expect(
            NowPlayingService.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: .paused,
                previousPID: 20,
                currentPID: 20
            )
        )
        #expect(
            !NowPlayingService.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: .playing,
                previousPID: 20,
                currentPID: 20
            )
        )
        #expect(
            !NowPlayingService.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: .paused,
                previousPID: 20,
                currentPID: 30
            )
        )
        #expect(
            NowPlayingService.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: .paused,
                previousPID: 20,
                currentPID: nil,
                activeProcessIdentifiers: [20]
            )
        )
        #expect(
            !NowPlayingService.shouldRetainSnapshotAfterEmptyRemoteInfo(
                playbackState: .paused,
                previousPID: nil,
                currentPID: nil
            )
        )
    }

    @Test
    func unrelatedAudioSourceCanFallbackWhenRemotePlayerIsPaused() {
        let source = source(id: "conference", pid: 30, isFrontmost: true)

        #expect(
            NowPlayingService.audioFallbackIsAllowed(
                source: source,
                remotePID: 20,
                playbackState: .paused,
                remotePIDPending: false
            )
        )
    }

    @Test
    func pausedRemoteWithStaleOutputsPrefersNewerFrontmostVideo() throws {
        // MediaRemote still points at paused QQ Music while Core Audio keeps both
        // output streams alive; sticky/frontmost may still mark the old player.
        let qqMusic = source(id: "qqmusic", pid: 1339, isFrontmost: true)
        let tencentVideo = source(id: "tencentvideo", pid: 1357, isFrontmost: false)

        let selected = try #require(
            NowPlayingService.preferredAudioFallbackSource(
                from: [qqMusic, tencentVideo],
                remotePID: 1339,
                playbackState: .paused,
                remotePIDPending: false
            )
        )

        #expect(selected.id == "tencentvideo")
        #expect(selected.processIdentifiers == [1357])
        #expect(
            !NowPlayingService.audioFallbackIsAllowed(
                source: qqMusic,
                remotePID: 1339,
                playbackState: .paused,
                remotePIDPending: false
            )
        )
    }

    @Test
    func pausedRemoteFallbackStillPrefersFrontmostAmongAllowedSources() throws {
        let background = source(id: "browser", pid: 40, isFrontmost: false)
        let frontmostVideo = source(id: "video", pid: 50, isFrontmost: true)

        let selected = try #require(
            NowPlayingService.preferredAudioFallbackSource(
                from: [background, frontmostVideo],
                remotePID: 1339,
                playbackState: .paused,
                remotePIDPending: false
            )
        )

        #expect(selected.id == "video")
    }

    @Test
    func playbackClockRejectsUnrepresentableAdvancesWithoutADuration() {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let snapshot = NowPlayingSnapshot(
            title: "Track", artist: "Artist", album: nil, artworkData: nil,
            duration: nil, elapsedTime: 0.125, timestamp: start, isPlaying: true
        )
        #expect(snapshot.elapsedTime(at: start.addingTimeInterval(0.25)) == 0.375)
        #expect(snapshot.elapsedTime(at: start.addingTimeInterval(.greatestFiniteMagnitude)) == nil)
    }

    @Test
    func repeatOnePlaybackClockWrapsAtTrackBoundary() {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let snapshot = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 178,
            timestamp: timestamp,
            isPlaying: true,
            playbackMode: .repeatOne
        )

        #expect(snapshot.elapsedTime(at: timestamp.addingTimeInterval(2)) == 0)
        #expect(snapshot.elapsedTime(at: timestamp.addingTimeInterval(5)) == 3)
        #expect(snapshot.elapsedTime(at: timestamp.addingTimeInterval(185)) == 3)
    }

    @Test
    func sequentialPlaybackClockStillStopsAtTrackEnd() {
        let timestamp = Date(timeIntervalSince1970: 1_000)
        let snapshot = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 178,
            timestamp: timestamp,
            isPlaying: true,
            playbackMode: .sequential
        )

        #expect(snapshot.elapsedTime(at: timestamp.addingTimeInterval(5)) == 180)
    }

    private func source(id: String, pid: pid_t, isFrontmost: Bool) -> AudioPlaybackSource {
        AudioPlaybackSource(
            id: id,
            processIdentifiers: [pid],
            bundleIdentifier: "test.\(id)",
            applicationName: id,
            iconData: nil,
            isFrontmost: isFrontmost
        )
    }

    @Test
    func adapterMetadataWithoutPlaybackFieldsRetainsKnownPlayingState() throws {
        let data = try #require(
            """
            {
              "title": "Track",
              "artist": "Artist",
              "duration": 180
            }
            """.data(using: .utf8)
        )
        let payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(data))

        let snapshot = try #require(
            NowPlayingService.parseAdapter(payload, fallbackIsPlaying: true)
        )

        #expect(snapshot.isPlaying)
    }

    @Test
    func explicitAdapterPlaybackStateOverridesKnownPlayingState() throws {
        let data = try #require(
            """
            {
              "title": "Track",
              "artist": "Artist",
              "duration": 180,
              "playing": false,
              "playbackRate": 1
            }
            """.data(using: .utf8)
        )
        let payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(data))

        let snapshot = try #require(
            NowPlayingService.parseAdapter(payload, fallbackIsPlaying: true)
        )

        #expect(!snapshot.isPlaying)
    }

    @Test
    func confirmedAudioStopRequestsPlaybackStateRefresh() {
        let playing = NowPlayingSnapshot(
            title: "Track",
            artist: "Artist",
            album: nil,
            artworkData: nil,
            duration: 180,
            elapsedTime: 30,
            isPlaying: true
        )
        var paused = playing
        paused.isPlaying = false

        #expect(
            NowPlayingService.shouldRefreshPlaybackAfterAudioChange(
                wasAudible: true,
                isAudible: false,
                snapshot: playing
            )
        )
        #expect(
            !NowPlayingService.shouldRefreshPlaybackAfterAudioChange(
                wasAudible: false,
                isAudible: false,
                snapshot: playing
            )
        )
        #expect(
            !NowPlayingService.shouldRefreshPlaybackAfterAudioChange(
                wasAudible: true,
                isAudible: true,
                snapshot: playing
            )
        )
        #expect(
            !NowPlayingService.shouldRefreshPlaybackAfterAudioChange(
                wasAudible: true,
                isAudible: false,
                snapshot: paused
            )
        )
    }

    @Test
    func refreshedAdapterSnapshotFreezesPlaybackClockWhenStopped() throws {
        let data = try #require(
            """
            {
              "title": "Track",
              "artist": "Artist",
              "duration": 180,
              "elapsedTime": 30,
              "timestamp": "2026-08-13T05:04:59Z",
              "playing": false,
              "playbackRate": 1
            }
            """.data(using: .utf8)
        )
        let payload = try #require(MediaRemoteAdapterClient.decodeNowPlayingInfo(data))
        let snapshot = try #require(NowPlayingService.parseAdapter(payload))
        let later = try #require(snapshot.timestamp).addingTimeInterval(20)

        #expect(!snapshot.isPlaying)
        #expect(snapshot.elapsedTime(at: later) == 30)
    }

    @Test
    func visionScreenPointConvertsBottomLeftToQuartzTopLeft() {
        let crop = CGRect(x: 100, y: 200, width: 400, height: 600)
        let box = CGRect(x: 0.25, y: 0.70, width: 0.10, height: 0.20)
        let point = MediaAppSpecialist.screenPoint(forVisionBoundingBox: box, inScreenCropRect: crop)
        #expect(abs(point.x - 220) < 0.001)
        #expect(abs(point.y - 320) < 0.001)
    }

    @Test
    func pixelCropRectScalesClampsAndRejectsTinyOrDisjointRects() {
        let windowFrame = CGRect(x: 100, y: 50, width: 1000, height: 700)
        let valid = MediaAppSpecialist.pixelCropRect(
            forScreenRect: CGRect(x: 80, y: 50, width: 300, height: 200),
            inWindowFrame: windowFrame,
            imageWidth: 2000,
            imageHeight: 1400
        )
        #expect(valid == CGRect(x: 0, y: 0, width: 560, height: 400))

        let disjoint = MediaAppSpecialist.pixelCropRect(
            forScreenRect: CGRect(x: 2000, y: 2000, width: 100, height: 100),
            inWindowFrame: windowFrame,
            imageWidth: 2000,
            imageHeight: 1400
        )
        #expect(disjoint == nil)

        let tiny = MediaAppSpecialist.pixelCropRect(
            forScreenRect: CGRect(x: 100, y: 50, width: 2, height: 2),
            inWindowFrame: windowFrame,
            imageWidth: 2000,
            imageHeight: 1400
        )
        #expect(tiny == nil)
    }

    @Test
    func qqMusicCountedFavoritesLabelMatchesTheSidebarButNotTrackActions() {
        let box = CGRect(x: 0.1, y: 0.5, width: 0.4, height: 0.04)
        let crop = CGRect(x: 50, y: 75, width: 230, height: 520)
        for text in ["喜欢·128", "喜欢 · 0", "喜欢•42"] {
            #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank([text]) == 2)
            #expect(MediaAppSpecialist.selectQQMusicFavoritesOCRPoint(
                observations: [.init(text: text, boundingBox: box)], cropRect: crop
            ) == MediaAppSpecialist.screenPoint(forVisionBoundingBox: box, inScreenCropRect: crop))
        }
        for text in ["喜欢", "喜欢·", "喜欢的歌曲", "取消喜欢·42", "喜欢·42首推荐", "最近·42", "添加到我喜欢"] {
            #expect(MediaAppSpecialist.qqMusicFavoritesLabelRank([text]) == 0)
        }
    }

    @Test
    func selectQQMusicFavoritesOCRPointPrefersExactMatchAndRejectsMutations() {
        let crop = CGRect(x: 100, y: 100, width: 200, height: 600)
        let rejected = MediaAppSpecialist.selectQQMusicFavoritesOCRPoint(
            observations: [
                .init(text: "添加到我喜欢", boundingBox: CGRect(x: 0.1, y: 0.8, width: 0.5, height: 0.05)),
                .init(text: "本地和下载", boundingBox: CGRect(x: 0.1, y: 0.6, width: 0.5, height: 0.05)),
            ],
            cropRect: crop
        )
        #expect(rejected == nil)

        let exact = MediaAppSpecialist.selectQQMusicFavoritesOCRPoint(
            observations: [
                .init(text: "我喜欢的音乐", boundingBox: CGRect(x: 0.1, y: 0.9, width: 0.5, height: 0.04)),
                .init(text: "我喜欢", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.3, height: 0.04)),
            ],
            cropRect: crop
        )
        let expected = MediaAppSpecialist.screenPoint(
            forVisionBoundingBox: CGRect(x: 0.1, y: 0.5, width: 0.3, height: 0.04),
            inScreenCropRect: crop
        )
        #expect(exact == expected)
    }

    @Test
    func selectQQMusicPlayAllOCRPointRequiresTitleAndPrefersExplicitPlayAll() {
        let crop = CGRect(x: 300, y: 100, width: 800, height: 300)
        let noTitle = MediaAppSpecialist.selectQQMusicPlayAllOCRPoint(
            observations: [
                .init(text: "播放全部", boundingBox: CGRect(x: 0.1, y: 0.5, width: 0.1, height: 0.1)),
            ],
            cropRect: crop,
            hasFavoritesTitle: false
        )
        #expect(noTitle == nil)

        let playAllBox = CGRect(x: 0.2, y: 0.3, width: 0.1, height: 0.1)
        let explicit = MediaAppSpecialist.selectQQMusicPlayAllOCRPoint(
            observations: [
                .init(text: "播放", boundingBox: CGRect(x: 0.1, y: 0.8, width: 0.1, height: 0.1)),
                .init(text: "全部播放", boundingBox: playAllBox),
                .init(text: "我喜欢", boundingBox: CGRect(x: 0.1, y: 0.9, width: 0.2, height: 0.08)),
            ],
            cropRect: crop,
            hasFavoritesTitle: false
        )
        #expect(explicit == MediaAppSpecialist.screenPoint(forVisionBoundingBox: playAllBox, inScreenCropRect: crop))

        let visualBox = CGRect(x: 0.1, y: 0.4, width: 0.08, height: 0.08)
        let visual = MediaAppSpecialist.selectQQMusicPlayAllOCRPoint(
            observations: [
                .init(text: "下载", boundingBox: CGRect(x: 0.3, y: 0.4, width: 0.08, height: 0.08)),
                .init(text: "播放", boundingBox: visualBox),
            ],
            cropRect: crop,
            hasFavoritesTitle: true
        )
        #expect(visual == MediaAppSpecialist.screenPoint(forVisionBoundingBox: visualBox, inScreenCropRect: crop))
    }

    @Test
    func bundleNowPlayingArgumentsValidatesBundleIdentifiers() {
        #expect(
            MediaRemoteAdapterClient.bundleNowPlayingArguments(
                bundleIdentifier: "com.bilibili.bilibiliPC"
            ) == ["get", "--bundle-id=com.bilibili.bilibiliPC"]
        )
        let maxValid = String(repeating: "a", count: 256)
        #expect(
            MediaRemoteAdapterClient.bundleNowPlayingArguments(bundleIdentifier: maxValid)
                == ["get", "--bundle-id=\(maxValid)"]
        )

        let invalid = [
            "",
            " com.bilibili.bilibiliPC",
            "com.bilibili.bilibiliPC ",
            "\tcom.bilibili.bilibiliPC",
            "com.bilibili.bilibiliPC\n",
            "com.bilibili\rbilibiliPC",
            "com.bilibili\0bilibiliPC",
            "com.bilibili\u{7F}bilibiliPC",
            String(repeating: "a", count: 257),
        ]
        for candidate in invalid {
            #expect(MediaRemoteAdapterClient.bundleNowPlayingArguments(bundleIdentifier: candidate) == nil)
        }
    }

    @Test
    func decodeNowPlayingInfoListHandlesArraysAndMalformedJSON() {
        #expect(MediaRemoteAdapterClient.decodeNowPlayingInfoList(Data("[]".utf8)).isEmpty)
        #expect(MediaRemoteAdapterClient.decodeNowPlayingInfoList(Data("not json".utf8)).isEmpty)
        #expect(MediaRemoteAdapterClient.decodeNowPlayingInfoList(Data("[{\"title\":\"half".utf8)).isEmpty)
        #expect(MediaRemoteAdapterClient.decodeNowPlayingInfoList(Data("{\"title\":\"single\"}".utf8)).isEmpty)

        let json = """
        [
          {
            "playbackRate": 0,
            "album": "",
            "elapsedTime": 80.6,
            "timestamp": "2027-01-01T06:25:16Z",
            "bundleIdentifier": "com.bilibili.bilibiliPC",
            "processIdentifier": 89445,
            "title": "第1话 喵",
            "duration": 305,
            "artist": "",
            "playing": false
          },
          {
            "title": "第2话 汪",
            "bundleIdentifier": "com.bilibili.bilibiliPC",
            "processIdentifier": 89446,
            "playing": true
          }
        ]
        """
        let decoded = MediaRemoteAdapterClient.decodeNowPlayingInfoList(Data(json.utf8))
        #expect(decoded.count == 2)
        #expect(decoded[0].title == "第1话 喵")
        #expect(decoded[0].playing == false)
        #expect(decoded[1].title == "第2话 汪")
        #expect(decoded[1].playing == true)
    }

    @Test
    func selectBundleFallbackSnapshotHandlesBilibiliAndVideoPayloads() {
        let source = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: Data([0x09]),
            isFrontmost: true
        )
        let bilibiliPayload = MediaRemoteAdapterPayload(
            title: "第1话 喵",
            artist: "",
            album: "",
            duration: 305,
            elapsedTime: 80.6,
            timestamp: "2027-01-01T06:25:16Z",
            playing: true,
            playbackRate: 1,
            processIdentifier: 89445,
            bundleIdentifier: "com.bilibili.bilibiliPC"
        )
        let bilibiliSnapshot = NowPlayingService.selectBundleFallbackSnapshot(
            from: [bilibiliPayload],
            for: source
        )
        #expect(bilibiliSnapshot?.title == "第1话 喵")
        #expect(bilibiliSnapshot?.artist == "")
        #expect(bilibiliSnapshot?.isPlaying == true)
        #expect(bilibiliSnapshot?.isVideo == false)
        #expect(bilibiliSnapshot?.supportsControls == false)
        #expect(bilibiliSnapshot?.sourceApplication == "哔哩哔哩")
        #expect(bilibiliSnapshot?.sourceBundleIdentifier == "com.bilibili.bilibiliPC")
        #expect(bilibiliSnapshot?.sourcePID == 89445)

        let videoPayload = MediaRemoteAdapterPayload(
            title: "Documentary",
            artist: "Channel",
            playing: true,
            processIdentifier: 89445,
            bundleIdentifier: "com.bilibili.bilibiliPC",
            mediaType: "kMRMediaRemoteNowPlayingInfoTypeVideo"
        )
        let videoSnapshot = NowPlayingService.selectBundleFallbackSnapshot(
            from: [videoPayload],
            for: source
        )
        #expect(videoSnapshot?.title == "Documentary")
        #expect(videoSnapshot?.isVideo == true)
        #expect(videoSnapshot?.supportsControls == false)
    }

    @Test
    func selectBundleFallbackSnapshotRejectsPausedAndBlankTitles() {
        let source = AudioPlaybackSource(
            id: "bilibili",
            processIdentifiers: [89445],
            bundleIdentifier: "com.bilibili.bilibiliPC",
            applicationName: "哔哩哔哩",
            iconData: nil,
            isFrontmost: true
        )
        let rejected: [MediaRemoteAdapterPayload] = [
            MediaRemoteAdapterPayload(title: "Paused", playing: false, playbackRate: 1),
            MediaRemoteAdapterPayload(title: "Zero Rate", playing: nil, playbackRate: 0),
            MediaRemoteAdapterPayload(title: "Negative Rate", playing: nil, playbackRate: -1),
            MediaRemoteAdapterPayload(title: nil, artist: "Only Artist", playing: true),
            MediaRemoteAdapterPayload(title: "   \n\t ", artist: "Artist", playing: true),
        ]
        #expect(NowPlayingService.selectBundleFallbackSnapshot(from: rejected, for: source) == nil)
    }

    @Test
    func selectBundleFallbackSnapshotRanksCandidatesDeterministically() {
        let source = AudioPlaybackSource(
            id: "chrome",
            processIdentifiers: [200],
            bundleIdentifier: "com.google.Chrome",
            applicationName: "Google Chrome",
            iconData: nil,
            isFrontmost: true
        )

        let unspecifiedNewerSamePID = MediaRemoteAdapterPayload(
            title: "Unspecified",
            timestamp: "2027-01-01T07:00:00Z",
            playing: nil,
            playbackRate: nil,
            processIdentifier: 200,
            bundleIdentifier: "com.google.Chrome"
        )
        let playingOlderWrongBundle = MediaRemoteAdapterPayload(
            title: "Playing Other Bundle",
            timestamp: "2027-01-01T06:00:00Z",
            playing: nil,
            playbackRate: 1,
            processIdentifier: 999,
            bundleIdentifier: "com.other.browser"
        )
        #expect(
            NowPlayingService.selectBundleFallbackSnapshot(
                from: [unspecifiedNewerSamePID, playingOlderWrongBundle],
                for: source
            )?.title == "Playing Other Bundle"
        )

        let playingParentMatch = MediaRemoteAdapterPayload(
            title: "Playing Parent Match",
            timestamp: "2027-01-01T06:01:00Z",
            playing: true,
            processIdentifier: 999,
            bundleIdentifier: "com.google.Chrome.helper",
            parentApplicationBundleIdentifier: "com.google.Chrome"
        )
        #expect(
            NowPlayingService.selectBundleFallbackSnapshot(
                from: [playingOlderWrongBundle, playingParentMatch],
                for: source
            )?.title == "Playing Parent Match"
        )

        let playingParentNewer = MediaRemoteAdapterPayload(
            title: "Playing Parent Newer",
            timestamp: "2027-01-01T06:05:00Z",
            playing: true,
            processIdentifier: 999,
            bundleIdentifier: "com.google.Chrome.helper",
            parentApplicationBundleIdentifier: "com.google.Chrome"
        )
        #expect(
            NowPlayingService.selectBundleFallbackSnapshot(
                from: [playingParentMatch, playingParentNewer],
                for: source
            )?.title == "Playing Parent Newer"
        )

        let playingSamePIDOlder = MediaRemoteAdapterPayload(
            title: "Playing Same PID",
            timestamp: "2027-01-01T05:00:00Z",
            playing: true,
            processIdentifier: 200,
            bundleIdentifier: "com.other.helper"
        )
        #expect(
            NowPlayingService.selectBundleFallbackSnapshot(
                from: [playingParentNewer, playingSamePIDOlder],
                for: source
            )?.title == "Playing Same PID"
        )
    }

    @Test
    func bundleFallbackSnapshotChangedDetectsMeaningfulChangesOnly() {
        let baseDate = Date(timeIntervalSince1970: 1_000)
        let base = NowPlayingSnapshot(
            title: "Episode 1",
            artist: "",
            album: nil,
            artworkData: Data([0x01]),
            duration: 300,
            elapsedTime: 10,
            timestamp: baseDate,
            isPlaying: true,
            isVideo: false,
            sourceApplication: "哔哩哔哩",
            sourceBundleIdentifier: "com.bilibili.bilibiliPC",
            sourcePID: 89445,
            supportsControls: false
        )

        #expect(!NowPlayingService.bundleFallbackSnapshotChanged(previous: nil, next: nil))
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: nil, next: base))
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: nil))
        #expect(!NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: base))

        var steady = base
        steady.elapsedTime = 13
        steady.timestamp = baseDate.addingTimeInterval(3)
        #expect(!NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: steady))

        var tinyDrift = base
        tinyDrift.elapsedTime = 11.5
        tinyDrift.timestamp = baseDate
        #expect(!NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: tinyDrift))

        var seeked = base
        seeked.elapsedTime = 12.1
        seeked.timestamp = baseDate
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: seeked))

        var seekedWithClock = base
        seekedWithClock.elapsedTime = 20
        seekedWithClock.timestamp = baseDate.addingTimeInterval(3)
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: seekedWithClock))

        var frozen = base
        frozen.timestamp = baseDate.addingTimeInterval(3)
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: frozen))

        var noTimestampBase = base
        noTimestampBase.timestamp = nil
        var noTimestampSmall = noTimestampBase
        noTimestampSmall.elapsedTime = 11.9
        var noTimestampLarge = noTimestampBase
        noTimestampLarge.elapsedTime = 12
        #expect(!NowPlayingService.bundleFallbackSnapshotChanged(previous: noTimestampBase, next: noTimestampSmall))
        #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: noTimestampBase, next: noTimestampLarge))

        var changedTitle = base
        changedTitle.title = "Episode 2"
        var changedArtist = base
        changedArtist.artist = "Uploader"
        var changedAlbum = base
        changedAlbum.album = "Season 1"
        var changedArtwork = base
        changedArtwork.artworkData = Data([0x02])
        var changedDuration = base
        changedDuration.duration = 320
        var changedVideo = base
        changedVideo.isVideo = true
        var changedBundle = base
        changedBundle.sourceBundleIdentifier = "com.google.Chrome"
        var changedPID = base
        changedPID.sourcePID = 89446

        for changed in [
            changedTitle, changedArtist, changedAlbum, changedArtwork,
            changedDuration, changedVideo, changedBundle, changedPID,
        ] {
            #expect(NowPlayingService.bundleFallbackSnapshotChanged(previous: base, next: changed))
        }
    }
}
