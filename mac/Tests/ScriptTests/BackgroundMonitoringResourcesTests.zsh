#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h:h}"
SOURCE_ROOT="${1:-$ROOT/Sources}"
TEST_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/zisla-background-monitoring.XXXXXX")"
trap 'find "$TEST_ROOT" -depth -delete' EXIT

python3 - "$SOURCE_ROOT" "$TEST_ROOT" <<'PYTHON'
from pathlib import Path
import sys

source, temporary = map(Path, sys.argv[1:])
lid = (source / "Zisla/LidCloseController.swift").read_text().replace("import ZislaKit\n", "")
(temporary / "Lid.swift").write_text(lid)
audio = (source / "ZislaKit/AudioPlaybackMonitor.swift").read_text()
(temporary / "Audio.swift").write_text(audio)
worker = (source / "ZislaKit/AudioPlaybackPropertyWorker.swift").read_text()
(temporary / "AudioPropertyWorker.swift").write_text(worker)
consumers = "let media = AudioPlaybackMonitor(sharedMonitor: backend)\nlet mixer = AudioPlaybackMonitor(sharedMonitor: backend)"
if "sharedMonitor:" not in audio:
    consumers = "let media = makeBackend()\nlet mixer = makeBackend()"
(temporary / "ConsumerCreation.swift.txt").write_text(consumers)
hardware = (source / "ZislaKit/SystemAVHardware.swift").read_text()
start = hardware.index("    static func otherMicrophoneIsInUse(\n")
end = hardware.index("    @MainActor", start)
(temporary / "Microphone.swift").write_text("import CoreAudio\nenum SystemAVHardware {\n" + hardware[start:end] + "}\n")
PYTHON

cat > "$TEST_ROOT/LidFixture.swift" <<'SWIFT'
import AppKit
import Combine
import QuartzCore

@MainActor
final class FeatureSettingsStore {
    struct Settings { var lidCloseAnimationEnabled = false }
    @Published var settings = Settings()
}

@MainActor
final class LidAngleSensor {
    static var opens = 0
    static var reads = 0
    static var available = true
    static var value: Double? = 135
    init() { Self.opens += 1 }
    var isAvailable: Bool { Self.available }
    func angle() -> Double? { Self.reads += 1; return Self.value }
}

@MainActor
final class LidCloseOverlay {
    static var allocations = 0
    static var warms = 0
    init() { Self.allocations += 1 }
    var isVisible = false
    var hostWindow: NSWindow? { nil }
    func warmUp() { Self.warms += 1 }
    func dismiss(animated: Bool) { isVisible = false }
    func present(image: CGImage, on: NSScreen, startAngle: Double) { isVisible = true }
    func update(progress: Double, currentAngle: Double) {}
    func setHiddenForScreenshotSession(_ hidden: Bool) {}
}

@MainActor
final class Timer {
    static var all: [Timer] = []
    var tolerance: Double = 0
    let timeInterval: Double
    var isValid = true
    let callback: @Sendable (Timer) -> Void
    init(timeInterval: Double, repeats: Bool, block: @escaping @Sendable (Timer) -> Void) {
        self.timeInterval = timeInterval
        callback = block
        Self.all.append(self)
    }
    func invalidate() { isValid = false }
    func fire() { if isValid { callback(self) } }
    static var active: [Timer] { all.filter(\.isValid) }
}

extension RunLoop {
    @MainActor func add(_ timer: Timer, forMode: RunLoop.Mode) {}
}

@MainActor
final class NSWorkspace {
    static let shared = NSWorkspace()
    static let willSleepNotification = Notification.Name("fixture.sleep")
    static let didWakeNotification = Notification.Name("fixture.wake")
    let notificationCenter = NotificationCenter()
}

@MainActor
enum ScreenshotCaptureService {
    struct Frame { let cgImage: CGImage }
    static func capture(screen: NSScreen, excludingApplicationWithProcessIdentifier: Int32) async throws -> Frame {
        fatalError("Fixture must not capture a display")
    }
    static func displayID(for screen: NSScreen) -> CGDirectDisplayID? { nil }
}

@main
struct LidProbe {
    @MainActor static func main() {
        let store = FeatureSettingsStore()
        let controller = LidCloseController(settingsStore: store)
        controller.start()
        controller.start()
        print("disabled timers=\(Timer.active.count) sensorOpens=\(LidAngleSensor.opens) reads=\(LidAngleSensor.reads)")
        guard Timer.active.isEmpty, LidAngleSensor.opens == 0, LidAngleSensor.reads == 0,
              LidCloseOverlay.allocations == 0 else {
            fputs("FAIL: disabled lid animation retains sensor work\n", stderr)
            exit(1)
        }
        store.settings.lidCloseAnimationEnabled = true
        precondition(Timer.active.count == 1)
        precondition(LidCloseOverlay.warms == 1)
        let timer = Timer.active[0]
        let before = LidAngleSensor.reads
        for _ in 0..<480 { timer.fire() }
        precondition(LidAngleSensor.reads - before == 480)
        precondition(timer.timeInterval == 0.125)
        LidAngleSensor.value = 119
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        timer.fire()
        precondition(Timer.active.count == 1 && Timer.active[0].timeInterval == 0.125,
                     "Ordinary open-lid positions must keep idle polling")
        LidAngleSensor.value = 95
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        timer.fire()
        precondition(Timer.active.count == 1 && Timer.active[0].timeInterval == 1.0 / 30,
                     "Fast polling must begin near the lid-close trigger")
        let fastTimer = Timer.active[0]
        LidAngleSensor.value = 105
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.5))
        fastTimer.fire()
        precondition(Timer.active.count == 1 && Timer.active[0].timeInterval == 0.125,
                     "Fast polling must return to idle after the lid opens away from the trigger")
        LidAngleSensor.value = 135
        store.settings.lidCloseAnimationEnabled = false
        let stoppedReads = LidAngleSensor.reads
        for _ in 0..<480 { timer.fire() }
        precondition(Timer.active.isEmpty && LidAngleSensor.reads == stoppedReads)
        store.settings.lidCloseAnimationEnabled = true
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.willSleepNotification, object: nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        precondition(Timer.active.isEmpty)
        store.settings.lidCloseAnimationEnabled = false
        NSWorkspace.shared.notificationCenter.post(name: NSWorkspace.didWakeNotification, object: nil)
        RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.01))
        precondition(Timer.active.isEmpty)
        store.settings.lidCloseAnimationEnabled = true
        precondition(Timer.active.count == 1)
        controller.stop()
        precondition(Timer.active.isEmpty)
        LidAngleSensor.available = false
        controller.start()
        precondition(Timer.active.isEmpty)
        let allocations = LidCloseOverlay.allocations
        let warms = LidCloseOverlay.warms
        controller.runPreview()
        precondition(LidCloseOverlay.allocations == allocations + 1,
                     "Settings preview must remain available without a lid sensor")
        precondition(LidCloseOverlay.warms == warms + 1)
        controller.stop()
        print("PASS: enabled minute=480 reads; disabled minute=0; toggle, suspend, disabled wake, stop and preview without sensor")
    }
}
SWIFT

if [[ "${PROBE:-all}" == all || "${PROBE:-all}" == lid ]]; then
xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$TEST_ROOT/Lid.swift" "$SOURCE_ROOT/Zisla/LidCloseMotion.swift" \
  "$TEST_ROOT/LidFixture.swift" -o "$TEST_ROOT/LidProbe"
"$TEST_ROOT/LidProbe"
fi

cat > "$TEST_ROOT/AudioFixture.swift" <<'SWIFT'
import AppKit
import CoreAudio

@MainActor
final class Fixture {
    var reads = 0
    var timers: [@MainActor @Sendable () -> Void] = []
    var cancelled = Set<Int>()
    var properties = 0
    var refusesProperties = false
    var listeners = Set<AudioObjectID>()
    var sources: [AudioPlaybackSource] = []
    var objects: [AudioObjectID] = [11]
    func makeBackend() -> AudioPlaybackMonitor {
        AudioPlaybackMonitor(readSources: { [self] in
            reads += 1
            return (objects, sources)
        }, registerProperty: { [self] object, _, _, adding in
            if refusesProperties { return kAudioHardwareBadObjectError }
            if adding { properties += 1; listeners.insert(object) } else { listeners.remove(object) }
            return noErr
        }, applicationNotifications: NotificationCenter(), scheduleRefresh: { [self] callback in
            let index = timers.count
            timers.append(callback)
            return { [self] in cancelled.insert(index) }
        })
    }
}

@main
struct AudioProbe {
    @MainActor static func main() {
        let fixture = Fixture()
        let makeBackend = { fixture.makeBackend() }
        let backend = makeBackend()
        fixture.sources = [AudioPlaybackSource(id: "fixture.music", processIdentifiers: [101], bundleIdentifier: nil,
                                               applicationName: "Fixture", iconData: nil, isFrontmost: false)]
        CONSUMERS
        media.start()
        mixer.start()
        media.start()
        for _ in 0..<60 { for timer in fixture.timers { timer() } }
        print("audio minute reads=\(fixture.reads) timers=\(fixture.timers.count) listenerAdds=\(fixture.properties)")
        guard fixture.reads == 61, fixture.timers.count == 1, fixture.properties == 2 else {
            fputs("FAIL: consumers duplicate audio polling or listeners\n", stderr)
            exit(1)
        }
        precondition(media.sources == fixture.sources && mixer.sources == fixture.sources)
        media.stop()
        precondition(fixture.cancelled.isEmpty)
        fixture.sources = []
        fixture.timers[0]()
        precondition(mixer.sources.isEmpty && media.sources.isEmpty)
        mixer.stop()
        precondition(fixture.cancelled == [0] && fixture.listeners.isEmpty)
        media.start()
        precondition(media.sources.isEmpty)
        media.stop()
        precondition(fixture.cancelled == [0, 1])
        do {
            let first = AudioPlaybackMonitor(sharedMonitor: backend)
            let second = AudioPlaybackMonitor(sharedMonitor: backend)
            first.start()
            second.start()
            var publications = 0
            first.onSourcesChanged = { if !$0.isEmpty { publications += 1; second.stop() } }
            second.onSourcesChanged = { if !$0.isEmpty { publications += 1; first.stop() } }
            fixture.sources = [AudioPlaybackSource(id: "fixture.other", processIdentifiers: [102], bundleIdentifier: nil,
                                                   applicationName: "Other", iconData: nil, isFrontmost: false)]
            fixture.timers.last?()
            precondition(publications == 1, "Stopped consumer accepted a queued publication")
            first.stop()
            second.stop()
        }
        for _ in 0..<120 {
            var temporary: AudioPlaybackMonitor? = AudioPlaybackMonitor(sharedMonitor: backend)
            temporary?.start()
            weak let released = temporary
            temporary = nil
            precondition(released == nil && fixture.listeners.isEmpty)
        }
        let refused = Fixture()
        refused.refusesProperties = true
        let refusedBackend = refused.makeBackend()
        let refusedMedia = AudioPlaybackMonitor(sharedMonitor: refusedBackend)
        let refusedMixer = AudioPlaybackMonitor(sharedMonitor: refusedBackend)
        refusedMedia.start()
        refusedMixer.start()
        refused.sources = fixture.sources
        refused.timers[0]()
        precondition(refusedMedia.sources == refused.sources && refusedMixer.sources == refused.sources)
        refusedMedia.stop()
        precondition(refused.cancelled.isEmpty)
        refused.sources = []
        refused.timers[0]()
        precondition(refusedMixer.sources.isEmpty)
        refusedMixer.stop()
        precondition(refused.cancelled == [0])
        print("PASS: independent consumer stop, empty output, missed-notification recovery and restart")
    }
}
SWIFT

python3 - "$TEST_ROOT" <<'PYTHON'
from pathlib import Path
import sys
temporary = Path(sys.argv[1])
fixture = temporary / "AudioFixture.swift"
text = fixture.read_text().replace("        CONSUMERS", (temporary / "ConsumerCreation.swift.txt").read_text())
if "sharedMonitor:" not in (temporary / "Audio.swift").read_text():
    start = text.index("        do {\n")
    end = text.index('        print("PASS:', start)
    text = text[:start] + text[end:]
fixture.write_text(text)
PYTHON
if [[ "${PROBE:-all}" == all || "${PROBE:-all}" == audio ]]; then
xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$TEST_ROOT/Audio.swift" "$TEST_ROOT/AudioPropertyWorker.swift" "$TEST_ROOT/AudioFixture.swift" -o "$TEST_ROOT/AudioProbe"
"$TEST_ROOT/AudioProbe"
fi

cat > "$TEST_ROOT/MicrophoneFixture.swift" <<'SWIFT'
import CoreAudio

@main
struct MicrophoneProbe {
    static func main() {
        var pidReads = 0
        let objects = Array(UInt32(1)...100)
        for _ in 0..<120 {
            let active = SystemAVHardware.otherMicrophoneIsInUse(objects, currentPID: 42,
                pid: { _ in pidReads += 1; return 101 }, running: { _ in false })
            precondition(active == false)
        }
        print("microphone idle minute pidQueries=\(pidReads)")
        guard pidReads == 0 else {
            fputs("FAIL: idle input objects require redundant PID queries\n", stderr)
            exit(1)
        }
        precondition(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42, pid: { _ in 42 }, running: { _ in true }) == false)
        precondition(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42, pid: { _ in 101 }, running: { _ in true }) == true)
        precondition(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42, pid: { _ in nil }, running: { _ in true }) == nil)
        precondition(SystemAVHardware.otherMicrophoneIsInUse([1], currentPID: 42, pid: { _ in 101 }, running: { _ in nil }) == nil)
        print("PASS: idle query bound; self, active and unknown remain distinct")
    }
}
SWIFT
if [[ "${PROBE:-all}" == all || "${PROBE:-all}" == microphone ]]; then
xcrun swiftc -swift-version 6 -parse-as-library \
  -module-cache-path "$TEST_ROOT/ModuleCache" \
  "$TEST_ROOT/Microphone.swift" "$TEST_ROOT/MicrophoneFixture.swift" -o "$TEST_ROOT/MicrophoneProbe"
"$TEST_ROOT/MicrophoneProbe"
fi
