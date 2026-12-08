import Darwin
import Foundation
import Testing

@testable import ZislaKit

struct SystemCleanupRecoveryTests {
    @Test
    func emptyCleanupHasNoMovesFailuresOrAbsentItems() {
        let files = MockFileManager()
        let result = SystemDiskCleanup.trashSelected(candidates: [], fileManager: files)
        #expect(result == DiskCleanupResult(successCount: 0, freedBytes: 0, failures: []))
        #expect(files.trashedURLs.isEmpty)
    }

    private func fixture() -> (MockFileManager, URL) {
        let files = MockFileManager()
        let file = files.homeDirectory.appendingPathComponent("Library/Caches/com.example.cache")
        files.existingPaths = [file.path]
        files.fileAttributes[file.path] = [
            .type: FileAttributeType.typeRegular, .systemNumber: NSNumber(value: 1),
            .systemFileNumber: NSNumber(value: 42), .creationDate: Date(timeIntervalSince1970: 100)
        ]
        return (files, file)
    }

    private func clean(_ file: URL, files: MockFileManager, useCandidates: Bool) -> DiskCleanupResult {
        if useCandidates {
            return SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(
                url: file, kind: .appCache, byteSize: 100, displayName: "fixture"
            )], fileManager: files, sizeProvider: { _ in 100 })
        }
        return SystemDiskCleanup.trashSelected(urls: [file], fileManager: files, sizeProvider: { _ in 100 })
    }

    @Test(arguments: [false, true])
    func repeatingCompletedCleanupRecordsAbsenceWithoutDeletingAgain(useCandidates: Bool) {
        let (files, file) = fixture()
        files.beforeTrash = { url in
            files.existingPaths.remove(url.path)
            files.fileAttributes[url.path] = nil
        }
        files.trashResults[file] = .success(file)
        let first = clean(file, files: files, useCandidates: useCandidates)
        let repeated = clean(file, files: files, useCandidates: useCandidates)
        #expect(first.successCount == 1 && first.freedBytes == 100)
        #expect(repeated == DiskCleanupResult(successCount: 0, freedBytes: 0, failures: [], alreadyAbsentCount: 1))
        #expect(files.trashedURLs == [file])
    }

    @Test(arguments: [false, true])
    func anInterruptedMoveRetriesTheSameFileOnce(useCandidates: Bool) {
        let (files, file) = fixture()
        files.beforeTrash = { url in
            files.trashResults[url] = files.trashedURLs.isEmpty
                ? .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))) : .success(url)
        }
        let result = clean(file, files: files, useCandidates: useCandidates)
        #expect(result == DiskCleanupResult(successCount: 1, freedBytes: 100, failures: []))
        #expect(files.trashedURLs == [file, file])
    }

    @Test(arguments: [false, true])
    func repeatedInterruptionsFailWithoutAnUnboundedRetry(useCandidates: Bool) {
        let (files, file) = fixture()
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))
        files.trashResults[file] = .failure(error)
        let result = clean(file, files: files, useCandidates: useCandidates)
        #expect(result.successCount == 0 && result.freedBytes == 0 && result.alreadyAbsentCount == 0)
        #expect(result.failures.map(\.message) == [error.localizedDescription])
        #expect(files.trashedURLs == [file, file] && files.existingPaths.contains(file.path))
    }

    @Test
    func cancellationDuringAnInterruptedMovePreventsRetry() async {
        let (files, file) = fixture()
        files.trashResults[file] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)))
        files.beforeTrash = { _ in withUnsafeCurrentTask { $0?.cancel() } }
        let task = Task { clean(file, files: files, useCandidates: true) }
        let result = await task.value
        #expect(task.isCancelled)
        #expect(result.failures.count == 1 && result.successCount == 0)
        #expect(files.trashedURLs == [file] && files.existingPaths.contains(file.path))
    }

    @Test(arguments: ["device", "inode", "creation", "missingIdentity"])
    func aChangedOrUnverifiableFileIdentityPreventsRetry(change: String) {
        let (files, file) = fixture()
        files.trashResults[file] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)))
        files.beforeTrash = { url in
            switch change {
            case "device": files.fileAttributes[url.path]?[.systemNumber] = NSNumber(value: 2)
            case "inode": files.fileAttributes[url.path]?[.systemFileNumber] = NSNumber(value: 43)
            case "creation": files.fileAttributes[url.path]?[.creationDate] = Date(timeIntervalSince1970: 101)
            default: files.fileAttributes[url.path] = [.type: FileAttributeType.typeRegular]
            }
        }
        let result = clean(file, files: files, useCandidates: true)
        #expect(result.failures.count == 1 && result.successCount == 0)
        #expect(files.trashedURLs == [file])
    }

    @Test(arguments: [EACCES, EPERM, ENOSPC, EIO, EBUSY, EEXIST])
    func permanentOrUnprovenFailuresDoNotRetryOrStopIndependentItems(code: Int32) {
        let (files, file) = fixture()
        let next = file.deletingLastPathComponent().appendingPathComponent("next-cache")
        files.existingPaths.insert(next.path)
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        files.trashResults[file] = .failure(error)
        files.trashResults[next] = .success(next)
        let result = SystemDiskCleanup.trashSelected(urls: [file, next], fileManager: files, sizeProvider: { _ in 100 })
        #expect(result.successCount == 1 && result.freedBytes == 100 && result.failures.count == 1)
        #expect(result.failures.first?.message == error.localizedDescription)
        #expect(result.failures.first?.isPermissionDenied == (code == EACCES || code == EPERM))
        #expect(files.trashedURLs == [file, next])
    }

    @Test
    func missingDestinationDoesNotMasqueradeAsAMissingSource() {
        let (files, file) = fixture()
        let error = NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))
        files.trashResults[file] = .failure(error)
        let result = clean(file, files: files, useCandidates: true)
        #expect(result.failures.map(\.message) == [error.localizedDescription])
        #expect(result.alreadyAbsentCount == 0 && files.existingPaths.contains(file.path))
    }

    @Test(arguments: [false, true])
    func disappearanceDuringTrashRecordsAbsenceWithoutClaimingAMove(useCandidates: Bool) {
        let (files, file) = fixture()
        files.beforeTrash = { url in
            files.existingPaths.remove(url.path)
            files.fileAttributes[url.path] = nil
        }
        files.trashResults[file] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT)))
        let result = clean(file, files: files, useCandidates: useCandidates)
        #expect(result == DiskCleanupResult(successCount: 0, freedBytes: 0, failures: [], alreadyAbsentCount: 1))
        #expect(files.trashedURLs == [file])
    }

    @Test(arguments: [EACCES, EPERM, EIO])
    func negativeExistenceCannotInventAbsenceWhenMetadataFails(code: Int32) {
        let (files, file) = fixture()
        files.existingPaths = []
        files.itemAttributeErrors[file.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(code))
        let result = clean(file, files: files, useCandidates: true)
        #expect(result.failures.count == 1 && result.alreadyAbsentCount == 0)
        #expect(result.failures.first?.isPermissionDenied == (code == EACCES || code == EPERM))
        #expect(files.trashedURLs.isEmpty)
    }

    @Test
    func wrappedMetadataPermissionDenialIsNotReportedAsAbsence() {
        let (files, file) = fixture()
        files.existingPaths = []
        files.itemAttributeErrors[file.path] = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError,
                                                       userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))])
        let result = clean(file, files: files, useCandidates: true)
        #expect(result.failures.first?.isPermissionDenied == true && result.alreadyAbsentCount == 0)
        #expect(files.trashedURLs.isEmpty)
    }

    @Test
    func permissionDenialCannotRetryOrBecomeAbsenceThroughAWrappedErrno() {
        let (files, file) = fixture()
        files.beforeTrash = { url in
            files.existingPaths.remove(url.path)
            files.fileAttributes[url.path] = nil
        }
        files.trashResults[file] = .failure(NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
                                                    userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))]))
        let result = clean(file, files: files, useCandidates: false)
        #expect(result.failures.first?.isPermissionDenied == true && result.alreadyAbsentCount == 0)
        #expect(files.trashedURLs == [file])
    }

    @Test
    func candidateEligibilityIsRecheckedBeforeRetryingAnApplicationSupportCache() {
        let (files, _) = fixture()
        let support = files.homeDirectory.appendingPathComponent("Library/Application Support")
        let application = support.appendingPathComponent("Code")
        let cache = application.appendingPathComponent("Cache")
        files.existingPaths.formUnion([support.path, application.path, cache.path])
        files.directoryContents[support.path] = [application]
        files.directoryContents[application.path] = [cache]
        files.fileAttributes[cache.path] = [
            .type: FileAttributeType.typeDirectory, .systemNumber: NSNumber(value: 1),
            .systemFileNumber: NSNumber(value: 42), .creationDate: Date(timeIntervalSince1970: 100)
        ]
        files.beforeTrash = { _ in files.directoryContents[support.path] = [] }
        files.trashResults[cache] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)))
        let result = clean(cache, files: files, useCandidates: true)
        #expect(result.failures.count == 1 && result.successCount == 0)
        #expect(files.trashedURLs == [cache])
    }

    @Test
    func interruptedCleanupPreservesTaskStateThatAppearedAfterTheFirstAttempt() {
        let (files, _) = fixture()
        let tool = files.homeDirectory.appendingPathComponent(".codex")
        let tasks = tool.appendingPathComponent("tasks")
        let workspace = tasks.appendingPathComponent("empty")
        let state = workspace.appendingPathComponent(".state")
        for directory in [tool, tasks, workspace] {
            files.existingPaths.insert(directory.path)
            files.fileAttributes[directory.path] = [
                .type: FileAttributeType.typeDirectory, .systemNumber: NSNumber(value: 1),
                .systemFileNumber: NSNumber(value: 42), .creationDate: Date(timeIntervalSince1970: 100)
            ]
        }
        files.directoryContents[workspace.path] = []
        files.beforeTrash = { _ in
            files.existingPaths.insert(state.path)
            files.fileAttributes[state.path] = [.type: FileAttributeType.typeRegular]
            files.directoryContents[workspace.path] = [state]
        }
        files.trashResults[workspace] = .failure(NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)))
        let candidate = DiskCleanupCandidate(url: workspace, kind: .temporaryFiles, byteSize: 100, displayName: "fixture task")
        let result = SystemDiskCleanup.trashSelected(candidates: [candidate], fileManager: files, sizeProvider: { _ in 100 })
        #expect(result.failures.count == 1 && result.successCount == 0)
        #expect(files.trashedURLs == [workspace] && files.existingPaths.contains(state.path))
    }

    @Test(arguments: [false, true])
    func missingAgentTaskIsClassifiedBeforeDynamicValidation(denied: Bool) {
        let files = MockFileManager()
        let workspace = files.homeDirectory.appendingPathComponent(".codex/tasks/removed")
        if denied { files.itemAttributeErrors[workspace.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES)) }
        let candidate = DiskCleanupCandidate(url: workspace, kind: .temporaryFiles, byteSize: 100, displayName: "stale task")
        let result = SystemDiskCleanup.trashSelected(candidates: [candidate], fileManager: files)
        #expect(result.alreadyAbsentCount == (denied ? 0 : 1))
        #expect(result.failures.count == (denied ? 1 : 0))
        if denied { #expect(result.failures.first?.isPermissionDenied == true) }
        #expect(result.successCount == 0 && result.freedBytes == 0 && files.trashedURLs.isEmpty)
    }
}
