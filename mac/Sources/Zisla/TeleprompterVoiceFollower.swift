import AppKit
@preconcurrency import AVFoundation
import Combine
import CoreMedia
import Foundation
import Speech
import ZislaCore
import ZislaKit
import ZislaLipReading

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

enum TeleprompterLipReadingReadiness: Equatable, Sendable {
    case ready(LipReadingLanguage)
    case pluginDisabled
    case modelMissing
}

struct TeleprompterVoiceScrollTarget: Equatable {
    let id: UUID
    let utf16Offset: Int
}

protocol TeleprompterSpeechRecognizing: AnyObject, Sendable {
    func stop()
}

protocol TeleprompterLipReadingCapturing: AnyObject, Sendable {
    func startAndWaitUntilRunning() async -> Bool
    func snapshotCrops(windowSeconds: Double?) async -> [UInt8]?
    func cancel()
}

extension LipReadingCaptureSession: TeleprompterLipReadingCapturing {}

@MainActor
protocol TeleprompterSpeechRecognitionBackend {
    func speechAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus
    func requestSpeechAuthorization(_ completion: @escaping @Sendable (TeleprompterSpeechAuthorizationStatus) -> Void)
    func microphoneAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus
    func requestMicrophoneAuthorization(_ completion: @escaping @Sendable (Bool) -> Void)
    func startStreaming(
        locale: Locale,
        contextualStrings: [String],
        useAlternatives: Bool,
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError>
}

@MainActor
protocol TeleprompterLipReadingBackend {
    func readiness(for locale: Locale) -> TeleprompterLipReadingReadiness
    func cameraAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus
    func requestCameraAuthorization(_ completion: @escaping @Sendable (Bool) -> Void)
    func warmUpModel(_ language: LipReadingLanguage)
    func makeCapture(rollingWindowDuration: Double) -> any TeleprompterLipReadingCapturing
    func recognize(crops: [UInt8], language: LipReadingLanguage) async -> String
}

/// Coordinates streaming speech recognition (macOS 26 SystemDictationSession with legacy SFSpeechRecognizer
/// fallback) and optional LipSense rolling-window lip reading with `TeleprompterSpeechMatcher`.
/// Permissions are requested strictly inside `start()`, and audio/video are never written to disk.
@MainActor
final class TeleprompterVoiceFollower: ObservableObject {
    typealias SilenceScheduler = @MainActor (@escaping @MainActor () -> Void) -> () -> Void
    typealias LipInferenceSleeper = @Sendable () async throws -> Void
    typealias MonotonicClock = @Sendable () -> TimeInterval

    static let lipRollingWindowSeconds: Double = 3.5
    static let lipInferenceInterval: Duration = .milliseconds(1_200)
    static let maxConsecutiveEmptyRestarts = 3

    @Published private(set) var state: TeleprompterVoiceFollowState = .idle
    @Published private(set) var scrollTarget: TeleprompterVoiceScrollTarget?
    @Published private(set) var isLipCaptureActive = false
    @Published var recognitionMode: VoiceInputRecognitionMode {
        didSet {
            guard oldValue != recognitionMode else { return }
            if isActive {
                stop()
                start()
            }
        }
    }

    var isActive: Bool {
        switch state {
        case .requestingPermission, .listening, .pausedOnSilence: true
        default: false
        }
    }

    var statusText: String? {
        switch state {
        case .idle:
            nil
        case .requestingPermission:
            AppLocalization.text("正在准备语音跟随…")
        case .listening:
            switch recognitionMode {
            case .voiceOnly:
                AppLocalization.text("正在聆听")
            case .lipOnly:
                AppLocalization.text("正在唇语跟随")
            case .audioAndLip:
                isLipCaptureActive
                    ? AppLocalization.text("正在综合识别")
                    : AppLocalization.text("正在聆听（仅语音，未启用 LipSense）")
            }
        case .pausedOnSilence:
            AppLocalization.text("静音已暂停")
        case .permissionDenied(let message), .unavailable(let message), .failed(let message):
            message
        }
    }

    private let backend: any TeleprompterSpeechRecognitionBackend
    private let lipReadingBackend: any TeleprompterLipReadingBackend
    private let configuredLanguageProvider: () -> AppLanguage?
    private let localeOverride: Locale?
    private let systemLocale: Locale
    private let scheduleSilenceCheck: SilenceScheduler
    private let sleepForLipInterval: LipInferenceSleeper
    private let now: MonotonicClock
    private let presentAuthorizationHost: () -> NSWindow?
    private let teardown = TeardownBox()

    private var scriptText: String
    private var matcher = TeleprompterSpeechMatcher()
    private var activeStartID: UUID?
    private var activeLocale: Locale = .autoupdatingCurrent
    private var activeContextualStrings: [String] = []
    private var lastTranscriptTokenCount = 0
    private var transcriptBaselineCount = 0
    private var lastEffectiveTokens: [String] = []
    private var lastEffectiveAudioCandidates: [[String]] = []
    private var recentLipText = ""
    private var recentLipTokens: [String] = []
    private var recentLipUpdatedAt: TimeInterval?
    private var lastVisualTokens: [String] = []
    private var sessionReceivedTranscript = false
    private var consecutiveEmptyFinalRestarts = 0
    private var authorizationPromptHost: NSWindow?

    init(
        script: String = "",
        backend: any TeleprompterSpeechRecognitionBackend = LiveTeleprompterSpeechBackend(),
        lipReading: LipReadingPlugin? = nil,
        settingsStore: FeatureSettingsStore? = nil,
        lipReadingBackend: (any TeleprompterLipReadingBackend)? = nil,
        recognitionMode: VoiceInputRecognitionMode? = nil,
        locale: Locale? = nil,
        systemLocale: Locale = .autoupdatingCurrent,
        configuredLanguageProvider: (() -> AppLanguage?)? = nil,
        silenceTimeout: Duration = .milliseconds(1_800),
        scheduleSilenceCheck: SilenceScheduler? = nil,
        sleepForLipInterval: LipInferenceSleeper? = nil,
        now: @escaping MonotonicClock = { ProcessInfo.processInfo.systemUptime },
        presentAuthorizationHost: @escaping () -> NSWindow? = { WindowPlacement.authorizationPromptHost() }
    ) {
        self.scriptText = script
        self.backend = backend
        self.lipReadingBackend = lipReadingBackend ?? LiveTeleprompterLipReadingBackend(plugin: lipReading)
        self.recognitionMode = recognitionMode ?? lipReading?.defaultRecognitionMode ?? .voiceOnly
        self.localeOverride = locale
        self.systemLocale = systemLocale
        self.configuredLanguageProvider = configuredLanguageProvider ?? { settingsStore?.settings.voiceInputLanguage }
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
        self.sleepForLipInterval = sleepForLipInterval ?? {
            try await Task.sleep(for: Self.lipInferenceInterval)
        }
        self.now = now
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
        scriptText = script
        matcher.setScript(script)
        resetTracking()
    }

    /// Moves the matching anchor after a manual scroll and ignores already-spoken words
    /// so cumulative partial results do not snap the teleprompter back to the previous line.
    func reanchor(toUTF16Offset offset: Int) {
        matcher.reanchor(toUTF16Offset: offset)
        transcriptBaselineCount = lastTranscriptTokenCount
        lastEffectiveTokens = []
        lastEffectiveAudioCandidates = []
        recentLipText = ""
        recentLipTokens = []
        recentLipUpdatedAt = nil
        lastVisualTokens = []
    }

    func start() {
        guard !isActive, !matcher.tokens.isEmpty else { return }
        let startID = UUID()
        activeStartID = startID
        activeLocale = localeOverride ?? TeleprompterSpeechMatcher.preferredRecognitionLocale(
            script: scriptText,
            configuredLanguage: configuredLanguageProvider(),
            systemLocale: systemLocale
        )
        activeContextualStrings = TeleprompterSpeechMatcher.contextualStrings(from: scriptText)
        resetTracking()
        consecutiveEmptyFinalRestarts = 0
        isLipCaptureActive = false
        state = .requestingPermission

        if recognitionMode == .lipOnly {
            checkLipOnlyReadinessAndStart(startID: startID)
        } else {
            checkSpeechAuthorization(startID: startID)
        }
    }

    func stop() {
        activeStartID = nil
        dismissAuthorizationHost()
        teardown.stopAll()
        isLipCaptureActive = false
        consecutiveEmptyFinalRestarts = 0
        resetTracking()
        state = .idle
    }

    private func resetTracking() {
        lastTranscriptTokenCount = 0
        transcriptBaselineCount = 0
        lastEffectiveTokens = []
        lastEffectiveAudioCandidates = []
        recentLipText = ""
        recentLipTokens = []
        recentLipUpdatedAt = nil
        lastVisualTokens = []
        sessionReceivedTranscript = false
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
            beginAudioAndOptionalLip(startID: startID)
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
                    self.beginAudioAndOptionalLip(startID: startID)
                }
            }
        }
    }

    private func beginAudioAndOptionalLip(startID: UUID) {
        guard beginAudioStreaming(startID: startID) else { return }
        if recognitionMode == .audioAndLip {
            checkAndStartCombinedLipReading(startID: startID)
        }
    }

    @discardableResult
    private func beginAudioStreaming(startID: UUID) -> Bool {
        let result = backend.startStreaming(
            locale: activeLocale,
            contextualStrings: activeContextualStrings,
            useAlternatives: recognitionMode == .audioAndLip,
            onTranscript: { [weak self] candidates, isFinal in
                self?.handleTranscript(candidates, isFinal: isFinal, startID: startID)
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
            return true
        case .failure(.unavailable(let message)):
            failStart(startID: startID, state: .unavailable(message))
            return false
        case .failure(.failed(let message)):
            failStart(startID: startID, state: .failed(message))
            return false
        }
    }

    private func checkLipOnlyReadinessAndStart(startID: UUID) {
        switch lipReadingBackend.readiness(for: activeLocale) {
        case .pluginDisabled:
            failStart(startID: startID, state: .unavailable(
                AppLocalization.text("请先在「设置 → 插件」中启用 LipSense")
            ))
        case .modelMissing:
            failStart(startID: startID, state: .unavailable(
                AppLocalization.text("请先在「设置 → 语音输入」中下载当前语言模型")
            ))
        case .ready(let language):
            switch lipReadingBackend.cameraAuthorizationStatus() {
            case .authorized:
                startLipCapture(startID: startID, language: language, required: true)
            case .denied:
                failStart(startID: startID, state: .permissionDenied(
                    AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
                ))
            case .notDetermined:
                showAuthorizationHost()
                lipReadingBackend.requestCameraAuthorization { [weak self] granted in
                    Task { @MainActor [weak self] in
                        guard let self, self.activeStartID == startID else { return }
                        self.dismissAuthorizationHost()
                        guard granted else {
                            self.failStart(startID: startID, state: .permissionDenied(
                                AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
                            ))
                            return
                        }
                        self.startLipCapture(startID: startID, language: language, required: true)
                    }
                }
            }
        }
    }

    private func checkAndStartCombinedLipReading(startID: UUID) {
        guard case .ready(let language) = lipReadingBackend.readiness(for: activeLocale) else {
            isLipCaptureActive = false
            return
        }
        switch lipReadingBackend.cameraAuthorizationStatus() {
        case .authorized:
            startLipCapture(startID: startID, language: language, required: false)
        case .denied:
            isLipCaptureActive = false
        case .notDetermined:
            showAuthorizationHost()
            lipReadingBackend.requestCameraAuthorization { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self, self.activeStartID == startID else { return }
                    self.dismissAuthorizationHost()
                    guard granted else {
                        self.isLipCaptureActive = false
                        return
                    }
                    self.startLipCapture(startID: startID, language: language, required: false)
                }
            }
        }
    }

    private func startLipCapture(startID: UUID, language: LipReadingLanguage, required: Bool) {
        guard activeStartID == startID else { return }
        let capture = lipReadingBackend.makeCapture(rollingWindowDuration: Self.lipRollingWindowSeconds)
        lipReadingBackend.warmUpModel(language)
        Task { [weak self] in
            let started = await capture.startAndWaitUntilRunning()
            guard let self, self.activeStartID == startID else {
                capture.cancel()
                return
            }
            guard started else {
                capture.cancel()
                self.isLipCaptureActive = false
                if required {
                    self.failStart(startID: startID, state: .failed(
                        AppLocalization.text("无法开启摄像头")
                    ))
                }
                return
            }
            self.teardown.setLipCapture(capture)
            self.isLipCaptureActive = true
            if required {
                self.state = .listening
                self.armSilenceTimer(startID: startID)
            }
            let loopTask = Task { @MainActor [weak self] in
                while !Task.isCancelled {
                    do {
                        try await self?.sleepForLipInterval()
                    } catch {
                        return
                    }
                    guard let self, self.activeStartID == startID, !Task.isCancelled else { return }
                    guard let crops = await capture.snapshotCrops(windowSeconds: Self.lipRollingWindowSeconds),
                          !Task.isCancelled,
                          self.activeStartID == startID else {
                        continue
                    }
                    let visualText = await self.lipReadingBackend.recognize(crops: crops, language: language)
                    guard !Task.isCancelled, self.activeStartID == startID else { return }
                    self.handleVisualTranscript(visualText, startID: startID)
                }
            }
            self.teardown.setLipLoopTask(loopTask)
        }
    }

    private func handleTranscript(_ rawCandidates: [String], isFinal: Bool, startID: UUID) {
        guard activeStartID == startID else { return }
        let candidateTexts = rawCandidates
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let tokenizedCandidates = candidateTexts.map {
            (text: $0, tokens: TeleprompterSpeechMatcher.normalizedTokenTexts(from: $0))
        }.filter { !$0.tokens.isEmpty }

        if let primary = tokenizedCandidates.first {
            sessionReceivedTranscript = true
            if primary.tokens.count < lastTranscriptTokenCount {
                transcriptBaselineCount = 0
            }
            lastTranscriptTokenCount = primary.tokens.count

            let effectiveStart = min(transcriptBaselineCount, primary.tokens.count)
            let effectivePrimary = Array(primary.tokens[effectiveStart...])
            if !effectivePrimary.isEmpty, effectivePrimary != lastEffectiveTokens {
                lastEffectiveTokens = effectivePrimary
                let effectiveCandidates = tokenizedCandidates.compactMap { entry -> [String]? in
                    let start = min(transcriptBaselineCount, entry.tokens.count)
                    let slice = Array(entry.tokens[start...])
                    return slice.isEmpty ? nil : slice
                }
                lastEffectiveAudioCandidates = effectiveCandidates
                state = .listening
                armSilenceTimer(startID: startID)

                let orderedAudioCandidates = orderedCandidatesWithLipFusion(
                    tokenized: effectiveCandidates
                )
                let lipTokens = freshLipTokens()
                if let match = matcher.advance(audioCandidates: orderedAudioCandidates, visualTokens: lipTokens),
                   match.didAdvance {
                    scrollTarget = TeleprompterVoiceScrollTarget(id: UUID(), utf16Offset: match.utf16Start)
                }
            }
        }

        if isFinal {
            if sessionReceivedTranscript {
                consecutiveEmptyFinalRestarts = 0
            } else {
                consecutiveEmptyFinalRestarts += 1
            }
            guard consecutiveEmptyFinalRestarts <= Self.maxConsecutiveEmptyRestarts else {
                failStart(startID: startID, state: .failed(
                    AppLocalization.text("语音识别已停止，请重新开启")
                ))
                return
            }
            // Restart streaming without resetting matcher.cursor so recognition continues past Apple's session cap.
            teardown.stopAudio()
            lastTranscriptTokenCount = 0
            transcriptBaselineCount = 0
            lastEffectiveTokens = []
            lastEffectiveAudioCandidates = []
            sessionReceivedTranscript = false
            beginAudioStreaming(startID: startID)
        }
    }

    private func handleVisualTranscript(_ visualText: String, startID: UUID) {
        guard activeStartID == startID else { return }
        let trimmed = visualText.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = TeleprompterSpeechMatcher.normalizedTokenTexts(from: trimmed)
        guard !tokens.isEmpty, tokens != lastVisualTokens else { return }
        lastVisualTokens = tokens
        recentLipText = trimmed
        recentLipTokens = tokens
        recentLipUpdatedAt = now()
        state = .listening
        armSilenceTimer(startID: startID)

        let audioCandidates = recognitionMode == .audioAndLip ? lastEffectiveAudioCandidates : []
        if let match = matcher.advance(audioCandidates: audioCandidates, visualTokens: tokens),
           match.didAdvance {
            scrollTarget = TeleprompterVoiceScrollTarget(id: UUID(), utf16Offset: match.utf16Start)
        }
    }

    private func freshLipTokens() -> [String] {
        guard let updatedAt = recentLipUpdatedAt,
              now() - updatedAt <= Self.lipRollingWindowSeconds else {
            return []
        }
        return recentLipTokens
    }

    private func orderedCandidatesWithLipFusion(
        tokenized: [[String]]
    ) -> [[String]] {
        let lipTokens = freshLipTokens()
        guard recognitionMode == .audioAndLip,
              !lipTokens.isEmpty,
              tokenized.count >= 2,
              !recentLipText.isEmpty else {
            return tokenized
        }
        // Slice each cumulative transcript candidate to the rolling lip window length so
        // `LipReadingFusion.select` compares matching time spans instead of full histories.
        let tailTexts = tokenized.map { tokens -> String in
            let tail = tokens.suffix(lipTokens.count)
            let hasCJK = tail.contains { token in
                token.unicodeScalars.contains { $0.properties.isIdeographic }
            }
            return tail.joined(separator: hasCJK ? "" : " ")
        }
        let selected = LipReadingFusion.select(tailTexts, visual: recentLipText)
        guard let winnerIndex = tailTexts.firstIndex(of: selected), winnerIndex > 0 else {
            return tokenized
        }
        var reordered = tokenized
        let winner = reordered.remove(at: winnerIndex)
        reordered.insert(winner, at: 0)
        return reordered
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
        isLipCaptureActive = false
        consecutiveEmptyFinalRestarts = 0
        resetTracking()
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

@MainActor
final class SystemDictationSegmentAssembler {
    struct Segment {
        let range: CMTimeRange
        let text: String
        let alternatives: [String]
    }

    static let maxCandidates = 8
    private var segments: [Segment] = []

    func update(range: CMTimeRange, text: String, alternatives: [String]) -> [String] {
        segments.removeAll { segment in
            CMTimeCompare(CMTimeRangeGetEnd(segment.range), range.start) > 0
                && CMTimeCompare(CMTimeRangeGetEnd(range), segment.range.start) > 0
        }
        segments.append(Segment(range: range, text: text, alternatives: alternatives))
        segments.sort {
            CMTimeCompare($0.range.start, $1.range.start) < 0
        }

        var candidates: [String] = []
        var seen = Set<String>()
        func appendCandidate(_ candidate: String) {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            candidates.append(trimmed)
        }

        let baseParts = segments.map(\.text)
        appendCandidate(baseParts.joined())
        for index in segments.indices {
            for alternative in segments[index].alternatives {
                var parts = baseParts
                parts[index] = alternative
                appendCandidate(parts.joined())
                if candidates.count >= Self.maxCandidates {
                    return candidates
                }
            }
        }
        return candidates
    }
}

private final class TeardownBox: @unchecked Sendable {
    private let lock = NSLock()
    private var session: (any TeleprompterSpeechRecognizing)?
    private var lipCapture: (any TeleprompterLipReadingCapturing)?
    private var lipLoopTask: Task<Void, Never>?
    private var silenceCanceller: (() -> Void)?

    func setSession(_ newSession: any TeleprompterSpeechRecognizing) {
        let previous: (any TeleprompterSpeechRecognizing)?
        lock.lock()
        previous = session
        session = newSession
        lock.unlock()
        previous?.stop()
    }

    func stopAudio() {
        let currentSession: (any TeleprompterSpeechRecognizing)?
        lock.lock()
        currentSession = session
        session = nil
        lock.unlock()
        currentSession?.stop()
    }

    func setLipCapture(_ capture: any TeleprompterLipReadingCapturing) {
        let previous: (any TeleprompterLipReadingCapturing)?
        lock.lock()
        previous = lipCapture
        lipCapture = capture
        lock.unlock()
        previous?.cancel()
    }

    func setLipLoopTask(_ task: Task<Void, Never>) {
        let previous: Task<Void, Never>?
        lock.lock()
        previous = lipLoopTask
        lipLoopTask = task
        lock.unlock()
        previous?.cancel()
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
        let currentLipCapture: (any TeleprompterLipReadingCapturing)?
        let currentLipLoop: Task<Void, Never>?
        let currentCancel: (() -> Void)?
        lock.lock()
        currentSession = session
        currentLipCapture = lipCapture
        currentLipLoop = lipLoopTask
        currentCancel = silenceCanceller
        session = nil
        lipCapture = nil
        lipLoopTask = nil
        silenceCanceller = nil
        lock.unlock()
        currentCancel?()
        currentLipLoop?.cancel()
        currentLipCapture?.cancel()
        currentSession?.stop()
    }
}

@MainActor
final class LiveTeleprompterLipReadingBackend: TeleprompterLipReadingBackend {
    private weak var plugin: LipReadingPlugin?

    init(plugin: LipReadingPlugin?) {
        self.plugin = plugin
    }

    func readiness(for locale: Locale) -> TeleprompterLipReadingReadiness {
        guard let plugin, plugin.isEnabled else { return .pluginDisabled }
        let language = LipReadingLanguage(locale: locale)
        plugin.refreshState(language)
        guard let language,
              plugin.downloadStates[language] == .installed,
              LipReadingModelStore.installedFiles(in: plugin.modelDirectory, language: language) != nil else {
            return .modelMissing
        }
        return .ready(language)
    }

    func cameraAuthorizationStatus() -> TeleprompterSpeechAuthorizationStatus {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: .authorized
        case .notDetermined: .notDetermined
        default: .denied
        }
    }

    func requestCameraAuthorization(_ completion: @escaping @Sendable (Bool) -> Void) {
        Self.requestVideoAccess(completion)
    }

    func warmUpModel(_ language: LipReadingLanguage) {
        plugin?.warmUpModel(language)
    }

    func makeCapture(rollingWindowDuration: Double) -> any TeleprompterLipReadingCapturing {
        LipReadingCaptureSession(
            deviceProvider: LipReadingCaptureSession.defaultCamera,
            rollingWindowDuration: rollingWindowDuration
        )
    }

    func recognize(crops: [UInt8], language: LipReadingLanguage) async -> String {
        guard let plugin else { return "" }
        return await plugin.recognize(crops: crops, language: language)
    }

    nonisolated private static func requestVideoAccess(
        _ completion: @escaping @Sendable (Bool) -> Void
    ) {
        AVCaptureDevice.requestAccess(for: .video, completionHandler: completion)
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
        contextualStrings: [String],
        useAlternatives: Bool,
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<any TeleprompterSpeechRecognizing, TeleprompterVoiceFollowStartError> {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let preparedFormat = input.outputFormat(forBus: 0)
        guard preparedFormat.sampleRate > 0, preparedFormat.channelCount > 0 else {
            return .failure(.unavailable(AppLocalization.text("未检测到可用的麦克风输入")))
        }

        if #available(macOS 26.0, *) {
            let session = LiveRecognitionSession(teardownQueue: Self.audioTeardownQueue)
            let setupTask = Task { @MainActor [weak self] in
                guard let self, !session.isStopped else { return }
                let assembler = SystemDictationSegmentAssembler()
                do {
                    let dictationSession = try await SystemDictationSession(
                        sourceFormat: preparedFormat,
                        contextualStrings: contextualStrings,
                        locale: locale,
                        useAlternatives: useAlternatives,
                        onResult: { range, text, alternatives in
                            guard !session.isStopped else { return }
                            let candidates = assembler.update(range: range, text: text, alternatives: alternatives)
                            onTranscript(candidates, false)
                        },
                        onError: { error in
                            let message = error.localizedDescription
                            Task { @MainActor in
                                guard !session.isStopped else { return }
                                onFailure(message)
                            }
                        }
                    )
                    guard !session.isStopped else {
                        dictationSession.cancel()
                        return
                    }
                    let liveFormat = input.outputFormat(forBus: 0)
                    guard liveFormat.sampleRate > 0,
                          liveFormat.channelCount > 0,
                          !VoiceInputController.audioTapFormatNeedsRefresh(
                              preparedFormat: preparedFormat,
                              liveFormat: liveFormat
                          ) else {
                        dictationSession.cancel()
                        self.startLegacyIntoSession(
                            session: session,
                            locale: locale,
                            contextualStrings: contextualStrings,
                            onTranscript: onTranscript,
                            onFailure: onFailure
                        )
                        return
                    }
                    Self.installBufferTap(on: input) { buffer in
                        dictationSession.append(buffer)
                    }
                    session.attachSystemDictation(engine: engine, cancelDictation: {
                        dictationSession.cancel()
                    })
                    do {
                        engine.prepare()
                        try engine.start()
                    } catch {
                        session.stop()
                        onFailure(error.localizedDescription)
                    }
                } catch {
                    guard !session.isStopped else { return }
                    self.startLegacyIntoSession(
                        session: session,
                        locale: locale,
                        contextualStrings: contextualStrings,
                        onTranscript: onTranscript,
                        onFailure: onFailure
                    )
                }
            }
            session.attachSetupTask(setupTask)
            return .success(session)
        }

        let session = LiveRecognitionSession(teardownQueue: Self.audioTeardownQueue)
        switch attachLegacyRecognition(
            to: session,
            locale: locale,
            contextualStrings: contextualStrings,
            onTranscript: onTranscript,
            onFailure: onFailure
        ) {
        case .success:
            return .success(session)
        case .failure(let error):
            return .failure(error)
        }
    }

    private func startLegacyIntoSession(
        session: LiveRecognitionSession,
        locale: Locale,
        contextualStrings: [String],
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) {
        guard !session.isStopped else { return }
        if case .failure(let error) = attachLegacyRecognition(
            to: session,
            locale: locale,
            contextualStrings: contextualStrings,
            onTranscript: onTranscript,
            onFailure: onFailure
        ) {
            let message = switch error {
            case .unavailable(let text), .failed(let text): text
            }
            onFailure(message)
        }
    }

    private func attachLegacyRecognition(
        to session: LiveRecognitionSession,
        locale: Locale,
        contextualStrings: [String],
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> Result<Void, TeleprompterVoiceFollowStartError> {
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

        let request = Self.makeRecognitionRequest(contextualStrings: contextualStrings)
        let task = Self.startRecognitionTask(
            with: recognizer,
            request: request,
            session: session,
            onTranscript: onTranscript,
            onFailure: onFailure
        )

        let appender = RecognitionRequestAppender(request: request)
        Self.installAudioTap(on: input, appender: appender)
        session.attachLegacy(engine: engine, request: request, task: task, recognizer: recognizer)

        do {
            engine.prepare()
            try engine.start()
            return .success(())
        } catch {
            session.stop()
            return .failure(.failed(error.localizedDescription))
        }
    }

    nonisolated static func makeRecognitionRequest(
        contextualStrings: [String] = []
    ) -> SFSpeechAudioBufferRecognitionRequest {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        request.contextualStrings = contextualStrings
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

    nonisolated static func installBufferTap(
        on input: AVAudioInputNode,
        onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void
    ) {
        input.installTap(
            onBus: 0,
            bufferSize: 1_024,
            format: nil,
            block: makeAudioTapBlock(onBuffer: onBuffer)
        )
    }

    nonisolated static func installAudioTap(
        on input: AVAudioInputNode,
        appender: RecognitionRequestAppender
    ) {
        installBufferTap(on: input) { buffer in
            appender.append(buffer)
        }
    }

    nonisolated static func makeRecognitionCallback(
        isStopped: @escaping @Sendable () -> Bool,
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
        onFailure: @escaping @MainActor @Sendable (String) -> Void
    ) -> (SFSpeechRecognitionResult?, (any Error)?) -> Void {
        // Speech invokes recognition callbacks on arbitrary queues, outside MainActor isolation.
        return { result, error in
            if let result {
                var candidates: [String] = []
                var seen = Set<String>()
                for raw in [result.bestTranscription.formattedString] + result.transcriptions.map(\.formattedString) {
                    if !raw.isEmpty, seen.insert(raw).inserted {
                        candidates.append(raw)
                    }
                }
                let isFinal = result.isFinal
                Task { @MainActor in
                    guard !isStopped() else { return }
                    onTranscript(candidates, isFinal)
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
        onTranscript: @escaping @MainActor @Sendable ([String], Bool) -> Void,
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
    private var setupTask: Task<Void, Never>?
    private var cancelSystemDictation: (@Sendable () -> Void)?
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

    func attachSetupTask(_ task: Task<Void, Never>) {
        lock.lock()
        let alreadyStopped = stopped
        if !alreadyStopped {
            setupTask = task
        }
        lock.unlock()
        if alreadyStopped {
            task.cancel()
        }
    }

    func attachSystemDictation(
        engine: AVAudioEngine,
        cancelDictation: @escaping @Sendable () -> Void
    ) {
        lock.lock()
        let alreadyStopped = stopped
        if !alreadyStopped {
            self.engine = engine
            cancelSystemDictation = cancelDictation
        }
        lock.unlock()
        if alreadyStopped {
            cancelDictation()
            teardownQueue.async {
                engine.inputNode.removeTap(onBus: 0)
                engine.stop()
            }
        }
    }

    func attachLegacy(
        engine: AVAudioEngine,
        request: SFSpeechAudioBufferRecognitionRequest,
        task: SFSpeechRecognitionTask,
        recognizer: SFSpeechRecognizer
    ) {
        lock.lock()
        let alreadyStopped = stopped
        if !alreadyStopped {
            self.engine = engine
            self.request = request
            self.task = task
            self.recognizer = recognizer
        }
        lock.unlock()
        if alreadyStopped {
            request.endAudio()
            task.cancel()
            teardownQueue.async {
                engine.inputNode.removeTap(onBus: 0)
                engine.stop()
            }
        }
    }

    func stop() {
        let setupToCancel: Task<Void, Never>?
        let dictationToCancel: (@Sendable () -> Void)?
        let engineToStop: AVAudioEngine?
        let requestToEnd: SFSpeechAudioBufferRecognitionRequest?
        let taskToCancel: SFSpeechRecognitionTask?
        lock.lock()
        guard !stopped else {
            lock.unlock()
            return
        }
        stopped = true
        setupToCancel = setupTask
        dictationToCancel = cancelSystemDictation
        engineToStop = engine
        requestToEnd = request
        taskToCancel = task
        setupTask = nil
        cancelSystemDictation = nil
        engine = nil
        request = nil
        task = nil
        recognizer = nil
        lock.unlock()

        setupToCancel?.cancel()
        dictationToCancel?()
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
