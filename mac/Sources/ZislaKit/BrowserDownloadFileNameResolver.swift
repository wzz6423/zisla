import Darwin
import Foundation
import os

struct BrowserDownloadFileNameResolver: Sendable {
    private typealias Rows = [[String: String]]

    private struct FileVersion: Equatable, Sendable {
        let identity: BrowserDownloadFileIdentity
        let size: off_t
        let modifiedSeconds: Int
        let modifiedNanoseconds: Int
        let changedSeconds: Int
        let changedNanoseconds: Int

        init?(at url: URL) {
            var metadata = stat()
            guard stat(url.path, &metadata) == 0 else { return nil }
            identity = BrowserDownloadFileIdentity(device: metadata.st_dev, inode: metadata.st_ino)
            size = metadata.st_size
            modifiedSeconds = metadata.st_mtimespec.tv_sec
            modifiedNanoseconds = metadata.st_mtimespec.tv_nsec
            changedSeconds = metadata.st_ctimespec.tv_sec
            changedNanoseconds = metadata.st_ctimespec.tv_nsec
        }
    }

    private struct CachedRows: Sendable {
        let versions: [URL: FileVersion]
        let rowsByPath: [String: Rows]?
    }

    private enum Lookup {
        case unavailable
        case changed
        case rows(Rows)
    }

    var homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    var temporaryDirectory: URL = FileManager.default.temporaryDirectory
    private let cache = OSAllocatedUnfairLock(initialState: [URL: CachedRows]())

    static func supports(_ url: URL, agent: BrowserDownloadAgent) -> Bool {
        url.isFileURL && [.crdownload, .opdownload].contains(
            BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased())
        ) && !profileRoots(for: agent).isEmpty
    }

    func fileNamesInBackground(for downloads: [URL: BrowserDownloadAgent]) async -> [URL: String] {
        let cancelled = OSAllocatedUnfairLock(initialState: false)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .utility).async {
                    let names = fileNames(for: downloads, isCancelled: { cancelled.withLock { $0 } })
                    continuation.resume(returning: names)
                }
            }
        } onCancel: {
            cancelled.withLock { $0 = true }
        }
    }

    func fileNames(for downloads: [URL: BrowserDownloadAgent], isCancelled: () -> Bool = { false }) -> [URL: String] {
        guard !isCancelled() else { return [:] }
        let temporaryDownloads = downloads.filter { Self.supports($0.key, agent: $0.value) }
        let support = homeDirectory.appendingPathComponent("Library/Application Support", isDirectory: true)
        var names: [URL: String] = [:]
        browser: for (agent, entries) in Dictionary(grouping: temporaryDownloads, by: { $0.value }) {
            let paths = Set(entries.map { $0.key.path })
            var matches: [String: Set<String>] = [:]
            for rootPath in Self.profileRoots(for: agent) {
                guard !isCancelled() else { return [:] }
                let root = support.appendingPathComponent(rootPath, isDirectory: true)
                let profiles = (try? FileManager.default.contentsOfDirectory(
                    at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
                )) ?? []
                for profile in [root] + profiles {
                    guard !isCancelled() else { return [:] }
                    let lookup = downloadRows(in: profile, currentPaths: paths, isCancelled: isCancelled)
                    if case .changed = lookup { continue browser }
                    guard case let .rows(rows) = lookup else { continue }
                    for row in rows {
                        guard let currentPath = row["current_path"],
                              let targetPath = row["target_path"],
                              targetPath.hasPrefix("/"), targetPath != "/"
                        else { continue }
                        let target = URL(fileURLWithPath: targetPath)
                        guard BrowserDownloadTempExtension(rawValue: target.pathExtension.lowercased()) == nil
                        else { continue }
                        matches[currentPath, default: []].insert(target.lastPathComponent)
                    }
                }
            }
            for (url, _) in entries where matches[url.path]?.count == 1 {
                names[url] = matches[url.path]?.first
            }
        }
        return names
    }

    private func downloadRows(in profile: URL, currentPaths: Set<String>, isCancelled: () -> Bool) -> Lookup {
        let metadata = profile.appendingPathComponent("shared_proto_db", isDirectory: true)
        let metadataRows = cachedRows(at: metadata, currentPaths: currentPaths, versions: {
            let files = try FileManager.default.contentsOfDirectory(
                at: metadata, includingPropertiesForKeys: nil
            ).filter {
                $0.lastPathComponent == "CURRENT" || $0.lastPathComponent.hasPrefix("MANIFEST-")
                    || ["log", "ldb"].contains($0.pathExtension)
            }
            return fileVersions(for: files)
        }, read: { paths in
            try BrowserDownloadMetadataReader.rows(at: metadata, currentPaths: paths)
        })
        guard case .unavailable = metadataRows else { return metadataRows }
        guard !isCancelled() else { return .unavailable }

        let history = profile.appendingPathComponent("History")
        let wal = URL(fileURLWithPath: history.path + "-wal")
        return cachedRows(at: history, currentPaths: currentPaths, versions: {
            let versions = fileVersions(for: [history, wal])
            return versions[history] == nil ? nil : versions
        }, read: { paths in
            try downloadRows(at: history, wal: wal, currentPaths: paths)
        })
    }

    private func fileVersions(for urls: [URL]) -> [URL: FileVersion] {
        urls.reduce(into: [:]) { $0[$1] = FileVersion(at: $1) }
    }

    private func cachedRows(
        at source: URL,
        currentPaths: Set<String>,
        versions: () throws -> [URL: FileVersion]?,
        read: (Set<String>) throws -> Rows?
    ) -> Lookup {
        guard let before = try? versions() else { return .unavailable }
        var knownRows: [String: Rows] = [:]
        if let cached = cache.withLock({ $0[source] }), cached.versions == before {
            guard let rowsByPath = cached.rowsByPath else { return .unavailable }
            knownRows = rowsByPath
        }
        let missingPaths = currentPaths.subtracting(knownRows.keys)
        if !missingPaths.isEmpty {
            let result = Result { try read(missingPaths) }
            // A changing source could disagree with the other profiles once it stabilizes.
            guard (try? versions()) == before else { return .changed }
            guard case let .success(rows) = result else { return .unavailable }
            let updated = rows.map { rows in
                let grouped = Dictionary(grouping: rows) { $0["current_path"] ?? "" }
                return missingPaths.reduce(into: knownRows) { $0[$1] = grouped[$1] ?? [] }
            }
            let retained = updated.map { $0.count > 256 ? $0.filter { currentPaths.contains($0.key) } : $0 }
            cache.withLock { $0[source] = CachedRows(versions: before, rowsByPath: retained) }
            guard let updated else { return .unavailable }
            knownRows = updated
        }
        return .rows(currentPaths.flatMap { knownRows[$0] ?? [] })
    }

    private func downloadRows(at source: URL, wal: URL, currentPaths: Set<String>) throws -> Rows {
        let quotedPaths = currentPaths.map { "'\($0.replacingOccurrences(of: "'", with: "''"))'" }
        let sql = """
        SELECT current_path, target_path FROM downloads
        WHERE state = 0 AND current_path IN (\(quotedPaths.joined(separator: ",")))
        """
        let fileManager = FileManager.default
        // Chromium keeps exclusive SQLite locks while running; query an isolated copy, including committed WAL pages.
        let temporary = temporaryDirectory.appendingPathComponent("zisla-download-name-\(UUID().uuidString)", isDirectory: true)
        try fileManager.createDirectory(at: temporary, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? fileManager.removeItem(at: temporary) }
        let destination = temporary.appendingPathComponent("History")
        try fileManager.copyItem(at: source, to: destination)
        if fileManager.fileExists(atPath: wal.path) {
            try fileManager.copyItem(at: wal, to: URL(fileURLWithPath: destination.path + "-wal"))
        }
        return try DesktopAIStorage.queryRows(at: destination, sql: sql).compactMap { $0 as? [String: String] }
    }

    private static func profileRoots(for agent: BrowserDownloadAgent) -> [String] {
        switch agent {
        case .chrome: ["Google/Chrome", "Google/Chrome Beta", "Google/Chrome Canary"]
        case .edge: ["Microsoft Edge", "Microsoft Edge Beta"]
        case .brave: ["BraveSoftware/Brave-Browser", "BraveSoftware/Brave-Browser-Beta"]
        case .arc: ["Arc/User Data"]
        case .vivaldi: ["Vivaldi"]
        case .opera: ["com.operasoftware.Opera", "com.operasoftware.OperaGX"]
        default: []
        }
    }
}
