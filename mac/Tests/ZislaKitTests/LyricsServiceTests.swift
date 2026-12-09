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
    private func makeService(
        session: URLSession,
        cacheDirectory: URL? = nil,
        localLookup: @escaping LyricsService.LocalLookup = { _, _, _ in nil }
    ) -> LyricsService {
        LyricsService(session: session, cacheDirectory: cacheDirectory, localLookup: localLookup)
    }

    private func makeStubSession() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [LyricsServiceStubURLProtocol.self]
        return URLSession(configuration: configuration)
    }

    @MainActor
    @Test
    func publishesKuwoArtistAndLyricsToTheNowPlayingSnapshot() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/r.s": (
                200,
                Data(#"{"abslist":[{"SONGNAME":"遗书 (Live)","ARTIST":"张碧晨&周震南","DURATION":"277","MUSICRID":"MUSIC_594285822"}]}"#.utf8)
            ),
            "/openapi/v1/www/lyric/getlyric": (
                200,
                Data(#"{"code":200,"data":{"lrclist":[{"time":"24.16","lineLyric":"平常不过的夜晚"},{"time":"29.42","lineLyric":"这是我最后一次"}]}}"#.utf8)
            ),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        let lyricsService = makeService(session: session)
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
            loadLyricsWithSource: { title, artist, duration, source in
                await lyricsService.lyrics(
                    title: title,
                    artist: artist,
                    duration: duration,
                    sourceBundleIdentifier: source
                )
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
    func localPlayerSyncedLyricsShortCircuitsAllNetworkRequestsAndPopulatesDiskCache() async throws {
        LyricsServiceStubURLProtocol.reset()
        let cacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-lyrics-cache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: cacheDir) }

        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let localLyrics = SyncedLyrics(lines: [.init(time: 12, text: "本地同步歌词")])
        let service = makeService(session: session, cacheDirectory: cacheDir) { _, _, bundle in
            #expect(bundle == "com.apple.Music")
            return LyricsSearchResult(lyrics: localLyrics, artistName: "张碧晨, 周震南")
        }

        let first = await service.lyrics(
            title: "遗书 (Live)",
            artist: "张碧晨",
            duration: 277,
            sourceBundleIdentifier: "com.apple.Music"
        )
        #expect(first.artistName == "张碧晨, 周震南")
        #expect(first.lyrics == localLyrics)
        #expect(LyricsServiceStubURLProtocol.requestedPaths().isEmpty)

        // A new service instance reads directly from disk cache without local lookup or network.
        let coldService = makeService(session: session, cacheDirectory: cacheDir) { _, _, _ in
            Issue.record("Disk cache hit should not call local player lookup")
            return nil
        }
        let cached = await coldService.lyrics(title: "遗书 (Live)", artist: "张碧晨", duration: 277)
        #expect(cached.artistName == "张碧晨, 周震南")
        #expect(cached.lyrics == localLyrics)
        #expect(LyricsServiceStubURLProtocol.requestedPaths().isEmpty)
    }

    @Test
    func corruptedDiskCacheFallsThroughToNetworkAndRecovers() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (
                200,
                Data(#"[{"trackName":"Song","artistName":"A, B","duration":200,"syncedLyrics":"[00:05.00]线上恢复歌词"}]"#.utf8)
            ),
        ]
        let cacheDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-lyrics-corrupt-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: cacheDir) }
        try FileManager.default.createDirectory(at: cacheDir, withIntermediateDirectories: true)
        let key = LyricsService.cacheKey(title: "Song", artist: "A", duration: 200)
        try Data("{corrupt json".utf8).write(to: cacheDir.appendingPathComponent("\(key).json"))

        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let service = makeService(session: session, cacheDirectory: cacheDir)

        let result = await service.lyrics(title: "Song", artist: "A", duration: 200)
        #expect(result.artistName == "A, B")
        #expect(result.lyrics?.currentLine(at: 6) == "线上恢复歌词")

        // Recovered entry is now persisted cleanly and served offline on next read.
        LyricsServiceStubURLProtocol.reset()
        let second = await makeService(session: session, cacheDirectory: cacheDir)
            .lyrics(title: "Song", artist: "A", duration: 200)
        #expect(second.lyrics?.currentLine(at: 6) == "线上恢复歌词")
        #expect(LyricsServiceStubURLProtocol.requestedPaths().isEmpty)
    }

    @Test
    func localPlayerArtistWithoutLyricsPreservesArtistAndFallsBackOnlineForLyrics() async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (503, Data()),
            "/r.s": (503, Data()),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let service = makeService(session: session) { _, _, _ in
            LyricsSearchResult(lyrics: nil, artistName: "本地歌手A, 本地歌手B")
        }

        let result = await service.lyrics(
            title: "Song",
            artist: "本地歌手A",
            duration: 200,
            sourceBundleIdentifier: "com.spotify.client"
        )

        #expect(result.artistName == "本地歌手A, 本地歌手B")
        #expect(result.lyrics == nil)
    }

    @Test
    func localLRCSidecarReadsRegularFilesAndRejectsSymlinksAndOversizedFiles() throws {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-lrc-sidecar-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)

        let audioFile = dir.appendingPathComponent("track.m4a")
        let lrcFile = dir.appendingPathComponent("track.lrc")
        try Data("[00:10.00]本地LRC歌词\n".utf8).write(to: lrcFile)

        let parsed = try #require(LyricsService.readLocalLRCFile(nextToAudioPath: audioFile.path))
        #expect(parsed.currentLine(at: 11) == "本地LRC歌词")

        // Reject mismatched track titles in local player output.
        let mismatched = LyricsService.parseLocalPlayerOutput(
            "Other Song\u{001F}Artist A, Artist B\u{001F}\u{001F}\(audioFile.path)",
            expectedTitle: "Target Song"
        )
        #expect(mismatched == nil)

        // Matching title parses sidecar LRC when embedded lyrics are plain text.
        let matched = try #require(LyricsService.parseLocalPlayerOutput(
            "Target Song\u{001F}Artist A, Artist B\u{001F}plain text lyrics\u{001F}\(audioFile.path)",
            expectedTitle: "Target Song"
        ))
        #expect(matched.artistName == "Artist A, Artist B")
        #expect(matched.lyrics?.currentLine(at: 11) == "本地LRC歌词")

        // Security negative case: reject symlink sidecar.
        let symlinkAudio = dir.appendingPathComponent("linked.m4a")
        let symlinkLRC = dir.appendingPathComponent("linked.lrc")
        try FileManager.default.createSymbolicLink(at: symlinkLRC, withDestinationURL: lrcFile)
        #expect(LyricsService.readLocalLRCFile(nextToAudioPath: symlinkAudio.path) == nil)

        // Security negative case: reject oversized sidecar (> 512 KB).
        let hugeAudio = dir.appendingPathComponent("huge.m4a")
        let hugeLRC = dir.appendingPathComponent("huge.lrc")
        let oversized = String(repeating: "[00:01.00]line\n", count: 40_000)
        try Data(oversized.utf8).write(to: hugeLRC)
        #expect(LyricsService.readLocalLRCFile(nextToAudioPath: hugeAudio.path) == nil)
    }

    @Test
    func prefersAvailableLRCLIBLyricsOverACloserMetadataOnlyMatch() throws {
        let data = Data(#"[{"trackName":"Song","artistName":"A, B","duration":277,"syncedLyrics":null},{"trackName":"Song","artistName":"A, B","duration":278,"syncedLyrics":"[00:01.00]Lyrics"}]"#.utf8)
        let result = try LyricsService.selectLyricsTrack(from: data, title: "Song", artist: "A", duration: 277)
        #expect(result.lyrics?.currentLine(at: 2) == "Lyrics")
        #expect(result.artistName == "A, B")
    }

    @Test(arguments: ["{}", "{", "{\"abslist\":[]}",
                      #"{"abslist":[{"SONGNAME":"Song","ARTIST":"A&B","DURATION":"277","MUSICRID":"MUSIC_"}]}"#])
    func unavailableKuwoMetadataLeavesArtistUnresolved(body: String) {
        let result = try? LyricsService.selectKuwoTrack(from: Data(body.utf8), title: "Song", artist: "A", duration: 277)
        #expect(result == nil)
    }

    @Test(arguments: [200, 503])
    func failedFallbackLookupsPreserveAnEmptyResult(status: Int) async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/r.s": (status, Data("invalid JSON".utf8)),
            "/search": (status, Data("invalid JSON".utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (status, Data("invalid JSON".utf8)),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let result = await makeService(session: session).lyrics(title: "Song", artist: "A", duration: 277)
        #expect(result.artistName == nil)
        #expect(result.lyrics == nil)
    }

    @Test
    func rejectsKuwoTracksWithDifferentTitleArtistOrDuration() throws {
        let data = Data(
            #"{"abslist":[{"SONGNAME":"遗书","ARTIST":"张碧晨&周震南","DURATION":"277","MUSICRID":"MUSIC_1"},{"SONGNAME":"遗书 (Live)","ARTIST":"其他歌手","DURATION":"277","MUSICRID":"MUSIC_2"},{"SONGNAME":"遗书 (Live)","ARTIST":"张碧晨&周震南","DURATION":"200","MUSICRID":"MUSIC_3"}]}"#.utf8
        )

        let selection = try LyricsService.selectKuwoTrack(
            from: data,
            title: "遗书 (Live)",
            artist: "张碧晨",
            duration: 277
        )

        #expect(selection == nil)
    }

    @Test
    func selectsKuwoTrackWhenQueryAlreadyIncludesMultipleArtists() throws {
        let data = Data(
            #"{"abslist":[{"SONGNAME":"遗书 (Live)","ARTIST":"张碧晨&周震南","DURATION":"277","MUSICRID":"MUSIC_594285822"}]}"#.utf8
        )

        let selection = try LyricsService.selectKuwoTrack(
            from: data,
            title: "遗书 (Live)",
            artist: "张碧晨 / 周震南",
            duration: 277
        )

        #expect(selection?.musicID == "594285822")
        #expect(selection?.artistName == "张碧晨, 周震南")
    }

    @Test
    func parseKuwoLyricsRejectsNon200StatusAndSkipsMalformedEntries() throws {
        let errorPayload = Data(#"{"code":500,"data":{"lrclist":[{"time":"1.0","lineLyric":"Ignored"}]}}"#.utf8)
        #expect(try LyricsService.parseKuwoLyrics(from: errorPayload) == nil)

        let mixedPayload = Data(
            #"{"code":200,"data":{"lrclist":[{"time":"bad","lineLyric":"Invalid time"},{"time":"-1","lineLyric":"Negative"},{"time":"2.0","lineLyric":"   "},{"time":"24.16","lineLyric":" 平常不过的夜晚 "}]}}"#.utf8
        )
        let parsed = try #require(try LyricsService.parseKuwoLyrics(from: mixedPayload))
        #expect(parsed.lines == [.init(time: 24.16, text: "平常不过的夜晚")])
    }

    @Test
    func loadsFullArtistAndLyricsFromNetEaseCloudSearchSchemaWhenKuwoFails() async {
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
            "/r.s": (500, Data()),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }

        let result = await makeService(session: session).lyrics(
            title: "遗书 (Live)", artist: "张碧晨", duration: 277
        )

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
    }

    @Test
    func fallsBackToKugouBase64LyricsWhenLRCLIBKuwoAndNetEaseMiss() async {
        LyricsServiceStubURLProtocol.reset()
        let encodedLRC = Data("[00:07.06]喜欢孤独\n".utf8).base64EncodedString()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (503, Data()),
            "/r.s": (503, Data()),
            "/search": (
                200,
                Data(#"{"candidates":[{"id":"123","accesskey":"abc","song":"国际孤独等级","singer":"Gareth.T","duration":193000}]}"#.utf8)
            ),
            "/download": (
                200,
                Data("{\"content\":\"\(encodedLRC)\"}".utf8)
            ),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }

        let result = await makeService(session: session).lyrics(
            title: "国际孤独等级", artist: "Gareth.T", duration: 193
        )

        #expect(result.artistName == "Gareth.T")
        #expect(result.lyrics?.currentLine(at: 8) == "喜欢孤独")
    }

    @Test
    func fallsBackToQQMusicWhenAllOtherProvidersMissAndMatchesMultiArtistQueries() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (503, Data()),
            "/r.s": (503, Data()),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (
                200,
                Data(#"{"code":0,"data":{"song":{"list":[{"songname":"遗书 (Live)","songmid":"002h3U6X3MIY09","interval":277,"singer":[{"name":"张碧晨"},{"name":"周震南"}]}]}}}"#.utf8)
            ),
            "/lyric/fcgi-bin/fcg_query_lyric_new.fcg": (
                200,
                Data(#"{"retcode":0,"code":0,"lyric":"[00:24.16]平常不过的夜晚"}"#.utf8)
            ),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }

        let result = await makeService(session: session).lyrics(
            title: "遗书 (Live)", artist: "张碧晨 / 周震南", duration: 277
        )

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
    }

    @Test
    func loadsSynchronizedLyricsAndFullArtistFromKuwoWhenOtherProvidersMiss() async throws {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/r.s": (
                200,
                Data(
                    #"{"abslist":[{"SONGNAME":"遗书 (Live)","ARTIST":"张碧晨&周震南","DURATION":"277","MUSICRID":"MUSIC_594285822"}]}"#.utf8
                )
            ),
            "/openapi/v1/www/lyric/getlyric": (
                200,
                Data(#"{"code":200,"data":{"lrclist":[{"time":"24.16","lineLyric":"平常不过的夜晚"},{"time":"29.42","lineLyric":"这是我最后一次"}]}}"#.utf8)
            ),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let service = makeService(session: session)

        let result = await service.lyrics(title: "遗书 (Live)", artist: "张碧晨", duration: 277)
        let request = try #require(LyricsServiceStubURLProtocol.lastRequest(path: "/openapi/v1/www/lyric/getlyric"))
        let query = try #require(URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems)

        #expect(result.artistName == "张碧晨, 周震南")
        #expect(result.lyrics?.currentLine(at: 25) == "平常不过的夜晚")
        #expect(result.lyrics?.currentLine(at: 30) == "这是我最后一次")
        #expect(query.contains(where: { $0.name == "musicId" && $0.value == "594285822" }))
    }

    @Test
    func unavailableKuwoLyricsKeepsTheMatchedArtistCredits() async {
        LyricsServiceStubURLProtocol.reset()
        LyricsServiceStubURLProtocol.responsesByPath = [
            "/api/search": (200, Data("[]".utf8)),
            "/api/cloudsearch/pc": (200, Data(#"{"result":{"songs":[]}}"#.utf8)),
            "/r.s": (
                200,
                Data(#"{"abslist":[{"SONGNAME":"遗书 (Live)","ARTIST":"张碧晨&周震南","DURATION":"277","MUSICRID":"MUSIC_594285822"}]}"#.utf8)
            ),
            "/openapi/v1/www/lyric/getlyric": (503, Data("{}".utf8)),
            "/search": (503, Data()),
            "/soso/fcgi-bin/search_for_qq_cp": (500, Data()),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }

        let result = await makeService(session: session).lyrics(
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
            "/r.s": (503, Data("{}".utf8)),
            "/search": (503, Data("{}".utf8)),
            "/soso/fcgi-bin/search_for_qq_cp": (503, Data("{}".utf8)),
        ]
        let session = makeStubSession()
        defer { session.invalidateAndCancel() }
        let service = makeService(session: session)

        let result = await service.lyrics(title: "遗书 (Live)", artist: "张碧晨", duration: 240)

        #expect(result.lyrics == nil)
        #expect(result.artistName == "张碧晨, 周震南")
        #expect(Set(LyricsServiceStubURLProtocol.requestedPaths()) == Set([
            "/api/search", "/api/cloudsearch/pc", "/r.s", "/search", "/soso/fcgi-bin/search_for_qq_cp",
        ]))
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
