#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
TEMPORARY_ROOT="$(mktemp -d "${TMPDIR%/}/zisla-application-termination-tests.XXXXXX")"
trap '[[ -d "$TEMPORARY_ROOT" ]] && find "$TEMPORARY_ROOT" -depth -delete' EXIT

python3 - "$ROOT" "$TEMPORARY_ROOT" <<'PYTHON'
from pathlib import Path
import subprocess
import sys
import textwrap

root, temporary = map(Path, sys.argv[1:])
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
        let scenario = CommandLine.arguments.last!
        let application = NSApplication.shared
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
    root / "Sources/Zisla/ZislaApp.swift": ["ApplicationTermination.request()", "ApplicationTermination.receivedTerminationReply(reply)"],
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
output.write_text(source.read_text() + "\n" + textwrap.dedent(harness))
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library "$TEMPORARY_ROOT/TerminationHarness.swift" \
  -o "$TEMPORARY_ROOT/termination-harness"

python3 - "$TEMPORARY_ROOT/termination-harness" <<'PYTHON'
import subprocess
import sys

binary = sys.argv[1]
for scenario in ("normal", "duplicate", "user-cancel", "cancel-retry", "editor-deferred"):
    result = subprocess.run([binary, scenario], capture_output=True, text=True, timeout=5)
    expected = f"PASS scenario={scenario}"
    if result.returncode or expected not in result.stdout:
        raise SystemExit(f"{scenario} failed ({result.returncode}):\n{result.stdout}{result.stderr}")
    print(result.stdout.strip())
PYTHON
