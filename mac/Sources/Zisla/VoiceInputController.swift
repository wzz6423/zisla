import AppKit
@preconcurrency import AVFoundation
import Combine
import CoreMedia
import ZislaCore
import ZislaKit
import ZislaLipReading
import Speech

/// Microphone and speech recognition permissions are requested only after the user explicitly taps.
@MainActor
final class VoiceInputController: ObservableObject {
    private static let audioTeardownQueue = DispatchQueue(label: "dev.wzz.zisla.voice.teardown", qos: .userInitiated)
    private static let maximumSystemDictationFormatRetries = 2

    @Published private(set) var isRecording = false
    @Published private(set) var isPreparing = false
    @Published private(set) var transcript = ""
    @Published private(set) var errorDescription: String?
    @Published private(set) var activeRecognitionMode: VoiceInputRecognitionMode = .voiceOnly
    @Published private(set) var translationTargetLanguage: VoiceTranslationTargetLanguage?
    @Published private(set) var audioLevel: Float = 0
    /// Whether the recognition service is still processing a final result after recording has stopped.
    private var isFinalizingTranscript = false
    private var lastAudioLevelTimestamp: TimeInterval?

    /// Drives the in-island recording surface. Presentation must not wait for `isRecording`:
    /// permission round-trips and the dictation engine's first-run setup take up to a second, so the
    /// surface would appear long after the keypress that asked for it.
    var isCapturingInput: Bool { isPreparing || isRecording }

    /// `isCapturingInput` as a publisher for the panel-sizing pipeline. Both assignments that hand
    /// preparation over to recording keep the combined value true, so it never dips mid-take.
    var isCapturingInputPublisher: AnyPublisher<Bool, Never> {
        $isPreparing
            .combineLatest($isRecording)
            .map { $0 || $1 }
            .removeDuplicates()
            .eraseToAnyPublisher()
    }

    private let transcriptOnly: Bool
    internal var makeLipReadingCapture: @MainActor () -> any VoiceInputLipReadingCapturing
    private let recognizeLipReading: @MainActor (LipReadingPlugin, [UInt8], LipReadingLanguage) async -> String
    private let warmUpLipReading: @MainActor (LipReadingPlugin, LipReadingLanguage) -> Void

    init(
        transcriptOnly: Bool = false,
        makeLipReadingCapture: @escaping @MainActor () -> any VoiceInputLipReadingCapturing = { LipReadingCaptureSession() },
        recognizeLipReading: @escaping @MainActor (LipReadingPlugin, [UInt8], LipReadingLanguage) async -> String = { plugin, crops, language in
            await plugin.recognize(crops: crops, language: language)
        },
        warmUpLipReading: @escaping @MainActor (LipReadingPlugin, LipReadingLanguage) -> Void = { plugin, language in
            plugin.warmUpModel(language)
        }
    ) {
        self.transcriptOnly = transcriptOnly
        self.makeLipReadingCapture = makeLipReadingCapture
        self.recognizeLipReading = recognizeLipReading
        self.warmUpLipReading = warmUpLipReading
    }

    private var recognizer: SFSpeechRecognizer?
    private var engine: AVAudioEngine?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var pendingStartID: UUID?
    private var recordingID: UUID?
    private var recordingStartedAt: Date?
    private var recordingFileURL: URL?
    private var recordingFile: AVAudioFile?
    private var tapInstalled = false
    private var finalizationTask: Task<Void, Never>?
    private var authorizationPromptHost: NSWindow?
    private var contextualStrings: [String] = []
    private var systemDictationSegments: [DictationTranscriptSegment] = []
    private var systemDictationSession: (any DictationSession)?
    private var lipReadingCapture: (any VoiceInputLipReadingCapturing)?
    private var lipReadingLanguage: LipReadingLanguage?
    private var lipReadingInferenceTask: Task<String, Never>?
    internal var transcriptAlternatives: [String] = []
    internal var waitingForLipReading = false

    weak var lipReading: LipReadingPlugin?
    var cameraAuthorizationStatus: () -> AVAuthorizationStatus = { AVCaptureDevice.authorizationStatus(for: .video) }
    var onRecordingWillStart: (() -> Void)?
    var onTranscriptCompleted: ((VoiceRecordingResult) -> Void)?

    func setContextualStrings(_ strings: [String]) {
        var seen = Set<String>()
        contextualStrings = strings.filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    func toggle(mode: VoiceInputRecognitionMode? = nil, translationTarget: VoiceTranslationTargetLanguage? = nil) {
        if isRecording || isPreparing {
            stop()
        } else {
            start(mode: mode, translationTarget: translationTarget)
        }
    }

    /// Push-to-talk mode: recording starts when the shortcut key is pressed.
    func start(mode: VoiceInputRecognitionMode? = nil, translationTarget: VoiceTranslationTargetLanguage? = nil) {
        guard !isRecording, !isPreparing else { return }
        // The previous take may still be waiting for its final result; deliver it now instead of
        // swallowing this keypress for the whole finalization window.
        if let recordingID { finishRecording(recordingID: recordingID, useLipReading: false) }
        let mode = mode ?? lipReading?.defaultRecognitionMode ?? .voiceOnly
        activeRecognitionMode = mode
        translationTargetLanguage = translationTarget
        let startID = UUID()
        pendingStartID = startID
        isPreparing = true
        onRecordingWillStart?()
        if mode == .lipOnly {
            requestCameraAndStartLipOnly(startID: startID)
        } else {
            requestPermissionsAndStart(startID: startID)
        }
    }

    func stop() {
        let wasPreparing = isPreparing
        pendingStartID = nil
        isPreparing = false
        dismissAuthorizationPromptHost()
        if wasPreparing, !isRecording {
            lipReadingCapture?.cancel()
            lipReadingCapture = nil
            lipReadingLanguage = nil
            return
        }
        guard let recordingID, isRecording else { return }
        stopAudioInput(for: recordingID)
    }

    func stopAndWaitForFinalTranscript() async -> String {
        stop()
        while let finalization = finalizationTask {
            await finalization.value
            if !isFinalizingTranscript { break }
        }
        return transcript
    }

    func cancel() {
        pendingStartID = nil
        isPreparing = false
        dismissAuthorizationPromptHost()
        clearRecordingResources(deleteAudioFile: true)
    }

    private func requestPermissionsAndStart(startID: UUID) {
        guard pendingStartID == startID else { return }
        errorDescription = nil
        // The island surface is already on screen at this point, and the recognizers only reset the
        // transcript once they are live — leaving the previous take's text on display until then.
        transcript = ""
        // Already-granted permissions still cost two async TCC round-trips before capture can begin,
        // which delays the first words of a take; go straight to the microphone check instead.
        guard SFSpeechRecognizer.authorizationStatus() != .authorized else {
            requestMicrophoneAccess(startID: startID)
            return
        }
        if SFSpeechRecognizer.authorizationStatus() == .notDetermined {
            presentAuthorizationPromptHost()
        }
        Self.requestSpeechAuthorization { [weak self] status in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.pendingStartID == startID else { return }
                self.dismissAuthorizationPromptHost()
                guard status == .authorized else {
                    self.finishPendingStart(
                        with: AppLocalization.text("未获得语音识别权限。请在系统设置的“隐私与安全性 > 语音识别”中允许 zisla。")
                    )
                    return
                }
                self.requestMicrophoneAccess(startID: startID)
            }
        }
    }

    private func requestMicrophoneAccess(startID: UUID) {
        guard AVCaptureDevice.authorizationStatus(for: .audio) != .authorized else {
            startRecording(startID: startID)
            return
        }
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            presentAuthorizationPromptHost()
        }
        Self.requestAudioAccess { [weak self] granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard self.pendingStartID == startID else { return }
                self.dismissAuthorizationPromptHost()
                guard granted else {
                    self.finishPendingStart(
                        with: AppLocalization.text("未获得麦克风权限。请在系统设置的“隐私与安全性 > 麦克风”中允许 zisla。")
                    )
                    return
                }
                self.startRecording(startID: startID)
            }
        }
    }

    private func requestCameraAndStartLipOnly(startID: UUID) {
        guard pendingStartID == startID else { return }
        errorDescription = nil
        transcript = ""
        guard let lipReading, lipReading.isEnabled else {
            finishPendingStart(with: AppLocalization.text("请先在「设置 → 插件」中启用 LipSense"))
            return
        }
        let locale = lipReading.recognitionLocale
        lipReading.refreshState(LipReadingLanguage(locale: locale))
        guard let language = LipReadingLanguage(locale: locale),
              lipReading.downloadStates[language] == .installed,
              LipReadingModelStore.installedFiles(in: lipReading.modelDirectory, language: language) != nil else {
            finishPendingStart(with: AppLocalization.text("请先在「设置 → 语音输入」中下载当前语言模型"))
            return
        }
        switch cameraAuthorizationStatus() {
        case .authorized:
            beginLipOnlyCapture(startID: startID, language: language)
        case .notDetermined:
            presentAuthorizationPromptHost()
            Self.requestVideoAccess { [weak self] granted in
                Task { @MainActor [weak self] in
                    guard let self, self.pendingStartID == startID else { return }
                    self.dismissAuthorizationPromptHost()
                    guard granted else {
                        self.finishPendingStart(
                            with: AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
                        )
                        return
                    }
                    self.beginLipOnlyCapture(startID: startID, language: language)
                }
            }
        case .denied, .restricted:
            finishPendingStart(
                with: AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
            )
        @unknown default:
            finishPendingStart(
                with: AppLocalization.text("未获得摄像头权限。请在系统设置的“隐私与安全性 > 摄像头”中允许 zisla。")
            )
        }
    }

    private func beginLipOnlyCapture(startID: UUID, language: LipReadingLanguage) {
        guard pendingStartID == startID, let lipReading else { return }
        resetTranscriptAndLipReadingWaitState()
        let capture = makeLipReadingCapture()
        lipReadingCapture = capture
        lipReadingLanguage = language
        warmUpLipReading(lipReading, language)
        Task { [weak self] in
            let started = await capture.startAndWaitUntilRunning()
            guard let self, self.pendingStartID == startID else {
                capture.cancel()
                return
            }
            guard started else {
                capture.cancel()
                if self.lipReadingCapture === capture {
                    self.lipReadingCapture = nil
                    self.lipReadingLanguage = nil
                }
                self.finishPendingStart(with: AppLocalization.text("无法开启摄像头"))
                return
            }
            self.resetTranscriptAndLipReadingWaitState()
            self.recordingID = UUID()
            self.recordingStartedAt = Date()
            self.finishPreparingIntoRecording()
        }
    }

    internal func resetTranscriptAndLipReadingWaitState() {
        transcript = ""
        transcriptAlternatives = []
        waitingForLipReading = false
    }

    nonisolated private static func requestVideoAccess(
        _ completion: @escaping @Sendable (Bool) -> Void
    ) {
        AVCaptureDevice.requestAccess(for: .video, completionHandler: completion)
    }

    private func finishPendingStart(with errorDescription: String) {
        pendingStartID = nil
        isPreparing = false
        dismissAuthorizationPromptHost()
        self.errorDescription = errorDescription
    }

    private func presentAuthorizationPromptHost() {
        dismissAuthorizationPromptHost()
        authorizationPromptHost = WindowPlacement.authorizationPromptHost()
    }

    private func dismissAuthorizationPromptHost() {
        authorizationPromptHost?.orderOut(nil)
        authorizationPromptHost?.close()
        authorizationPromptHost = nil
    }

    // System authorization callbacks may fire on any queue and cannot inherit the controller's main-actor isolation.
    nonisolated private static func requestSpeechAuthorization(
        _ completion: @escaping @Sendable (SFSpeechRecognizerAuthorizationStatus) -> Void
    ) {
        SFSpeechRecognizer.requestAuthorization(completion)
    }

    nonisolated private static func requestAudioAccess(
        _ completion: @escaping @Sendable (Bool) -> Void
    ) {
        AVCaptureDevice.requestAccess(for: .audio, completionHandler: completion)
    }

    nonisolated static func makeAudioTapHandler(
        recordingFile: AVAudioFile?,
        recordingID: UUID,
        onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
        onLevel: (@Sendable (Float) -> Void)? = nil,
        onWriteFailure: @escaping @Sendable (UUID, Error) -> Void
    ) -> AVAudioNodeTapBlock {
        // AVAudioEngine invokes tap blocks on a realtime queue, outside MainActor isolation.
        return { buffer, _ in
            onBuffer(buffer)
            if let onLevel {
                onLevel(VoiceAudioLevelMeter.normalizedLevel(from: buffer))
            }
            do {
                try recordingFile?.write(from: buffer)
            } catch {
                onWriteFailure(recordingID, error)
            }
        }
    }

    nonisolated static func audioTapFormatNeedsRefresh(
        preparedFormat: AVAudioFormat,
        liveFormat: AVAudioFormat
    ) -> Bool {
        preparedFormat.sampleRate != liveFormat.sampleRate
            || preparedFormat.channelCount != liveFormat.channelCount
            || preparedFormat.commonFormat != liveFormat.commonFormat
            || preparedFormat.isInterleaved != liveFormat.isInterleaved
    }

    nonisolated private static func installAudioTap(
        on input: AVAudioInputNode,
        recordingFile: AVAudioFile?,
        recordingID: UUID,
        onBuffer: @escaping @Sendable (AVAudioPCMBuffer) -> Void,
        onLevel: (@Sendable (Float) -> Void)? = nil,
        onWriteFailure: @escaping @Sendable (UUID, Error) -> Void
    ) {
        input.installTap(
            onBus: 0,
            bufferSize: 1_024,
            // The input device can change while dictation prepares asynchronously. Passing a cached
            // format here makes AVFAudio raise an Objective-C exception instead of returning an error.
            format: nil,
            block: makeAudioTapHandler(
                recordingFile: recordingFile,
                recordingID: recordingID,
                onBuffer: onBuffer,
                onLevel: onLevel,
                onWriteFailure: onWriteFailure
            )
        )
    }

    private func startRecording(startID: UUID) {
        let locale = lipReading?.recognitionLocale ?? .autoupdatingCurrent
        guard pendingStartID == startID else { return }
        if #available(macOS 26.0, *) {
            startSystemDictationRecording(startID: startID, locale: locale)
        } else {
            startLegacyRecording(startID: startID, locale: locale)
        }
    }

    @available(macOS 26.0, *)
    private func startSystemDictationRecording(startID: UUID, locale: Locale, formatRetryCount: Int = 0) {
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let preparedFormat = input.outputFormat(forBus: 0)
        guard preparedFormat.sampleRate > 0, preparedFormat.channelCount > 0 else {
            finishPendingStart(with: AppLocalization.text("未检测到可用的麦克风输入"))
            return
        }

        let recordingID = UUID()
        let contextualStrings = self.contextualStrings
        let useLipReading = activeRecognitionMode == .audioAndLip && (lipReading?.canCapture(locale: locale) ?? false)
        if useLipReading, let lipReading, let language = LipReadingLanguage(locale: locale) {
            warmUpLipReading(lipReading, language)
        }
        Task { [weak self] in
            do {
                let session = try await SystemDictationSession(
                    sourceFormat: preparedFormat,
                    contextualStrings: contextualStrings,
                    locale: locale,
                    useAlternatives: useLipReading,
                    onResult: { [weak self] range, text, alternatives in
                        self?.receiveSystemDictationResult(
                            text,
                            alternatives: alternatives,
                            range: range,
                            recordingID: recordingID
                        )
                    },
                    onError: { [weak self] error in
                        Task { @MainActor [weak self] in
                            self?.failSystemDictation(recordingID: recordingID, error: error)
                        }
                    }
                )
                guard let self, self.pendingStartID == startID else {
                    session.cancel()
                    return
                }
                self.beginSystemDictationRecording(
                    startID: startID,
                    locale: locale,
                    recordingID: recordingID,
                    engine: engine,
                    input: input,
                    preparedFormat: preparedFormat,
                    formatRetryCount: formatRetryCount,
                    session: session
                )
            } catch {
                guard let self, self.pendingStartID == startID else { return }
                self.startLegacyRecording(startID: startID, locale: locale)
            }
        }
    }

    @available(macOS 26.0, *)
    private func beginSystemDictationRecording(
        startID: UUID,
        locale: Locale,
        recordingID: UUID,
        engine: AVAudioEngine,
        input: AVAudioInputNode,
        preparedFormat: AVAudioFormat,
        formatRetryCount: Int,
        session: SystemDictationSession
    ) {
        guard pendingStartID == startID else {
            session.cancel()
            return
        }
        let liveFormat = input.outputFormat(forBus: 0)
        guard liveFormat.sampleRate > 0, liveFormat.channelCount > 0 else {
            session.cancel()
            finishPendingStart(with: AppLocalization.text("未检测到可用的麦克风输入"))
            return
        }
        if Self.audioTapFormatNeedsRefresh(
            preparedFormat: preparedFormat,
            liveFormat: liveFormat
        ) {
            session.cancel()
            if formatRetryCount < Self.maximumSystemDictationFormatRetries {
                startSystemDictationRecording(
                    startID: startID,
                    locale: locale,
                    formatRetryCount: formatRetryCount + 1
                )
            } else {
                startLegacyRecording(startID: startID, locale: locale)
            }
            return
        }
        let recordingFile: AVAudioFile?
        let recordingFileURL: URL?
        do {
            (recordingFileURL, recordingFile) = try makeRecordingFile(
                recordingID: recordingID,
                format: liveFormat
            )
        } catch {
            session.cancel()
            finishPendingStart(with: AppLocalization.text("无法保存录音：%@", error.localizedDescription))
            return
        }

        transcript = ""
        systemDictationSegments = []
        transcriptAlternatives = []
        waitingForLipReading = false
        self.engine = engine
        self.recordingID = recordingID
        self.recordingStartedAt = Date()
        self.recordingFileURL = recordingFileURL
        self.recordingFile = recordingFile
        systemDictationSession = session
        Self.installAudioTap(
            on: input,
            recordingFile: recordingFile,
            recordingID: recordingID,
            onBuffer: { session.append($0) },
            onLevel: { [weak self] level in
                let now = ProcessInfo.processInfo.systemUptime
                Task { @MainActor [weak self] in
                    self?.receiveAudioLevel(level, recordingID: recordingID, at: now)
                }
            }
        ) { [weak self] recordingID, error in
            Task { @MainActor [weak self] in
                self?.failRecordingWrite(recordingID: recordingID, error: error)
            }
        }
        tapInstalled = true
        do {
            engine.prepare()
            try engine.start()
            startLipReadingCaptureIfEligible()
            finishPreparingIntoRecording()
        } catch {
            clearRecordingResources(deleteAudioFile: true)
            finishPendingStart(with: error.localizedDescription)
        }
    }

    private func startLegacyRecording(startID: UUID, locale: Locale) {
        guard pendingStartID == startID else { return }
        let recognizer = SFSpeechRecognizer(locale: locale)
        guard recognizer?.isAvailable == true else {
            finishPendingStart(with: AppLocalization.text("当前语音识别不可用"))
            return
        }

        resetTranscriptAndLipReadingWaitState()
        let engine = AVAudioEngine()
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        request.taskHint = .dictation
        request.addsPunctuation = true
        request.contextualStrings = contextualStrings
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            finishPendingStart(with: AppLocalization.text("未检测到可用的麦克风输入"))
            return
        }
        let recordingID = UUID()
        let recordingFile: AVAudioFile?
        let recordingFileURL: URL?
        do {
            (recordingFileURL, recordingFile) = try makeRecordingFile(
                recordingID: recordingID,
                format: format
            )
        } catch {
            finishPendingStart(with: AppLocalization.text("无法保存录音：%@", error.localizedDescription))
            return
        }
        let task = recognizer?.recognitionTask(with: request) { [weak self] result, error in
            Task { @MainActor [weak self] in
                guard let self, self.recordingID == recordingID else { return }
                if let result {
                    self.transcript = result.bestTranscription.formattedString
                    self.transcriptAlternatives = result.transcriptions.map(\.formattedString)
                    if result.isFinal {
                        self.finishRecording(recordingID: recordingID)
                        return
                    }
                }
                if let error {
                    // Once endAudio() has been called the recognizer reports end-of-stream as an error;
                    // only a failure that interrupts an active take is worth surfacing.
                    if self.isRecording {
                        self.errorDescription = error.localizedDescription
                    }
                    self.finishRecording(recordingID: recordingID)
                }
            }
        }
        let requestAppender = LegacyRecognitionRequestAppender(request: request)
        Self.installAudioTap(
            on: input,
            recordingFile: recordingFile,
            recordingID: recordingID,
            onBuffer: { requestAppender.append($0) },
            onLevel: { [weak self] level in
                let now = ProcessInfo.processInfo.systemUptime
                Task { @MainActor [weak self] in
                    self?.receiveAudioLevel(level, recordingID: recordingID, at: now)
                }
            }
        ) { [weak self] recordingID, error in
            Task { @MainActor [weak self] in
                self?.failRecordingWrite(recordingID: recordingID, error: error)
            }
        }
        tapInstalled = true
        self.engine = engine
        self.recognizer = recognizer
        self.request = request
        self.task = task
        self.recordingID = recordingID
        self.recordingStartedAt = Date()
        self.recordingFileURL = recordingFileURL
        self.recordingFile = recordingFile
        do {
            engine.prepare()
            try engine.start()
            startLipReadingCaptureIfEligible()
            finishPreparingIntoRecording()
        } catch {
            clearRecordingResources(deleteAudioFile: true)
            finishPendingStart(with: error.localizedDescription)
        }
    }

    /// Hands preparation over to a live take. `isRecording` rises before `isPreparing` clears so
    /// `isCapturingInput` never dips to false in between, which would tear the island surface down
    /// and rebuild it in the middle of a take.
    private func finishPreparingIntoRecording() {
        pendingStartID = nil
        isRecording = true
        isPreparing = false
    }

    func makeRecordingFile(
        recordingID: UUID,
        format: AVAudioFormat
    ) throws -> (URL?, AVAudioFile?) {
        guard !transcriptOnly else { return (nil, nil) }
        let url = AppPaths.voiceRecordings
            .appendingPathComponent("\(recordingID.uuidString).caf", isDirectory: false)
        do {
            try FileManager.default.createDirectory(
                at: AppPaths.voiceRecordings,
                withIntermediateDirectories: true
            )
            return (url, try AVAudioFile(forWriting: url, settings: format.settings))
        } catch {
            try? FileManager.default.removeItem(at: url)
            throw error
        }
    }

    private func receiveSystemDictationResult(
        _ text: String,
        alternatives: [String],
        range: CMTimeRange,
        recordingID: UUID
    ) {
        guard self.recordingID == recordingID else { return }
        // Progressive dictation revises earlier time ranges, so replace overlaps before rendering.
        systemDictationSegments.removeAll { segment in
            CMTimeCompare(CMTimeRangeGetEnd(segment.range), range.start) > 0
                && CMTimeCompare(CMTimeRangeGetEnd(range), segment.range.start) > 0
        }
        systemDictationSegments.append(.init(range: range, text: text, alternatives: alternatives))
        systemDictationSegments.sort {
            CMTimeCompare($0.range.start, $1.range.start) < 0
        }
        transcript = systemDictationSegments.map(\.text).joined()
    }

    private func failSystemDictation(recordingID: UUID, error: Error) {
        guard self.recordingID == recordingID else { return }
        if isRecording {
            errorDescription = error.localizedDescription
        }
        finishRecording(recordingID: recordingID)
    }

    private func stopAudioInput(for recordingID: UUID) {
        guard self.recordingID == recordingID else { return }
        if activeRecognitionMode == .lipOnly {
            isRecording = false
            isFinalizingTranscript = true
            beginLipReadingInferenceIfCaptured()
            finalizationTask?.cancel()
            guard let inferenceTask = lipReadingInferenceTask else {
                finishRecording(recordingID: recordingID, useLipReading: false)
                return
            }
            finalizationTask = Task { [weak self] in
                let visual = await inferenceTask.value
                guard let self, self.recordingID == recordingID else { return }
                self.transcript = visual
                self.finishRecording(recordingID: recordingID, useLipReading: false)
            }
            return
        }
        stopAudioCapture()
        lipReadingCapture?.stopCapture()
        isFinalizingTranscript = true
        finalizationTask?.cancel()
        if let session = systemDictationSession {
            finalizationTask = Task { [weak self, session] in
                do {
                    try await session.finalizeAndFinish()
                    guard !Task.isCancelled else { return }
                    self?.finishRecording(recordingID: recordingID)
                } catch is CancellationError {
                    return
                } catch {
                    self?.failSystemDictation(recordingID: recordingID, error: error)
                }
            }
            return
        }
        finalizationTask = Task { [weak self] in
            // Server-side recognition needs a couple of seconds after endAudio() to return the final
            // transcription, which fixes punctuation and homophones; a shorter wait delivers the partial one.
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            self?.finishRecording(recordingID: recordingID)
        }
    }

    private func receiveAudioLevel(_ rawLevel: Float, recordingID: UUID, at timestamp: TimeInterval) {
        guard self.recordingID == recordingID, isRecording else { return }
        let dt = lastAudioLevelTimestamp.map { max(0, timestamp - $0) } ?? (1.0 / 30.0)
        // Throttle published SwiftUI refreshes to ~30Hz while still smoothing fast speech peaks.
        guard lastAudioLevelTimestamp == nil || dt >= 1.0 / 35.0 else { return }
        lastAudioLevelTimestamp = timestamp
        let next = VoiceAudioLevelMeter.smoothed(current: audioLevel, target: rawLevel, dt: dt)
        if abs(next - audioLevel) >= 0.005 || (next == 0 && audioLevel != 0) {
            audioLevel = next
        }
    }

    private func stopAudioCapture() {
        guard tapInstalled || isRecording || engine != nil else { return }
        let engineToStop = engine
        let shouldRemoveTap = tapInstalled
        engine = nil
        tapInstalled = false
        request?.endAudio()
        systemDictationSession?.finishInput()
        isRecording = false
        audioLevel = 0
        lastAudioLevelTimestamp = nil
        if let engineToStop {
            Self.audioTeardownQueue.async {
                if shouldRemoveTap {
                    engineToStop.inputNode.removeTap(onBus: 0)
                }
                engineToStop.stop()
            }
        }
    }

    private func finishRecording(recordingID: UUID, useLipReading: Bool = true) {
        guard self.recordingID == recordingID else { return }
        stopAudioCapture()
        isFinalizingTranscript = false
        if useLipReading, !waitingForLipReading, lipReadingCapture != nil || lipReadingInferenceTask != nil {
            let candidates = audioTranscriptCandidates()
            if candidates.count >= 2 || candidates.isEmpty {
                beginLipReadingInferenceIfCaptured()
                if let inferenceTask = lipReadingInferenceTask {
                    waitingForLipReading = true
                    isFinalizingTranscript = true
                    finalizationTask?.cancel()
                    finalizationTask = Task { [weak self] in
                        let visual = await inferenceTask.value
                        guard let self, self.recordingID == recordingID else { return }
                        if candidates.isEmpty {
                            self.transcript = visual
                        } else {
                            self.transcript = LipReadingFusion.select(candidates, visual: visual)
                        }
                        self.finishRecording(recordingID: recordingID, useLipReading: false)
                    }
                    return
                }
            }
        }
        if transcriptOnly {
            clearRecordingResources(deleteAudioFile: false)
            return
        }
        let completedTranscript = transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let createdAt = recordingStartedAt ?? Date()
        let fallbackDuration = max(0, Date().timeIntervalSince(createdAt))
        let completedTranslationTarget = translationTargetLanguage
        if activeRecognitionMode == .lipOnly {
            clearRecordingResources(deleteAudioFile: false)
            onTranscriptCompleted?(VoiceRecordingResult(
                id: recordingID,
                audioFileURL: nil,
                transcript: completedTranscript,
                duration: fallbackDuration,
                createdAt: createdAt,
                translationTargetLanguage: completedTranslationTarget
            ))
            return
        }
        let recordedDuration = recordingFile.map {
            guard $0.fileFormat.sampleRate > 0 else { return fallbackDuration }
            return Double($0.length) / $0.fileFormat.sampleRate
        } ?? fallbackDuration
        guard let recordingFileURL else {
            clearRecordingResources(deleteAudioFile: true)
            errorDescription = AppLocalization.text("录音文件未能保存")
            return
        }
        clearRecordingResources(deleteAudioFile: false)
        onTranscriptCompleted?(VoiceRecordingResult(
            id: recordingID,
            audioFileURL: recordingFileURL,
            transcript: completedTranscript,
            duration: recordedDuration,
            createdAt: createdAt,
            translationTargetLanguage: completedTranslationTarget
        ))
    }

    private func failRecordingWrite(recordingID: UUID, error: Error) {
        guard self.recordingID == recordingID else { return }
        errorDescription = AppLocalization.text("无法保存录音：%@", error.localizedDescription)
        clearRecordingResources(deleteAudioFile: true)
    }

    private func clearRecordingResources(deleteAudioFile: Bool) {
        let fileURL = recordingFileURL
        finalizationTask?.cancel()
        finalizationTask = nil
        stopAudioCapture()
        lipReadingCapture?.cancel()
        lipReadingCapture = nil
        lipReadingLanguage = nil
        lipReadingInferenceTask?.cancel()
        lipReadingInferenceTask = nil
        transcriptAlternatives = []
        waitingForLipReading = false
        task?.cancel()
        systemDictationSession?.cancel()
        systemDictationSession = nil
        engine = nil
        recognizer = nil
        request = nil
        task = nil
        recordingFile = nil
        recordingFileURL = nil
        recordingStartedAt = nil
        recordingID = nil
        isRecording = false
        isFinalizingTranscript = false
        translationTargetLanguage = nil
        audioLevel = 0
        lastAudioLevelTimestamp = nil
        systemDictationSegments = []
        if deleteAudioFile, let fileURL {
            try? FileManager.default.removeItem(at: fileURL)
        }
    }

    private func startLipReadingCaptureIfEligible() {
        guard activeRecognitionMode == .audioAndLip,
              let lipReading, lipReading.canCapture(locale: lipReading.recognitionLocale),
              let language = LipReadingLanguage(locale: lipReading.recognitionLocale) else { return }
        lipReadingLanguage = language
        let capture = makeLipReadingCapture()
        lipReadingCapture = capture
        capture.start()
        warmUpLipReading(lipReading, language)
    }

    private func beginLipReadingInferenceIfCaptured() {
        guard lipReadingInferenceTask == nil, let capture = lipReadingCapture else { return }
        lipReadingCapture = nil
        guard let lipReading, let language = lipReadingLanguage else {
            capture.cancel()
            return
        }
        let recognize = recognizeLipReading
        lipReadingInferenceTask = Task {
            guard let crops = await capture.extractCrops(), !Task.isCancelled else {
                return ""
            }
            return await recognize(lipReading, crops, language)
        }
    }

    private func audioTranscriptCandidates() -> [String] {
        var candidates: [String] = []
        var seen = Set<String>()
        func appendCandidate(_ text: String) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, seen.insert(trimmed).inserted else { return }
            candidates.append(trimmed)
        }
        appendCandidate(transcript)
        if !systemDictationSegments.isEmpty {
            for index in systemDictationSegments.indices {
                for alternative in systemDictationSegments[index].alternatives {
                    var parts = systemDictationSegments.map(\.text)
                    parts[index] = alternative
                    appendCandidate(parts.joined())
                }
            }
        }
        for alternative in transcriptAlternatives {
            appendCandidate(alternative)
        }
        return candidates
    }

    #if DEBUG
        func installActiveAudioTakeForTesting(
            id: UUID,
            transcript: String,
            alternatives: [String],
            capture: any VoiceInputLipReadingCapturing,
            language: LipReadingLanguage
        ) {
            recordingID = id
            activeRecognitionMode = .audioAndLip
            isRecording = true
            isPreparing = false
            isFinalizingTranscript = false
            self.transcript = transcript
            transcriptAlternatives = alternatives
            lipReadingCapture = capture
            lipReadingLanguage = language
            waitingForLipReading = false
        }

        func finishActiveTakeForTesting(id: UUID, useLipReading: Bool = true) {
            finishRecording(recordingID: id, useLipReading: useLipReading)
        }

        func stopActiveAudioInputForTesting(id: UUID) {
            stopAudioInput(for: id)
        }

        var isFinalizingForTesting: Bool { isFinalizingTranscript }
    #endif
}

internal protocol VoiceInputLipReadingCapturing: AnyObject, Sendable {
    func start()
    func startAndWaitUntilRunning() async -> Bool
    func stopCapture()
    func extractCrops() async -> [UInt8]?
    func stopAndExtractCrops() async -> [UInt8]?
    func cancel()
}

extension VoiceInputLipReadingCapturing {
    func startAndWaitUntilRunning() async -> Bool {
        start()
        return true
    }

    func stopCapture() {}

    func extractCrops() async -> [UInt8]? {
        await stopAndExtractCrops()
    }
}

extension LipReadingCaptureSession: VoiceInputLipReadingCapturing {}

private struct DictationTranscriptSegment {
    let range: CMTimeRange
    let text: String
    let alternatives: [String]
}

private protocol DictationSession: AnyObject, Sendable {
    func finishInput()
    func finalizeAndFinish() async throws
    func cancel()
}

private final class LegacyRecognitionRequestAppender: @unchecked Sendable {
    private let request: SFSpeechAudioBufferRecognitionRequest

    init(request: SFSpeechAudioBufferRecognitionRequest) {
        self.request = request
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        request.append(buffer)
    }
}

@available(macOS 26.0, *)
final class SystemDictationSession: DictationSession, @unchecked Sendable {
    private enum SessionError: Error {
        case unsupportedLocale
        case incompatibleAudioFormat
        case audioConverterUnavailable
        case audioConversionFailed
    }

    private let analyzer: SpeechAnalyzer
    private let inputContinuation: AsyncStream<AnalyzerInput>.Continuation
    private let converter: AVAudioConverter
    private let outputFormat: AVAudioFormat
    private let onError: @Sendable (Error) -> Void
    private var resultsTask: Task<Void, Never>?

    init(
        sourceFormat: AVAudioFormat,
        contextualStrings: [String],
        locale requestedLocale: Locale,
        useAlternatives: Bool = false,
        onResult: @escaping @MainActor @Sendable (CMTimeRange, String, [String]) -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) async throws {
        guard let locale = await DictationTranscriber.supportedLocale(
            equivalentTo: requestedLocale
        ) else {
            throw SessionError.unsupportedLocale
        }

        var preset = DictationTranscriber.Preset.progressiveShortDictation
        if useAlternatives {
            preset.reportingOptions.insert(.alternativeTranscriptions)
        }
        let transcriber = DictationTranscriber(
            locale: locale,
            preset: preset
        )
        let modules: [any SpeechModule] = [transcriber]
        guard let outputFormat = await SpeechAnalyzer.bestAvailableAudioFormat(
            compatibleWith: modules,
            considering: sourceFormat
        ) else {
            throw SessionError.incompatibleAudioFormat
        }
        guard let converter = AVAudioConverter(from: sourceFormat, to: outputFormat) else {
            throw SessionError.audioConverterUnavailable
        }

        let stream = AsyncStream.makeStream(of: AnalyzerInput.self)
        let context = AnalysisContext()
        context.contextualStrings[.general] = contextualStrings
        let analyzer = SpeechAnalyzer(modules: modules)
        try await analyzer.setContext(context)
        try await analyzer.prepareToAnalyze(in: outputFormat)
        try await analyzer.start(inputSequence: stream.stream)

        self.analyzer = analyzer
        inputContinuation = stream.continuation
        self.converter = converter
        self.outputFormat = outputFormat
        self.onError = onError
        resultsTask = Self.makeResultsTask(
            for: transcriber.results,
            onResult: { result in
                let alternatives = result.alternatives.map { String($0.characters) }
                await onResult(result.range, String(result.text.characters), alternatives)
            },
            onError: onError
        )
    }

    static func makeResultsTask<Results: AsyncSequence & Sendable>(
        for results: Results,
        onResult: @escaping @Sendable (Results.Element) async -> Void,
        onError: @escaping @Sendable (Error) -> Void
    ) -> Task<Void, Never> where Results.Element: Sendable {
        Task {
            do {
                for try await result in results {
                    guard !Task.isCancelled else { return }
                    // Finalization awaits this task, including the last update on the main actor.
                    await onResult(result)
                }
            } catch is CancellationError {
                return
            } catch {
                onError(error)
            }
        }
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        do {
            let outputFrameCapacity = AVAudioFrameCount(max(
                1,
                Int(ceil(Double(buffer.frameLength) * outputFormat.sampleRate / buffer.format.sampleRate)) + 1
            ))
            guard let outputBuffer = AVAudioPCMBuffer(
                pcmFormat: outputFormat,
                frameCapacity: outputFrameCapacity
            ) else {
                throw SessionError.audioConversionFailed
            }

            let inputProvider = AudioBufferInputProvider(buffer: buffer)
            var conversionError: NSError?
            let status = converter.convert(to: outputBuffer, error: &conversionError) { _, inputStatus in
                guard let inputBuffer = inputProvider.nextBuffer() else {
                    inputStatus.pointee = .noDataNow
                    return nil
                }
                inputStatus.pointee = .haveData
                return inputBuffer
            }
            if status == .error {
                throw conversionError ?? SessionError.audioConversionFailed
            }
            if outputBuffer.frameLength > 0 {
                inputContinuation.yield(AnalyzerInput(buffer: outputBuffer))
            }
        } catch {
            onError(error)
        }
    }

    func finishInput() {
        inputContinuation.finish()
    }

    func finalizeAndFinish() async throws {
        inputContinuation.finish()
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        await resultsTask?.value
    }

    func cancel() {
        inputContinuation.finish()
        resultsTask?.cancel()
        Task { [analyzer] in
            await analyzer.cancelAndFinishNow()
        }
    }
}

private final class AudioBufferInputProvider: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: AVAudioPCMBuffer?

    init(buffer: AVAudioPCMBuffer) {
        self.buffer = buffer
    }

    func nextBuffer() -> AVAudioPCMBuffer? {
        lock.lock()
        defer { lock.unlock() }
        defer { buffer = nil }
        return buffer
    }
}
