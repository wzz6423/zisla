import Foundation

@MainActor
public final class ScreenRecordingOutputDirectoryStore {
    public private(set) var directory: URL
    private let defaults: UserDefaults
    private let bookmarkKey: String
    private let pathKey: String?
    private let bookmarkBuilder: (URL) throws -> Data
    private var scopedDirectory: URL?

    public convenience init(defaults: UserDefaults = .standard,
                            bookmarkKey: String = "screen-recording-directory-bookmark",
                            pathKey: String? = "screen-recording-directory-path") {
        self.init(defaults: defaults, bookmarkKey: bookmarkKey, pathKey: pathKey,
                  bookmarkBuilder: { try Self.makeBookmark(for: $0) })
    }

    init(defaults: UserDefaults = .standard,
         bookmarkKey: String = "screen-recording-directory-bookmark",
         pathKey: String? = "screen-recording-directory-path",
         bookmarkBuilder: @escaping (URL) throws -> Data) {
        self.defaults = defaults
        self.bookmarkKey = bookmarkKey
        self.pathKey = pathKey
        self.bookmarkBuilder = bookmarkBuilder
        if let bookmark = defaults.data(forKey: bookmarkKey),
           let resolved = Self.resolveBookmark(bookmark) {
            directory = resolved.standardizedFileURL
        } else if let pathKey, let path = defaults.string(forKey: pathKey), !path.isEmpty {
            directory = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        } else {
            directory = AppPaths.downloads
        }
        if directory.startAccessingSecurityScopedResource() { scopedDirectory = directory }
    }

    deinit { scopedDirectory?.stopAccessingSecurityScopedResource() }

    static func makeBookmark(
        for url: URL,
        scopedBookmark: (URL) throws -> Data = {
            try $0.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        }
    ) throws -> Data {
        do {
            return try scopedBookmark(url)
        } catch {
            // Ad-hoc binaries and headless runners can fail to fetch an app-scope key from scopedbookmarksagent.
            return try url.bookmarkData(options: .minimalBookmark, includingResourceValuesForKeys: nil, relativeTo: nil)
        }
    }

    private static func resolveBookmark(_ bookmark: Data) -> URL? {
        var stale = false
        if let resolved = try? URL(resolvingBookmarkData: bookmark,
                                   options: [.withSecurityScope, .withoutUI],
                                   relativeTo: nil, bookmarkDataIsStale: &stale) {
            return resolved
        }
        return try? URL(resolvingBookmarkData: bookmark,
                        options: .withoutUI, relativeTo: nil, bookmarkDataIsStale: &stale)
    }

    public func setDirectory(_ url: URL) throws {
        guard url.isFileURL else { throw CocoaError(.fileWriteInvalidFileName) }
        let directory = url.standardizedFileURL
        let accessing = directory.startAccessingSecurityScopedResource()
        do {
            guard try directory.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true else {
                throw CocoaError(.fileWriteInvalidFileName)
            }
            let bookmark = try bookmarkBuilder(directory)
            defaults.set(bookmark, forKey: bookmarkKey)
            if let pathKey { defaults.set(directory.path, forKey: pathKey) }
            scopedDirectory?.stopAccessingSecurityScopedResource()
            scopedDirectory = accessing ? directory : nil
            self.directory = directory
        } catch {
            if accessing { directory.stopAccessingSecurityScopedResource() }
            throw error
        }
    }
}
