#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TERMINATION_SOURCE="${1:-$ROOT/Sources/ZislaKit/ApplicationTermination.swift}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-application-termination-tests.XXXXXX")"
trap '[[ -d "$TEMPORARY_ROOT" ]] && find "$TEMPORARY_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEMPORARY_ROOT" "$TERMINATION_SOURCE" <<'PYTHON'
from pathlib import Path
import subprocess
import sys
import textwrap
import re

root, temporary, termination_source = map(Path, sys.argv[1:])
source = root / "Sources/ZislaKit/ApplicationTermination.swift"
output = temporary / "TerminationHarness.swift"
harness = r'''
import AppKit
import Foundation

@MainActor
final class TerminationHarness: NSObject, NSApplicationDelegate {
    private let scenario: String
    private var attempts = 0
    private var flushes = 0
    private var activeFlushes = 0
    private var maxActiveFlushes = 0
    private var editorSaves = 0
    private var editorCleanups = 0

    init(scenario: String) { self.scenario = scenario }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        attempts += 1
        let reply: NSApplication.TerminateReply
        if scenario == "user-cancel", attempts == 1 {
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(15))
                ApplicationTermination.reply(toApplicationShouldTerminate: sender, shouldTerminate: false)
                try? await Task.sleep(for: .milliseconds(60))
                ApplicationTermination.request()
            }
            reply = .terminateLater
        } else if scenario == "cancel-retry", attempts == 1 {
            flushAndReply(sender, succeeds: false)
            reply = .terminateLater
        } else if scenario == "editor-deferred" {
            if attempts == 1 {
                Task { @MainActor in
                    editorSaves += 1
                    try? await Task.sleep(for: .milliseconds(15))
                    editorCleanups += 1
                    let succeeds = await flush()
                    ApplicationTermination.reply(toApplicationShouldTerminate: sender, shouldTerminate: succeeds)
                }
                reply = .terminateLater
            } else {
                reply = .terminateCancel
            }
        } else {
            flushAndReply(sender, succeeds: true)
            reply = .terminateLater
        }
        ApplicationTermination.receivedTerminationReply(reply)
        return reply
    }

    private func flushAndReply(_ application: NSApplication, succeeds: Bool) {
        Task { @MainActor in
            let persisted = await flush() && succeeds
            ApplicationTermination.reply(toApplicationShouldTerminate: application, shouldTerminate: persisted)
            if scenario == "cancel-retry", !persisted {
                try? await Task.sleep(for: .milliseconds(60))
                ApplicationTermination.request()
                ApplicationTermination.request()
            }
        }
    }

    private func flush() async -> Bool {
        activeFlushes += 1
        maxActiveFlushes = max(maxActiveFlushes, activeFlushes)
        flushes += 1
        try? await Task.sleep(for: .milliseconds(15))
        activeFlushes -= 1
        return scenario != "cancel-retry" || flushes > 1
    }

    func applicationWillTerminate(_ notification: Notification) {
        let expectedAttempts = ["cancel-retry", "user-cancel"].contains(scenario) ? 2 : 1
        let valid = attempts == expectedAttempts && maxActiveFlushes == 1
            && flushes == (scenario == "user-cancel" ? 1 : expectedAttempts)
            && (scenario != "editor-deferred" || editorSaves == 1 && editorCleanups == 1)
        guard valid else {
            print("FAIL scenario=\(scenario) attempts=\(attempts) flushes=\(flushes) active=\(maxActiveFlushes) saves=\(editorSaves) cleanups=\(editorCleanups)")
            exit(1)
        }
        print("PASS scenario=\(scenario) attempts=\(attempts) flushes=\(flushes) active=\(maxActiveFlushes) saves=\(editorSaves) cleanups=\(editorCleanups)")
    }

    func request(_ application: NSApplication) {
        switch scenario {
        case "system-termination":
            application.terminate(nil)
        case "duplicate":
            ApplicationTermination.request()
            ApplicationTermination.request()
            ApplicationTermination.request()
        default:
            ApplicationTermination.request()
        }
    }
}

@main
struct TerminationHarnessMain {
    @MainActor static func main() {
        let scenario = CommandLine.arguments[1]
        if scenario.hasPrefix("production-") {
            let application = ZislaApplication.shared
            let delegate = ProductionTerminationHarness(scenario: scenario, file: URL(fileURLWithPath: CommandLine.arguments[2]))
            application.delegate = delegate
            application.setActivationPolicy(.prohibited)
            DispatchQueue.main.async { MainActor.assumeIsolated { delegate.request(application) } }
            withExtendedLifetime(delegate) { application.run() }
            return
        }
        let application = ZislaApplication.shared
        let delegate = TerminationHarness(scenario: scenario)
        application.delegate = delegate
        application.setActivationPolicy(.prohibited)
        DispatchQueue.main.async {
            MainActor.assumeIsolated { delegate.request(application) }
        }
        withExtendedLifetime(delegate) { application.run() }
    }
}
'''
checks = {
    root / "Sources/Zisla/SettingsNavigation.swift": ["ApplicationTermination.request()"],
    root / "Sources/Zisla/ZislaApp.swift": ["ZislaApplication.shared", "ApplicationTermination.request()", "ApplicationTermination.receivedTerminationReply(reply)"],
    root / "Sources/KeyboardKit/MenuBarView.swift": ["ApplicationTermination.request()"],
    root / "Sources/KeyboardKit/KeyboardAppModel.swift": ["ApplicationTermination.reply(toApplicationShouldTerminate: application, shouldTerminate: persisted)"],
    root / "Sources/KeyboardKit/SoundPackEditorWindowController.swift": ["ApplicationTermination.reply(toApplicationShouldTerminate: application, shouldTerminate: cleaned)"],
}
for path, expected in checks.items():
    actual = path.read_text()
    for snippet in expected:
        if snippet not in actual:
            raise SystemExit(f"Missing production termination integration: {path}: {snippet}")
for path in checks:
    if "application.reply(toApplicationShouldTerminate:" in path.read_text() and path != source:
        raise SystemExit(f"Unwrapped termination reply remains in {path}")
swift_sources = list((root / "Sources").rglob("*.swift"))
direct_termination_calls = [
    path for path in swift_sources
    if "NSApp.terminate(" in path.read_text() or "NSApplication.shared.terminate(" in path.read_text()
]
if direct_termination_calls != [source]:
    raise SystemExit(f"App termination must use the shared entry point: {direct_termination_calls}")
direct_replies = [
    path for path in swift_sources
    if any(
        ".reply(toApplicationShouldTerminate:" in line and "ApplicationTermination.reply" not in line
        for line in path.read_text().splitlines()
    )
]
if direct_replies != [source]:
    raise SystemExit(f"Termination replies must use the shared wrapper: {direct_replies}")
def method(path, name):
    match = re.search(r"(?ms)^    (?:private )?func " + name + r"\(.*?^    }", path.read_text())
    if not match:
        raise SystemExit(f"Missing production method: {path}: {name}")
    return match.group().replace("private func beginStatsTermination", "func beginStatsTermination")

keyboard_source = root / "Sources/KeyboardKit/KeyboardAppModel.swift"
keyboard_methods = "\n".join(method(keyboard_source, name) for name in (
    "applicationShouldTerminate", "flushTypingStatsBeforeTermination", "beginStatsTermination"))
delegate_method = method(root / "Sources/Zisla/ZislaApp.swift", "applicationShouldTerminate")
production = r'''
@MainActor
final class TypingStatsProbe {
    let file: URL
    var flushes = 0
    var failsFirstWrite = false
    init(file: URL) { self.file = file }
    func flushPending() async -> Bool {
        flushes += 1
        await Task.yield()
        if failsFirstWrite && flushes == 1 { return false }
        do { try Data("7".utf8).write(to: file); return true }
        catch { return false }
    }
}
@MainActor
final class EditorProbe {
    func applicationShouldTerminate(_ application: NSApplication) -> NSApplication.TerminateReply { .terminateNow }
}
@MainActor
final class KeyboardAppModel {
    let typingStats: TypingStatsProbe
    var onBeforeTermination: (@MainActor () async -> Bool)?
    var soundPackEditorWindowController: EditorProbe?
    var isPreparingStatsTermination = false
    var monitorRestarts = 0
    init(file: URL) { typingStats = TypingStatsProbe(file: file) }
    func stopPermissionPolling() {}
    func stopKeyboardMonitor() {}
    func startKeyboardMonitor() { monitorRestarts += 1 }
__KEYBOARD_METHODS__
}
@MainActor
final class RunningModelProbe {
    let keyboardSound: KeyboardAppModel
    init(file: URL) { keyboardSound = KeyboardAppModel(file: file) }
}
@MainActor
final class RecordingProbe {
    var rejectsQuit = false
    var attempts = 0
    func prepareToTerminate() -> Bool { attempts += 1; return !rejectsQuit }
}
@MainActor
final class ProductionTerminationHarness: NSObject, NSApplicationDelegate {
    let runningModel: RunningModelProbe?
    let screenRecordingController: RecordingProbe? = RecordingProbe()
    let scenario: String
    var hostFlushes = 0
    var hostPersisted = false
    init(scenario: String, file: URL) {
        self.scenario = scenario
        runningModel = RunningModelProbe(file: file)
        super.init()
        let keyboard = runningModel!.keyboardSound
        keyboard.typingStats.failsFirstWrite = scenario == "production-write-retry"
        keyboard.onBeforeTermination = { [self] in
            require((try? String(contentsOf: file, encoding: .utf8)) == "7", "host flush ran before the final keystrokes were persisted")
            hostFlushes += 1
            await Task.yield()
            if scenario == "production-host-retry" && hostFlushes == 1 { return false }
            hostPersisted = true
            return true
        }
        screenRecordingController?.rejectsQuit = scenario == "production-recording-cancel"
    }
__DELEGATE_METHOD__
    func request(_ application: NSApplication) {
        application.terminate(nil)
        if scenario == "production-duplicate" { application.terminate(nil); application.terminate(nil) }
        if scenario.hasSuffix("retry") || scenario == "production-recording-cancel" {
            Task { @MainActor in
                let keyboard = runningModel!.keyboardSound
                while screenRecordingController!.attempts == 0 || keyboard.isPreparingStatsTermination {
                    await Task.yield()
                }
                await withCheckedContinuation { continuation in
                    RunLoop.main.perform(inModes: [.default]) { continuation.resume() }
                }
                require(!hostPersisted, "a rejected quit must keep the application alive")
                if scenario == "production-recording-cancel" {
                    require(keyboard.typingStats.flushes == 0, "recording must veto quit before statistics or host cleanup")
                    screenRecordingController?.rejectsQuit = false
                } else {
                    require(keyboard.monitorRestarts == 1, "a failed final flush must restore keyboard monitoring")
                }
                application.terminate(nil)
            }
        }
    }
    func applicationWillTerminate(_ notification: Notification) {
        let keyboard = runningModel!.keyboardSound
        let retries = scenario.hasSuffix("retry")
        require(keyboard.typingStats.flushes == (retries ? 2 : 1), "final statistics flush count changed")
        require(hostFlushes == (scenario == "production-host-retry" ? 2 : 1) && hostPersisted, "quit did not wait for the host aggregate flush")
        require((try? String(contentsOf: keyboard.typingStats.file, encoding: .utf8)) == "7", "quit lost the final keystrokes")
        print("PASS scenario=\(scenario) flushes=\(keyboard.typingStats.flushes) hostFlushes=\(hostFlushes) restarts=\(keyboard.monitorRestarts)")
    }
    func require(_ condition: Bool, _ message: String) {
        if !condition { print("FAIL scenario=\(scenario): \(message)"); exit(1) }
    }
}
'''.replace("__KEYBOARD_METHODS__", keyboard_methods).replace("__DELEGATE_METHOD__", delegate_method)
output.write_text(termination_source.read_text() + "\n" + production + "\n" + textwrap.dedent(harness))
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library "$TEMPORARY_ROOT/TerminationHarness.swift" \
  -module-cache-path "$TEMPORARY_ROOT/ModuleCache" \
  -o "$TEMPORARY_ROOT/termination-harness"

python3 - "$TEMPORARY_ROOT/termination-harness" <<'PYTHON'
import subprocess
import sys

binary = sys.argv[1]
for scenario in ("normal", "duplicate", "user-cancel", "cancel-retry", "editor-deferred", "system-termination",
                 "production-normal", "production-duplicate", "production-write-retry", "production-host-retry", "production-recording-cancel"):
    try:
        result = subprocess.run([binary, scenario, binary + "." + scenario + ".stats"], capture_output=True, text=True, timeout=5)
    except subprocess.TimeoutExpired:
        raise SystemExit(f"FAIL scenario={scenario}: quit did not complete within 5 seconds")
    expected = f"PASS scenario={scenario}"
    if result.returncode or expected not in result.stdout:
        raise SystemExit(f"{scenario} failed ({result.returncode}):\n{result.stdout}{result.stderr}")
    print(result.stdout.strip())
PYTHON
