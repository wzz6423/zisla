#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
SOURCE="${1:-$ROOT/Sources/ZislaKit/AIStateMonitor.swift}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-activity-autorelease.XXXXXX")"
trap 'rm -rf "$TEST_ROOT"' EXIT

cat > "$TEST_ROOT/Probe.swift" <<'SWIFT'
import Foundation

final class LifetimeCounter: @unchecked Sendable {
    var live = 0
    var peak = 0
    var largestLiveCount = 0
}

final class TemporaryObject: NSObject {
    let counter: LifetimeCounter
    init(_ counter: LifetimeCounter) {
        self.counter = counter
        counter.live += 1
        counter.peak = max(counter.peak, counter.live)
    }
    deinit { counter.live -= 1 }
}

enum FixtureError: Error { case unavailable }

final class Detector: @unchecked Sendable {
    let counter: LifetimeCounter
    let fails: Bool
    var activityFileURLs: [URL] { [URL(fileURLWithPath: "/fixture/session.jsonl")] }

    init(counter: LifetimeCounter, fails: Bool) {
        self.counter = counter
        self.fails = fails
    }

    func taskUpdates(changedFileURLs: Set<URL>?) throws -> [Int] {
        for _ in 0..<256 {
            _ = Unmanaged.passRetained(TemporaryObject(counter)).autorelease()
        }
        if fails { throw FixtureError.unavailable }
        return [42]
    }
}

struct ActivityDetection {
    let tasks: [Int]?
    let fileURLs: [URL]
}

struct CancellationFlag: Sendable {
    let isCancelled = false
}

enum ScanOutcome {
    case tasks([Int: ActivityDetection], usageChanged: Bool)
}

struct Dependencies: Sendable {
    let activityDetectors: [Detector]
    let cancellation = CancellationFlag()
}

func detectOutcome(_ dependencies: Dependencies) -> ScanOutcome {
    let detectorIndices = Set(dependencies.activityDetectors.indices)
    let changedFileURLs: Set<URL>? = nil
    let usageChanged = false
    var activities: [Int: ActivityDetection] = [:]
    PRODUCTION_LOOP
    return .tasks(activities, usageChanged: usageChanged)
}

func detect(_ dependencies: Dependencies) -> [Int: ActivityDetection] {
    switch detectOutcome(dependencies) {
    case let .tasks(activities, _):
        return activities
    }
}

@main
struct Probe {
    static func main() {
        let queue = DispatchQueue(label: "zisla.activity-lifetime.fixture", qos: .utility)
        let ready = DispatchSemaphore(value: 0)
        let done = DispatchSemaphore(value: 0)
        let counter = LifetimeCounter()
        let dependencies = Dependencies(activityDetectors: [
            Detector(counter: counter, fails: false),
            Detector(counter: counter, fails: true),
        ])
        queue.async { ready.wait() }
        for _ in 0..<1_000 {
            queue.async {
                precondition(detect(Dependencies(activityDetectors: [])).isEmpty)
                let result = detect(dependencies)
                precondition(result[0]?.tasks == [42], "Healthy detector output changed")
                precondition(result[1]?.tasks == nil, "Failed detector must stay isolated")
                precondition(result[0]?.fileURLs.count == 1, "Watch paths must survive the drain")
                counter.largestLiveCount = max(counter.largestLiveCount, counter.live)
            }
        }
        queue.async {
            print("scans=1000 temporaryObjects=512000 liveAfterScans=\(counter.largestLiveCount) peakLive=\(counter.peak)")
            guard counter.largestLiveCount == 0, counter.peak <= 256 else {
                fputs("FAIL: activity scans retain autoreleased objects across detector calls\n", stderr)
                exit(1)
            }
            print("PASS: bounded transient lifetime, preserved results, isolated detector failure")
            done.signal()
        }
        ready.signal()
        precondition(done.wait(timeout: .now() + 10) == .success, "Activity scan queue did not finish")
    }
}
SWIFT

python3 - "$SOURCE" "$TEST_ROOT/Probe.swift" <<'PYTHON'
from pathlib import Path
import sys

source, probe = map(Path, sys.argv[1:])
text = source.read_text()
start = text.index("            for index in detectorIndices.sorted() {")
end = text.index("            if loadsUsageHistory, usageChanged {", start)
probe.write_text(probe.read_text().replace("    PRODUCTION_LOOP\n", text[start:end]))
PYTHON

xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$TEST_ROOT/Probe.swift" -o "$TEST_ROOT/Probe"
"$TEST_ROOT/Probe"
