@preconcurrency import AVFoundation
import Foundation
import Testing
import ZislaCore

@testable import Zisla

@MainActor
struct TeleprompterVoiceFollowerTests {
    @Test
    func initAndScriptUpdatesNeverRequestPermissions() {
        let backend = MockSpeechBackend()
        let follower = TeleprompterVoiceFollower(
            script: "Opening line for test",
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )

        follower.updateScript("Updated script text")

        #expect(follower.state == .idle)
        #expect(backend.speechRequestCount == 0)
        #expect(backend.microphoneRequestCount == 0)
        #expect(backend.startStreamingCount == 0)
    }

    @Test
    func emptyScriptDoesNotStartOrRequestPermissions() {
        let backend = MockSpeechBackend()
        let follower = TeleprompterVoiceFollower(
            script: "",
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )

        follower.start()

        #expect(follower.state == .idle)
        #expect(backend.speechRequestCount == 0)
        #expect(backend.microphoneRequestCount == 0)
        #expect(backend.startStreamingCount == 0)
    }

    @Test
    func permissionDeniedStopsBeforeStreaming() async throws {
        let speechDeniedBackend = MockSpeechBackend()
        speechDeniedBackend.speechStatus = .denied
        let speechFollower = TeleprompterVoiceFollower(
            script: "Hello world script",
            backend: speechDeniedBackend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        speechFollower.start()
        #expect(
            speechFollower.state == .permissionDenied(
                AppLocalization.text("未获得语音识别权限。请在系统设置的“隐私与安全性 > 语音识别”中允许 zisla。")
            )
        )
        #expect(speechDeniedBackend.microphoneRequestCount == 0)
        #expect(speechDeniedBackend.startStreamingCount == 0)

        let micDeniedBackend = MockSpeechBackend()
        micDeniedBackend.speechStatus = .authorized
        micDeniedBackend.microphoneStatus = .notDetermined
        micDeniedBackend.nextMicrophoneGrant = false
        let micFollower = TeleprompterVoiceFollower(
            script: "Hello world script",
            backend: micDeniedBackend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        micFollower.start()
        #expect(micFollower.state == .requestingPermission)
        try await waitUntil { !micFollower.isActive }
        #expect(
            micFollower.state == .permissionDenied(
                AppLocalization.text("未获得麦克风权限。请在系统设置的“隐私与安全性 > 麦克风”中允许 zisla。")
            )
        )
        #expect(micDeniedBackend.microphoneRequestCount == 1)
        #expect(micDeniedBackend.startStreamingCount == 0)
    }

    @Test
    func unavailableBackendReportsUnavailableWithoutCrashing() {
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized
        backend.startResult = .failure(.unavailable("Recognizer unavailable"))

        let follower = TeleprompterVoiceFollower(
            script: "Hello world script",
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        follower.start()

        #expect(follower.state == .unavailable("Recognizer unavailable"))
        #expect(!follower.isActive)
    }

    @Test
    func streamsScrollTargetsAndPausesOnSilenceThenResumes() throws {
        let script = "First line opening\nSecond line continuation\nThird line finale"
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized
        let silence = ManualSilenceScheduler()

        let follower = TeleprompterVoiceFollower(
            script: script,
            backend: backend,
            scheduleSilenceCheck: silence.schedule,
            presentAuthorizationHost: { nil }
        )
        follower.start()
        #expect(follower.state == .listening)
        #expect(silence.scheduledCount == 1)

        backend.emitTranscript("first line opening")
        let target1 = try #require(follower.scrollTarget)
        #expect(target1.utf16Offset >= 0)
        #expect(silence.scheduledCount == 2)
        #expect(silence.cancelCount == 1)

        // Repeating the identical transcript must not reset the silence pause.
        backend.emitTranscript("first line opening")
        #expect(silence.scheduledCount == 2)

        silence.fireLatest()
        #expect(follower.state == .pausedOnSilence)

        backend.emitTranscript("first line opening second line continuation")
        #expect(follower.state == .listening)
        let target2 = try #require(follower.scrollTarget)
        #expect(target2.id != target1.id)
        #expect(target2.utf16Offset > target1.utf16Offset)
    }

    @Test
    func manualReanchorIgnoresAlreadySpokenPrefixUntilRecognizerRestarts() throws {
        let script = "Line zero opening\nLine one middle\nLine two finale"
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized

        let follower = TeleprompterVoiceFollower(
            script: script,
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        follower.start()
        backend.emitTranscript("line zero opening line one middle line two finale")
        let reachedEndTarget = try #require(follower.scrollTarget)

        // User scrolls back to line 0 while cumulative transcript still contains lines 0..2.
        follower.reanchor(toUTF16Offset: 0)
        backend.emitTranscript("line zero opening line one middle line two finale")
        #expect(follower.scrollTarget == reachedEndTarget)

        // A shorter transcript simulates a restarted recognizer and clears the stale baseline.
        backend.emitTranscript("line zero opening")
        let restartedTarget = try #require(follower.scrollTarget)
        #expect(restartedTarget.id != reachedEndTarget.id)
        #expect(restartedTarget.utf16Offset < reachedEndTarget.utf16Offset)
    }

    @Test
    func finalResultFailureAndStopTearDownCleanly() {
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized
        let silence = ManualSilenceScheduler()

        let follower = TeleprompterVoiceFollower(
            script: "One two three four",
            backend: backend,
            scheduleSilenceCheck: silence.schedule,
            presentAuthorizationHost: { nil }
        )
        follower.start()
        let session1 = backend.sessions[0]
        backend.emitTranscript("one two", isFinal: true)
        #expect(session1.stopCount == 1)
        #expect(follower.state == .failed(AppLocalization.text("语音识别已停止，请重新开启")))

        follower.start()
        let session2 = backend.sessions[1]
        backend.emitFailure("Audio engine error")
        #expect(session2.stopCount == 1)
        #expect(follower.state == .failed("Audio engine error"))

        follower.start()
        let session3 = backend.sessions[2]
        let cancelsBeforeStop = silence.cancelCount
        follower.stop()
        #expect(session3.stopCount == 1)
        #expect(silence.cancelCount > cancelsBeforeStop)
        #expect(follower.state == .idle)
    }

    @Test
    func cancellingDuringPermissionPromptIgnoresLateCallback() async throws {
        let backend = MockSpeechBackend()
        backend.speechStatus = .notDetermined
        backend.deferSpeechCallback = true
        let follower = TeleprompterVoiceFollower(
            script: "Hello world",
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )

        follower.start()
        #expect(follower.state == .requestingPermission)
        follower.stop()
        #expect(follower.state == .idle)

        backend.completeDeferredSpeechRequest(.authorized)
        try await Task.sleep(for: .milliseconds(25))
        #expect(follower.state == .idle)
        #expect(backend.microphoneRequestCount == 0)
        #expect(backend.startStreamingCount == 0)
    }

    @Test
    func deinitStopsSessionAndCancelsSilenceTimer() {
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized
        let silence = ManualSilenceScheduler()

        var follower: TeleprompterVoiceFollower? = TeleprompterVoiceFollower(
            script: "Hello world",
            backend: backend,
            scheduleSilenceCheck: silence.schedule,
            presentAuthorizationHost: { nil }
        )
        follower?.start()
        let session = backend.sessions[0]
        let cancelsBefore = silence.cancelCount

        follower = nil
        #expect(session.stopCount == 1)
        #expect(silence.cancelCount > cancelsBefore)
    }

    @Test
    func updateScriptStopsActiveSessionAndClearsError() {
        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized

        let follower = TeleprompterVoiceFollower(
            script: "First script",
            backend: backend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        follower.start()
        let session = backend.sessions[0]
        follower.updateScript("Second script")
        #expect(session.stopCount == 1)
        #expect(follower.state == .idle)

        backend.startResult = .failure(.unavailable("Temp error"))
        follower.start()
        #expect(follower.state == .unavailable("Temp error"))
        follower.updateScript("Third script")
        #expect(follower.state == .idle)
    }

    @Test
    func audioTapBlockExecutesOffMainActorWithoutIsolationTrap() async throws {
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1))
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 256))
        buffer.frameLength = 128
        let time = AVAudioTime(sampleTime: 0, atRate: 44_100)

        let result: (ranOffMain: Bool, frameLength: AVAudioFrameCount) = await withCheckedContinuation { continuation in
            nonisolated(unsafe) let tapBlock = LiveTeleprompterSpeechBackend.makeAudioTapBlock { received in
                continuation.resume(returning: (!Thread.isMainThread, received.frameLength))
            }
            DispatchQueue.global(qos: .userInitiated).async {
                tapBlock(buffer, time)
            }
        }

        #expect(result.ranOffMain)
        #expect(result.frameLength == 128)
    }

    @Test
    func recognitionCallbackExecutesOffMainActorAndHopsFailureToMainActor() async {
        let error = NSError(
            domain: "TeleprompterVoiceFollowerTests",
            code: 7,
            userInfo: [NSLocalizedDescriptionKey: "Recognizer interrupted"]
        )
        let invokedOffMain = LockBox(false)

        let delivered: (onMain: Bool, message: String) = await withCheckedContinuation { continuation in
            nonisolated(unsafe) let callback = LiveTeleprompterSpeechBackend.makeRecognitionCallback(
                isStopped: { false },
                onTranscript: { _, _ in },
                onFailure: { message in
                    continuation.resume(returning: (Thread.isMainThread, message))
                }
            )
            DispatchQueue.global(qos: .userInitiated).async {
                invokedOffMain.set(!Thread.isMainThread)
                callback(nil, error)
            }
        }

        #expect(invokedOffMain.value)
        #expect(delivered.onMain)
        #expect(delivered.message == "Recognizer interrupted")
    }

    @Test
    func recognitionCallbackIgnoresFailureAfterStop() async throws {
        let error = NSError(
            domain: "TeleprompterVoiceFollowerTests",
            code: 8,
            userInfo: [NSLocalizedDescriptionKey: "Late error"]
        )
        var failureCount = 0

        await withCheckedContinuation { continuation in
            nonisolated(unsafe) let callback = LiveTeleprompterSpeechBackend.makeRecognitionCallback(
                isStopped: { true },
                onTranscript: { _, _ in },
                onFailure: { _ in failureCount += 1 }
            )
            DispatchQueue.global(qos: .userInitiated).async {
                callback(nil, error)
                continuation.resume()
            }
        }
        try await Task.sleep(for: .milliseconds(25))

        #expect(failureCount == 0)
    }

    @Test
    func recognitionRequestPrefersOnDeviceWithoutHardRequiringUnavailablePack() {
        let onDeviceRequest = LiveTeleprompterSpeechBackend.makeRecognitionRequest(
            supportsOnDeviceRecognition: true
        )
        #expect(onDeviceRequest.requiresOnDeviceRecognition)
        #expect(onDeviceRequest.shouldReportPartialResults)
        #expect(onDeviceRequest.taskHint == .dictation)

        let fallbackRequest = LiveTeleprompterSpeechBackend.makeRecognitionRequest(
            supportsOnDeviceRecognition: false
        )
        #expect(!fallbackRequest.requiresOnDeviceRecognition)
        #expect(fallbackRequest.shouldReportPartialResults)
        #expect(fallbackRequest.taskHint == .dictation)
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

private final class LockBox<Value: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var storage: Value

    init(_ value: Value) {
        storage = value
    }

    var value: Value {
        lock.lock()
        defer { lock.unlock() }
        return storage
    }

    func set(_ newValue: Value) {
        lock.lock()
        storage = newValue
        lock.unlock()
    }
}

private final class MockSpeechSession: TeleprompterSpeechRecognizing, @unchecked Sendable {
    private let lock = NSLock()
    private var stops = 0

    var stopCount: Int {
        lock.lock()
        defer { lock.unlock() }
        return stops
    }

    func stop() {
        lock.lock()
        stops += 1
        lock.unlock()
    }
}

@MainActor
private final class ManualSilenceScheduler {
    private(set) var scheduledCount = 0
    private(set) var cancelCount = 0
    private var latestCallback: (@MainActor () -> Void)?

    lazy var schedule: TeleprompterVoiceFollower.SilenceScheduler = { [weak self] callback in
        self?.scheduledCount += 1
        self?.latestCallback = callback
        return { [weak self] in
            self?.cancelCount += 1
            self?.latestCallback = nil
        }
    }

    func fireLatest() {
        let callback = latestCallback
        latestCallback = nil
        callback?()
    }
}

@MainActor
private final class MockSpeechBackend: TeleprompterSpeechRecognitionBackend {
    var speechStatus: TeleprompterSpeechAuthorizationStatus = .notDetermined
    var microphoneStatus: TeleprompterSpeechAuthorizationStatus = .notDetermined
    var nextSpeechGrant: TeleprompterSpeechAuthorizationStatus = .authorized
    var nextMicrophoneGrant = true
    var deferSpeechCallback = false
    var startResult: Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError>?

    private(set) var speechRequestCount = 0
    private(set) var microphoneRequestCount = 0
    private(set) var startStreamingCount = 0
    private(set) var sessions: [MockSpeechSession] = []

    private var deferredSpeechCompletion: (@Sendable (TeleprompterSpeechAuthorizationStatus) -> Void)?
    private var onTranscript: (@MainActor @Sendable (String, Bool) -> Void)?
    private var onFailure: (@MainActor @Sendable (String) -> Void)?

    func speechAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        speechStatus
    }

    func requestSpeechAuthorization(_ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void) {
        speechRequestCount += 1
        if deferSpeechCallback {
            deferredSpeechCompletion = completion
        } else {
            completion(nextSpeechGrant)
        }
    }

    func completeDeferredSpeechRequest(_ status: TeleprompterSpeechAuthorizationStatus) {
        let completion = deferredSpeechCompletion
        deferredSpeechCompletion = nil
        completion?(status)
    }

    func microphoneAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        microphoneStatus
    }

    func requestMicrophoneAuthorization(_ completion: @escaping @Sendable (Bool) -> Void) {
        microphoneRequestCount += 1
        completion(nextMicrophoneGrant)
    }

    func startStreaming(
        locale: Locale,
        onTranscript: @escaping @MainActor @Sendable (String, Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError> {
        startStreamingCount += 1
        if let startResult {
            return startResult
        }
        let session = MockSpeechSession()
        sessions.append(session)
        self.onTranscript = onTranscript
        self.onFailure = onFailure
        return .success(session)
    }

    func emitTranscript(_ text: String, isFinal: Bool = false) {
        onTranscript?(text, isFinal)
    }

    func emitFailure(_ message: String) {
        onFailure?(message)
    }
}
