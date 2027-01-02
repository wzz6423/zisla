import CryptoKit
import Foundation

public struct SyncedLyrics: Equatable, Sendable {
    public struct Line: Codable, Equatable, Sendable {
        public var time: Double
        public var text: String

        public init(time: Double, text: String) {
            self.time = time
            self.text = text
        }
    }

    public var lines: [Line]

    public init(lines: [Line]) {
        self.lines = lines.sorted { lhs, rhs in
            lhs.time == rhs.time ? lhs.text < rhs.text : lhs.time < rhs.time
        }
    }

    public func currentLine(at elapsedTime: Double) -> String? {
        lines.last(where: { $0.time <= elapsedTime })?.text
    }

    public func currentLineProgress(at elapsedTime: Double, duration: Double?) -> Double? {
        guard let index = lines.lastIndex(where: { $0.time <= elapsedTime }) else { return nil }
        let startTime = lines[index].time
        let endTime = lines.indices.contains(index + 1) ? lines[index + 1].time : duration
        guard let endTime, endTime > startTime else { return nil }
        return min(max((elapsedTime - startTime) / (endTime - startTime), 0), 1)
    }

    static func parse(_ value: String?) -> SyncedLyrics? {
        guard let value, !value.isEmpty else { return nil }
        let pattern = #"\[(\d{1,3}):(\d{2})(?:[\.:](\d{1,3}))?\]"#
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return nil }
        var parsed: [Line] = []

        for rawLine in value.split(whereSeparator: \Character.isNewline) {
            let line = String(rawLine)
            let range = NSRange(line.startIndex..., in: line)
            let matches = expression.matches(in: line, range: range)
            guard let lastMatch = matches.last,
                  let textStart = Range(lastMatch.range, in: line)?.upperBound else { continue }
            let text = line[textStart...].trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }

            for match in matches {
                guard let minutesRange = Range(match.range(at: 1), in: line),
                      let secondsRange = Range(match.range(at: 2), in: line),
                      let minutes = Double(line[minutesRange]),
                      let seconds = Double(line[secondsRange]) else { continue }
                var fraction = 0.0
                if let fractionRange = Range(match.range(at: 3), in: line) {
                    let digits = line[fractionRange]
                    fraction = (Double(digits) ?? 0) / pow(10, Double(digits.count))
                }
                parsed.append(Line(time: minutes * 60 + seconds + fraction, text: text))
            }
        }

        guard !parsed.isEmpty else { return nil }
        return SyncedLyrics(lines: parsed)
    }
}

struct LyricsTrackIdentity: Hashable, Sendable {
    var title: String
    var artist: String
    var duration: Double?

    init?(title: String, artist: String, duration: Double?) {
        let normalizedTitle = LyricsService.normalized(title)
        let normalizedArtist = LyricsService.normalized(artist)
        guard !normalizedTitle.isEmpty, !normalizedArtist.isEmpty else { return nil }
        self.title = normalizedTitle
        self.artist = normalizedArtist
        self.duration = duration
    }
}

/// Lyrics search result, also carrying the full artist name from the API.
/// MediaRemote usually returns only the first artist; this supplements the display
/// with the complete artist list returned by the API.
struct LyricsSearchResult: Sendable {
    var lyrics: SyncedLyrics?
    var artistName: String?
}

actor LyricsService {
    private struct LRCLIBTrack: Decodable, Sendable {
        var trackName: String
        var artistName: String
        var duration: Double?
        var syncedLyrics: String?
    }

    private struct NetEaseSearchResponse: Decodable, Sendable {
        struct Result: Decodable, Sendable {
            var songs: [Song]?
        }

        struct Song: Decodable, Sendable {
            struct Artist: Decodable, Sendable {
                var name: String
            }

            var id: Int
            var name: String
            var duration: Double?
            var dt: Double?
            var artists: [Artist]?
            var ar: [Artist]?

            var durationMilliseconds: Double? { duration ?? dt }
            var resolvedArtists: [Artist] { artists ?? ar ?? [] }
        }

        var result: Result?
    }

    private struct NetEaseLyricsResponse: Decodable, Sendable {
        struct Lyrics: Decodable, Sendable {
            var lyric: String?
        }

        var code: Int?
        var lrc: Lyrics?
    }

    private struct KuwoSearchResponse: Decodable, Sendable {
        struct Song: Decodable, Sendable {
            enum CodingKeys: String, CodingKey {
                case songName = "SONGNAME"
                case artist = "ARTIST"
                case duration = "DURATION"
                case musicRID = "MUSICRID"
            }

            var songName: String?
            var artist: String?
            var duration: String?
            var musicRID: String?
        }

        var abslist: [Song]?
    }

    private struct KuwoLyricsResponse: Decodable, Sendable {
        struct Payload: Decodable, Sendable {
            struct Entry: Decodable, Sendable {
                var time: String
                var lineLyric: String
            }

            var lrclist: [Entry]?
        }

        var code: Int?
        var data: Payload?
    }

    struct KuwoTrackSelection: Sendable {
        var musicID: String
        var artistName: String
    }

    private struct KugouSearchResponse: Decodable, Sendable {
        struct Candidate: Decodable, Sendable {
            var id: String
            var accesskey: String
            var song: String?
            var singer: String?
            var duration: Double?
        }

        var candidates: [Candidate]?
    }

    private struct KugouDownloadResponse: Decodable, Sendable {
        var content: String?
    }

    struct KugouTrackSelection: Sendable {
        var id: String
        var accessKey: String
        var artistName: String?
    }

    private struct QQMusicSearchResponse: Decodable, Sendable {
        struct Payload: Decodable, Sendable {
            struct Song: Decodable, Sendable {
                struct Artist: Decodable, Sendable {
                    var name: String
                }

                var songname: String
                var songmid: String
                var singer: [Artist]
                var interval: Double?
            }

            struct SongList: Decodable, Sendable {
                var list: [Song]?
            }

            var song: SongList?
        }

        var code: Int
        var data: Payload?
    }

    private struct QQMusicLyricsResponse: Decodable, Sendable {
        var code: Int?
        var retcode: Int?
        var lyric: String?
    }

    struct QQMusicTrackSelection: Sendable {
        var songID: String
        var artistName: String
    }

    private struct CachedLyricsRecord: Codable, Sendable {
        var artistName: String?
        var lines: [SyncedLyrics.Line]
    }

    typealias LocalLookup = @Sendable (String, String, String?) async -> LyricsSearchResult?

    private static let maxLocalLRCBytes = 512 * 1024

    private let session: URLSession
    private let cacheDirectory: URL?
    private let localLookup: LocalLookup
    private let maximumMemoryEntries: Int
    private let maximumDiskEntries: Int
    private var memoryCache: [String: LyricsSearchResult] = [:]
    private var accessOrder: [String] = []
    private struct PendingRequest {
        let id: UUID
        let task: Task<Void, Never>
        var waiters: [UUID: CheckedContinuation<LyricsSearchResult, Never>]
    }
    private var pendingRequests: [String: PendingRequest] = [:]
    private var didPruneDiskCache = false

    init(
        session: URLSession? = nil,
        cacheDirectory: URL? = AppPaths.lyricsCache,
        localLookup: LocalLookup? = nil,
        maximumMemoryEntries: Int = 128,
        maximumDiskEntries: Int = 512
    ) {
        if let session {
            self.session = session
        } else {
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = 8
            configuration.timeoutIntervalForResource = 12
            self.session = URLSession(configuration: configuration)
        }
        self.cacheDirectory = cacheDirectory
        self.localLookup = localLookup ?? Self.readLocalPlayerLyrics
        self.maximumMemoryEntries = max(1, maximumMemoryEntries)
        self.maximumDiskEntries = max(1, maximumDiskEntries)
    }

    func lyrics(
        title: String,
        artist: String,
        duration: Double?,
        sourceBundleIdentifier: String? = nil
    ) async -> LyricsSearchResult {
        guard !Task.isCancelled else { return LyricsSearchResult(lyrics: nil, artistName: nil) }
        let cacheKey = Self.cacheKey(title: title, artist: artist, duration: duration)
        if let cached = cachedResult(forKey: cacheKey) {
            return cached
        }
        let waiterID = UUID()
        return await fetchUncachedLyrics(
            key: cacheKey,
            waiterID: waiterID,
            title: title,
            artist: artist,
            duration: duration,
            sourceBundleIdentifier: sourceBundleIdentifier
        )
    }

    func fetchUncachedLyrics(
        key cacheKey: String,
        waiterID: UUID,
        title: String,
        artist: String,
        duration: Double?,
        sourceBundleIdentifier: String?
    ) async -> LyricsSearchResult {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                // Cancellation can arrive during cache lookup before this handler registers the waiter.
                guard !Task.isCancelled else {
                    continuation.resume(returning: LyricsSearchResult(lyrics: nil, artistName: nil))
                    return
                }
                if var pending = pendingRequests[cacheKey] {
                    pending.waiters[waiterID] = continuation
                    pendingRequests[cacheKey] = pending
                    return
                }
                let requestID = UUID()
                let task = Task {
                    let result = await lookupLyrics(title: title, artist: artist, duration: duration,
                                                    sourceBundleIdentifier: sourceBundleIdentifier, cacheKey: cacheKey)
                    finishLyricsRequest(key: cacheKey, requestID: requestID, result: result)
                }
                pendingRequests[cacheKey] = PendingRequest(id: requestID, task: task, waiters: [waiterID: continuation])
            }
        } onCancel: {
            Task { await self.cancelLyricsWaiter(key: cacheKey, waiterID: waiterID) }
        }
    }

    private func cancelLyricsWaiter(key: String, waiterID: UUID) {
        guard var pending = pendingRequests[key], let continuation = pending.waiters.removeValue(forKey: waiterID) else { return }
        if pending.waiters.isEmpty {
            pending.task.cancel()
            pendingRequests[key] = nil
        } else {
            pendingRequests[key] = pending
        }
        continuation.resume(returning: LyricsSearchResult(lyrics: nil, artistName: nil))
    }

    private func finishLyricsRequest(key: String, requestID: UUID, result: LyricsSearchResult) {
        guard let pending = pendingRequests[key], pending.id == requestID else { return }
        pendingRequests[key] = nil
        for continuation in pending.waiters.values { continuation.resume(returning: result) }
    }

    private func lookupLyrics(title: String, artist: String, duration: Double?,
                              sourceBundleIdentifier: String?, cacheKey: String) async -> LyricsSearchResult {

        let localResult = await localLookup(title, artist, sourceBundleIdentifier)
        guard !Task.isCancelled else { return LyricsSearchResult(lyrics: nil, artistName: nil) }
        if let localResult, localResult.lyrics != nil {
            storeCache(localResult, forKey: cacheKey)
            return localResult
        }

        let trackDuration = MediaDuration(duration)
        let duration = trackDuration?.seconds
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: title),
            URLQueryItem(name: "artist_name", value: artist),
        ]

        var lrclibSelection: LyricsSearchResult?
        if let url = components?.url {
            do {
                let (data, response) = try await responseData(for: URLRequest(url: url))
                if let http = response as? HTTPURLResponse,
                   http.statusCode == 200 {
                    let selection = try Self.selectLyricsTrack(
                        from: data,
                        title: title,
                        artist: artist,
                        duration: duration
                    )
                    if selection.lyrics != nil {
                        guard !Task.isCancelled else { return LyricsSearchResult(lyrics: nil, artistName: nil) }
                        let resolved = LyricsSearchResult(
                            lyrics: selection.lyrics,
                            artistName: selection.artistName ?? localResult?.artistName
                        )
                        storeCache(resolved, forKey: cacheKey)
                        return resolved
                    }
                    lrclibSelection = selection
                }
            } catch {}
        }
        guard !Task.isCancelled else { return LyricsSearchResult(lyrics: nil, artistName: nil) }

        async let kuwoResult = kuwoLyrics(title: title, artist: artist, duration: duration)
        async let netEaseResult = netEaseLyrics(title: title, artist: artist, duration: duration)
        async let kugouResult = kugouLyrics(title: title, artist: artist, duration: trackDuration)
        async let qqMusicResult = qqMusicLyrics(title: title, artist: artist, duration: duration)
        let (kuwo, netEase, kugou, qqMusic) = await (kuwoResult, netEaseResult, kugouResult, qqMusicResult)

        let resolved = LyricsSearchResult(
            lyrics: kuwo?.lyrics ?? netEase.lyrics ?? kugou?.lyrics ?? qqMusic?.lyrics,
            artistName: kuwo?.artistName
                ?? netEase.artistName
                ?? qqMusic?.artistName
                ?? lrclibSelection?.artistName
                ?? kugou?.artistName
                ?? localResult?.artistName
        )
        guard !Task.isCancelled else { return LyricsSearchResult(lyrics: nil, artistName: nil) }
        if resolved.lyrics != nil {
            storeCache(resolved, forKey: cacheKey)
        }
        return resolved
    }

    private func cachedResult(forKey key: String) -> LyricsSearchResult? {
        if !didPruneDiskCache {
            pruneDiskCache()
            didPruneDiskCache = true
        }
        if let cached = memoryCache[key] {
            remember(cached, forKey: key)
            return cached
        }
        guard let cacheDirectory else { return nil }
        let fileURL = cacheDirectory.appendingPathComponent("\(key).json", isDirectory: false)
        guard let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              values.isRegularFile == true,
              let size = values.fileSize, size > 0, size <= Self.maxLocalLRCBytes,
              let data = try? Data(contentsOf: fileURL),
              let record = try? JSONDecoder().decode(CachedLyricsRecord.self, from: data),
              !record.lines.isEmpty else { return nil }
        let result = LyricsSearchResult(
            lyrics: SyncedLyrics(lines: record.lines),
            artistName: record.artistName
        )
        remember(result, forKey: key)
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fileURL.path)
        return result
    }

    private func storeCache(_ result: LyricsSearchResult, forKey key: String) {
        guard let lyrics = result.lyrics, !lyrics.lines.isEmpty else { return }
        let record = CachedLyricsRecord(artistName: result.artistName, lines: lyrics.lines)
        guard let data = try? JSONEncoder().encode(record), data.count <= Self.maxLocalLRCBytes else { return }
        remember(result, forKey: key)
        guard let cacheDirectory else { return }
        try? FileManager.default.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
        let fileURL = cacheDirectory.appendingPathComponent("\(key).json", isDirectory: false)
        try? data.write(to: fileURL, options: .atomic)
        pruneDiskCache()
    }

    private func remember(_ result: LyricsSearchResult, forKey key: String) {
        memoryCache[key] = result
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
        if accessOrder.count > maximumMemoryEntries {
            memoryCache[accessOrder.removeFirst()] = nil
        }
    }

    private func pruneDiskCache() {
        guard let cacheDirectory,
              let files = try? FileManager.default.contentsOfDirectory(
                  at: cacheDirectory, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey]
              ) else { return }
        let entries = files.compactMap { url -> (URL, Date)? in
            guard url.pathExtension == "json",
                  let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true else { return nil }
            return (url, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.1 < $1.1 }
        for entry in entries.prefix(max(0, entries.count - maximumDiskEntries)) {
            try? FileManager.default.removeItem(at: entry.0)
        }
    }

    private func responseData(for request: URLRequest) async throws -> (Data, URLResponse) {
        try Task.checkCancellation()
        let limit = 1_024 * 1_024
        let (bytes, response) = try await session.bytes(for: request)
        guard response.expectedContentLength <= limit else { throw URLError(.dataLengthExceedsMaximum) }
        var data = Data()
        for try await byte in bytes {
            guard data.count < limit else { throw URLError(.dataLengthExceedsMaximum) }
            data.append(byte)
        }
        return (data, response)
    }

    nonisolated static func cacheKey(title: String, artist: String, duration: Double?) -> String {
        let roundedDuration = MediaDuration(duration).map { String(Int($0.seconds.rounded())) } ?? "nil"
        let raw = "\(normalized(title))|\(normalized(artist))|\(roundedDuration)"
        return SHA256.hash(data: Data(raw.utf8))
            .map { String(format: "%02x", $0) }
            .joined()
    }

    nonisolated static func readLocalLRCFile(nextToAudioPath audioPath: String) -> SyncedLyrics? {
        let trimmed = audioPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let lrcURL = URL(fileURLWithPath: trimmed)
            .deletingPathExtension()
            .appendingPathExtension("lrc")
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: lrcURL.path),
              (attributes[.type] as? FileAttributeType) == .typeRegular,
              let size = attributes[.size] as? Int,
              size > 0, size <= maxLocalLRCBytes,
              let data = try? Data(contentsOf: lrcURL),
              let content = String(data: data, encoding: .utf8) else { return nil }
        return SyncedLyrics.parse(content)
    }

    nonisolated static func parseLocalPlayerOutput(
        _ output: String,
        expectedTitle: String,
        readSidecar: (String) -> SyncedLyrics? = readLocalLRCFile(nextToAudioPath:)
    ) -> LyricsSearchResult? {
        let fields = output.components(separatedBy: "\u{001F}")
        guard fields.count >= 2 else { return nil }
        let trackTitle = fields[0].trimmingCharacters(in: .whitespacesAndNewlines)
        guard normalized(trackTitle) == normalized(expectedTitle) else { return nil }
        let artistText = fields[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let artistName = artistText.isEmpty ? nil : artistText
        let embeddedLyrics = fields.count >= 3 ? SyncedLyrics.parse(fields[2]) : nil
        let sidecarLyrics = embeddedLyrics ?? (fields.count >= 4 ? readSidecar(fields[3]) : nil)
        guard sidecarLyrics != nil || artistName != nil else { return nil }
        return LyricsSearchResult(lyrics: sidecarLyrics, artistName: artistName)
    }

    nonisolated private static func readLocalPlayerLyrics(
        title: String,
        artist _: String,
        bundleIdentifier: String?
    ) async -> LyricsSearchResult? {
        let scriptSource: String
        switch bundleIdentifier {
        case "com.apple.Music":
            scriptSource = """
            tell application "Music"
                if player state is not playing then return ""
                set t to current track
                set sep to ASCII character 31
                set locPath to ""
                try
                    set locPath to POSIX path of (get location of t)
                end try
                set lrcText to ""
                try
                    set lrcText to (get lyrics of t)
                end try
                return (get name of t) & sep & (get artist of t) & sep & lrcText & sep & locPath
            end tell
            """
        case "com.spotify.client":
            scriptSource = """
            tell application "Spotify"
                if player state is not playing then return ""
                set t to current track
                set sep to ASCII character 31
                return (get name of t) & sep & (get artist of t)
            end tell
            """
        default:
            return nil
        }

        let output = await Task.detached(priority: .utility) { () -> String? in
            var error: NSDictionary?
            return NSAppleScript(source: scriptSource)?.executeAndReturnError(&error).stringValue
        }.value
        guard let output, !output.isEmpty else { return nil }
        return parseLocalPlayerOutput(output, expectedTitle: title)
    }

    private func kuwoLyrics(
        title: String,
        artist: String,
        duration: Double?
    ) async -> LyricsSearchResult? {
        var components = URLComponents(string: "https://search.kuwo.cn/r.s")
        components?.queryItems = [
            URLQueryItem(name: "client", value: "kt"),
            URLQueryItem(name: "all", value: "\(title) \(artist)"),
            URLQueryItem(name: "pn", value: "0"),
            URLQueryItem(name: "rn", value: "10"),
            URLQueryItem(name: "vipver", value: "1"),
            URLQueryItem(name: "show_copyright_off", value: "1"),
            URLQueryItem(name: "newver", value: "1"),
            URLQueryItem(name: "ft", value: "music"),
            URLQueryItem(name: "cluster", value: "0"),
            URLQueryItem(name: "strategy", value: "2012"),
            URLQueryItem(name: "encoding", value: "utf8"),
            URLQueryItem(name: "rformat", value: "json"),
            URLQueryItem(name: "vermerge", value: "1"),
            URLQueryItem(name: "mobi", value: "1"),
        ]
        guard let url = components?.url else { return nil }

        let selection: KuwoTrackSelection
        do {
            let (data, response) = try await responseData(for: URLRequest(url: url))
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  let selected = try Self.selectKuwoTrack(
                      from: data,
                      title: title,
                      artist: artist,
                      duration: duration
                  ) else { return nil }
            selection = selected
        } catch {
            return nil
        }

        var lyricComponents = URLComponents(
            string: "https://kuwo.cn/openapi/v1/www/lyric/getlyric"
        )
        lyricComponents?.queryItems = [
            URLQueryItem(name: "musicId", value: selection.musicID),
        ]
        guard let lyricURL = lyricComponents?.url else {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
        do {
            let (lyricData, lyricResponse) = try await responseData(for: URLRequest(url: lyricURL))
            guard let lyricHTTP = lyricResponse as? HTTPURLResponse,
                  lyricHTTP.statusCode == 200 else {
                return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
            }
            let lyrics = try Self.parseKuwoLyrics(from: lyricData)
            return LyricsSearchResult(lyrics: lyrics, artistName: selection.artistName)
        } catch {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
    }

    nonisolated static func selectKuwoTrack(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> KuwoTrackSelection? {
        let response = try JSONDecoder().decode(KuwoSearchResponse.self, from: data)
        let normalizedTitle = normalized(title)
        let normalizedArtist = normalized(artist)
        let matches = (response.abslist ?? []).compactMap { song -> (musicID: String, artistName: String, duration: Double?)? in
            guard let songName = song.songName,
                  let artistText = song.artist,
                  let rawRID = song.musicRID else { return nil }
            let musicID = rawRID.hasPrefix("MUSIC_") ? String(rawRID.dropFirst(6)) : rawRID
            let songDuration = song.duration.flatMap(Double.init)
            guard !musicID.isEmpty,
                  normalized(songName) == normalizedTitle,
                  artistMatches(artistText, query: normalizedArtist),
                  durationMatches(songDuration, expected: duration) else { return nil }
            let artistName = artistText
                .split(separator: "&")
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            guard !artistName.isEmpty else { return nil }
            return (musicID: musicID, artistName: artistName, duration: songDuration)
        }
        guard let selected = matches.min(by: { lhs, rhs in
            durationDistance(lhs.duration, expected: duration)
                < durationDistance(rhs.duration, expected: duration)
        }) else { return nil }
        return KuwoTrackSelection(musicID: selected.musicID, artistName: selected.artistName)
    }

    nonisolated static func parseKuwoLyrics(from data: Data) throws -> SyncedLyrics? {
        let response = try JSONDecoder().decode(KuwoLyricsResponse.self, from: data)
        guard response.code == nil || response.code == 200 else { return nil }
        let lines = (response.data?.lrclist ?? []).compactMap { entry -> SyncedLyrics.Line? in
            guard let time = Double(entry.time), time.isFinite, time >= 0 else { return nil }
            let text = entry.lineLyric.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            return SyncedLyrics.Line(time: time, text: text)
        }
        guard !lines.isEmpty else { return nil }
        return SyncedLyrics(lines: lines)
    }

    private func kugouLyrics(
        title: String,
        artist: String,
        duration: MediaDuration?
    ) async -> LyricsSearchResult? {
        var components = URLComponents(string: "https://lyrics.kugou.com/search")
        var queryItems = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "man", value: "yes"),
            URLQueryItem(name: "client", value: "mobi"),
            URLQueryItem(name: "keyword", value: "\(artist) - \(title)"),
        ]
        if let duration {
            queryItems.append(URLQueryItem(name: "duration", value: String(duration.milliseconds)))
        }
        components?.queryItems = queryItems
        guard let url = components?.url else { return nil }

        let selection: KugouTrackSelection
        do {
            let (data, response) = try await responseData(for: URLRequest(url: url))
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  let selected = try Self.selectKugouCandidate(
                      from: data,
                      title: title,
                      artist: artist,
                      duration: duration?.seconds
                  ) else { return nil }
            selection = selected
        } catch {
            return nil
        }

        var downloadComponents = URLComponents(string: "https://lyrics.kugou.com/download")
        downloadComponents?.queryItems = [
            URLQueryItem(name: "ver", value: "1"),
            URLQueryItem(name: "client", value: "pc"),
            URLQueryItem(name: "id", value: selection.id),
            URLQueryItem(name: "accesskey", value: selection.accessKey),
            URLQueryItem(name: "fmt", value: "lrc"),
            URLQueryItem(name: "charset", value: "utf8"),
        ]
        guard let downloadURL = downloadComponents?.url else {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
        do {
            let (lyricData, lyricResponse) = try await responseData(for: URLRequest(url: downloadURL))
            guard let lyricHTTP = lyricResponse as? HTTPURLResponse,
                  lyricHTTP.statusCode == 200 else {
                return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
            }
            let lyrics = try Self.parseKugouLyrics(from: lyricData)
            return LyricsSearchResult(lyrics: lyrics, artistName: selection.artistName)
        } catch {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
    }

    nonisolated static func selectKugouCandidate(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> KugouTrackSelection? {
        let response = try JSONDecoder().decode(KugouSearchResponse.self, from: data)
        let normalizedTitle = normalized(title)
        let normalizedArtist = normalized(artist)
        let matches = (response.candidates ?? []).filter { candidate in
            guard !candidate.id.isEmpty,
                  !candidate.accesskey.isEmpty,
                  let song = candidate.song,
                  let singer = candidate.singer else { return false }
            return normalized(song) == normalizedTitle
                && artistMatches(singer, query: normalizedArtist)
                && durationMatches(candidate.duration.map { $0 / 1_000 }, expected: duration)
        }
        guard let selected = matches.min(by: { lhs, rhs in
            durationDistance(lhs.duration.map { $0 / 1_000 }, expected: duration)
                < durationDistance(rhs.duration.map { $0 / 1_000 }, expected: duration)
        }) else { return nil }
        let trimmedSinger = selected.singer?.trimmingCharacters(in: .whitespacesAndNewlines)
        return KugouTrackSelection(
            id: selected.id,
            accessKey: selected.accesskey,
            artistName: trimmedSinger?.isEmpty == false ? trimmedSinger : nil
        )
    }

    nonisolated static func parseKugouLyrics(from data: Data) throws -> SyncedLyrics? {
        let response = try JSONDecoder().decode(KugouDownloadResponse.self, from: data)
        guard let encoded = response.content,
              let decoded = Data(base64Encoded: encoded, options: .ignoreUnknownCharacters),
              let text = String(data: decoded, encoding: .utf8) else { return nil }
        return SyncedLyrics.parse(text)
    }

    private func qqMusicLyrics(
        title: String,
        artist: String,
        duration: Double?
    ) async -> LyricsSearchResult? {
        var components = URLComponents(string: "https://c.y.qq.com/soso/fcgi-bin/search_for_qq_cp")
        components?.queryItems = [
            URLQueryItem(name: "w", value: "\(title) \(artist)"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "p", value: "1"),
            URLQueryItem(name: "n", value: "10"),
        ]
        guard let url = components?.url else { return nil }

        var request = URLRequest(url: url)
        request.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let selection: QQMusicTrackSelection
        do {
            let (data, response) = try await responseData(for: request)
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200,
                  let selected = try Self.selectQQMusicTrack(
                      from: data,
                      title: title,
                      artist: artist,
                      duration: duration
                  ) else { return nil }
            selection = selected
        } catch {
            return nil
        }

        var lyricComponents = URLComponents(
            string: "https://c.y.qq.com/lyric/fcgi-bin/fcg_query_lyric_new.fcg"
        )
        lyricComponents?.queryItems = [
            URLQueryItem(name: "songmid", value: selection.songID),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "nobase64", value: "1"),
        ]
        guard let lyricURL = lyricComponents?.url else {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
        var lyricRequest = URLRequest(url: lyricURL)
        lyricRequest.setValue("https://y.qq.com/", forHTTPHeaderField: "Referer")
        lyricRequest.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (lyricData, lyricResponse) = try await responseData(for: lyricRequest)
            guard let lyricHTTP = lyricResponse as? HTTPURLResponse,
                  lyricHTTP.statusCode == 200 else {
                return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
            }
            let lyricPayload = try JSONDecoder().decode(QQMusicLyricsResponse.self, from: lyricData)
            let lyrics = (lyricPayload.code == nil || lyricPayload.code == 0)
                && (lyricPayload.retcode == nil || lyricPayload.retcode == 0)
                ? SyncedLyrics.parse(lyricPayload.lyric)
                : nil
            return LyricsSearchResult(lyrics: lyrics, artistName: selection.artistName)
        } catch {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
    }

    nonisolated static func selectQQMusicTrack(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> QQMusicTrackSelection? {
        let response = try JSONDecoder().decode(QQMusicSearchResponse.self, from: data)
        guard response.code == 0 else { return nil }
        let normalizedTitle = normalized(title)
        let normalizedArtist = normalized(artist)
        let matches = (response.data?.song?.list ?? []).filter { song in
            let artistNames = song.singer.map(\.name)
            let artistMatches = normalized(artistNames.joined()) == normalizedArtist
                || artistNames.contains { normalized($0) == normalizedArtist }
            return normalized(song.songname) == normalizedTitle
                && artistMatches
                && durationMatches(song.interval, expected: duration)
        }
        let selected = matches.min { lhs, rhs in
            durationDistance(lhs.interval, expected: duration)
                < durationDistance(rhs.interval, expected: duration)
        }
        guard let selected,
              !selected.songmid.isEmpty,
              !selected.singer.isEmpty else { return nil }
        return QQMusicTrackSelection(
            songID: selected.songmid,
            artistName: selected.singer.map(\.name).joined(separator: ", ")
        )
    }

    private func netEaseLyrics(
        title: String,
        artist: String,
        duration: Double?
    ) async -> LyricsSearchResult {
        var search = URLComponents(string: "https://music.163.com/api/cloudsearch/pc")
        search?.queryItems = [
            URLQueryItem(name: "s", value: "\(title) \(artist)"),
            URLQueryItem(name: "type", value: "1"),
            URLQueryItem(name: "limit", value: "10"),
            URLQueryItem(name: "offset", value: "0"),
        ]
        guard let searchURL = search?.url,
              let searchData = await netEaseData(from: searchURL),
              let selection = try? Self.selectNetEaseSong(
                  from: searchData,
                  title: title,
                  artist: artist,
                  duration: duration
              ) else { return LyricsSearchResult(lyrics: nil, artistName: nil) }

        var lyric = URLComponents(string: "https://music.163.com/api/song/lyric")
        lyric?.queryItems = [
            URLQueryItem(name: "id", value: "\(selection.songID)"),
            URLQueryItem(name: "lv", value: "1"),
            URLQueryItem(name: "kv", value: "1"),
            URLQueryItem(name: "tv", value: "-1"),
        ]
        guard let lyricURL = lyric?.url,
              let lyricData = await netEaseData(from: lyricURL) else {
            return LyricsSearchResult(lyrics: nil, artistName: selection.artistName)
        }
        let lyrics = try? Self.parseNetEaseLyrics(from: lyricData)
        return LyricsSearchResult(lyrics: lyrics, artistName: selection.artistName)
    }

    private func netEaseData(from url: URL) async -> Data? {
        var request = URLRequest(url: url)
        request.setValue("https://music.163.com/", forHTTPHeaderField: "Referer")
        request.setValue("zisla/1.0", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await responseData(for: request)
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200 else { return nil }
            return data
        } catch {
            return nil
        }
    }

    nonisolated static func selectLyrics(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> SyncedLyrics? {
        try selectLyricsTrack(from: data, title: title, artist: artist, duration: duration).lyrics
    }

    nonisolated static func selectLyricsTrack(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?,
        parseLyrics: @escaping (String?) -> SyncedLyrics? = SyncedLyrics.parse
    ) throws -> LyricsSearchResult {
        let candidates = try JSONDecoder().decode([LRCLIBTrack].self, from: data)
        let normalizedTitle = normalized(title)
        let normalizedArtist = normalized(artist)
        let selected = candidates.lazy.filter { candidate in
            normalized(candidate.trackName) == normalizedTitle
                && artistMatches(candidate.artistName, query: normalizedArtist)
                && durationMatches(candidate.duration, expected: duration)
        }.map { candidate in
            let lyrics = parseLyrics(candidate.syncedLyrics)
            let rank = (lyrics == nil ? 1 : 0, durationDistance(candidate.duration, expected: duration))
            return (lyrics: lyrics, artistName: candidate.artistName, rank: rank)
        }.min { $0.rank < $1.rank }
        return LyricsSearchResult(lyrics: selected?.lyrics, artistName: selected?.artistName)
    }

    /// MediaRemote usually returns only the first artist, while LRCLIB may return "Artist1, Artist2".
    /// Tries an exact match first, then splits the candidate by separators and matches each part.
    nonisolated static func artistMatches(_ candidateArtist: String, query: String) -> Bool {
        if normalized(candidateArtist) == query { return true }
        let separators = CharacterSet(charactersIn: ",&/、;|")
        return candidateArtist
            .components(separatedBy: separators)
            .contains { normalized($0) == query }
    }

    private struct NetEaseSongSelection: Sendable {
        var songID: Int
        var artistName: String?
    }

    nonisolated static func selectNetEaseSongID(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> Int? {
        try selectNetEaseSong(from: data, title: title, artist: artist, duration: duration)?.songID
    }

    /// Selects the song while also returning the full artist list (the `artists` array from the NetEase API).
    nonisolated private static func selectNetEaseSong(
        from data: Data,
        title: String,
        artist: String,
        duration: Double?
    ) throws -> NetEaseSongSelection? {
        let response = try JSONDecoder().decode(NetEaseSearchResponse.self, from: data)
        let normalizedTitle = normalized(title)
        let normalizedArtist = normalized(artist)
        let matches = (response.result?.songs ?? []).filter { song in
            let artistNames = song.resolvedArtists.map(\.name)
            let artistMatches = normalized(artistNames.joined()) == normalizedArtist
                || artistNames.contains { normalized($0) == normalizedArtist }
            return normalized(song.name) == normalizedTitle
                && artistMatches
                && durationMatches(song.durationMilliseconds.map { $0 / 1_000 }, expected: duration)
        }
        guard let selected = matches.min(by: { lhs, rhs in
            durationDistance(lhs.durationMilliseconds.map { $0 / 1_000 }, expected: duration)
                < durationDistance(rhs.durationMilliseconds.map { $0 / 1_000 }, expected: duration)
        }) else { return nil }

        let artistName = selected.resolvedArtists.map(\.name)
            .joined(separator: ", ")
        return NetEaseSongSelection(
            songID: selected.id,
            artistName: artistName.isEmpty ? nil : artistName
        )
    }

    nonisolated static func parseNetEaseLyrics(from data: Data) throws -> SyncedLyrics? {
        let response = try JSONDecoder().decode(NetEaseLyricsResponse.self, from: data)
        guard response.code == nil || response.code == 200 else { return nil }
        return SyncedLyrics.parse(response.lrc?.lyric)
    }

    nonisolated static func normalized(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
            .unicodeScalars
            .filter { CharacterSet.alphanumerics.contains($0) }
            .map(String.init)
            .joined()
    }

    nonisolated private static func durationMatches(_ value: Double?, expected: Double?) -> Bool {
        guard let value, let expected, value > 0, expected > 0 else { return true }
        return abs(value - expected) <= max(3, expected * 0.03)
    }

    nonisolated private static func durationDistance(_ value: Double?, expected: Double?) -> Double {
        guard let value, let expected else { return 0 }
        return abs(value - expected)
    }
}
