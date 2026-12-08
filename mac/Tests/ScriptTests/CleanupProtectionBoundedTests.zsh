#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-cleanup-protection.XXXXXX")"
trap '[[ -d "$TEST_ROOT" ]] && find "$TEST_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEST_ROOT" "${1:-none}" <<'PYTHON'
from pathlib import Path
import re
import sys

root, temporary = map(Path, sys.argv[1:3])
source = (root / "Sources/ZislaKit/SystemMonitorService.swift").read_text()
def section(start, end):
    return source[source.index(start):source.index(end)]

files = section("public protocol SystemMonitorFileManaging", "// MARK: - Pure helpers")
paths = section("public enum SystemMonitorPathSafety", "// MARK: - Sampling core")
sizes = section("    public static func allocatedByteSize", "    private static let maximumConcurrentScanWorkers")
roots = section("    public static func allowedScanRoots", "    public static func allocatedByteSize")
orchestration = section("    private static let maximumConcurrentScanWorkers", "    private static func scanApplicationCaches")
application_caches = section("    private static func scanApplicationCaches", "    private static func cleanupItemIsProtected")
file_types = section("    private static func isSymbolicLink", "    /// Moves selected URLs to the Trash;")
scan = section("    /// Directory scan: list direct children of known root directories (safe candidates).", "    private static func scanBrowserCaches")
trash = section("    /// Moves selected URLs to the Trash;", "    private static func candidatePathIsEligibleForTrash")
protection = section("    private static func cleanupItemIsProtected", "    /// Directory scan: list direct children of known root directories (safe candidates).") if "    private static func cleanupItemIsProtected" in source else ""
mock = (root / "Tests/ZislaKitTests/SystemMonitorServiceTests.swift").read_text()
mock = mock[mock.index("final class MockFileManager"):mock.index("private final class CleanupScanProgressCapture")]
models = (root / "Sources/ZislaKit/DiskCleanupModels.swift").read_text().replace("import ZislaCore\n", "")
tests = (root / "Tests/ZislaKitTests/SystemCleanupProtectionBoundedTests.swift").read_text()
names = re.findall(r"    @Test\n    func (\w+)\(\) throws", tests)
tests = tests.replace("import Testing\n", "").replace("@testable import ZislaKit\n", "").replace("    @Test\n", "").replace("#expect(", "try expect(")
helpers = r'''
import CryptoKit
import Darwin
import Foundation
enum AppLocalization {
    static func text(_ key: String, _ arguments: CVarArg...) -> String { key }
}
struct AISessionWorkspaceCleanup {
    struct Root { let url: URL }
    var roots: [Root] { [] }
    init(fileManager: SystemMonitorFileManaging, referenceDate: Date = Date(), checking: [URL]? = nil) {}
    func candidates() -> [DiskCleanupCandidate] { [] }
    func filterCandidates(_ candidates: [DiskCleanupCandidate]) -> [DiskCleanupCandidate] { candidates }
    func canTrash(_ url: URL, wholeWorkspaceOnly: Bool = false) -> Bool { true }
}
struct AIAgentArtifactCleanup {
    init(fileManager: SystemMonitorFileManaging, referenceDate: Date = Date()) {}
    func candidates() -> [DiskCleanupCandidate] { [] }
    func canTrash(_ url: URL) -> Bool? { nil }
}
struct ApplicationInstallationCleanup {
    init(fileManager: SystemMonitorFileManaging) {}
    func candidates() -> [DiskCleanupCandidate] { [] }
}
struct FixtureFailure: Error {}
func expect(_ condition: @autoclosure () throws -> Bool, file: StaticString = #filePath, line: UInt = #line) throws {
    guard try condition() else { print("FAIL: \(file):\(line)"); throw FixtureFailure() }
}
'''
stubs = r'''
    static func readOnlyCommand(executable: String, arguments: [String]) -> String? { nil }
    static func scanBrowserCaches(fileManager: SystemMonitorFileManaging) -> [DiskCleanupCandidate] { [] }
    static func scanUserFileCandidates(fileManager: SystemMonitorFileManaging, kinds: Set<DiskCleanupKind>, options: DiskCleanupScanOptions) -> [DiskCleanupCandidate] { [] }
    static func scanUnfinishedDownloads(fileManager: SystemMonitorFileManaging, options: DiskCleanupScanOptions) -> [DiskCleanupCandidate] { [] }
    static func scanProjectBuildArtifacts(fileManager: SystemMonitorFileManaging) -> [DiskCleanupCandidate] { [] }
    static func scanApplicationResiduals(fileManager: SystemMonitorFileManaging) -> [DiskCleanupCandidate] { [] }
    static func scanLanguagePacks(fileManager: SystemMonitorFileManaging) -> [DiskCleanupCandidate] { [] }
    static func runningProcessNames(fileManager: SystemMonitorFileManaging) -> Set<String> { [] }
    static func installedBundleIdentifiers(fileManager: SystemMonitorFileManaging, home: URL) -> Set<String> { [] }
    static func candidatePathIsEligibleForTrash(_ candidate: DiskCleanupCandidate, fileManager: SystemMonitorFileManaging, installedResidualOwners: Set<String>) -> Bool { true }
'''
mutations = {
    "scan": ("(try? cleanupItemIsProtected(at: child, fileManager: fileManager, ancestorCache: &ancestorCache)) == false", "true"),
    "unknown": (") == false", ") != true"),
    "ancestor-link": ("if metadata.isSpecialFile", "if current == url.standardizedFileURL && metadata.isSpecialFile"),
    "cache-preflight": ("(try? cleanupItemIsProtected(at: cacheURL, fileManager: fileManager, ancestorCache: &ancestorCache)) == false", "true"),
    "container-preflight": ("(try? cleanupItemIsProtected(at: root.url, fileManager: fileManager, ancestorCache: &ancestorCache)) == false", "true"),
    "trash": ("if try cleanupItemIsProtected(at: standardized, fileManager: fileManager, ancestorCache: &ancestorCache)", "if false"),
    "flags": ("metadata.flags & flags != 0", "false"),
    "special": ("metadata.isSpecialFile", "false"),
    "owner": ("owner != geteuid()", "false"),
    "directory-access": ("if metadata.isInaccessibleDirectory", "if false"),
    "ancestors": ("current = current.deletingLastPathComponent()", "break"),
    "retry": ("if try cleanupItemIsProtected(at: standardized, fileManager: fileManager, ancestorCache: &ancestorCache)", "if try retryIdentity == nil && cleanupItemIsProtected(at: standardized, fileManager: fileManager, ancestorCache: &ancestorCache)"),
    "boundaries": ("isBoundary ? protectedFlags & ~UInt32(SF_NOUNLINK) : protectedFlags", "protectedFlags"),
    "boundary-immutable": ("let flags = isBoundary ? protectedFlags & ~UInt32(SF_NOUNLINK) : protectedFlags", "let flags = isBoundary ? UInt32(0) : protectedFlags"),
    "cache": ("let cached = ancestorCache[current.path]", "let cached = Optional<Bool>.none"),
}
body = roots + sizes + orchestration + application_caches + protection + scan + file_types + trash
if sys.argv[3] != "none":
    before, after = mutations[sys.argv[3]]
    assert before in body, sys.argv[3]
    body = body.replace(before, after)
(temporary / "Cleanup.swift").write_text(helpers + files + paths + models + mock + "enum SystemDiskCleanup {\n" + body + stubs + "}\n")
calls = "\n".join(f'do {{ try suite.{name}(); print("PASS: {name}") }} catch {{ failures += 1; print("FAIL: {name}: \\(error)") }}' for name in names)
(temporary / "Harness.swift").write_text(tests + '\n@main struct Harness { static func main() {\nlet suite = SystemCleanupProtectionBoundedTests()\nvar failures = 0\n' + calls + f'\nprint("Cleanup protection: {len(names)} cases, \\(failures) failures")\nexit(failures == 0 ? 0 : 1)\n}}\n}}\n')
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$TEST_ROOT/ModuleCache" \
    "$TEST_ROOT/Cleanup.swift" "$TEST_ROOT/Harness.swift" -o "$TEST_ROOT/protection-tests"
"$TEST_ROOT/protection-tests"
