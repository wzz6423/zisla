#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-cleanup-recovery-tests.XXXXXX")"
trap '[[ -d "$TEST_ROOT" ]] && find "$TEST_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEST_ROOT" "${1:-none}" <<'PYTHON'
from pathlib import Path
import sys

root, temporary = map(Path, sys.argv[1:3])
source = (root / "Sources/ZislaKit/SystemMonitorService.swift").read_text()
files = source[source.index("public protocol SystemMonitorFileManaging"):source.index("// MARK: - Pure helpers")]
paths = source[source.index("public enum SystemMonitorPathSafety"):source.index("// MARK: - Sampling core")]
sizes = source[source.index("    public static func allocatedByteSize"):source.index("    private static let maximumConcurrentScanWorkers")]
protection = source[source.index("    private static func cleanupItemIsProtected"):source.index("    /// Directory scan: list direct children of known root directories (safe candidates).")]
urls = source[source.index("    /// Moves selected URLs to the Trash;"):source.index("    /// Moves verified scan candidates")]
candidates = source[source.index("    /// Moves verified scan candidates"):source.index("    private static func trashSelected(\n        url:")]
trash = source[source.index("    private static func trashSelected(\n        url:"):source.index("    private static func candidatePathIsEligibleForTrash")]
models = (root / "Sources/ZislaKit/DiskCleanupModels.swift").read_text().replace("import ZislaCore\n", "")
helper = r'''
import CryptoKit
import Darwin
import Foundation
enum AppLocalization {
    static func text(_ key: String, _ arguments: CVarArg...) -> String { key }
}
struct AISessionWorkspaceCleanup {
    let home: URL
    let permitted: Bool
    let artifacts: AIAgentArtifactCleanup
    var roots: [Root] { [] }
    struct Root { let url: URL }
    init(fileManager: SystemMonitorFileManaging, checking: [URL]) {
        home = fileManager.homeDirectoryForCurrentUser()
        permitted = !fileManager.fileExists(atPath: home.appendingPathComponent("deny-retry").path)
        artifacts = AIAgentArtifactCleanup(fileManager: fileManager)
    }
    func canTrash(_ url: URL, wholeWorkspaceOnly: Bool = false) -> Bool {
        if let eligible = artifacts.canTrash(url) { return permitted && eligible }
        return permitted && !SystemMonitorPathSafety.isURL(url, withinAllowedRoots: [home.appendingPathComponent("protected")])
    }
}
struct ApplicationInstallationCleanup {
    init(fileManager: SystemMonitorFileManaging) {}
    func candidates() -> [DiskCleanupCandidate] { [] }
}
'''
helpers = r'''
    static func readOnlyCommand(executable: String, arguments: [String]) -> String? { nil }
    static func allowedScanRoots(fileManager: SystemMonitorFileManaging) -> [(kind: DiskCleanupKind, url: URL)] {
        [(.appCache, fileManager.homeDirectoryForCurrentUser().appendingPathComponent("Caches"))]
    }
    static func fixtureRetry(_ url: URL, fileManager: SystemMonitorFileManaging, revalidate: () -> Bool) -> DiskCleanupResult {
        trashSelected(url: url, fileManager: fileManager, allowedRoots: defaultRoots(fileManager), sizeProvider: { _ in 100 },
                      sessionWorkspaces: AISessionWorkspaceCleanup(fileManager: fileManager, checking: [url]), revalidate: revalidate)
    }
    static func defaultRoots(_ fileManager: SystemMonitorFileManaging) -> [URL] { allowedScanRoots(fileManager: fileManager).map(\.url) }
    static func installedBundleIdentifiers(fileManager: SystemMonitorFileManaging, home: URL) -> Set<String> { [] }
    static func candidatePathIsEligibleForTrash(_ candidate: DiskCleanupCandidate, fileManager: SystemMonitorFileManaging, installedResidualOwners: Set<String>) -> Bool {
        if let eligible = AIAgentArtifactCleanup(fileManager: fileManager).canTrash(candidate.url) { return eligible }
        return SystemMonitorPathSafety.isURL(candidate.url, withinAllowedRoots: defaultRoots(fileManager))
    }
'''
mutations = {
    "absence": ("return DiskCleanupResult(successCount: 0, freedBytes: 0, failures: [], alreadyAbsentCount: 1)", "return DiskCleanupResult(successCount: 0, freedBytes: 0, failures: [DiskCleanupFailure(url: url, message: error.localizedDescription)])"),
    "absence-confirmation": ("let missing = missingItemResult(at: standardized, fileManager: fileManager) { return missing }", "let missing = Optional(DiskCleanupResult(successCount: 0, freedBytes: 0, failures: [], alreadyAbsentCount: 1)) { return missing }"),
    "retry": ("retryInterrupted: Bool = true", "retryInterrupted: Bool = false"),
    "retry-bound": ("retryInterrupted: false, revalidate: revalidate", "retryInterrupted: true, revalidate: revalidate"),
    "device": ("current[.systemNumber] as? NSNumber == retryIdentity.device", "true"),
    "inode": ("current[.systemFileNumber] as? NSNumber == retryIdentity.inode", "true"),
    "creation": ("current[.creationDate] as? Date == retryIdentity.created", "true"),
    "resolved-path": ("SystemMonitorPathSafety.standardizedPath(standardized) == retryIdentity.path", "true"),
    "original-identity": ("retryIdentity: (device, inode, created, resolvedPath, error)", "retryIdentity: nil"),
    "late-cancellation": ("            guard !Task.isCancelled else { return fileFailure(retryIdentity.error) }\n", ""),
    "candidate-absence": ("               let missing = missingItemResult(at: candidate.url.standardizedFileURL, fileManager: fileManager)", "               let missing = Optional<DiskCleanupResult>.none"),
    "revalidation": ("               revalidate()", "               true"),
    "revalidate-default": ("revalidate: () -> Bool = { true }", "revalidate: () -> Bool = { false }"),
    "session-refresh": ("sessionWorkspaces: AISessionWorkspaceCleanup(fileManager: fileManager, checking: [standardized])", "sessionWorkspaces: sessionWorkspaces"),
    "permission": ("            guard !isPermissionDenied(error) else { return fileFailure(error) }\n", ""),
    "metadata-permission": ("!isPermissionDenied(error as NSError),", "true,"),
    "cancellation": ("retryInterrupted, !Task.isCancelled", "retryInterrupted"),
    "absence-count": ("alreadyAbsent += result.alreadyAbsentCount", "alreadyAbsent += 0"),
}
ablation = sys.argv[3]
if ablation != "none":
    before, after = mutations[ablation]
    if ablation == "candidate-absence":
        assert before in candidates
        candidates = candidates.replace(before, after)
    elif ablation == "absence-count":
        assert before in urls
        urls = urls.replace(before, after)
    else:
        assert before in trash, f"Missing ablation target: {ablation}"
        trash = trash.replace(before, after)
(temporary / "Cleanup.swift").write_text(helper + files + paths + models + "enum SystemDiskCleanup {\n" + sizes + protection + urls + candidates + trash + helpers + "}\n")
(temporary / "RecoveryHarness.swift").write_text(r'''
import Darwin
import Foundation

final class IsolatedTrashFileManager: FileManager, @unchecked Sendable {
    let root: URL
    var errors: [String: [NSError]] = [:]
    var attributeErrors: [String: NSError] = [:]
    var negativeExistence: Set<String> = []
    var alteredIdentity: [String: [FileAttributeKey: Any]] = [:]
    var beforeTrash: ((URL) throws -> Void)?
    var attempted: [URL] = []
    init(root: URL) { self.root = root; super.init() }
    override var homeDirectoryForCurrentUser: URL { root }
    override var temporaryDirectory: URL { root.appendingPathComponent("Temporary") }
    override func fileExists(atPath path: String) -> Bool {
        !negativeExistence.contains(path) && super.fileExists(atPath: path)
    }
    override func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        if let error = attributeErrors[path] { throw error }
        var attributes = try super.attributesOfItem(atPath: path)
        if let overrides = alteredIdentity[path] { attributes.merge(overrides) { _, changed in changed } }
        return attributes
    }
    override func trashItem(at url: URL, resultingItemURL: AutoreleasingUnsafeMutablePointer<NSURL?>?) throws {
        guard url.path.hasPrefix(root.path + "/") else { fatalError("Fixture must not move real user data") }
        attempted.append(url)
        try beforeTrash?(url)
        if var pending = errors[url.path], !pending.isEmpty {
            let error = pending.removeFirst()
            errors[url.path] = pending
            throw error
        }
        let trash = root.appendingPathComponent("FixtureTrash")
        try createDirectory(at: trash, withIntermediateDirectories: true)
        let destination = trash.appendingPathComponent(UUID().uuidString)
        try moveItem(at: url, to: destination)
        resultingItemURL?.pointee = destination as NSURL
    }
}

@main struct RecoveryHarness {
    static func main() async throws {
        var checks = 0
        var failures = 0
        func expect(_ condition: Bool, _ name: String) {
            checks += 1
            if !condition { print("FAIL: \(name)"); failures += 1 }
        }
        let root = URL(fileURLWithPath: CommandLine.arguments[0]).deletingLastPathComponent().appendingPathComponent("zisla-recovery-\(UUID().uuidString)").resolvingSymlinksInPath()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = IsolatedTrashFileManager(root: root)
        let manager = DefaultSystemMonitorFileManager(fileManager: files)
        let caches = root.appendingPathComponent("Caches")
        try files.createDirectory(at: caches, withIntermediateDirectories: true)
        func file(_ name: String) throws -> URL {
            let url = caches.appendingPathComponent(name)
            try Data("fixture payload".utf8).write(to: url)
            return url
        }
        func clean(_ urls: [URL]) -> DiskCleanupResult {
            SystemDiskCleanup.trashSelected(urls: urls, fileManager: manager, sizeProvider: { _ in 100 })
        }
        let repeated = try file("repeated")
        let first = clean([repeated])
        let second = clean([repeated])
        expect(first.successCount == 1 && first.freedBytes == 100, "initial isolated trash moves the item")
        expect(second.successCount == 0 && second.freedBytes == 0 && second.failures.isEmpty, "repeat cleanup: absent item is not a deletion failure")
        expect(second.alreadyAbsentCount == 1, "repeat cleanup explicitly counts an absent path")
        let parent = caches.appendingPathComponent("parent")
        try files.createDirectory(at: parent, withIntermediateDirectories: true)
        let child = parent.appendingPathComponent("child")
        try Data("fixture child".utf8).write(to: child)
        let overlapping = clean([parent, child])
        expect(overlapping.successCount == 1 && overlapping.failures.isEmpty, "parent move satisfies stale child without a second deletion")
        expect(overlapping.alreadyAbsentCount == 1 && overlapping.freedBytes == 100, "parent-child cleanup does not double count freed bytes")
        let renamed = try file("renamed")
        let destination = caches.appendingPathComponent("new-name")
        try files.moveItem(at: renamed, to: destination)
        let renameResult = clean([renamed])
        expect(renameResult.failures.isEmpty && renameResult.successCount == 0, "stale renamed path is absent")
        expect(files.fileExists(atPath: destination.path), "cleanup must not follow a renamed file")
        expect(renameResult.alreadyAbsentCount == 1, "renamed old path is explicitly counted as absent")
        for (name, error) in [("interrupt", NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))),
                              ("wrapped-interrupt", NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                                                           userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]))] {
            let interrupted = try file(name)
            files.errors[interrupted.path] = [error]
            let result = clean([interrupted])
            expect(result.successCount == 1 && result.failures.isEmpty, "\(name): retry once and actually move the item")
            expect(files.attempted.filter { $0 == interrupted }.count == 2, "\(name): bounded retry")
        }
        let vanished = try file("vanished-during-trash")
        files.beforeTrash = { url in
            if url == vanished {
                try files.removeItem(at: url)
                throw NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))
            }
        }
        let vanishedResult = clean([vanished])
        expect(vanishedResult.failures.isEmpty && vanishedResult.freedBytes == 0, "source disappearing during trash does not invent freed bytes")
        expect(vanishedResult.alreadyAbsentCount == 1, "disappearance during trash is counted")
        files.beforeTrash = nil
        let denied = try file("denied")
        let other = try file("other")
        files.errors[denied.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))]
        let partial = clean([denied, other])
        expect(partial.successCount == 1 && partial.failures.count == 1 && partial.failures[0].isPermissionDenied, "a real denial does not stop the next item")
        expect(files.fileExists(atPath: denied.path), "permission failure preserves the item")
        let unavailable = try file("unavailable")
        files.negativeExistence.insert(unavailable.path)
        files.attributeErrors[unavailable.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))
        let unavailableResult = clean([unavailable])
        expect(unavailableResult.failures.first?.isPermissionDenied == true, "false fileExists must not hide a metadata permission failure")
        expect(unavailableResult.alreadyAbsentCount == 0, "metadata denial is not absence")
        let wrappedMetadata = caches.appendingPathComponent("wrapped-metadata-denial")
        files.attributeErrors[wrappedMetadata.path] = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT))])
        let wrappedMetadataResult = clean([wrappedMetadata])
        expect(wrappedMetadataResult.failures.first?.isPermissionDenied == true && wrappedMetadataResult.alreadyAbsentCount == 0,
               "metadata permission denial overrides nested ENOENT")
        let falseNegative = try file("false-negative")
        files.negativeExistence.insert(falseNegative.path)
        let falseNegativeResult = clean([falseNegative])
        expect(falseNegativeResult.successCount == 1, "an existing item confirmed by metadata can still be trashed")
        let continuous = try file("continuous-interrupt")
        files.errors[continuous.path] = Array(repeating: NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR)), count: 3)
        let exhausted = clean([continuous])
        expect(exhausted.failures.count == 1 && exhausted.successCount == 0, "persistent EINTR remains a failure")
        expect(files.attempted.filter { $0 == continuous }.count == 2 && files.fileExists(atPath: continuous.path), "retry budget is one and preserves the failed source")
        for key in [FileAttributeKey.systemNumber, .systemFileNumber, .creationDate] {
            let changed = try file("identity-\(key.rawValue)")
            let original = try files.attributesOfItem(atPath: changed.path)
            files.errors[changed.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
            files.beforeTrash = { url in
                if url == changed {
                    if key == .creationDate { files.alteredIdentity[url.path] = [key: Date(timeIntervalSince1970: 0)] }
                    else { files.alteredIdentity[url.path] = [key: NSNumber(value: (original[key] as! NSNumber).uint64Value + 1)] }
                }
            }
            let changedResult = clean([changed])
            expect(changedResult.failures.count == 1 && changedResult.successCount == 0, "\(key.rawValue) change blocks retry")
            expect(files.attempted.filter { $0 == changed }.count == 1 && files.fileExists(atPath: changed.path), "\(key.rawValue) change preserves the replacement")
        }
        files.beforeTrash = nil
        let revoked = try file("revalidation")
        files.errors[revoked.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        let revokedResult = SystemDiskCleanup.fixtureRetry(revoked, fileManager: manager, revalidate: { false })
        expect(revokedResult.failures.count == 1 && files.attempted.filter { $0 == revoked }.count == 1, "changed candidate eligibility blocks retry")
        let replacedDuringValidation = try file("replaced-during-validation")
        let preservedOriginal = root.appendingPathComponent("preserved-original")
        files.errors[replacedDuringValidation.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        let replacementResult = SystemDiskCleanup.fixtureRetry(replacedDuringValidation, fileManager: manager, revalidate: {
            try! files.moveItem(at: replacedDuringValidation, to: preservedOriginal)
            try! Data("replacement must stay".utf8).write(to: replacedDuringValidation)
            return true
        })
        expect(replacementResult.successCount == 0 && replacementResult.failures.count == 1, "replacement inside revalidate cannot acquire a new retry identity")
        expect(files.attempted.filter { $0 == replacedDuringValidation }.count == 1 &&
               (try? Data(contentsOf: replacedDuringValidation)) == Data("replacement must stay".utf8), "replacement after identity check remains intact")
        let cancelledDuringValidation = try file("cancelled-during-validation")
        let validationError = NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))
        files.errors[cancelledDuringValidation.path] = [validationError]
        let validationTask = Task {
            SystemDiskCleanup.fixtureRetry(cancelledDuringValidation, fileManager: manager, revalidate: {
                withUnsafeCurrentTask { $0?.cancel() }
                return true
            })
        }
        let validationResult = await validationTask.value
        expect(validationTask.isCancelled && validationResult.successCount == 0 &&
               validationResult.failures.map(\.message) == [validationError.localizedDescription], "cancellation inside revalidate returns the original error")
        expect(files.attempted.filter { $0 == cancelledDuringValidation }.count == 1 && files.fileExists(atPath: cancelledDuringValidation.path),
               "cancellation inside revalidate preserves the source without a second move")
        let session = try file("new-retained-session")
        files.errors[session.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        let marker = root.appendingPathComponent("deny-retry")
        files.beforeTrash = { url in if url == session { try Data("fixture marker".utf8).write(to: marker) } }
        let sessionResult = clean([session])
        expect(sessionResult.failures.count == 1 && files.attempted.filter { $0 == session }.count == 1, "fresh session protection blocks retry")
        try files.removeItem(at: marker)
        files.beforeTrash = nil
        let workspace = root.appendingPathComponent(".codex/tasks/empty")
        try files.createDirectory(at: workspace, withIntermediateDirectories: true)
        expect(AIAgentArtifactCleanup(fileManager: manager).canTrash(workspace) == true, "empty fixture task is initially eligible")
        files.errors[workspace.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        let liveState = workspace.appendingPathComponent(".state")
        files.beforeTrash = { url in if url == workspace { try Data("retained task".utf8).write(to: liveState) } }
        let workspaceResult = SystemDiskCleanup.trashSelected(urls: [workspace], fileManager: manager, allowedRoots: [root], sizeProvider: { _ in 100 })
        expect(workspaceResult.failures.count == 1 && files.attempted.filter { $0 == workspace }.count == 1, "actual artifact validation rejects task content created during EINTR")
        expect((try? Data(contentsOf: liveState)) == Data("retained task".utf8), "new task state remains intact")
        files.beforeTrash = nil
        try files.removeItem(at: workspace)
        let missingTask = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(url: workspace, kind: .temporaryFiles, byteSize: 100, displayName: "stale task")], fileManager: manager)
        expect(missingTask.alreadyAbsentCount == 1 && missingTask.failures.isEmpty, "missing task is classified before dynamic artifact rejection")
        let missingApp = root.appendingPathComponent("Applications/Missing.app")
        let missingInstallation = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(url: missingApp, kind: .applicationResidual, byteSize: 100, displayName: "stale app")], fileManager: manager)
        expect(missingInstallation.alreadyAbsentCount == 1 && missingInstallation.failures.isEmpty, "missing app is classified before installation rescan rejection")
        files.attributeErrors[workspace.path] = NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES))
        let deniedTask = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(url: workspace, kind: .temporaryFiles, byteSize: 100, displayName: "unreadable task")], fileManager: manager)
        expect(deniedTask.alreadyAbsentCount == 0 && deniedTask.failures.first?.isPermissionDenied == true, "dynamic task rejection cannot hide metadata permission denial")
        for code in [EACCES, EPERM, ENOSPC, EIO, EBUSY, EEXIST, ENOENT] {
            let retained = try file("error-\(code)")
            files.errors[retained.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(code))]
            let retainedResult = clean([retained])
            expect(retainedResult.failures.count == 1 && retainedResult.alreadyAbsentCount == 0, "errno \(code) remains an explicit failure when the source exists")
            expect(files.attempted.filter { $0 == retained }.count == 1 && files.fileExists(atPath: retained.path), "errno \(code) is not retried")
        }
        let wrappedDenial = try file("wrapped-denial")
        files.errors[wrappedDenial.path] = [NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
            userInfo: [NSUnderlyingErrorKey: NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))])]
        let wrappedResult = clean([wrappedDenial])
        expect(wrappedResult.failures.first?.isPermissionDenied == true && files.attempted.filter { $0 == wrappedDenial }.count == 1, "outer permission denial overrides nested EINTR")
        let cancelled = try file("cancelled")
        files.errors[cancelled.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        files.beforeTrash = { url in if url == cancelled { withUnsafeCurrentTask { $0?.cancel() } } }
        let cancelledTask = Task { SystemDiskCleanup.trashSelected(urls: [cancelled], fileManager: manager, sizeProvider: { _ in 100 }) }
        let cancelledResult = await cancelledTask.value
        expect(cancelledTask.isCancelled && cancelledResult.failures.count == 1, "cancellation keeps the interrupted move as an explicit failure")
        expect(files.attempted.filter { $0 == cancelled }.count == 1 && files.fileExists(atPath: cancelled.path), "cancellation does not retry or delete the source")
        files.beforeTrash = nil
        let outside = root.appendingPathComponent("outside")
        try Data("outside fixture".utf8).write(to: outside)
        let boundary = clean([outside])
        expect(boundary.failures.count == 1 && files.fileExists(atPath: outside.path), "allowed roots remain unchanged")
        let outsideMissing = clean([root.appendingPathComponent("outside-missing")])
        expect(outsideMissing.failures.count == 1 && outsideMissing.alreadyAbsentCount == 0, "missing path outside allowed roots is rejected before absence detection")
        let invalid = clean([URL(string: "https://invalid.example/fixture")!])
        expect(invalid.failures.count == 1 && invalid.alreadyAbsentCount == 0, "non-file URL is rejected before absence detection")
        let invalidCandidate = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(url: root.appendingPathComponent("outside-missing"), kind: .appCache, byteSize: 100, displayName: "outside")], fileManager: manager)
        expect(invalidCandidate.failures.count == 1 && invalidCandidate.alreadyAbsentCount == 0, "candidate outside allowed roots stays invalid even when missing")
        let redirected = try file("redirected")
        let relocatedCaches = root.appendingPathComponent("RelocatedCaches")
        files.errors[redirected.path] = [NSError(domain: NSPOSIXErrorDomain, code: Int(EINTR))]
        files.beforeTrash = { url in
            if url == redirected {
                try files.moveItem(at: caches, to: relocatedCaches)
                try files.createSymbolicLink(at: caches, withDestinationURL: relocatedCaches)
            }
        }
        let redirectedResult = clean([redirected])
        expect(redirectedResult.failures.count == 1 && files.attempted.filter { $0 == redirected }.count == 1, "a migrated parent or new symlink cannot redirect retry")
        expect(files.fileExists(atPath: relocatedCaches.appendingPathComponent(redirected.lastPathComponent).path), "migrated file remains intact")
        print("Cleanup recovery: \(checks) checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
''')
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$TEST_ROOT/ModuleCache" \
    "$TEST_ROOT/Cleanup.swift" "$ROOT/Sources/ZislaKit/AIAgentArtifactCleanup.swift" "$TEST_ROOT/RecoveryHarness.swift" -o "$TEST_ROOT/recovery-tests"
"$TEST_ROOT/recovery-tests"
