import AppKit
@preconcurrency import AVFoundation
import Combine
import Foundation
import Speech
import ZislaCore
import ZislaKit

enum TeleprompterSpeechAuthorizationStatus: Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
}

enum TeleprompterVoiceFollowStartError: Error, Equatable, Sendable {
    case unavailable(String)
    case failed(String)
}

enum TeleprompterVoiceFollowState: Equatable {
    case idle
    case requestingPermission
    case listening
    case pausedOnSilence
    case permissionDenied(String)
    case unavailable(String)
    case failed(String)
}

struct TeleprompterVoiceScrollTarget: Equatable {
    let id: UUID
    let utf16Offset: Int
}

protocol TeleprompterSpeechRecognizing: AnyObject, Sendable {
    func stop()
}

@MainActor
protocol TeleprompterSpeechRecognitionBackend {
    func speechAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus
    func requestSpeechAuthorization(_ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void)
    func microphoneAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus
    func requestMicrophoneAuthorization(_ completion: @escaping @Sendable (Bool) -> Void)
    func startStreaming(
        locale: Locale,
        onTranscript: @escaping @MainActor @Sendable (String, Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError>
}

/// Coordinates streaming speech recognition (preferring on-device when available) with `TeleprompterSpeechMatcher`.
/// Permissions are requested strictly inside `start()`, and audio is never written to disk.
@MainActor
final class TeleprompterVoiceFollower: ObservableObject {
    typealias SilenceScheduler = @MainActor (@escaping @MainActor () -> Void) -> () -> Void

    @Published private(set) var state: TeleprompterVoiceFollowState = .idle
    @Published private(set) var scrollTarget: TeleprompterVoiceScrollTarget?

    var isActive: Bool {
        switch state {
        case .requestingPermission, .listening, .pausedOnSilence: true
        default: false
        }
    }

    var statusText: String? {
        switch state {
        case .idle: nil
        case .requestingPermission: AppLocalization.text("正在准备语音跟随…")
        case .listening: AppLocalization.text("正在聆听")
        case .pausedOnSilence: AppLocalization.text("静音已暂停")
        case .permissionDenied(let message), .unavailable(let message), .failed(let message): message
        }
    }

    private let backend: any TeleprompterSpeechRecognitionBackend
    private let locale: Locale
    private let scheduleSilenceCheck: SilenceScheduler
    private let presentAuthorizationHost: () -> NSWindow?
    private let teardown = TeardownBox()

    private var matcher = TeleprompterSpeechMatcher()
    private var activeStartID: UUID?
    private var lastTranscriptTokenCount = 0
    private var transcriptBaselineCount = 0
    private var lastEffectiveTokens: [String] = []
    private var authorizationPromptHost: NSWindow?

    init(
        script: String = "",
        backend: any TeleprompterSpeechRecognitionBackend = LiveTeleprompterSpeechBackend(),
        locale: Locale = .autoupdatingCurrent,
        silenceTimeout: Duration = .milliseconds(1_800),
        scheduleSilenceCheck: SilenceScheduler? = nil,
        presentAuthorizationHost: @escaping () -> NSWindow? = { WindowPlacement.authorizationPromptHost() }
    ) {
        self.backend = backend
        self.locale = locale
        self.scheduleSilenceCheck = scheduleSilenceCheck ?? { onSilence in
            let task = Task { @MainActor in
                do {
                    try await Task.sleep(for: silenceTimeout)
                } catch {
                    return
                }
                onSilence()
            }
            return { task.cancel() }
        }
        self.presentAuthorizationHost = presentAuthorizationHost
        matcher.setScript(script)
    }

    deinit {
        teardown.stopAll()
    }

    func updateScript(_ script: String) {
        if state != .idle {
            stop()
        }
        matcher.setScript(script)
        resetTranscriptTracking()
    }

    /// Moves the matching anchor after a manual scroll and ignores already-spoken words
    /// so cumulative partial results do not snap the teleprompter back to the previous line.
    func reanchor(toUTF16Offset offset: Int) {
        matcher.reanchor(toUTF16Offset: offset)
        transcriptBaselineCount = lastTranscriptTokenCount
        lastEffectiveTokens = []
    }

    func start() {
        guard !isActive, !matcher.tokens.isEmpty else { return }
        let startID = UUID()
        activeStartID = startID
        resetTranscriptTracking()
        state = .requestingPermission
        checkSpeechAuthorization(startID: startID)
    }

    func stop() {
        activeStartID = nil
        dismissAuthorizationHost()
        teardown.stopAll()
        resetTranscriptTracking()
        state = .idle
    }

    private func resetTranscriptTracking() {
        lastTranscriptTokenCount = 0
        transcriptBaselineCount = 0
        lastEffectiveTokens = []
    }

    private func checkSpeechAuthorization(startID: UUID) {
        switch backend.speechAuthorizationStatus() {
        case .authorized:
            checkMicrophoneAuthorization(startID: startID)
        case .denied:
            failStart(startID: startID, state: .permissionDenied(
                AppLocalization.text("未获得语音识别权限。请在系统设置的“隐私与安全性 > 语音识别”中允许 zisla。")
            ))
        case .notDetermined:
            showAuthorizationHost()
            backend.requestSpeechAuthorization { [weak self] status in
                Task { @MainActor [weak self] in
                    guard let self, self.activeStartID == startID else { return }
                    self.dismissAuthorizationHost()
                    guard status == .authorized else {
                        self.failStart(startID: startID, state: .permissionDenied(
                            AppLocalization.text("未获得语音识别权限。请在系统设置的“隐私与安全性 > 语音识别”中允许 zisla。")
                        ))
                        return
                    }
                    self.checkMicrophoneAuthorization(startID: startID)
                }
            }
        }
    }

    private func checkMicrophoneAuthorization(startID: UUID) {
        guard activeStartID == startID else { return }
        switch backend.microphoneAuthorizationStatus() {
        case .authorized:
            beginStreaming(startID: startID)
        case .denied:
            failStart(startID: startID, state: .permissionDenied(
                AppLocalization.text("未获得麦克风权限。请在系统设置的“隐私与安全性 > 麦克风”中允许 zisla。")
            ))
        case .notDetermined:
            showAuthorizationHost()
            backend.requestMicrophoneAuthorization { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self, self.activeStartID == startID else { return }
                    self.dismissAuthorizationHost()
                    guard granted else {
                        self.failStart(startID: startID, state: .permissionDenied(
                            AppLocalization.text("未获得麦克风权限。请在系统设置的“隐私与安全性 > 麦克风”中允许 zisla。")
                        ))
                        return
                    }
                    self.beginStreaming(startID: startID)
                }
            }
        }
    }

    private func beginStreaming(startID: UUID) {
        let result = backend.startStreaming(
            locale: locale,
            onTranscript: { [weak self] transcript, isFinal in
                self?.handleTranscript(transcript, isFinal: isFinal, startID: startID)
            },
            onFailure: { [weak self] message in
                guard let self, self.activeStartID == startID else { return }
                self.failStart(startID: startID, state: .failed(message))
            }
        )
        switch result {
        case .success(let session):
            teardown.setSession(session)
            state = .listening
            armSilenceTimer(startID: startID)
        case .failure(.unavailable(let message)):
            failStart(startID: startID, state: .unavailable(message))
        case .failure(.failed(let message)):
            failStart(startID: startID, state: .failed(message))
        }
    }

    private func handleTranscript(_ transcript: String, isFinal: Bool, startID: UUID) {
        guard activeStartID == startID else { return }
        let tokens = TeleprompterSpeechMatcher.normalizedTokenTexts(from: transcript)
        if tokens.count < lastTranscriptTokenCount {
            transcriptBaselineCount = 0
        }
        lastTranscriptTokenCount = tokens.count

        let effectiveStart = min(transcriptBaselineCount, tokens.count)
        let effectiveTokens = Array(tokens[effectiveStart...])
        if !effectiveTokens.isEmpty, effectiveTokens != lastEffectiveTokens {
            lastEffectiveTokens = effectiveTokens
            state = .listening
            armSilenceTimer(startID: startID)
            if let match = matcher.advance(withNormalizedTokens: effectiveTokens), match.didAdvance {
                scrollTarget = TeleprompterVoiceScrollTarget(id: UUID(), utf16Offset: match.utf16Start)
            }
        }

        if isFinal {
            failStart(startID: startID, state: .failed(
                AppLocalization.text("语音识别已停止，请重新开启")
            ))
        }
    }

    private func armSilenceTimer(startID: UUID) {
        teardown.cancelSilence()
        let cancel = scheduleSilenceCheck { [weak self] in
            guard let self, self.activeStartID == startID, self.state == .listening else { return }
            self.state = .pausedOnSilence
        }
        teardown.setSilenceCancel(cancel)
    }

    private func failStart(startID: UUID, state newState: TeleprompterVoiceFollowState) {
        guard activeStartID == startID else { return }
        activeStartID = nil
        dismissAuthorizationHost()
        teardown.stopAll()
        resetTranscriptTracking()
        state = newState
    }

    private func showAuthorizationHost() {
        dismissAuthorizationHost()
        authorizationPromptHost = presentAuthorizationHost()
    }

    private func dismissAuthorizationHost() {
        authorizationPromptHost?.orderOut(nil)
        authorizationPromptHost?.close()
        authorizationPromptHost = nil
    }
}

private final class TeardownBox: @unchecked Sendable {
    private let lock = NSLock()
    private var session: (any TeleprompterSpeechRecognizing)?
    private var silenceCanceller: (() -> Void)?

    func setSession(_ newSession: any TeleprompterSpeechRecognizing) {
        let previous: (any TeleprompterSpeechRecognizing)?
        lock.lock()
        previous = session
        session = newSession
        lock.unlock()
        previous?.stop()
    }

    func cancelSilence() {
        let currentCancel: (() -> Void)?
        lock.lock()
        currentCancel = silenceCanceller
        silenceCanceller = nil
        lock.unlock()
        currentCancel?()
    }

    func setSilenceCancel(_ cancel: @escaping () -> Void) {
        lock.lock()
        silenceCanceller = cancel
        lock.unlock()
    }

    func stopAll() {
        let currentSession: (any TeleprompterSpeechRecognizing)?
        let currentCancel: (() -> Void)?
        lock.lock()
        currentSession = session
        currentCancel = silenceCanceller
        session = nil
        silenceCanceller = nil
        lock.unlock()
        currentCancel?()
        currentSession?.stop()
    }
}

@MainActor
final class LiveTeleprompterSpeechBackend: TeleprompterSpeechRecognitionBackend {
    private static let audioTeardownQueue = DispatchQueue(
        label: "dev.wzz.zisla.teleprompter.voice.teardown",
        qos: .userInitiated
    )

    func speechAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        switch SFSpeechRecognizer.authorizationStatus() {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestSpeechAuthorization(_ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void) {
        Self.requestSpeechAccess(completion)
    }

    func microphoneAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestMicrophoneAuthorization(_ completion: @escaping @Sendable (Bool) -> Void) {
        Self.requestAudioAccess(completion)
    }

    func startStreaming(
        locale: Locale,
        onTranscript: @escaping @MainActor @Sendable (String, Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError> {
        guard let recognizer = SFSpeechRecognizer(locale: locale),
              recognizer.isAvailable else {
            return .failure(.unavailable(AppLocalization.text("当前语音识别不可用")))
        }

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            return .failure(.unavailable(AppLocalization.text("未检测到可用的麦克风输入")))
        }

        let request = Self.makeRecognitionRequest(
            supportsOnDeviceRecognition: recognizer.supportsOnDeviceRecognition
        )

        let session = LiveRecognitionSession(teardownQueue: Self.audioTeardownQueue)
        let task = Self.startRecognitionTask(
            with: recognizer,
            request: request,
            session: session,
            onTranscript: onTranscript,
            onFailure: onFailure
        )

        let appender = RecognitionRequestAppender(request: request)
        Self.installAudioTap(on: input, appender: appender)
        session.attach(engine: engine, request: request, task: task, recognizer: recognizer)

        do {
            engine.prepare()
            try engine.start()
            return .success(session)
        } catch {
            session.stop()
            return .failure(.failed(error.localizedDescription))
        }
    }

    nonisolated static func makeRecognitionRequest(
        supportsOnDeviceRecognition: Bool
    ) -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = supportsOnDeviceRecognition
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        return request
    }

    nonisolated static func makeAudioTapBlock(
        onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void
    ) -> AVAudioNodeTapBlock {
        // AVAudioEngine invokes tap blocks on a realtime queue, outside MainActor isolation.
        return { buffer, _ in
            onBuffer(buffer)
        }
    }

    nonisolated static func installAudioTap(
        on input: AVAudioInputNode,
        appender: RecognitionRequestAppender
    ) {
        input.installTap(
            onBus: 0,
            bufferSize: 1_024,
            format: nil,
            block: makeAudioTapBlock { buffer in
                appender.append(buffer)
            }
        )
    }

    nonisolated static func makeRecognitionCallback(
        isStopped: @escaping @Sendable () -> Bool,
        onTranscript: @escaping @MainActor @Sendable (String, Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        // Speech invokes recognition callbacks on arbitrary queues, outside MainActor isolation.
        return { result, error in
            if let result {
                let text = result.bestTranscription.formattedString
                let isFinal = result.isFinal
                Task { @MainActor in
                    guard !isStopped() else { return }
                    onTranscript(text, isFinal)
                }
                if isFinal { return }
            }
            if let error {
                let message = error.localizedDescription
                Task { @MainActor in
                    guard !isStopped() else { return }
                    onFailure(message)
                }
            }
        }
    }

    nonisolated private static func startRecognitionTask(
        with recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        session: LiveRecognitionSession,
        onTranscript: @escaping @MainActor @Sendable (String, Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(
            with: request,
            resultHandler: makeRecognitionCallback(
                isStopped: { [weak session] in session?.isStopped ?? true },
                onTranscript: onTranscript,
                onFailure: onFailure
            )
        )
    }

    // System authorization callbacks fire on arbitrary queues outside MainActor isolation.
    nonisolated private static func requestSpeechAccess(
        _ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void
    ) {
        SFSpeechRecognizer.requestAuthorization { status in
            switch status {
            case .authorized: completion(.authorized)
            case .notDetermined: completion(.notDetermined)
            default: completion(.denied)
            }
        }
    }

    nonisolated private static func requestAudioAccess(
        _ completion: @escaping @Sendable (Bool) -> Void
    ) {
        AVCaptureDevice.requestAccess(for: .audio, completionHandler: completion)
    }
}

final class RecognitionRequestAppender: @unchecked Sendable {
    private let request: SFSpeechAudioBufferRecognitionRequest

    init(request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
    }
}

private final class LiveRecognitionSession: TeleprompterSpeechRecognizing, @unchecked Sendable {
    private let lock = NSLock()
    private let teardownQueue: DispatchQueue
    private var stopped = false
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var recognizer: SFSpeechRecognizer?

    init(teardownQueue: DispatchQueue) {
        self.teardownQueue = teardownQueue
    }

    deinit {
        stop()
    }

    var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    func attach(
        engine: AVAudioEngine,
        request: SFSpeechAudioBufferRecognitionRequest,
        task: SFSpeechRecognitionTask,
        recognizer: SFSpeechRecognizer
    ) {
        lock.lock()
        self.engine = engine
        self.request = request
        self.task = task
        self.recognizer = recognizer
        lock.unlock()
    }

    func stop() {
        let engineToStop: AVAudioEngine?
        let requestToEnd: SFSpeechAudioBufferRecognitionRequest?
        let taskToCancel: SFSpeechRecognitionTask?
        lock.lock()
        guard !stopped else {
            lock.unlock()
            return
        }
        stopped = true
        engineToStop = engine
        requestToEnd = request
        taskToCancel = task
        engine = nil
        request = nil
        task = nil
        recognizer = nil
        lock.unlock()

        requestToEnd?.endAudio()
        taskToCancel?.cancel()
        if let engineToStop {
            teardownQueue.async {
                engineToStop.inputNode.removeTap(onBus: 0)
                engineToStop.stop()
            }
        }
    }
}
