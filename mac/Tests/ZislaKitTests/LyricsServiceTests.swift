import Foundation
import Testing

@testable import ZislaKit

struct LyricsServiceTests {
    @Test
    func lrcParserBuildsTimelineAndSwitchesCurrentLine() throws {
        let lyrics = try #require(SyncedLyrics.parse(
            """
            [ar:Artist]
            [00:01.50]第一句
            [00:03.250][00:05.25]重复句
            [01:02]最后一句
            """
        ))

        #expect(lyrics.lines.count == 4)
        #expect(lyrics.currentLine(at: 1.49) == nil)
        #expect(lyrics.currentLine(at: 1.5) == "第一句")
        #expect(lyrics.currentLine(at: 4) == "重复句")
        #expect(lyrics.currentLine(at: 62) == "最后一句")
    }

    @Test
    func currentLineProgressTracksItsTimestampWindow() {
        let lyrics = SyncedLyrics(lines: [
            .init(time: 1, text: "第一句"),
            .init(time: 3, text: "第二句"),
        ])

        #expect(lyrics.currentLineProgress(at: 0.9, duration: 8) == nil)
        #expect(lyrics.currentLineProgress(at: 1, duration: 8) == 0)
        #expect(lyrics.currentLineProgress(at: 2, duration: 8) == 0.5)
        #expect(lyrics.currentLineProgress(at: 3, duration: 8) == 0)
        #expect(lyrics.currentLineProgress(at: 5.5, duration: 8) == 0.5)
        #expect(lyrics.currentLineProgress(at: 9, duration: 8) == 1)
    }

    @Test
    func lrclibSelectionRequiresNormalizedExactMetadata() throws {
        let data = Data(
            """
            [
              {
                "trackName": "Song Name",
                "artistName": "The Artist",
                "duration": 180.4,
                "syncedLyrics": "[00:01.00]正确歌词"
              },
              {
                "trackName": "Song Name (Live)",
                "artistName": "The Artist",
                "duration": 180.2,
                "syncedLyrics": "[00:01.00]错误版本"
              }
            ]
            """.utf8
        )

        let selected = try LyricsService.selectLyrics(
            from: data,
            title: " song-name ",
            artist: "THE ARTIST",
            duration: 181
        )
        let lyrics = try #require(selected)

        #expect(lyrics.currentLine(at: 2) == "正确歌词")
    }

    @Test
    func lrclibSelectionRejectsDurationMismatch() throws {
        let data = Data(
            """
            [
              {
                "trackName": "Song",
                "artistName": "Artist",
                "duration": 240,
                "syncedLyrics": "[00:01.00]其他版本"
              }
            ]
            """.utf8
        )

        let lyrics = try LyricsService.selectLyrics(
            from: data,
            title: "Song",
            artist: "Artist",
            duration: 180
        )

        #expect(lyrics == nil)
    }

    @Test
    func lrclibMultiArtistMatchReturnsFullArtistName() throws {
        // MediaRemote returns only the first artist "Gareth.T",
        // while LRCLIB returns the full artist "Gareth.T, Tray".
        let data = Data(
            """
            [
              {
                "trackName": "合作曲目",
                "artistName": "Gareth.T, Tray",
                "duration": 200,
                "syncedLyrics": "[00:01.00]合唱歌词"
              }
            ]
            """.utf8
        )

        let result = try LyricsService.selectLyricsTrack(
            from: data,
            title: "合作曲目",
            artist: "Gareth.T",
            duration: 200
        )
        let lyrics = try #require(result.lyrics)

        #expect(lyrics.currentLine(at: 2) == "合唱歌词")
        #expect(result.artistName == "Gareth.T, Tray")
    }

    @Test
    func artistMatchesHandlesMultiArtistSeparators() {
        #expect(LyricsService.artistMatches("A, B", query: LyricsService.normalized("A")))
        #expect(LyricsService.artistMatches("A & B", query: LyricsService.normalized("B")))
        #expect(LyricsService.artistMatches("A/B", query: LyricsService.normalized("A")))
        #expect(!LyricsService.artistMatches("A", query: LyricsService.normalized("B")))
    }

    @Test
    func mediaRemoteEmbeddedLyricsAreParsedBeforeFallback() throws {
        let dictionary: NSDictionary = [
            "kMRMediaRemoteNowPlayingInfoTitle": "Track",
            "kMRMediaRemoteNowPlayingInfoArtist": "Artist",
            "kMRMediaRemoteNowPlayingInfoPlaybackRate": NSNumber(value: 1),
            "kMRMediaRemoteNowPlayingInfoLyrics": "[00:02.00]内嵌歌词",
        ]

        let snapshot = try #require(NowPlayingService.parse(dictionary))

        #expect(snapshot.lyrics?.currentLine(at: 3) == "内嵌歌词")
    }

    @Test
    func netEaseFallbackSelectsExactChineseTrackAndParsesSyncedLyrics() throws {
        let searchData = Data(
            """
            {
              "result": {
                "songs": [
                  {
                    "id": 2026303431,
                    "name": "国际孤独等级",
                    "duration": 193747,
                    "artists": [{"name": "Gareth.T"}]
                  },
                  {
                    "id": 2601894020,
                    "name": "国际孤独等级 (翻唱版)",
                    "duration": 193746,
                    "artists": [{"name": "音乐休憩站"}]
                  }
                ]
              }
            }
            """.utf8
        )
        let lyricData = Data(
            """
            {
              "code": 200,
              "lrc": {
                "lyric": "[00:00.05]不怕寂寞\\n[00:02.80]沉迷手机就过\\n[00:07.06]喜欢孤独"
              }
            }
            """.utf8
        )

        let selectedSongID = try LyricsService.selectNetEaseSongID(
            from: searchData,
            title: "国际孤独等级",
            artist: "Gareth.T",
            duration: 193
        )
        let parsedLyrics = try LyricsService.parseNetEaseLyrics(from: lyricData)
        let songID = try #require(selectedSongID)
        let lyrics = try #require(parsedLyrics)

        #expect(songID == 2026303431)
        #expect(lyrics.currentLine(at: 3) == "沉迷手机就过")
    }
}

@Suite(.serialized)
struct LyricsServiceArtistMetadataTests {
    @MainActor
    @Test
    func publishesQQMusicArtistAndLyricsToTheNowPlayingSnapshot() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (
                200,
                Data(#"{"code":0,"data":{"song":{"list":[{"songname":"遗书 (Live)","songmid":"002h3U6X3MIY09","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8)
            ),
            "/lyric/fcgi-bin/fcg_query_lyric_new.fcg": (
                200,
                Data(#"{"retcode":0,"code":0,"lyric":"[00:24.16]平常不过的夜晚\n[00:29.42]这是我最后一次"}"#.utf8)
            ),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let lyricsService = LyricsService(session: session)
        let current = NowPlayingSnapshot(
            title: "遗书 (Live)",
            artist: "张碧晨",
            album: nil,
            artworkData: nil,
            duration: 277,
            elapsedTime: 25,
            isPlaying: true,
            sourceBundleIdentifier: "com.tencent.QQMusicMac"
        )
        let iconCache = ApplicationIconDataCache(
            genericIcons: [],
            waitForRetry: { throw CancellationError() },
            applicationURL: { _ in nil },
            fileIcon: { _ in nil },
            runningApplication: { _ in nil }
        )
        let service = NowPlayingService(
            loadLyrics: { title, artist, duration in
                await lyricsService.lyrics(title: title, artist: artist, duration: duration)
            },
            initialRemoteSnapshot: current,
            iconCache: iconCache
        )
        defer {
            service.stop()
            session.invalidateAndCancel()
        }

        service.resolveSnapshot(from: [])
        let request = try #require(service.lyricsTask)
        await request.value

        #expect(service.snapshot?.artist == "张碧晨, 周震南")
        #expect(service.snapshot?.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
    }

    @Test
    func prefersAvailableLRCLIBLyricsOverACloserMetadataOnlyMatch() throws {
        let data = Data(#"[{"trackName":"Song","artistName":"A, B","duration":277,"syncedLyrics":null},{"trackName":"Song","artistName":"A, B","duration":278,"syncedLyrics":"[00:01.00]Lyrics"}]"#.utf8)
        let result = try LyricsService.selectLyricsTrack(from: data, title: "Song", artist: "A", duration: 277)
        #expect(result.lyrics?.currentLine(at: 2) == "Lyrics")
        #expect(result.artistName == "A, B")
    }

    @Test(arguments: ["{}", "{", "{\"code\":0}", "{\"code\":0,\"data\":{\"song\":{\"list\":[]}}}",
                      #"{"code":1,"data":{"song":{"list":[{"songname":"Song","songmid":"song-mid","interval":277,"singer":[{"name":"A"},{"name":"B"}]}]}}}"#])
    func unavailableQQMusicMetadataLeavesArtistUnresolved(body: String) throws {
        let result = try? LyricsService.selectQQMusicTrack(from: Data(body.utf8), title: "Song", artist: "A", duration: 277)
        #expect(result == nil)
    }

    @Test(arguments: [200, 503])
    func failedQQMusicLookupPreservesAnEmptyResult(status: Int) async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (status, Data("invalid JSON".utf8)),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let result = await LyricsService(session: session).lyrics(title: "Song", artist: "A", duration: 277)
        #expect(result.artistName == nil)
        #expect(result.lyrics == nil)
    }

    @Test
    func rejectsQQMusicTracksWithDifferentTitleArtistOrDuration() throws {
        let data = Data(
            #"{"code":0,"data":{"song":{"list":[{"songname":"遗书","songmid":"wrong-title","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]},{"songname":"遗书 (Live)","songmid":"wrong-artist","interval":277,"singer":[{"name":"其他歌手"}]},{"songname":"遗书 (Live)","songmid":"wrong-duration","interval":200,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8
        )

        let selection = try LyricsService.selectQQMusicTrack(
            from: data,
            title: "遗书 (Live)",
            artist: "张碧晨",
            duration: 277
        )

        #expect(selection == nil)
    }

    @Test
    func selectsQQMusicTrackWhenQueryAlreadyIncludesMultipleArtists() throws {
        let data = Data(
            #"{"code":0,"data":{"song":{"list":[{"songname":"遗书 (Live)","songmid":"002h3U6X3MIY09","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8
        )

        let selection = try LyricsService.selectQQMusicTrack(
            from: data,
            title: "遗书 (Live)",
            artist: "张碧晨 / 周震南",
            duration: 277
        )

        #expect(selection?.songID == "002h3U6X3MIY09")
        #expect(selection?.artistName == "张碧晨, 周震南")
    }

    @Test
    func loadsFullArtistAndLyricsFromNetEaseCloudSearchSchemaWhenQQMusicFails() async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (
                200,
                Data(#"{"result":{"songs":[{"id":3392551011,"name":"遗书(Live)","dt":277724,"ar":[{"name":"张碧晨"},{"name":"周震南"}]}]}}"#.utf8)
            ),
            "/api/song/lyric": (
                200,
                Data(#"{"code":200,"lrc":{"lyric":"[00:24.16]平常不过的夜晚"}}"#.utf8)
            ),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let result = await LyricsService(session: session).lyrics(
            title: "遗书 (Live)", artist: "张碧晨", duration: 277
        )

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
    }

    @Test
    func loadsSynchronizedLyricsAndFullArtistFromQQMusicWhenOtherProvidersMiss() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (
                200,
                Data(
                    #"{"code":0,"data":{"song":{"list":[{"songname":"遗书 (Live)","songmid":"002h3U6X3MIY09","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8
                )
            ),
            "/lyric/fcgi-bin/fcg_query_lyric_new.fcg": (
                200,
                Data(#"{"retcode":0,"code":0,"lyric":"[00:24.16]平常不过的夜晚\n[00:29.42]这是我最后一次"}"#.utf8)
            ),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }
        let service = LyricsService(session: session)

        let result = await service.lyrics(title: "遗书 (Live)", artist: "张碧晨", duration: 277)
        let request = try #require(LyricsServiceStubURLProtocol.lastRequest(path: "/lyric/fcgi-bin/fcg_query_lyric_new.fcg"))
        let query = try #require(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
        #expect(result.lyrics?.currentLine(at: 30) == "这是我最后一次")
        #expect(query.contains(where: { $0.name == "songmid" && $0.value == "002h3U6X3MIY09" }))
    }

    @Test
    func unavailableQQMusicLyricsKeepsTheMatchedArtistCredits() async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (
                200,
                Data(#"{"code":0,"data":{"song":{"list":[{"songname":"遗书 (Live)","songmid":"002h3U6X3MIY09","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8)
            ),
            "/lyric/fcgi-bin/fcg_query_lyric_new.fcg": (503, Data("{}".utf8)),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let session = URLSession(configuration: configuration)
        defer { session.invalidateAndCancel() }

        let result = await LyricsService(session: session).lyrics(
            title: "遗书 (Live)", artist: "张碧晨", duration: 277
        )

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics == nil)
    }

    @Test
    func retainsFullArtistWhenMatchingTrackHasNoSyncedLyrics() async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (
                200,
                Data(
                    """
                    [{"trackName":"遗书 (Live)","artistName":"张碧晨, 周震南","duration":240,"syncedLyrics":null}]
                    """.utf8
                )
            ),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (503, Data("{}".utf8)),
        ]
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        let service = LyricsService(session: URLSession(configuration: configuration))

        let result = await service.lyrics(title: "遗书 (Live)", artist: "张碧晨", duration: 240)

        #expect(result.lyrics == nil)
        #expect(result.artistName == "张碧晨, 周震南")
        #expect(LyricsServiceStubURLProtocol.requestedPaths() == [
            "/api/search", "/api/cloudsearch/pc", "/soso/fcgi-bin/search_for_qq_cp",
        ])
    }
}

private final class LyricsServiceStubURLProtocol: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var responsesByPath: [String: (Int, Data)] = [:]
    nonisolated(unsafe) private static var recordedPaths: [String] = []
    nonisolated(unsafe) private static var recordedRequests: [URLRequest] = []
    private static let lock = NSLock()

    nonisolated static override func canInit(with request: URLRequest) -> Bool { true }

    nonisolated static override func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url,
              let responseData = Self.responsesByPath[url.path] else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        Self.lock.lock()
        Self.recordedPaths.append(url.path)
        Self.recordedRequests.append(request)
        Self.lock.unlock()
        let response = HTTPURLResponse(
            url: url,
            statusCode: responseData.0,
            httpVersion: nil,
            headerFields: ["Content-Type": "application/json"]
        )!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: responseData.1)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    nonisolated static func reset() {
        responsesByPath = [:]
        lock.lock()
        recordedPaths = []
        recordedRequests = []
        lock.unlock()
    }

    nonisolated static func requestedPaths() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return recordedPaths
    }

    nonisolated static func lastRequest(path: String) -> URLRequest? {
        lock.lock()
        defer { lock.unlock() }
        return recordedRequests.last(where: { $0.url?.path == path })
    }
}
