import AVFoundation
import Foundation
import Testing
import ZislaCore
import ZislaKit
import ZislaLipReading

@testable import Zisla

struct VoiceInputLipReadingRestartTests {
    @Test @MainActor
    func restartingLipOnlyCancelsPreviousInferenceStopsSecondCaptureAndDeliversSecondTranscript() async throws {
        let fixture = try LipReadingControllerFixture.make()
        defer { fixture.cleanup() }

        let capture1 = StubLipReadingCapture(crops: [1, 2, 3])
        let capture2 = StubLipReadingCapture(crops: [4, 5, 6])
        let captures = CaptureQueue([capture1, capture2])

        let take1Gate = InferenceGate()
        let take2Gate = InferenceGate()
        let recognitionState = RecognitionInvocationTracker([take1Gate, take2Gate])

        let controller = VoiceInputController(
            makeLipReadingCapture: { captures.next() },
            recognizeLipReading: { _, crops, _ in
                await recognitionState.run(crops: crops)
            },
            warmUpLipReading: { _, _ in }
        )
        controller.lipReading = fixture.plugin
        controller.cameraAuthorizationStatus = { .authorized }

        var delivered: [VoiceRecordingResult] = []
        controller.onTranscriptCompleted = { delivered.append($0) }

        defer {
            take1Gate.resumeIfNeeded(with: "cleanup")
            take2Gate.resumeIfNeeded(with: "cleanup")
        }

        // Start and stop Take 1 so it suspends inside lip-reading inference.
        controller.start(mode: .lipOnly)
        let started1 = await waitFor(timeout: .milliseconds(500)) { controller.isRecording }
        #expect(started1)
        #expect(capture1.startCount == 1)

        controller.stop()
        #expect(!controller.isRecording)
        let take1Started = await waitFor(timeout: .milliseconds(500)) {
            recognitionState.hasStarted(index: 0)
        }
        #expect(take1Started)
        #expect(capture1.stopCount == 1)

        // Restart Take 2 while Take 1 inference is still suspended and waitingForLipReading is false.
        controller.start(mode: .lipOnly)
        #expect(take1Gate.wasCancelled)
        let started2 = await waitFor(timeout: .milliseconds(500)) { controller.isRecording }
        #expect(started2)
        #expect(capture2.startCount == 1)
        #expect(!delivered.contains(where: { $0.transcript == "first take" }))

        let take1Result = delivered.first

        // Stop Take 2; it must stop capture 2 and launch Take 2 inference rather than reusing Take 1.
        controller.stop()
        let take2Started = await waitFor(timeout: .milliseconds(500)) {
            recognitionState.hasStarted(index: 1)
        }
        #expect(take2Started)
        #expect(capture2.stopCount == 1)
        #expect(capture2.cancelCount == 0)

        // Resolve Take 1 even though it was cancelled, then resolve Take 2.
        take1Gate.resumeIfNeeded(with: "first take")
        await Task.yield()
        await Task.yield()

        take2Gate.resumeIfNeeded(with: "second take")
        let finalTranscript = await controller.stopAndWaitForFinalTranscript()

        #expect(finalTranscript == "second take")
        #expect(delivered.last?.transcript == "second take")
        #expect(delivered.last?.audioFileURL == nil)
        #expect(!delivered.contains(where: { $0.transcript == "first take" }))
        if let take1Result, let take2Result = delivered.last {
            #expect(take1Result.id != take2Result.id)
        }
    }

    @Test @MainActor
    func resetAndLipOnlyStartClearStaleWaitingStateAndAlternatives() async throws {
        let fixture = try LipReadingControllerFixture.make()
        defer { fixture.cleanup() }

        let capture = StubLipReadingCapture(crops: [7, 8, 9])
        let controller = VoiceInputController(
            makeLipReadingCapture: { capture },
            recognizeLipReading: { _, _, _ in "" },
            warmUpLipReading: { _, _ in }
        )
        controller.lipReading = fixture.plugin
        controller.cameraAuthorizationStatus = { .authorized }

        controller.transcriptAlternatives = ["stale alternative"]
        controller.waitingForLipReading = true

        controller.resetTranscriptAndLipReadingWaitState()
        #expect(controller.transcript.isEmpty)
        #expect(controller.transcriptAlternatives.isEmpty)
        #expect(!controller.waitingForLipReading)

        // Verify beginLipOnlyCapture also clears stale state when no prior recordingID triggers resource cleanup.
        controller.transcriptAlternatives = ["stale lip alternative"]
        controller.waitingForLipReading = true

        controller.start(mode: .lipOnly)
        #expect(controller.transcript.isEmpty)
        #expect(controller.transcriptAlternatives.isEmpty)
        #expect(!controller.waitingForLipReading)
        let started = await waitFor(timeout: .milliseconds(500)) { controller.isRecording }
        #expect(started)
    }

    @Test @MainActor
    func singleTakeLipOnlyStopWaitsForInferenceAndDeliversTranscript() async throws {
        let fixture = try LipReadingControllerFixture.make()
        defer { fixture.cleanup() }

        let capture = StubLipReadingCapture(crops: [1, 2, 3])
        let gate = InferenceGate()
        let recognitionState = RecognitionInvocationTracker([gate])

        let controller = VoiceInputController(
            makeLipReadingCapture: { capture },
            recognizeLipReading: { _, crops, _ in
                await recognitionState.run(crops: crops)
            },
            warmUpLipReading: { _, _ in }
        )
        controller.lipReading = fixture.plugin
        controller.cameraAuthorizationStatus = { .authorized }

        var delivered: [VoiceRecordingResult] = []
        controller.onTranscriptCompleted = { delivered.append($0) }

        defer {
            gate.resumeIfNeeded(with: "cleanup")
        }

        controller.start(mode: .lipOnly)
        let started1 = await waitFor(timeout: .milliseconds(500)) { controller.isRecording }
        #expect(started1)
        #expect(capture.startCount == 1)

        controller.stop()
        #expect(!controller.isRecording)
        let started = await waitFor(timeout: .milliseconds(500)) {
            recognitionState.hasStarted(index: 0)
        }
        #expect(started)
        #expect(delivered.isEmpty)
        #expect(capture.stopCount == 1)

        gate.resumeIfNeeded(with: "hello lip reading")
        let finalTranscript = await controller.stopAndWaitForFinalTranscript()

        #expect(finalTranscript == "hello lip reading")
        #expect(delivered.count == 1)
        #expect(delivered.first?.transcript == "hello lip reading")
        #expect(delivered.first?.audioFileURL == nil)
        #expect(capture.cancelCount == 0)
    }
}

@MainActor
private func waitFor(
    timeout: Duration,
    condition: @escaping @MainActor () -> Bool
) async -> Bool {
    let deadline = ContinuousClock.now + timeout
    while !condition() {
        if ContinuousClock.now >= deadline {
            return false
        }
        try? await Task.sleep(for: .milliseconds(5))
    }
    return true
}

@MainActor
private final class LipReadingControllerFixture {
    let suiteName: String
    let defaults: UserDefaults
    let root: URL
    let plugin: LipReadingPlugin

    private init(suiteName: String, defaults: UserDefaults, root: URL, plugin: LipReadingPlugin) {
        self.suiteName = suiteName
        self.defaults = defaults
        self.root = root
        self.plugin = plugin
    }

    static func make() throws -> LipReadingControllerFixture {
        let suiteName = "zisla-lip-restart-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(suiteName, isDirectory: true)
        let modelDirectory = root.appendingPathComponent("models", isDirectory: true)
        try FileManager.default.createDirectory(at: modelDirectory, withIntermediateDirectories: true)
        try Data("fake-onnx-model".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.modelFileName))
        try Data("[\"<blank>\",\"<eos>\"]".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.tokensFileName))
        try Data("fake-onnxruntime-binary".utf8)
            .write(to: modelDirectory.appendingPathComponent(LipReadingModelManifest.runtimeLibraryFileName))

        let store = FeatureSettingsStore(defaults: defaults)
        store.settings.voiceInputLanguage = .english
        store.settings.voiceLipReadingEnabled = true
        let plugin = LipReadingPlugin(settingsStore: store, modelDirectory: modelDirectory)
        return LipReadingControllerFixture(suiteName: suiteName, defaults: defaults, root: root, plugin: plugin)
    }

    func cleanup() {
        plugin.shutdown()
        defaults.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: root)
    }
}

private final class StubLipReadingCapture: VoiceInputLipReadingCapturing, @unchecked Sendable {
    private let lock = NSLock()
    private let crops: [UInt8]?
    private var _startCount = 0
    private var _stopCount = 0
    private var _cancelCount = 0

    init(crops: [UInt8]?) {
        self.crops = crops
    }

    var startCount: Int {
        lock.withLock { _startCount }
    }

    var stopCount: Int {
        lock.withLock { _stopCount }
    }

    var cancelCount: Int {
        lock.withLock { _cancelCount }
    }

    func start() {
        lock.withLock { _startCount += 1 }
    }

    func stopAndExtractCrops() async -> [UInt8]? {
        lock.withLock { _stopCount += 1 }
        return crops
    }

    func cancel() {
        lock.withLock { _cancelCount += 1 }
    }
}

@MainActor
private final class CaptureQueue {
    private var items: [StubLipReadingCapture]

    init(_ items: [StubLipReadingCapture]) {
        self.items = items
    }

    func next() -> StubLipReadingCapture {
        items.removeFirst()
    }
}

private final class InferenceGate: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<String, Never>?
    private var pendingValue: String?
    private var _started = false
    private var _wasCancelled = false

    var wasCancelled: Bool {
        lock.withLock { _wasCancelled }
    }

    var started: Bool {
        lock.withLock { _started }
    }

    func wait() async -> String {
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let earlyValue: String? = lock.withLock {
                    _started = true
                    if let pendingValue {
                        self.pendingValue = nil
                        return pendingValue
                    }
                    self.continuation = continuation
                    return nil
                }
                if let earlyValue {
                    continuation.resume(returning: earlyValue)
                }
            }
        } onCancel: {
            lock.withLock { _wasCancelled = true }
        }
    }

    func resumeIfNeeded(with value: String) {
        let toResume: CheckedContinuation<String, Never>? = lock.withLock {
            if let continuation {
                self.continuation = nil
                return continuation
            }
            pendingValue = value
            return nil
        }
        toResume?.resume(returning: value)
    }
}

@MainActor
private final class RecognitionInvocationTracker {
    private let gates: [InferenceGate]
    private var nextIndex = 0

    init(_ gates: [InferenceGate]) {
        self.gates = gates
    }

    func hasStarted(index: Int) -> Bool {
        gates.indices.contains(index) && gates[index].started
    }

    func run(crops _: [UInt8]) async -> String {
        let index = nextIndex
        nextIndex += 1
        guard gates.indices.contains(index) else { return "" }
        return await gates[index].wait()
    }
}
