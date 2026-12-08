import Darwin
import Foundation
import Testing

@testable import ZislaKit

struct SystemCleanupProtectionBoundedTests {
    private final class MetadataFixtureFileManager: FileManager, @unchecked Sendable {
        var attempted: [URL] = []
        var fixtureHome: URL?
        var directoryReads: [String: Int] = [:]
        var enumerationReads: [String: Int] = [:]
        override var homeDirectoryForCurrentUser: URL { fixtureHome ?? super.homeDirectoryForCurrentUser }
        override func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
            fixtureHome == nil ? super.urls(for: directory, in: domainMask) : []
        }
        override func contentsOfDirectory(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?, options: FileManager.DirectoryEnumerationOptions) throws -> [URL] {
            directoryReads[url.standardizedFileURL.path, default: 0] += 1
            return try super.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)
        }
        override func __enumerator(at url: URL, includingPropertiesForKeys keys: [URLResourceKey]?, options: FileManager.DirectoryEnumerationOptions, errorHandler handler: ((URL, Error) -> Bool)?) -> FileManager.DirectoryEnumerator? {
            enumerationReads[url.standardizedFileURL.path, default: 0] += 1
            return nil
        }
        override func trashItem(at url: URL, resultingItemURL: AutoreleasingUnsafeMutablePointer<NSURL?>?) throws {
            attempted.append(url)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(EIO))
        }
    }

    private func fixture() -> (MockFileManager, URL, URL) {
        let files = MockFileManager()
        let root = files.temporaryDirectory
        let item = root.appendingPathComponent("com.apple.businessservicesd")
        files.existingPaths = [root.path, item.path]
        files.directoryContents[root.path] = [item]
        files.fileAttributes[item.path] = [
            .type: FileAttributeType.typeDirectory, .ownerAccountID: NSNumber(value: geteuid()),
            .modificationDate: Date(timeIntervalSince1970: 1),
            .systemNumber: NSNumber(value: 1), .systemFileNumber: NSNumber(value: 42),
            .creationDate: Date(timeIntervalSince1970: 1),
        ]
        files.trashResults[item] = .success(item)
        return (files, root, item)
    }

    @Test
    func protectedFlagsExcludeWholeDirectoriesWithoutReadingChildren() throws {
        for flag in [SF_NOUNLINK, SF_IMMUTABLE, SF_APPEND, UF_IMMUTABLE, UF_APPEND] {
            let (files, _, item) = fixture()
            let child = item.appendingPathComponent("unprotected-child")
            files.existingPaths.insert(child.path)
            files.fileAttributes[child.path] = [.type: FileAttributeType.typeRegular, .modificationDate: Date(timeIntervalSince1970: 1)]
            files.directoryContents[item.path] = [child]
            files.cleanupFlags[item.path] = UInt32(flag)
            let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles], maxDepthChildrenOnly: false)
            #expect(!candidates.contains { $0.url == item || $0.url == child })
            #expect(files.directoryReadCount(atPath: item.path) == 0)
            let result = SystemDiskCleanup.trashSelected(urls: [item, child], fileManager: files)
            #expect(result.successCount == 0 && result.failures.count == 2)
            #expect(result.failures.allSatisfy { !$0.isPermissionDenied })
            #expect(files.trashedURLs.isEmpty)
        }
    }

    @Test
    func socketsAndForeignOwnedTemporaryDirectoriesAreNotCandidates() throws {
        for type in [FileAttributeType.typeSocket, .typeCharacterSpecial, .typeBlockSpecial, .typeUnknown] {
            let (files, _, item) = fixture()
            files.fileAttributes[item.path]?[.type] = type
            #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles]).isEmpty)
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(result.failures.count == 1 && files.trashedURLs.isEmpty)
        }
        let (files, _, item) = fixture()
        files.fileAttributes[item.path]?[.ownerAccountID] = NSNumber(value: geteuid() == 0 ? 501 : 0)
        #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles]).isEmpty)
        let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
        #expect(result.failures.count == 1 && files.trashedURLs.isEmpty)
    }

    @Test
    func foreignPrivateLogsAreProtectedWhileOrdinaryDenialsStayVisible() throws {
        let files = MockFileManager()
        let root = files.homeDirectory.appendingPathComponent("Library/Logs")
        let item = root.appendingPathComponent("ToDesk")
        files.existingPaths = [root.path, item.path]
        files.directoryContents[root.path] = [item]
        files.fileAttributes[item.path] = [
            .type: FileAttributeType.typeDirectory, .ownerAccountID: NSNumber(value: geteuid() == 0 ? 501 : 0),
            .posixPermissions: NSNumber(value: 0o700),
        ]
        #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.log]).isEmpty)
        let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files, allowedRoots: [root])
        #expect(result.failures.count == 1 && result.failures.first?.isPermissionDenied == false)
        #expect(files.trashedURLs.isEmpty)
        files.fileAttributes[item.path]?[.ownerAccountID] = NSNumber(value: geteuid())
        files.trashResults[item] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)))
        #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.log]).contains { $0.url == item })
        let denied = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files, allowedRoots: [root])
        #expect(denied.failures.first?.isPermissionDenied == true && files.trashedURLs == [item])
    }

    @Test
    func ordinaryOldTemporaryItemsRemainEligibleIncludingAppleNames() throws {
        for directory in [true, false] {
            let (files, _, item) = fixture()
            files.fileAttributes[item.path]?[.type] = directory ? FileAttributeType.typeDirectory : .typeRegular
            files.cleanupFlags[item.path] = UInt32(UF_HIDDEN)
            let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles])
            #expect(candidates.contains { $0.url == item && $0.isActionable })
            let result = SystemDiskCleanup.trashSelected(candidates: candidates, fileManager: files, sizeProvider: { _ in 100 })
            #expect(result.successCount == 1 && result.freedBytes == 100 && result.failures.isEmpty)
            #expect(files.trashedURLs == [item])
        }
    }

    @Test
    func sharedTemporaryAliasStillScansOrdinaryOldFiles() throws {
        for path in ["/tmp", "/private/tmp"] {
            let files = MockFileManager()
            let root = URL(fileURLWithPath: path).standardizedFileURL
            let item = root.appendingPathComponent("ordinary-old-fixture")
            files.existingPaths = [root.path, item.path]
            files.directoryContents[root.path] = [item]
            files.fileAttributes["/tmp"] = [.type: FileAttributeType.typeSymbolicLink]
            files.fileAttributes[item.path] = [
                .type: FileAttributeType.typeRegular, .ownerAccountID: NSNumber(value: geteuid()),
                .modificationDate: Date(timeIntervalSince1970: 1),
            ]
            let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles])
            #expect(candidates.contains { $0.url == item.standardizedFileURL })
        }
    }

    @Test
    func protectedScanningRootStillAllowsOrdinaryChildren() throws {
        for flag in [SF_NOUNLINK, SF_IMMUTABLE, SF_APPEND, UF_IMMUTABLE, UF_APPEND] {
            let (files, root, item) = fixture()
            files.cleanupFlags[root.path] = UInt32(flag)
            let allowed = flag == SF_NOUNLINK
            #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles]).contains { $0.url == item } == allowed)
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(result.successCount == (allowed ? 1 : 0))
            #expect(files.trashedURLs == (allowed ? [item] : []))
            let protectedRoot = SystemDiskCleanup.trashSelected(urls: [root], fileManager: files)
            #expect(protectedRoot.failures.count == 1 && files.trashedURLs == (allowed ? [item] : []))
        }
    }

    @Test
    func symbolicLinkAtHomeOrTemporaryBoundaryCannotBypassProtection() throws {
        for useTemporary in [false, true] {
            let files = MockFileManager()
            let root = useTemporary ? files.temporaryDirectory : files.homeDirectory
            let item = useTemporary ? root.appendingPathComponent("fixture.log")
                : root.appendingPathComponent("Library/Logs/fixture.log")
            files.existingPaths = [root.path, item.path, item.deletingLastPathComponent().path]
            files.directoryContents[item.deletingLastPathComponent().path] = [item]
            files.fileAttributes[root.path] = [.type: FileAttributeType.typeSymbolicLink]
            files.fileAttributes[item.path] = [
                .type: FileAttributeType.typeRegular, .modificationDate: Date(timeIntervalSince1970: 1)
            ]
            let kinds: Set<DiskCleanupKind> = useTemporary ? [.temporaryFiles] : [.log]
            #expect(SystemDiskCleanup.scanCandidates(fileManager: files, kinds: kinds).isEmpty)
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(result.successCount == 0 && result.failures.count == 1)
            #expect(files.trashedURLs.isEmpty)
        }
    }

    @Test
    func scanCachesAncestorChecksWhileTrashRefreshesEveryItem() throws {
        let files = MockFileManager()
        let root = files.homeDirectory.appendingPathComponent("Library/Logs")
        let items = (0..<200).map { root.appendingPathComponent("fixture-\($0)") }
        files.existingPaths = Set(([root] + items).map(\.path))
        files.directoryContents[root.path] = items
        for item in items {
            files.fileAttributes[item.path] = [.type: FileAttributeType.typeRegular]
            files.trashResults[item] = .success(item)
        }
        let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.log])
        #expect(candidates.count == 200)
        let before = files.cleanupMetadataReadCount(atPath: root.path)
        #expect(before > 0 && before <= 2)
        let result = SystemDiskCleanup.trashSelected(urls: Array(items.prefix(2)), fileManager: files, sizeProvider: { _ in 1 })
        #expect(result.successCount == 2 && files.cleanupMetadataReadCount(atPath: root.path) == before + 2)
    }

    @Test
    func protectionAddedAfterScanIsRecheckedForBothTrashEntryPoints() throws {
        let (files, _, item) = fixture()
        let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.temporaryFiles])
        #expect(candidates.count == 1)
        files.cleanupFlags[item.path] = UInt32(SF_NOUNLINK)
        let selected = SystemDiskCleanup.trashSelected(candidates: candidates, fileManager: files)
        let direct = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
        #expect(selected.failures.count == 1 && direct.failures.count == 1)
        #expect(files.trashedURLs.isEmpty)
    }

    @Test
    func interruptedTrashRechecksNewProtectionWithoutRetrying() throws {
        for flag in [SF_NOUNLINK, SF_IMMUTABLE, SF_APPEND, UF_IMMUTABLE, UF_APPEND] {
            let (files, _, item) = fixture()
            files.trashResults[item] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)))
            files.beforeTrash = { _ in files.cleanupFlags[item.path] = UInt32(flag) }
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(result.successCount == 0 && result.failures.count == 1)
            #expect(files.trashedURLs == [item])
        }
    }

    @Test
    func metadataAndTrashPermissionErrorsRemainExplicit() throws {
        for code in [EACCES, EPERM, EIO] {
            let (files, _, item) = fixture()
            files.itemAttributeErrors[item.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(result.failures.count == 1 && result.alreadyAbsentCount == 0)
            #expect(result.failures.first?.isPermissionDenied == (code != EIO))
            #expect(files.trashedURLs.isEmpty)
            files.itemAttributeErrors = [:]
            files.trashResults[item] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(code)))
            let denied = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files)
            #expect(denied.failures.first?.isPermissionDenied == (code != EIO))
        }
    }

    @Test
    func unknownMetadataNeverOffersOrRecursesIntoAnActionableItem() throws {
        for code in [EACCES, EPERM, EIO] {
            for failAncestor in [false, true] {
                let files = MockFileManager()
                let root = files.homeDirectory.appendingPathComponent("Library/Logs")
                let item = root.appendingPathComponent("unreadable")
                let child = item.appendingPathComponent("child.log")
                files.existingPaths = [root.path, item.path, child.path]
                files.directoryContents[root.path] = [item]
                files.directoryContents[item.path] = [child]
                files.fileAttributes[item.path] = [.type: FileAttributeType.typeDirectory]
                files.fileAttributes[child.path] = [.type: FileAttributeType.typeRegular]
                files.itemAttributeErrors[failAncestor ? root.path : item.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
                let candidates = SystemDiskCleanup.scanCandidates(fileManager: files, kinds: [.log], maxDepthChildrenOnly: false)
                #expect(!candidates.contains { $0.isActionable && ($0.url == item || $0.url == child) })
                #expect(files.directoryReadCount(atPath: item.path) == 0)
                let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: files, allowedRoots: [root])
                #expect(result.failures.count == 1 && result.failures.first?.isPermissionDenied == (code != EIO))
                #expect(files.trashedURLs.isEmpty)
            }
        }
    }

    @Test
    func aSymlinkedLogAncestorCannotBypassAProtectedCacheDirectory() throws {
        let files = MetadataFixtureFileManager()
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let library = root.appendingPathComponent("Library")
        let protected = library.appendingPathComponent("Caches/com.example.protected")
        try files.createDirectory(at: protected, withIntermediateDirectories: true)
        let item = protected.appendingPathComponent("fixture.log")
        try Data("fixture".utf8).write(to: item)
        let logs = library.appendingPathComponent("Logs")
        try files.createSymbolicLink(at: logs, withDestinationURL: protected)
        defer {
            _ = chflags(protected.path, 0)
            try? files.removeItem(at: root)
        }
        files.fixtureHome = root
        #expect(chflags(protected.path, UInt32(UF_IMMUTABLE)) == 0)
        let manager = DefaultSystemMonitorFileManager(fileManager: files)
        let aliasedItem = logs.appendingPathComponent("fixture.log")
        let candidates = SystemDiskCleanup.scanCandidates(fileManager: manager, kinds: [.log])
        #expect(!candidates.contains { $0.isActionable })
        let direct = SystemDiskCleanup.trashSelected(urls: [aliasedItem], fileManager: manager, allowedRoots: [library])
        #expect(direct.failures.count == 1 && direct.successCount == 0)
        let selected = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(
            url: aliasedItem, kind: .log, byteSize: 7, displayName: "fixture"
        )], fileManager: manager)
        #expect(selected.failures.count == 1 && selected.successCount == 0)
        #expect(files.attempted.isEmpty && files.fileExists(atPath: item.path))
    }

    @Test
    func applicationCacheProtectionPrecedesAnyRecursiveSizeEnumeration() throws {
        for suffix in ["Caches/com.example.protected", "Application Support/Fixture/Cache", "Containers/com.example.fixture/Data/Library/Caches", "Group Containers/com.example.fixture/Library/Caches"] {
            let files = MetadataFixtureFileManager()
            let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            let cache = root.appendingPathComponent("Library/" + suffix)
            try files.createDirectory(at: cache, withIntermediateDirectories: true)
            try Data("fixture".utf8).write(to: cache.appendingPathComponent("child"))
            defer {
                _ = chflags(cache.path, 0)
                try? files.removeItem(at: root)
            }
            files.fixtureHome = root
            #expect(chflags(cache.path, UInt32(UF_IMMUTABLE)) == 0)
            let manager = DefaultSystemMonitorFileManager(fileManager: files)
            let candidates = SystemDiskCleanup.scanCandidates(fileManager: manager, kinds: [.appCache])
            #expect(!candidates.contains { $0.url == cache.standardizedFileURL && $0.isActionable })
            #expect(files.directoryReads[cache.standardizedFileURL.path, default: 0] == 0)
            #expect(files.enumerationReads[cache.standardizedFileURL.path, default: 0] == 0)
        }
    }

    @Test
    func realUserFlagsAndSocketMetadataUseLstatWithoutChangingSystemFlags() throws {
        let files = FileManager.default
        let root = URL(fileURLWithPath: "/private/tmp").appendingPathComponent(UUID().uuidString)
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        let item = root.appendingPathComponent("fixture")
        try Data("fixture".utf8).write(to: item)
        defer {
            _ = chflags(item.path, 0)
            try? files.removeItem(at: root)
        }
        let fixtureFiles = MetadataFixtureFileManager()
        let manager = DefaultSystemMonitorFileManager(fileManager: fixtureFiles)
        for flag in [UF_IMMUTABLE, UF_APPEND] {
            #expect(chflags(item.path, UInt32(flag)) == 0)
            #expect(try manager.cleanupItemMetadata(atPath: item.path).flags & UInt32(flag) != 0)
            let result = SystemDiskCleanup.trashSelected(urls: [item], fileManager: manager, allowedRoots: [root])
            #expect(result.failures.count == 1 && result.successCount == 0)
            #expect(fixtureFiles.attempted.isEmpty)
            #expect(files.fileExists(atPath: item.path))
            #expect(chflags(item.path, 0) == 0)
        }
        let socketURL = root.appendingPathComponent("socket")
        let descriptor = socket(AF_UNIX, SOCK_STREAM, 0)
        #expect(descriptor >= 0)
        defer { close(descriptor) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bytes = socketURL.path.utf8CString
        #expect(bytes.count <= MemoryLayout.size(ofValue: address.sun_path))
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in buffer.copyBytes(from: bytes.map { UInt8(bitPattern: $0) }) }
        let bound = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
        #expect(bound == 0)
        #expect(try manager.cleanupItemMetadata(atPath: socketURL.path).isSpecialFile)
        let result = SystemDiskCleanup.trashSelected(urls: [socketURL], fileManager: manager, allowedRoots: [root])
        #expect(result.failures.count == 1 && files.fileExists(atPath: socketURL.path))
        #expect(fixtureFiles.attempted.isEmpty)
        _ = SystemDiskCleanup.trashSelected(urls: [item], fileManager: manager, allowedRoots: [root])
        #expect(fixtureFiles.attempted == [item.standardizedFileURL])
    }
}
