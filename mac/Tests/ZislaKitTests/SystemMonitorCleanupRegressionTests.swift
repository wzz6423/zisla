import Foundation
import Testing

@testable import ZislaKit

private final class CountingRealFileManager: SystemMonitorFileManaging, @unchecked Sendable {
    private let wrapped = DefaultSystemMonitorFileManager()
    private let homeURL: URL
    private let lock = NSLock()
    private var listedPaths: [String] = []

    init(homeURL: URL) {
        self.homeURL = homeURL
    }

    func recordedContentsOfDirectoryPaths() -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return listedPaths
    }

    func fileExists(atPath path: String) -> Bool {
        wrapped.fileExists(atPath: path)
    }

    func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
        switch directory {
        case .downloadsDirectory:
            return [homeURL.appendingPathComponent("Downloads", isDirectory: true)]
        case .desktopDirectory:
            return [homeURL.appendingPathComponent("Desktop", isDirectory: true)]
        case .documentDirectory:
            return [homeURL.appendingPathComponent("Documents", isDirectory: true)]
        case .trashDirectory:
            return [homeURL.appendingPathComponent(".Trash", isDirectory: true)]
        default:
            return []
        }
    }

    func homeDirectoryForCurrentUser() -> URL {
        homeURL
    }

    func temporaryDirectoryForCurrentUser() -> URL {
        homeURL.appendingPathComponent("tmp", isDirectory: true)
    }

    func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) throws -> [URL] {
        lock.lock()
        listedPaths.append(url.standardizedFileURL.path)
        lock.unlock()
        return try wrapped.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)
    }

    func attributesOfFileSystem(forPath path: String) throws -> [FileAttributeKey: Any] {
        try wrapped.attributesOfFileSystem(forPath: path)
    }

    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        try wrapped.attributesOfItem(atPath: path)
    }

    func cleanupItemMetadata(atPath path: String) throws -> (flags: UInt32, isSpecialFile: Bool, owner: UInt32?, isInaccessibleDirectory: Bool) {
        try wrapped.cleanupItemMetadata(atPath: path)
    }

    func enumerator(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) -> FileManager.DirectoryEnumerator? {
        wrapped.enumerator(at: url, includingPropertiesForKeys: keys, options: options)
    }

    func trashItem(at url: URL) throws -> URL {
        try wrapped.trashItem(at: url)
    }

    func createDirectory(at url: URL, withIntermediateDirectories: Bool) throws {
        try wrapped.createDirectory(at: url, withIntermediateDirectories: withIntermediateDirectories)
    }

    func removeItem(at url: URL) throws {
        try wrapped.removeItem(at: url)
    }

    func createFile(atPath path: String, contents data: Data?) -> Bool {
        wrapped.createFile(atPath: path, contents: data)
    }

    func contents(atPath path: String) -> Data? {
        wrapped.contents(atPath: path)
    }

    func readPrefix(at url: URL, maximumBytes: Int) -> Data? {
        wrapped.readPrefix(at: url, maximumBytes: maximumBytes)
    }

    func sha256Digest(at url: URL) -> Data? {
        wrapped.sha256Digest(at: url)
    }
}

private final class StubClockAndDiskCounters: @unchecked Sendable {
    private let lock = NSLock()
    var now: Date
    private var samples: [(UInt64, UInt64)?]

    init(start: Date, samples: [(UInt64, UInt64)?]) {
        now = start
        self.samples = samples
    }

    func currentDate() -> Date {
        lock.lock()
        defer { lock.unlock() }
        return now
    }

    func advance(by seconds: TimeInterval) {
        lock.lock()
        now = now.addingTimeInterval(seconds)
        lock.unlock()
    }

    func nextCounters() -> (UInt64, UInt64)? {
        lock.lock()
        defer { lock.unlock() }
        guard !samples.isEmpty else { return nil }
        return samples.removeFirst()
    }
}

private struct OfflinePublicIPProvider: PublicIPProviding {
    func publicIPAddress() async -> PublicIPLookupResult { .absent }
    func publicIPv6Address() async -> PublicIPLookupResult { .absent }
}

struct SystemMonitorCleanupRegressionTests {
    @Test
    func allocatedByteSizeIncludesPackageContents() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-package-size-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let binaryDir = root.appendingPathComponent("Sample.app/Contents/MacOS", isDirectory: true)
        try FileManager.default.createDirectory(at: binaryDir, withIntermediateDirectories: true)
        let binaryURL = binaryDir.appendingPathComponent("binary")
        try Data(repeating: 0x5A, count: 65_536).write(to: binaryURL)

        let size = SystemDiskCleanup.allocatedByteSize(of: root, fileManager: DefaultSystemMonitorFileManager())

        #expect(size >= 65_536)
    }

    @Test
    func scanSkipsContentsOfDirectoryOnRegularFilesAndGitDirectory() throws {
        let home = FileManager.default.temporaryDirectory
            .appendingPathComponent("zisla-scan-spy-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: home) }

        let gitObjectsDir = home.appendingPathComponent("Projects/Repo/.git/objects/aa", isDirectory: true)
        let downloadsDir = home.appendingPathComponent("Downloads", isDirectory: true)
        try FileManager.default.createDirectory(at: gitObjectsDir, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: downloadsDir, withIntermediateDirectories: true)

        let gitObject = gitObjectsDir.appendingPathComponent("objfile")
        let readme = home.appendingPathComponent("Projects/Repo/README.md")
        let downloadFile = downloadsDir.appendingPathComponent("sample.txt")
        try Data("object".utf8).write(to: gitObject)
        try Data("readme".utf8).write(to: readme)
        try Data("sample".utf8).write(to: downloadFile)

        let spy = CountingRealFileManager(homeURL: home)
        _ = SystemDiskCleanup.scanCandidates(
            fileManager: spy,
            kinds: [.projectBuildArtifact, .largeFile],
            options: DiskCleanupScanOptions(largeFileThreshold: 1, oldFileAge: 0, userFileMaxDepth: 4)
        )

        let listedPaths = spy.recordedContentsOfDirectoryPaths()
        let readmePath = readme.standardizedFileURL.path
        let downloadFilePath = downloadFile.standardizedFileURL.path
        let gitPrefix = home.appendingPathComponent("Projects/Repo/.git").standardizedFileURL.path

        #expect(!listedPaths.contains(readmePath))
        #expect(!listedPaths.contains(downloadFilePath))
        #expect(listedPaths.allSatisfy { path in
            path != gitPrefix && !path.hasPrefix(gitPrefix + "/")
        })
    }

    @Test
    @MainActor
    func outOfPhaseDiskCapacityRefreshPreservesThroughputRates() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.volumeCapacities[volume.path] = (total: 100_000, available: 40_000)

        let clockAndCounters = StubClockAndDiskCounters(
            start: Date(timeIntervalSince1970: 1_000),
            samples: [(1_000, 500), (7_000, 3_500)]
        )
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            dateProvider: { clockAndCounters.currentDate() },
            publicIPProvider: OfflinePublicIPProvider(),
            privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            diskCapacityRefreshInterval: 20
        )
        service.diskCountersProvider = { clockAndCounters.nextCounters() }

        _ = await service.sampleOnce()

        clockAndCounters.advance(by: 6)
        let withRates = await service.sampleOnce()
        #expect(withRates.disk.readBytesPerSecond == 1_000)
        #expect(withRates.disk.writeBytesPerSecond == 500)

        clockAndCounters.advance(by: 2)
        mock.volumeCapacities[volume.path] = (total: 100_000, available: 45_000)
        let refreshed = await service.refresh()

        #expect(refreshed.disk.freeBytes == 45_000)
        #expect(refreshed.disk.readBytesPerSecond == 1_000)
        #expect(refreshed.disk.writeBytesPerSecond == 500)
    }

    @Test
    func processMatchingRejectsDaemonsAndMatchesOwnedApplications() {
        let daemonPaths: Set<String> = [
            "/usr/libexec/searchpartyd",
            "/usr/libexec/maild",
            "/System/Library/PrivateFrameworks/EmailDaemon.framework/Versions/A/icloudmailagent",
            "/System/Cryptexes/App/System/Library/CoreServices/SafariSupport.bundle/Contents/MacOS/SafariBookmarksSyncAgent",
            "/Library/Google/GoogleSoftwareUpdate/chrome_crashpad_handler",
            "/Applications/MyMail.app/Contents/MacOS/MyMail",
            "/Applications/SearchArc.app/Contents/MacOS/SearchArc",
        ]

        #expect(!SystemDiskCleanup.ownedApplicationIsRunning(for: .mailDownloads, processNames: daemonPaths))
        #expect(!SystemDiskCleanup.ownedApplicationIsRunning(for: .xcodeArchive, processNames: daemonPaths))

        let browserCacheURLs: [(URL, Set<String>, Set<String>)] = [
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/com.apple.Safari"),
                ["/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari"],
                ["Safari"]
            ),
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/com.google.Chrome"),
                ["/Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper"],
                ["chrome"]
            ),
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/com.microsoft.edgemac"),
                ["/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"],
                ["msedge"]
            ),
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/com.brave.Browser"),
                ["/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"],
                ["brave"]
            ),
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/Firefox"),
                ["/Applications/Firefox.app/Contents/MacOS/firefox"],
                ["firefox"]
            ),
            (
                URL(fileURLWithPath: "/Users/test/Library/Caches/company.thebrowser.Browser"),
                ["/Applications/Arc.app/Contents/MacOS/Arc"],
                ["Arc"]
            ),
        ]

        for (cacheURL, appPaths, bareNames) in browserCacheURLs {
            #expect(!SystemDiskCleanup.browserOwnerIsRunning(for: cacheURL, processNames: daemonPaths))
            #expect(SystemDiskCleanup.browserOwnerIsRunning(for: cacheURL, processNames: appPaths))
            #expect(SystemDiskCleanup.browserOwnerIsRunning(for: cacheURL, processNames: bareNames))
        }

        #expect(SystemDiskCleanup.ownedApplicationIsRunning(
            for: .mailDownloads,
            processNames: ["/System/Applications/Mail.app/Contents/MacOS/Mail"]
        ))
        #expect(SystemDiskCleanup.ownedApplicationIsRunning(
            for: .mailDownloads,
            processNames: ["Mail"]
        ))
        #expect(SystemDiskCleanup.ownedApplicationIsRunning(
            for: .xcodeArchive,
            processNames: ["/Applications/Xcode.app/Contents/Developer/usr/bin/ibtoold"]
        ))
        #expect(SystemDiskCleanup.ownedApplicationIsRunning(
            for: .xcodeArchive,
            processNames: ["Xcode"]
        ))
    }
}
