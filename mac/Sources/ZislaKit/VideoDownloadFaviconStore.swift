import Foundation

/// Official icon source for long-tail sites: only requests favicons from the target site itself,
/// without routing through any third-party icon service, so the user's download activity is not
/// leaked to additional parties (the target site is already the yt-dlp request destination).
public protocol VideoDownloadFaviconFetching: Sendable {
    func data(from url: URL) async throws -> Data
}

public struct VideoDownloadFaviconURLSessionFetcher: VideoDownloadFaviconFetching {
    private let session: URLSession

    public init(session: URLSession = .shared) {
        self.session = session
    }

    public func data(from url: URL) async throws -> Data {
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.httpShouldHandleCookies = false
        let (bytes, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw VideoDownloadFaviconError.badResponse
        }
        guard response.expectedContentLength <= 512 * 1024 else { throw VideoDownloadFaviconError.tooLarge }
        var data = Data()
        for try await byte in bytes {
            guard data.count < 512 * 1024 else { throw VideoDownloadFaviconError.tooLarge }
            data.append(byte)
        }
        return data
    }
}

public enum VideoDownloadFaviconError: Error, Equatable {
    case badResponse
    case tooLarge
    case notFound
}

/// Fetches and persists site icon cache to disk. Cache hits produce no network requests.
public actor VideoDownloadFaviconStore {
    /// Candidate relative paths tried in order: high-resolution first, falling back to the traditional favicon.ico.
    static let candidatePaths = [
        "/apple-touch-icon.png",
        "/apple-touch-icon-precomposed.png",
        "/favicon.ico",
    ]

    private static let maximumByteCount = 512 * 1024

    /// Sites often answer a nonexistent icon path with "200 + a JSON error body" (Douyin's /apple-touch-icon.png does exactly this).
    /// Relying on the status code alone would write that error body into the disk cache as an icon and pollute the domain permanently, so confirm it really is an image by magic number.
    static func looksLikeImage(_ data: Data) -> Bool {
        let bytes = [UInt8](data.prefix(12))
        guard bytes.count >= 4 else { return false }
        switch (bytes[0], bytes[1], bytes[2], bytes[3]) {
        case (0x89, 0x50, 0x4E, 0x47): return true // PNG
        case (0x00, 0x00, 0x01, 0x00): return true // ICO
        case (0x00, 0x00, 0x02, 0x00): return true // CUR
        case (0x47, 0x49, 0x46, 0x38): return true // GIF
        case (0xFF, 0xD8, 0xFF, _): return true // JPEG
        case (0x52, 0x49, 0x46, 0x46): // RIFF container, still needs a WEBP check
            return bytes.count >= 12 && Array(bytes[8..<12]) == [0x57, 0x45, 0x42, 0x50]
        default: return false
        }
    }

    private let fetcher: any VideoDownloadFaviconFetching
    private let directory: URL
    private let fileManager: FileManager
    private let maximumMemoryEntries: Int
    private let maximumDiskEntries: Int
    private let missLifetime: TimeInterval
    private let now: @Sendable () -> Date
    private var memoryCache: [String: Data] = [:]
    private var accessOrder: [String] = []
    private(set) var pendingRequests: [String: Task<Data?, Never>] = [:]
    /// Records domains with no icon in a negative cache to avoid three failed requests on every download.
    private var knownMisses: [String: Date] = [:]

    public init(
        fetcher: any VideoDownloadFaviconFetching = VideoDownloadFaviconURLSessionFetcher(),
        directory: URL = AppPaths.favicons,
        fileManager: FileManager = .default,
        maximumMemoryEntries: Int = 128,
        maximumDiskEntries: Int = 512,
        missLifetime: TimeInterval = 300,
        now: @escaping @Sendable () -> Date = Date.init
    ) {
        self.fetcher = fetcher
        self.directory = directory
        self.fileManager = fileManager
        self.maximumMemoryEntries = max(1, maximumMemoryEntries)
        self.maximumDiskEntries = max(1, maximumDiskEntries)
        self.missLifetime = missLifetime
        self.now = now
    }

    public func icon(forHost host: String) async -> Data? {
        let key = host.lowercased()
        guard !key.isEmpty else { return nil }
        knownMisses = knownMisses.filter { now().timeIntervalSince($0.value) < missLifetime }
        guard knownMisses[key] == nil else { return nil }
        if let cached = memoryCache[key] {
            remember(cached, forHost: key)
            return cached
        }
        if let pending = pendingRequests[key] { return await pending.value }
        let fileURL = cacheURL(forHost: key)
        if let values = try? fileURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
           values.isRegularFile == true,
           let size = values.fileSize, size > 0, size <= Self.maximumByteCount,
           let onDisk = try? Data(contentsOf: fileURL), Self.looksLikeImage(onDisk) {
            remember(onDisk, forHost: key)
            try? fileManager.setAttributes([.modificationDate: now()], ofItemAtPath: fileURL.path)
            return onDisk
        }

        // A caller's cancellation must not discard an icon another caller is still waiting for.
        let request = Task { await fetchIcon(forHost: key) }
        pendingRequests[key] = request
        defer { pendingRequests[key] = nil }
        return await request.value
    }

    private func fetchIcon(forHost key: String) async -> Data? {
        for path in Self.candidatePaths {
            guard let url = URL(string: "https://\(key)\(path)") else { continue }
            guard let data = try? await fetcher.data(from: url),
                  !data.isEmpty,
                  data.count <= Self.maximumByteCount,
                  Self.looksLikeImage(data)
            else { continue }
            remember(data, forHost: key)
            persist(data, forHost: key)
            return data
        }

        knownMisses[key] = now()
        if knownMisses.count > maximumMemoryEntries,
           let oldest = knownMisses.min(by: { $0.value < $1.value })?.key {
            knownMisses[oldest] = nil
        }
        return nil
    }

    private func remember(_ data: Data, forHost key: String) {
        memoryCache[key] = data
        accessOrder.removeAll { $0 == key }
        accessOrder.append(key)
        if accessOrder.count > maximumMemoryEntries {
            memoryCache[accessOrder.removeFirst()] = nil
        }
    }

    private func persist(_ data: Data, forHost host: String) {
        try? fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: cacheURL(forHost: host), options: .atomic)
        guard let files = try? fileManager.contentsOfDirectory(
            at: directory, includingPropertiesForKeys: [.contentModificationDateKey, .isRegularFileKey]
        ) else { return }
        let entries = files.compactMap { url -> (URL, Date)? in
            guard url.pathExtension == "icon",
                  let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
                  values.isRegularFile == true else { return nil }
            return (url, values.contentModificationDate ?? .distantPast)
        }.sorted { $0.1 < $1.1 }
        for entry in entries.prefix(max(0, entries.count - maximumDiskEntries)) {
            try? fileManager.removeItem(at: entry.0)
        }
    }

    /// Using the hostname directly as a filename would introduce path-separator characters; replace them with safe characters.
    private func cacheURL(forHost host: String) -> URL {
        let safe = host.map { $0.isLetter || $0.isNumber || $0 == "." || $0 == "-" ? $0 : "_" }
        return directory.appendingPathComponent(String(safe), isDirectory: false)
            .appendingPathExtension("icon")
    }
}
