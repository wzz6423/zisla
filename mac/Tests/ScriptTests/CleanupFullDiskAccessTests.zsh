#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEST_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-cleanup-permission-tests.XXXXXX")"
trap '[[ -d "$TEST_ROOT" ]] && find "$TEST_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEST_ROOT" "${1:-none}" <<'PYTHON'
from pathlib import Path
import sys

root, temporary = map(Path, sys.argv[1:3])
ablation = sys.argv[3]
controller = (root / "Sources/Zisla/ImmediateCleanupController.swift").read_text()
controller = controller.split("    static func cleanConfiguredItems(")[0] + "}\n"
controller = controller.replace("import ZislaCore\n", "").replace("import ZislaKit\n", "")
mutations = {
    "grant-guard": ("guard status == .denied || status == .notDetermined else { continue }", "if false { continue }"),
    "denied": ("status == .denied || status == .notDetermined", "status == .notDetermined"),
    "not-determined": ("status == .denied || status == .notDetermined", "status == .denied"),
    "cancellation": ("                    guard !Task.isCancelled else { onMessage(nil); return }\n", ""),
    "task-lifetime": ("            let outcome = await operation(settings)", "            let outcome = await operation(settings)\n            isRunning = false\n            task = nil"),
}
if ablation != "none":
    before, after = mutations[ablation]
    assert before in controller, f"Ablation target missing: {ablation}"
    controller = controller.replace(before, after, 1)
(temporary / "Controller.swift").write_text(controller)
(temporary / "Harness.swift").write_text(r'''
import Combine
import Foundation

enum OnboardingPermissionID: Hashable { case fullDiskAccess, automation }
enum OnboardingPermissionStatus: CaseIterable { case granted, denied, notDetermined, unknown, restricted, unavailable }
enum Policy { case never, sevenDays }
struct FeatureSettings {
    var systemMonitorEnabled = true
    var systemCleanupPolicy = Policy.sevenDays
    var trashCleanupPolicy = Policy.never
    var clipboardHistoryEnabled = false
    var clipboardHistoryCleanupPolicy = Policy.never
    var voiceRecordingCleanupPolicy = Policy.never
}
enum AppLocalization { static func text(_ key: String) -> String { key } }
@MainActor enum FullDiskAccess {
    static var current = OnboardingPermissionStatus.granted
    static var reads = 0
    static var reading: (() -> Void)?
    static func status() async -> OnboardingPermissionStatus {
        reads += 1
        reading?()
        return current
    }
}

@main struct Harness {
    @MainActor static func main() async {
        var checks = 0
        var failures = 0
        func expect(_ condition: Bool, _ name: String) {
            checks += 1
            if !condition { print("FAIL: \(name)"); failures += 1 }
        }
        for status in OnboardingPermissionStatus.allCases {
            FullDiskAccess.current = status
            FullDiskAccess.reads = 0
            var requests: [OnboardingPermissionID] = []
            let controller = ImmediateCleanupController(operation: { _ in
                .init(didSucceed: false, errors: ["fixture: permission denied"], permissions: [.fullDiskAccess])
            }, onMessage: { _ in }, requestPermission: { requests.append($0); return true })
            controller.start(settings: FeatureSettings())
            await controller.task?.value
            let expected: [OnboardingPermissionID] = status == .denied || status == .notDetermined ? [.fullDiskAccess] : []
            expect(requests == expected, "FDA \(status): expected \(expected), got \(requests)")
            expect(controller.errors == ["fixture: permission denied"], "FDA \(status): retain cleanup error")
            expect(!controller.isRunning && controller.task == nil, "FDA \(status): release task")
        }
        var requests: [OnboardingPermissionID] = []
        let controller = ImmediateCleanupController(operation: { _ in
            .init(didSucceed: false, errors: ["fixture error"], permissions: [.fullDiskAccess])
        }, onMessage: { _ in }, requestPermission: { requests.append($0); return true })
        for status in [OnboardingPermissionStatus.denied, .granted, .unknown, .denied] {
            FullDiskAccess.current = status
            controller.start(settings: FeatureSettings())
            await controller.task?.value
        }
        expect(requests == [.fullDiskAccess, .fullDiskAccess], "fresh grant/revocation decisions on repeated cleanup")
        requests = []
        FullDiskAccess.reads = 0
        let automation = ImmediateCleanupController(operation: { _ in
            .init(didSucceed: false, errors: ["automation denied"], permissions: [.automation])
        }, onMessage: { _ in }, requestPermission: { requests.append($0); return true })
        automation.start(settings: FeatureSettings())
        await automation.task?.value
        expect(requests == [.automation] && FullDiskAccess.reads == 0, "automation must not probe FDA")
        FullDiskAccess.current = .denied
        FullDiskAccess.reading = { controller.cancel() }
        requests = []
        controller.start(settings: FeatureSettings())
        await controller.task?.value
        expect(requests.isEmpty, "cancellation during permission check must not open settings")
        FullDiskAccess.reading = nil
        print("Cleanup FDA: \(checks) checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
''')
(temporary / "ProbeHarness.swift").write_text(r'''
import Darwin
import Foundation

public enum OnboardingPermissionStatus: Equatable, Sendable { case granted, denied, unknown, partiallyGranted }
enum OnboardingPermissionID { case fullDiskAccess, files, automation, systemAudio, other }

@main struct ProbeHarness {
    static func main() throws {
        var checks = 0
        var failures = 0
        func expect(_ condition: Bool, _ name: String) {
            checks += 1
            if !condition { print("FAIL: \(name)"); failures += 1 }
        }
        for native in [Int?(0), 1, 2, nil] {
            for probe in [OnboardingPermissionStatus.granted, .denied, .unknown] {
                let reader = SystemPermissionStatusReader(preflight: { _ in native }, fullDiskAccess: { probe })
                let expected: OnboardingPermissionStatus = native == 0 ? .granted : native == 1 ? .denied : probe
                expect(reader.read(.fullDiskAccess) == expected, "preflight \(String(describing: native)) / probe \(probe)")
            }
        }
        var closed: [Int32] = []
        let missing = SystemPermissionStatusReader.fullDiskAccessStatus(paths: [], openFile: { _, _ in
            fatalError("Empty paths must not open a file")
        }, closeFile: { closed.append($0) })
        expect(missing == .unknown && closed.isEmpty, "no available probe path stays unknown")
        for error in [ENOENT, EACCES, EPERM, EIO, EMFILE, ELOOP] {
            let state = SystemPermissionStatusReader.fullDiskAccessStatus(paths: ["/fake/permission-canary"],
                openFile: { _, _ in -1 }, errorCode: { error }, closeFile: { closed.append($0) })
            expect(state == (error == EACCES || error == EPERM ? .denied : .unknown), "errno \(error)")
        }
        expect(closed.isEmpty, "failed opens do not close unrelated descriptors")
        var attempted: [String] = []
        let state = SystemPermissionStatusReader.fullDiskAccessStatus(paths: ["/fake/missing", "/fake/present"],
            openFile: { path, flags in
                expect(flags == O_RDONLY | O_CLOEXEC | O_NOFOLLOW, "safe probe flags")
                attempted.append(path)
                return path == "/fake/present" ? 0 : -1
            }, errorCode: { ENOENT }, closeFile: { closed.append($0) })
        expect(state == .granted && closed == [0] && attempted == ["/fake/missing", "/fake/present"], "missing first probe falls back and closes fd zero")
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("zisla-probe-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let canary = directory.appendingPathComponent("canary")
        let data = Data("fixture only".utf8)
        try data.write(to: canary)
        expect(SystemPermissionStatusReader.fullDiskAccessStatus(paths: [canary.path]) == .granted, "isolated canary opens")
        expect(try Data(contentsOf: canary) == data, "canary content stays unchanged")
        let absent = directory.appendingPathComponent("absent")
        expect(SystemPermissionStatusReader.fullDiskAccessStatus(paths: [absent.path]) == .unknown, "missing isolated file stays unknown")
        expect(!FileManager.default.fileExists(atPath: absent.path), "probe does not create a missing file")
        let link = directory.appendingPathComponent("link")
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: canary)
        expect(SystemPermissionStatusReader.fullDiskAccessStatus(paths: [link.path]) == .unknown, "probe refuses symlink")
        expect(try Data(contentsOf: canary) == data, "symlink target stays unchanged")
        print("FDA probe: \(checks) checks, \(failures) failures")
        exit(failures == 0 ? 0 : 1)
    }
}
''')
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$TEST_ROOT/ModuleCache" \
    "$TEST_ROOT/Controller.swift" "$TEST_ROOT/Harness.swift" -o "$TEST_ROOT/cleanup-permission-tests"
"$TEST_ROOT/cleanup-permission-tests"
xcrun swiftc -swift-version 6 -parse-as-library -module-cache-path "$TEST_ROOT/ModuleCache" \
    "$ROOT/Sources/ZislaKit/SystemPermissionStatusReader.swift" "$TEST_ROOT/ProbeHarness.swift" -o "$TEST_ROOT/probe-tests"
"$TEST_ROOT/probe-tests"
