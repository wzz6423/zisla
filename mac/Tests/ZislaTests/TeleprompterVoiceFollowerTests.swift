@preconcurrency import AVFoundation
import CoreMedia
import Foundation
import Testing
import ZislaCore
import ZislaLipReading

@testable import Zisla

@MainActor
struct TeleprompterVoiceFollowerTests {
    @Test
    func initAndScriptUpdatesNeverRequestPermissions() {
        let backend = MockSpeechBackend()
        let lipBackend = MockLipReadingBackend()
        let follower = TeleprompterVoiceFollower(
            script: "Opening line for test",
            backend: backend,
            lipReadingBackend: lipBackend,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )

        follower.updateScript("Updated script text")

        #expect(follower.state == .idle)
        #expect(backend.speechRequestCount == 0)
        #expect(backend.microphoneRequestCount == 0)
        #expect(backend.startStreamingCount == 0)
        #expect(lipBackend.cameraRequestCount == 0)
        #expect(lipBackend.makeCaptureCount == 0)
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
    func defaultSilenceTimeoutAllowsNaturalReadingPauses() {
        #expect(TeleprompterVoiceFollower.defaultSilenceTimeout == .milliseconds(4_500))
    }

    @Test
    func doesNotArmSilenceTimerBeforeFirstSpeechOrLipActivity() async throws {
        let script = "Opening remark\nSecond remark follows here"

        // Voice-only mode waits for speech before arming silence pause.
        let voiceBackend = MockSpeechBackend()
        voiceBackend.speechStatus = .authorized
        voiceBackend.microphoneStatus = .authorized
        let voiceSilence = ManualSilenceScheduler()
        let voiceFollower = TeleprompterVoiceFollower(
            script: script,
            backend: voiceBackend,
            recognitionMode: .voiceOnly,
            scheduleSilenceCheck: voiceSilence.schedule,
            presentAuthorizationHost: { nil }
        )
        voiceFollower.start()
        #expect(voiceFollower.state == .listening)
        #expect(voiceSilence.scheduledCount == 0)
        voiceSilence.fireLatest()
        #expect(voiceFollower.state == .listening)
        voiceFollower.stop()

        // Combined audio+lip mode waits for speech or lip activity before arming silence pause.
        let combinedBackend = MockSpeechBackend()
        combinedBackend.speechStatus = .authorized
        combinedBackend.microphoneStatus = .authorized
        let combinedLip = MockLipReadingBackend()
        combinedLip.readinessResult = .ready(.english)
        combinedLip.cameraStatus = .authorized
        let combinedSilence = ManualSilenceScheduler()
        let combinedGate = AsyncGate()
        let combinedFollower = TeleprompterVoiceFollower(
            script: script,
            backend: combinedBackend,
            lipReadingBackend: combinedLip,
            recognitionMode: .audioAndLip,
            scheduleSilenceCheck: combinedSilence.schedule,
            sleepForLipInterval: { try await combinedGate.wait() },
            presentAuthorizationHost: { nil }
        )
        combinedFollower.start()
        try await waitUntil { combinedFollower.isLipCaptureActive }
        #expect(combinedFollower.state == .listening)
        #expect(combinedSilence.scheduledCount == 0)
        combinedSilence.fireLatest()
        #expect(combinedFollower.state == .listening)
        combinedFollower.stop()

        // Lip-only mode waits for visual tokens before arming silence pause, then pauses and resumes on speech.
        let lipBackend = MockLipReadingBackend()
        lipBackend.readinessResult = .ready(.english)
        lipBackend.cameraStatus = .authorized
        lipBackend.nextCapture.snapshotResult = [UInt8](repeating: 1, count: 100)
        lipBackend.recognitionResults = ["opening remark", "second remark follows"]
        let lipSilence = ManualSilenceScheduler()
        let lipGate = AsyncGate()
        let lipFollower = TeleprompterVoiceFollower(
            script: script,
            backend: MockSpeechBackend(),
            lipReadingBackend: lipBackend,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: lipSilence.schedule,
            sleepForLipInterval: { try await lipGate.wait() },
            presentAuthorizationHost: { nil }
        )
        lipFollower.start()
        try await waitUntil { lipFollower.isLipCaptureActive }
        #expect(lipFollower.state == .listening)
        #expect(lipSilence.scheduledCount == 0)
        lipSilence.fireLatest()
        #expect(lipFollower.state == .listening)

        lipGate.releaseNext()
        try await waitUntil { lipSilence.scheduledCount == 1 }
        lipSilence.fireLatest()
        #expect(lipFollower.state == .pausedOnSilence)

        lipGate.releaseNext()
        try await waitUntil { lipFollower.state == .listening }
        #expect(lipSilence.scheduledCount == 2)
        lipFollower.stop()
    }

    @Test
    func asyncBackendWaitsForReadyAndIgnoresLateReadyAfterStop() {
        let script = "Opening remark\nSecond remark follows here"

        let backend = MockSpeechBackend()
        backend.speechStatus = .authorized
        backend.microphoneStatus = .authorized
        backend.deferReadyCallback = true
        let lipBackend = MockLipReadingBackend()
        lipBackend.readinessResult = .ready(.english)
        lipBackend.cameraStatus = .authorized
        let silence = ManualSilenceScheduler()

        let follower = TeleprompterVoiceFollower(
            script: script,
            backend: backend,
            lipReadingBackend: lipBackend,
            recognitionMode: .audioAndLip,
            scheduleSilenceCheck: silence.schedule,
            presentAuthorizationHost: { nil }
        )
        follower.start()
        #expect(follower.state == .requestingPermission)
        #expect(follower.statusText == AppLocalization.text("正在准备语音跟随…"))
        #expect(silence.scheduledCount == 0)
        #expect(lipBackend.makeCaptureCount == 0)

        backend.completeDeferredReady()
        #expect(follower.state == .listening)
        #expect(silence.scheduledCount == 0)
        #expect(lipBackend.makeCaptureCount == 1)

        // Seamless isFinal restart must not re-initialize combined lip capture.
        backend.emitTranscript(["opening remark"], isFinal: true)
        backend.completeDeferredReady()
        #expect(lipBackend.makeCaptureCount == 1)
        #expect(silence.scheduledCount == 1)
        #expect(!silence.hasPendingSilence)

        follower.stop()
        #expect(follower.state == .idle)

        // Late onReady from a cancelled async start must not flip back to listening or restart lip capture.
        let stopLipCapturesBeforeLate = lipBackend.makeCaptureCount
        let silenceCountBeforeLate = silence.scheduledCount
        follower.start()
        #expect(follower.state == .requestingPermission)
        follower.stop()
        #expect(follower.state == .idle)
        backend.completeDeferredReady()
        #expect(follower.state == .idle)
        #expect(lipBackend.makeCaptureCount == stopLipCapturesBeforeLate)
        #expect(silence.scheduledCount == silenceCountBeforeLate)
    }

    @Test
    func streamsScrollTargetsPassesContextualStringsAndPausesOnSilenceThenResumes() throws {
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
        #expect(backend.lastContextualStrings == ["First line opening", "Second line continuation", "Third line finale"])
        #expect(backend.lastUseAlternatives == false)
        #expect(silence.scheduledCount == 0)

        backend.emitTranscript(["first line opening"])
        let target1 = try #require(follower.scrollTarget)
        #expect(target1.utf16Offset >= 0)
        #expect(silence.scheduledCount == 1)
        #expect(silence.cancelCount == 0)

        // Repeating the identical transcript must not reset the silence pause.
        backend.emitTranscript(["first line opening"])
        #expect(silence.scheduledCount == 1)

        silence.fireLatest()
        #expect(follower.state == .pausedOnSilence)

        backend.emitTranscript(["first line opening second line continuation"])
        #expect(follower.state == .listening)
        #expect(silence.scheduledCount == 2)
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
        backend.emitTranscript(["line zero opening line one middle line two finale"])
        let reachedEndTarget = try #require(follower.scrollTarget)

        // User scrolls back to line 0 while cumulative transcript still contains lines 0..2.
        follower.reanchor(toUTF16Offset: 0)
        backend.emitTranscript(["line zero opening line one middle line two finale"])
        #expect(follower.scrollTarget == reachedEndTarget)

        // A shorter transcript simulates a restarted recognizer and clears the stale baseline.
        backend.emitTranscript(["line zero opening"])
        let restartedTarget = try #require(follower.scrollTarget)
        #expect(restartedTarget.id != reachedEndTarget.id)
        #expect(restartedTarget.utf16Offset < reachedEndTarget.utf16Offset)
    }

    @Test
    func finalResultRestartsSeamlesslyPreservingCursorAndCapsEmptyRestartLoops() throws {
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
        let session1 = backend.sessions[0]
        backend.emitTranscript(["first line opening"], isFinal: true)
        #expect(session1.stopCount == 1)
        #expect(backend.startStreamingCount == 2)
        #expect(follower.state == .listening)
        #expect(silence.scheduledCount == 1)
        #expect(silence.cancelCount == 1)
        #expect(!silence.hasPendingSilence)
        silence.fireLatest()
        #expect(follower.state == .listening)
        let targetAfterLine0 = try #require(follower.scrollTarget)

        // Matcher cursor was preserved across the seamless restart.
        backend.emitTranscript(["second line continuation"])
        let targetAfterLine1 = try #require(follower.scrollTarget)
        #expect(targetAfterLine1.utf16Offset > targetAfterLine0.utf16Offset)
        #expect(silence.hasPendingSilence)

        // Finalizing session 2 (which received text) resets the empty-restart counter and cancels stale silence.
        backend.emitTranscript([], isFinal: true)
        #expect(!silence.hasPendingSilence)
        silence.fireLatest()
        #expect(follower.state == .listening)
        // Empty restarts are capped after maxConsecutiveEmptyRestarts (3).
        backend.emitTranscript([], isFinal: true) // empty restart 1
        backend.emitTranscript([], isFinal: true) // empty restart 2
        backend.emitTranscript([], isFinal: true) // empty restart 3
        #expect(follower.state == .listening)
        backend.emitTranscript([], isFinal: true) // empty restart 4 exceeds cap
        #expect(follower.state == .failed(AppLocalization.text("语音识别已停止，请重新开启")))

        follower.start()
        let sessionAfterRestart = try #require(backend.sessions.last)
        backend.emitFailure("Audio engine error")
        #expect(sessionAfterRestart.stopCount == 1)
        #expect(follower.state == .failed("Audio engine error"))

        follower.start()
        let finalSession = try #require(backend.sessions.last)
        backend.emitTranscript(["first line opening"])
        let cancelsBeforeStop = silence.cancelCount
        follower.stop()
        #expect(finalSession.stopCount == 1)
        #expect(silence.cancelCount > cancelsBeforeStop)
        #expect(follower.state == .idle)
    }

    @Test
    func lipOnlyGatesOnReadinessAndCameraAndAdvancesWithoutSpeechOrMicPermissions() async throws {
        let script = "Opening remark\nSecond remark follows here"
        let speechBackend = MockSpeechBackend()

        // Plugin disabled
        let disabledLip = MockLipReadingBackend()
        disabledLip.readinessResult = .pluginDisabled
        let disabledFollower = TeleprompterVoiceFollower(
            script: script,
            backend: speechBackend,
            lipReadingBackend: disabledLip,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        disabledFollower.start()
        #expect(disabledFollower.state == .unavailable(AppLocalization.text("请先在「设置 → 插件」中启用 LipSense")))
        #expect(speechBackend.speechRequestCount == 0)
        #expect(speechBackend.microphoneRequestCount == 0)

        // Model missing
        let missingModelLip = MockLipReadingBackend()
        missingModelLip.readinessResult = .modelMissing
        let missingModelFollower = TeleprompterVoiceFollower(
            script: script,
            backend: speechBackend,
            lipReadingBackend: missingModelLip,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        missingModelFollower.start()
        #expect(missingModelFollower.state == .unavailable(AppLocalization.text("请先在「设置 → 语音输入」中下载当前语言模型")))

        // Camera denied
        let deniedLip = MockLipReadingBackend()
        deniedLip.readinessResult = .ready(.english)
        deniedLip.cameraStatus = .denied
        let deniedFollower = TeleprompterVoiceFollower(
            script: script,
            backend: speechBackend,
            lipReadingBackend: deniedLip,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        deniedFollower.start()
        #expect(
            deniedFollower.state == .permissionDenied(
                AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
            )
        )

        // Camera start fails
        let failStartLip = MockLipReadingBackend()
        failStartLip.readinessResult = .ready(.english)
        failStartLip.cameraStatus = .authorized
        failStartLip.nextCapture.startResult = false
        let failStartFollower = TeleprompterVoiceFollower(
            script: script,
            backend: speechBackend,
            lipReadingBackend: failStartLip,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        failStartFollower.start()
        try await waitUntil { !failStartFollower.isActive }
        #expect(failStartFollower.state == .failed(AppLocalization.text("无法开启摄像头")))

        // Happy path: rolling capture advances without touching mic/speech
        let liveLip = MockLipReadingBackend()
        liveLip.readinessResult = .ready(.english)
        liveLip.cameraStatus = .authorized
        liveLip.nextCapture.snapshotResult = [UInt8](repeating: 1, count: 100)
        liveLip.recognitionResults = ["second remark follows"]
        let gate = AsyncGate()
        let follower = TeleprompterVoiceFollower(
            script: script,
            backend: speechBackend,
            lipReadingBackend: liveLip,
            recognitionMode: .lipOnly,
            scheduleSilenceCheck: { _ in {} },
            sleepForLipInterval: { try await gate.wait() },
            presentAuthorizationHost: { nil }
        )
        follower.start()
        try await waitUntil { follower.isLipCaptureActive }
        #expect(follower.state == .listening)
        #expect(follower.statusText == AppLocalization.text("正在唇语跟随"))
        #expect(liveLip.warmUpCount == 1)
        #expect(speechBackend.speechRequestCount == 0)
        #expect(speechBackend.microphoneRequestCount == 0)

        gate.releaseNext()
        try await waitUntil { follower.scrollTarget != nil }
        let target = try #require(follower.scrollTarget)
        #expect(target.utf16Offset > 0)

        follower.stop()
        #expect(liveLip.nextCapture.cancelCount >= 1)
        #expect(!follower.isLipCaptureActive)
        #expect(follower.state == .idle)
    }

    @Test
    func audioAndLipFusesCandidatesAndFallsBackGracefullyWhenUnavailable() async throws {
        // Fallback when LipSense disabled: audio keeps running and status clarifies fallback.
        let fallbackSpeech = MockSpeechBackend()
        fallbackSpeech.speechStatus = .authorized
        fallbackSpeech.microphoneStatus = .authorized
        let disabledLip = MockLipReadingBackend()
        disabledLip.readinessResult = .pluginDisabled
        let fallbackFollower = TeleprompterVoiceFollower(
            script: "First line opening\nSecond line continuation",
            backend: fallbackSpeech,
            lipReadingBackend: disabledLip,
            recognitionMode: .audioAndLip,
            scheduleSilenceCheck: { _ in {} },
            presentAuthorizationHost: { nil }
        )
        fallbackFollower.start()
        #expect(fallbackFollower.state == .listening)
        #expect(!fallbackFollower.isLipCaptureActive)
        #expect(fallbackFollower.statusText == AppLocalization.text("正在聆听（仅语音，未启用 LipSense）"))
        #expect(disabledLip.cameraRequestCount == 0)

        // Active combined mode: requests alternatives and fuses recent lip tokens into audio scoring.
        // A single lip token ("delta") cannot advance on its own, while audio alone favors closer line 0,
        // so only audio+lip fusion selects line 2.
        let combinedSpeech = MockSpeechBackend()
        combinedSpeech.speechStatus = .authorized
        combinedSpeech.microphoneStatus = .authorized
        let combinedLip = MockLipReadingBackend()
        combinedLip.readinessResult = .ready(.english)
        combinedLip.cameraStatus = .authorized
        combinedLip.nextCapture.snapshotResult = [UInt8](repeating: 2, count: 100)
        combinedLip.recognitionResults = ["delta"]
        let gate = AsyncGate()
        let combinedScript = "hello world alpha beta\none two three\nhello world gamma delta"
        let combinedFollower = TeleprompterVoiceFollower(
            script: combinedScript,
            backend: combinedSpeech,
            lipReadingBackend: combinedLip,
            recognitionMode: .audioAndLip,
            scheduleSilenceCheck: { _ in {} },
            sleepForLipInterval: { try await gate.wait() },
            presentAuthorizationHost: { nil }
        )
        combinedFollower.start()
        try await waitUntil { combinedFollower.isLipCaptureActive }
        #expect(combinedSpeech.lastUseAlternatives == true)
        #expect(combinedFollower.statusText == AppLocalization.text("正在综合识别"))

        gate.releaseNext()
        try await waitUntil { combinedLip.recognizeCount == 1 }
        // Wait a tick for handleVisualTranscript to record recent lip tokens without advancing alone.
        try await Task.sleep(for: .milliseconds(20))
        #expect(combinedFollower.scrollTarget == nil)

        combinedSpeech.emitTranscript([
            "hello world alpha beta",
            "hello world gamma delta",
        ])
        let fusedTarget = try #require(combinedFollower.scrollTarget)
        let lineTwoStart = (combinedScript as NSString).range(of: "hello world gamma delta").location
        #expect(fusedTarget.utf16Offset >= lineTwoStart)

        // Switching mode while active restarts cleanly with the new mode.
        combinedFollower.recognitionMode = .voiceOnly
        #expect(combinedLip.nextCapture.cancelCount >= 1)
        #expect(combinedSpeech.startStreamingCount == 2)
        #expect(combinedFollower.state == .listening)
        #expect(combinedFollower.statusText == AppLocalization.text("正在聆听"))
        combinedFollower.stop()
    }

    @Test
    func systemDictationSegmentAssemblerReplacesOverlapsSortsAndCapsAlternatives() {
        let assembler = SystemDictationSegmentAssembler()
        let r0 = CMTimeRange(start: CMTime(seconds: 0, preferredTimescale: 100), duration: CMTime(seconds: 1, preferredTimescale: 100))
        let r1 = CMTimeRange(start: CMTime(seconds: 1, preferredTimescale: 100), duration: CMTime(seconds: 1, preferredTimescale: 100))
        let r0Revised = CMTimeRange(start: CMTime(seconds: 0, preferredTimescale: 100), duration: CMTime(seconds: 1, preferredTimescale: 100))

        _ = assembler.update(range: r1, text: "world", alternatives: ["word", "whirled"])
        _ = assembler.update(range: r0, text: "helo ", alternatives: ["hello "])
        let candidates = assembler.update(
            range: r0Revised,
            text: "hello ",
            alternatives: (0..<10).map { "alt\($0) " }
        )

        #expect(candidates.first == "hello world")
        #expect(candidates.contains("alt0 world"))
        #expect(candidates.count == SystemDictationSegmentAssembler.maxCandidates)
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
        backend.emitTranscript(["hello world"])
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
    func recognitionRequestAlignsWithLegacyDictationAndPassesContextualStrings() {
        let request = LiveTeleprompterSpeechBackend.makeRecognitionRequest(
            contextualStrings: ["Zisla", "LipSense"]
        )
        #expect(!request.requiresOnDeviceRecognition)
        #expect(request.shouldReportPartialResults)
        #expect(request.taskHint == .dictation)
        #expect(request.addsPunctuation)
        #expect(request.contextualStrings == ["Zisla", "LipSense"])
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() {
            try await Task.sleep(for: .milliseconds(10))
        }
        #expect(condition())
    }
}

private final class AsyncGate: @unchecked Sendable {
    private let lock = NSLock()
    private var waiters: [CheckedContinuation<Void, Error>] = []
    private var pendingPermits = 0

    func wait() async throws {
        try await withCheckedThrowingContinuation { continuation in
            let resumeImmediately: Bool = lock.withLock {
                if pendingPermits > 0 {
                    pendingPermits -= 1
                    return true
                }
                waiters.append(continuation)
                return false
            }
            if resumeImmediately {
                continuation.resume()
            }
        }
    }

    func releaseNext() {
        let waiter: CheckedContinuation<Void, Error>? = lock.withLock {
            if waiters.isEmpty {
                pendingPermits += 1
                return nil
            }
            return waiters.removeFirst()
        }
        waiter?.resume()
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

private final class MockLipCapture: TeleprompterLipReadingCapturing, @unchecked Sendable {
    private let lock = NSLock()
    var startResult = true
    var snapshotResult: [UInt8]?
    private var cancels = 0

    var cancelCount: Int {
        lock.withLock { cancels }
    }

    func startAndWaitUntilRunning() async -> Bool {
        lock.withLock { startResult }
    }

    func snapshotCrops(windowSeconds _: Double?) async -> [UInt8]? {
        lock.withLock { snapshotResult }
    }

    func cancel() {
        lock.withLock { cancels += 1 }
    }
}

@MainActor
private final class MockLipReadingBackend: TeleprompterLipReadingBackend {
    var readinessResult: TeleprompterLipReadingReadiness = .pluginDisabled
    var cameraStatus: TeleprompterSpeechAuthorizationStatus = .authorized
    var nextCameraGrant = true
    let nextCapture = MockLipCapture()
    var recognitionResults: [String] = []

    private(set) var cameraRequestCount = 0
    private(set) var warmUpCount = 0
    private(set) var makeCaptureCount = 0
    private(set) var recognizeCount = 0

    func readiness(for _: Locale) -> TeleprompterLipReadingReadiness {
        readinessResult
    }

    func cameraAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        cameraStatus
    }

    func requestCameraAuthorization(_ completion: @escaping @Sendable (Bool) -> Void) {
        cameraRequestCount += 1
        completion(nextCameraGrant)
    }

    func warmUpModel(_: LipReadingLanguage) {
        warmUpCount += 1
    }

    func makeCapture(rollingWindowDuration _: Double) -> any TeleprompterLipReadingCapturing {
        makeCaptureCount += 1
        return nextCapture
    }

    func recognize(crops _: [UInt8], language _: LipReadingLanguage) async -> String {
        let index = recognizeCount
        recognizeCount += 1
        return index < recognitionResults.count ? recognitionResults[index] : ""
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

    var hasPendingSilence: Bool {
        latestCallback != nil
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
    var deferReadyCallback = false
    var startResult: Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError>?

    private(set) var speechRequestCount = 0
    private(set) var microphoneRequestCount = 0
    private(set) var startStreamingCount = 0
    private(set) var lastLocale: Locale?
    private(set) var lastContextualStrings: [String] = []
    private(set) var lastUseAlternatives = false
    private(set) var sessions: [MockSpeechSession] = []

    private var deferredSpeechCompletion: (@Sendable (TeleprompterSpeechAuthorizationStatus) -> Void)?
    private var deferredReadyCallback: (@MainActor @Sendable () -> Void)?
    private var onTranscript: (@MainActor @Sendable ([String], Bool) -> Void)?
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
        contextualStrings: [String],
        useAlternatives: Bool,
        onReady: @escaping @MainActor @Sendable () -> Void,
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError> {
        startStreamingCount += 1
        lastLocale = locale
        lastContextualStrings = contextualStrings
        lastUseAlternatives = useAlternatives
        if let startResult {
            return startResult
        }
        let session = MockSpeechSession()
        sessions.append(session)
        self.onTranscript = onTranscript
        self.onFailure = onFailure
        if deferReadyCallback {
            deferredReadyCallback = onReady
        } else {
            onReady()
        }
        return .success(session)
    }

    func completeDeferredReady() {
        let callback = deferredReadyCallback
        deferredReadyCallback = nil
        callback?()
    }

    func emitTranscript(_ candidates: [String], isFinal: Bool = false) {
        onTranscript?(candidates, isFinal)
    }

    func emitFailure(_ message: String) {
        onFailure?(message)
    }
}
