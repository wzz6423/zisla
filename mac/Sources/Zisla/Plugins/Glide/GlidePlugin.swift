import AppKit
import Carbon.HIToolbox
import Combine
import OSLog
import SwiftUI
import ZislaCore
import ZislaKit

struct GlideOptions: Codable, Equatable {
    static let defaultVoiceHotkey = VoiceInputHotkeyPreset(keyCode: 0, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "A")
    static let defaultTextHotkey = VoiceInputHotkeyPreset(keyCode: 11, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "B")
    static let defaultPickHotkey = VoiceInputHotkeyPreset(keyCode: 8, carbonModifiers: 0x1000 | 0x0200, keyDisplayName: "C")
    private static let legacyDefaultHotkey = VoiceInputHotkeyPreset(
        keyCode: VoiceInputModifier.leftControl.keyCode,
        carbonModifiers: VoiceInputModifier.leftControl.carbonModifier,
        keyDisplayName: VoiceInputModifier.leftControl.displayName,
        modifierSides: [.leftControl]
    )

    enum Speed: String, Codable, CaseIterable {
        case deliberate, balanced, fast

        var title: String {
            switch self {
            case .deliberate: "慢速"
            case .balanced: "均衡"
            case .fast: "快速"
            }
        }

        var delay: Duration {
            switch self {
            case .deliberate: .milliseconds(300)
            case .balanced: .milliseconds(50)
            case .fast: .zero
            }
        }
    }

    enum ApprovalMode: String, Codable, CaseIterable {
        case smart, direct

        var title: String {
            switch self {
            case .smart: "智能审批"
            case .direct: "直接操作"
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            let raw = try container.decode(String.self)
            switch raw {
            case "smart", "ask":
                self = .smart
            case "direct":
                self = .direct
            default:
                throw DecodingError.dataCorruptedError(
                    in: container,
                    debugDescription: "Unknown Glider approval mode: \(raw)"
                )
            }
        }
    }

    var enabled = false
    var hotkey = Self.defaultVoiceHotkey
    var textHotkey = Self.defaultTextHotkey
    var pickHotkey = Self.defaultPickHotkey
    var model: AIModelConfigurationReference?
    var speed = Speed.balanced
    var approvalMode = ApprovalMode.smart
    var showCursor = true
    var skills: [GlideSkill] = []
    var blockedBundleIdentifiers: [String] = []

    init() {}

    private enum CodingKeys: String, CodingKey {
        case enabled, hotkey, textHotkey, pickHotkey, model, speed, approvalMode, showCursor, skills, blockedBundleIdentifiers
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? false
        let savedHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .hotkey)
        let savedTextHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .textHotkey)
        hotkey = savedTextHotkey == nil && savedHotkey == Self.legacyDefaultHotkey
            ? Self.defaultVoiceHotkey : savedHotkey ?? Self.defaultVoiceHotkey
        textHotkey = savedTextHotkey ?? Self.defaultTextHotkey
        pickHotkey = try container.decodeIfPresent(VoiceInputHotkeyPreset.self, forKey: .pickHotkey) ?? Self.defaultPickHotkey
        model = try container.decodeIfPresent(AIModelConfigurationReference.self, forKey: .model)
        speed = try container.decodeIfPresent(Speed.self, forKey: .speed) ?? .balanced
        approvalMode = try container.decodeIfPresent(ApprovalMode.self, forKey: .approvalMode) ?? .smart
        showCursor = try container.decodeIfPresent(Bool.self, forKey: .showCursor) ?? true
        skills = try container.decodeIfPresent([GlideSkill].self, forKey: .skills) ?? []
        let rawBlocked = try container.decodeIfPresent([String].self, forKey: .blockedBundleIdentifiers) ?? []
        blockedBundleIdentifiers = Self.normalizedBlockedBundleIdentifiers(rawBlocked)
    }

    static func normalizedBundleIdentifier(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func normalizedBlockedBundleIdentifiers(_ raw: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for item in raw {
            guard let normalized = normalizedBundleIdentifier(item),
                  seen.insert(normalized).inserted else { continue }
            result.append(normalized)
        }
        return result.sorted { $0.localizedCaseInsensitiveCompare($1) == .orderedAscending }
    }

    func isAppBlocked(_ bundleIdentifier: String?) -> Bool {
        guard let bundleIdentifier,
              let normalized = Self.normalizedBundleIdentifier(bundleIdentifier) else { return false }
        return blockedBundleIdentifiers.contains {
            $0.caseInsensitiveCompare(normalized) == .orderedSame
        }
    }

    @discardableResult
    mutating func addBlockedApp(bundleIdentifier: String) -> Bool {
        guard let normalized = Self.normalizedBundleIdentifier(bundleIdentifier),
              !isAppBlocked(normalized) else { return false }
        blockedBundleIdentifiers = Self.normalizedBlockedBundleIdentifiers(blockedBundleIdentifiers + [normalized])
        return true
    }

    mutating func removeBlockedApp(bundleIdentifier: String) {
        guard let normalized = Self.normalizedBundleIdentifier(bundleIdentifier) else { return }
        blockedBundleIdentifiers.removeAll { $0.caseInsensitiveCompare(normalized) == .orderedSame }
    }
}

enum GlidePresentationMode: Equatable {
    case voiceOnly, composer
}

enum GlideIslandPlacement: Equatable {
    case inPlace
    case belowIsland
}

struct GlideVoiceTurnState {
    static let settleDelay = Duration.milliseconds(2_500)

    private(set) var resumesAfterTurn = false
    private(set) var isFinalizing = false

    func shouldHandleTranscript(listening: Bool) -> Bool {
        listening && !isFinalizing
    }

    mutating func beginFinalizing() {
        isFinalizing = true
    }

    mutating func finishFinalizing() {
        isFinalizing = false
    }

    mutating func submittedWhileListening(_ listening: Bool) {
        resumesAfterTurn = listening
    }

    mutating func completeTurn(
        hasMessage: Bool,
        mode: GlidePresentationMode
    ) -> (reveal: Bool, mode: GlidePresentationMode, autoListen: Bool) {
        let resumes = resumesAfterTurn
        resumesAfterTurn = false
        guard resumes || hasMessage else { return (false, .composer, false) }
        return (true, resumes ? mode : .composer, resumes)
    }

    mutating func cancel() {
        resumesAfterTurn = false
        isFinalizing = false
    }

    @MainActor
    static func settleAndFinalize(
        partial: String,
        wait: (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        finalize: () async -> String
    ) async -> String? {
        do {
            try await wait(settleDelay)
        } catch {
            return nil
        }
        guard !Task.isCancelled else { return nil }
        let finalTranscript = await finalize().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !Task.isCancelled else { return nil }
        return finalTranscript.isEmpty ? partial : finalTranscript
    }
}

@MainActor
final class GlidePlugin: ObservableObject {
    typealias LocalModelPredictor = @Sendable (
        _ appName: String,
        _ bundleID: String,
        _ recentCommands: [String],
        _ languageCode: String
    ) async -> String?

    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    nonisolated static let id = "dev.wzz.zisla.desktop-assistant"
    nonisolated static let name = "Glider"
    private static let predictionHistoryKey = "\(id).prediction-history"
    let store: AIAgentStore
    private let language: AppLanguageStore
    private let defaults: UserDefaults
    private let settingsStore: FeatureSettingsStore?
    private let isGemmaInstalled: @MainActor () -> Bool
    private let secureInputEnabled: @MainActor () -> Bool
    private let predictionTarget: (@MainActor () -> (appName: String, bundleID: String)?)?
    private let localModelPredictor: LocalModelPredictor?
    private var gemmaDownloadTask: Task<Void, Never>?

    private let voiceHotkey = GlobalHotkeyManager()
    private let textHotkey = GlobalHotkeyManager()
    private let pickHotkey = GlobalHotkeyManager()
    private var reopenOnPickerCancel = false
    private var marker: GlideMarker?
    #if DEBUG
        private var isShutDown = false
    #endif
    private lazy var picker = GlidePicker()
    private let accessibility = GlideAccessibility()
    private var voiceStart: Task<Void, Never>?
    private var observers = Set<AnyCancellable>()
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var secureInputTask: Task<Void, Never>?
    private var lastPhase = GlideSession.Phase.idle
    private var display: CGDirectDisplayID?
    var targetApplication: NSRunningApplication?
    private var targetWindow: GlideWindow?
    private var assistantRunToken: UUID?
    private var computerUseModel: AgentChatModel?
    private var voiceConversation = GlideVoiceTurnState()
    private var locked = false
    private var utterance: Task<Void, Never>?
    private var predictionHistory: GlidePredictionHistory
    private var lastSubmittedCommand: String?
    var lastCompletedCommand: String?
    private var lastPredictionBundleID = ""
    private var localModelPrediction: String?
    private var predictionGeneration: UInt64 = 0
    private var predictionTask: Task<Void, Never>?
    let voice = VoiceInputController(transcriptOnly: true)
    var presentationPoint: CGPoint?
    var hostWindow: () -> NSWindow? = { nil }
    var onWillDismiss: () -> Void = {}
    @Published private(set) var presentationMode = GlidePresentationMode.composer
    @Published private(set) var islandPlacement = GlideIslandPlacement.inPlace
    @Published private(set) var isPresented = false
    @Published private(set) var isPicking = false
    @Published private(set) var selectedTarget: GlideSelection?
    @Published private(set) var hasDetailRow = false
    @Published private(set) var hotkeyIssue: String?
    @Published private(set) var listening = false
    @Published var draft = ""
    @Published private(set) var predictedAction = ""
    @Published private(set) var gemmaDownloadProgress: Int?
    @Published private(set) var gemmaDownloadFailed = false
    @Published private(set) var gemmaUpdateFailed = false

    lazy var session: GlideSession = GlideSession(
        runtime: { [weak self] in
            guard let self, !locked, let display, let choice = executionChoice,
                  let application = targetApplication ?? Self.userFacingApplication(),
                  !application.isTerminated else { throw GlideError.changed }
            guard !options.isAppBlocked(application.bundleIdentifier) else { throw GlideError.blockedApp }
            targetApplication = application
            let window: GlideWindow
            if let targetWindow {
                window = targetWindow
            } else {
                window = try GlideWindow.resolve(pid: application.processIdentifier).window
            }
            let targetDisplay = window.displayID ?? display
            targetWindow = window
            self.display = targetDisplay
            let screen = GlideScreen(display: targetDisplay, application: application, expectedWindow: window)
            screen.onWindowMoved = { [weak self] updated in self?.targetWindow = updated }
            if choice.isGemma {
                guard GlideGemma.isInstalled else { throw GlideError.model }
                if !session.isClicking { GlideInference.warmUp() }
                return GlideRuntime.gemma(screen: screen, accessibility: accessibility, context: session.inference)
            }
            return try GlideRuntime.live(
                screen: screen,
                accessibility: accessibility,
                choice: choice,
                store: store,
                skills: computerUseModel == nil ? options.skills : []
            )
        },
        launch: { [weak self] command in
            guard let self, !locked, options.enabled || computerUseModel != nil else { throw CancellationError() }
            try GlideInput.checkSecureInput()
            return try await command.perform(blockedBundleIdentifiers: session.blockedBundleIdentifiers) { application in
                self.targetApplication = application
                self.targetWindow = nil
                self.accessibility.clear()
            }
        },
        minimize: { [weak self] plan in
            guard let self, !locked, options.enabled || computerUseModel != nil else { throw CancellationError() }
            try await GlideLaunchCommand.performMinimize(plan, blockedBundleIdentifiers: session.blockedBundleIdentifiers) {
                self.targetApplication?.processIdentifier ?? Self.userFacingApplication()?.processIdentifier
            }
        },
        applications: GlideLaunchCommand.applications,
        highlight: { [weak self] action in
            guard let self else { return }
            guard let action, action != .done else {
                #if DEBUG
                    if session.phase == .idle, Self.shouldShowDebugCursorPreview(
                        isShutDown: isShutDown,
                        computerUseActive: computerUseModel != nil,
                        enabled: options.enabled,
                        locked: locked,
                        phase: .idle
                    ) {
                        syncDebugCursorPreview(phase: .idle)
                        return
                    }
                #endif
                marker?.orderOut(nil)
                return
            }
            let resolved: GlideStep.Action
            switch action {
            case .press(let id), .fill(let id, _):
                resolved = accessibility.latest?.element(id: id).map { .point($0.info.center) } ?? action
            default:
                resolved = action
            }
            let targetDisplay = targetWindow?.displayID ?? display
            let screen = targetDisplay.flatMap { id in
                NSScreen.screens.first { ScreenshotCaptureService.displayID(for: $0) == id }
            } ?? hostWindow()?.screen
            if marker == nil { marker = GlideMarker() }
            marker?.show(
                resolved,
                message: session.message,
                showCursor: options.showCursor,
                on: screen,
                targetBounds: targetWindow?.bounds
            )
        }
    )

    @Published var options: GlideOptions {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: Self.id)
            if options.enabled != oldValue.enabled || options.hotkey != oldValue.hotkey
                || options.textHotkey != oldValue.textHotkey
                || options.pickHotkey != oldValue.pickHotkey { registerShortcut() }
            if !options.enabled || options.model != oldValue.model { close() }
            if options.enabled, options.model == GlideGemma.reference, GlideGemma.isInstalled {
                GlideInference.warmUp()
            } else if options.model != GlideGemma.reference || !options.enabled {
                GlideInference.shutDown()
            }
            if !options.showCursor { marker?.reset() }
            #if DEBUG
                syncDebugCursorPreview()
            #endif
            session.speed = options.speed
            session.approvalMode = options.approvalMode
            session.blockedBundleIdentifiers = Set(options.blockedBundleIdentifiers.compactMap(GlideOptions.normalizedBundleIdentifier))
        }
    }

    init(
        store: AIAgentStore,
        language: AppLanguageStore,
        lipReading: LipReadingPlugin? = nil,
        settingsStore: FeatureSettingsStore? = nil,
        defaults: UserDefaults = .standard,
        isGemmaInstalled: @escaping @MainActor () -> Bool = { GlideGemma.isInstalled },
        secureInputEnabled: @escaping @MainActor () -> Bool = { IsSecureEventInputEnabled() },
        predictionTarget: (@MainActor () -> (appName: String, bundleID: String)?)? = nil,
        localModelPredictor: LocalModelPredictor? = nil
    ) {
        self.store = store
        self.language = language
        self.settingsStore = settingsStore
        self.defaults = defaults
        self.isGemmaInstalled = isGemmaInstalled
        self.secureInputEnabled = secureInputEnabled
        self.predictionTarget = predictionTarget
        self.localModelPredictor = localModelPredictor
        voice.lipReading = lipReading
        options = defaults.data(forKey: Self.id).flatMap { try? JSONDecoder().decode(GlideOptions.self, from: $0) } ?? GlideOptions()
        predictionHistory = GlidePredictionHistory.load(from: defaults, key: Self.predictionHistoryKey)
        session.blockedBundleIdentifiers = Set(options.blockedBundleIdentifiers.compactMap(GlideOptions.normalizedBundleIdentifier))
        $draft.dropFirst().removeDuplicates().sink { [weak self] nextDraft in
            self?.refreshInstantPrediction(draft: nextDraft)
        }.store(in: &observers)
    }

    struct Choice: Identifiable, Equatable {
        let id: AIModelConfigurationReference
        let model: String
        let baseURL: String

        var title: String {
            if id == GlideGemma.reference { return GlideGemma.name }
            let host = URL(string: baseURL)?.host ?? ""
            return model + " · " + host
        }

        var isGemma: Bool { id == GlideGemma.reference }

        static func available(in state: AIAgentState, source: AIModelConfigurationSource? = nil) -> [Choice] {
            let local = source == .channel ? [] : state.localModels.compactMap { config -> Choice? in
                guard config.isEnabled, config.endpoint.isEnabled, !config.modelName.isEmpty else { return nil }
                return Choice(id: .local(config.id), model: config.modelName, baseURL: config.endpoint.baseURL)
            }
            let channels = source == .local ? [] : state.channels.flatMap { channel -> [Choice] in
                guard channel.isEnabled, channel.officialCLI == nil,
                      let group = channel.endpointGroups.first, group.isEnabled,
                      let url = group.baseURLs.first, let accountID = group.accountIDs.first,
                      let account = state.accounts.first(where: { $0.id == accountID }),
                      account.credentialKind == .apiKey, account.isEligible() else { return [] }
                return channel.effectiveModels.map { modelID in
                    Choice(id: .channel(channel.id, modelName: modelID), model: modelID, baseURL: url)
                }
            }
            let gemma: [Choice] = source != .channel && GlideGemma.executable != nil
                ? [Choice(id: GlideGemma.reference, model: GlideGemma.name, baseURL: "")]
                : []
            return local + gemma + channels
        }
    }

    var selected: Choice? {
        let choices = Choice.available(in: store.state)
        if let exact = choices.first(where: { $0.id == options.model }) {
            return exact
        }
        guard let model = options.model, model.source == .channel, model.modelName == nil else { return nil }
        return choices.first { $0.id.source == .channel && $0.id.id == model.id }
    }

    private var executionChoice: Choice? {
        guard let pinned = computerUseModel else { return options.enabled ? selected : nil }
        guard !options.enabled, let model = AgentChatModel.available(in: store.state).first(where: pinned.matches) else { return nil }
        return Choice.available(in: store.state).first { $0.id == model.reference }
    }

    func start(monitor: AIStateMonitor) {
        session.speed = options.speed
        session.approvalMode = options.approvalMode
        session.blockedBundleIdentifiers = Set(options.blockedBundleIdentifiers.compactMap(GlideOptions.normalizedBundleIdentifier))
        registerShortcut()
        store.$state.map { Choice.available(in: $0) }.removeDuplicates().sink { [weak self] choices in
            guard let self, let selected, !choices.contains(selected) else { return }
            close()
        }.store(in: &observers)
        voice.$transcript.removeDuplicates().sink { [weak self] text in
            self?.heard(text)
        }.store(in: &observers)
        voice.$errorDescription.compactMap { $0 }.sink { [weak self] _ in
            self?.voiceConversation.cancel()
            self?.mute()
        }.store(in: &observers)
        Publishers.CombineLatest4($listening, voice.$transcript, voice.$errorDescription, session.$phase)
            .combineLatest(session.$message)
            .map { state, message in
                let (listening, transcript, error, phase) = state
                if listening, !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
                if error != nil { return true }
                if case .review = phase { return true }
                return !message.isEmpty && phase != .paused
            }
            .removeDuplicates()
            .sink { [weak self] value in self?.hasDetailRow = value }
            .store(in: &observers)
        session.$phase.removeDuplicates().sink { [weak self] phase in
            guard let self else { return }
            let previous = lastPhase
            lastPhase = phase
            monitor.inAppTasks[Self.id] = computerUseModel == nil
                ? Self.progressTask(for: phase, startedAt: monitor.inAppTasks[Self.id]?.startedAt)
                : nil
            if phase == .idle || phase == .paused { accessibility.clear() }
            var completedApplication: NSRunningApplication?
            var completedWindow: GlideWindow?
            if phase == .idle {
                secureInputTask?.cancel()
                secureInputTask = nil
                if previous != .idle {
                    completedApplication = targetApplication
                    completedWindow = targetWindow
                    targetApplication = nil
                    targetWindow = nil
                }
            }
            if case .review = phase, computerUseModel == nil {
                clearPrediction()
                reveal(autoListen: false)
            } else if previous == .working, phase == .idle, computerUseModel == nil {
                if session.lastRunSucceeded, let submitted = lastSubmittedCommand {
                    lastCompletedCommand = submitted
                    localModelPrediction = nil
                }
                if isPresented {
                    refreshPrediction(
                        allowLocalModel: true,
                        application: completedApplication,
                        window: completedWindow,
                        phase: phase
                    )
                }
                completeVoiceTurn(hasMessage: !session.message.isEmpty)
            } else if phase != .idle {
                clearPrediction()
            }
            if phase == .idle {
                if !isPresented { releaseDisplay() }
            } else {
                startSecureInputMonitorIfNeeded()
            }
            #if DEBUG
                syncDebugCursorPreview(phase: phase)
            #endif
        }.store(in: &observers)
        NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)
            .merge(with: NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification))
            .sink { [weak self] _ in self?.close() }
            .store(in: &observers)
        #if DEBUG
            syncDebugCursorPreview()
        #endif
    }

    #if DEBUG
        static func shouldShowDebugCursorPreview(
            isShutDown: Bool,
            computerUseActive: Bool,
            enabled: Bool,
            locked: Bool,
            phase: GlideSession.Phase,
            environment: [String: String] = ProcessInfo.processInfo.environment
        ) -> Bool {
            !isShutDown
                && !computerUseActive
                && enabled
                && !locked
                && phase == .idle
                && GlideMarker.debugCenterPreviewEnabled(environment: environment)
        }

        private func syncDebugCursorPreview(phase: GlideSession.Phase? = nil) {
            let shouldPreview = Self.shouldShowDebugCursorPreview(
                isShutDown: isShutDown,
                computerUseActive: computerUseModel != nil,
                enabled: options.enabled,
                locked: locked,
                phase: phase ?? session.phase
            )
            if shouldPreview {
                if marker == nil { marker = GlideMarker() }
                let targetScreen = NSScreen.main ?? NSScreen.screens.first
                marker?.showDebugCenterPreview(showCursor: options.showCursor, on: targetScreen)
                Self.logger.debug("debugCursorPreview active=true screen=\(targetScreen != nil, privacy: .public)")
            } else {
                marker?.reset()
            }
        }
    #endif

    private static func progressTask(for phase: GlideSession.Phase, startedAt: Date?) -> AIProgressTask? {
        let detail: String
        switch phase {
        case .idle: return nil
        case .working: detail = AppLocalization.text("正在工作")
        case .paused: detail = AppLocalization.text("已暂停")
        case .review: detail = AppLocalization.text("正在等待操作")
        }
        let now = Date()
        return AIProgressTask(
            id: id, provider: .harness, title: name, detail: detail, progress: nil,
            status: phase == .working ? .running : .blocked, updatedAt: now, startedAt: startedAt ?? now
        )
    }

    func startGemmaDownload(
        installed: Bool = GlideGemma.isInstalled,
        install: @escaping @MainActor (@MainActor @Sendable (Int) -> Void) async throws -> Void = { try await GlideGemma.install(updating: false, progress: $0) }
    ) {
        guard gemmaDownloadTask == nil, !installed else { return }
        gemmaDownloadFailed = false
        gemmaUpdateFailed = false
        gemmaDownloadProgress = 0
        gemmaDownloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                try Task.checkCancellation()
                try await install { progress in
                    if self.gemmaDownloadProgress != progress { self.gemmaDownloadProgress = progress }
                }
            } catch {
                if !Task.isCancelled && !(error is CancellationError) { self.gemmaDownloadFailed = true }
            }
            self.gemmaDownloadTask = nil
            self.gemmaDownloadProgress = nil
        }
    }

    static func defaultGemmaUpdate(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        pause: @MainActor (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        progress: @MainActor @Sendable (Int) -> Void
    ) async throws {
        #if DEBUG
            if ModelUpdateDebugPreview.isEnabled(environment: environment) {
                try await ModelUpdateDebugPreview.simulate(pause: pause, progress: progress)
                return
            }
        #endif
        try await GlideGemma.install(updating: true, progress: progress)
    }

    func startGemmaUpdate(
        installed: Bool = GlideGemma.isInstalled,
        update: @escaping @MainActor (@MainActor @Sendable (Int) -> Void) async throws -> Void = { try await GlidePlugin.defaultGemmaUpdate(progress: $0) },
        onUpdated: @escaping @MainActor () async -> Void = { GlideInference.shutDown(resetBackoff: true) }
    ) {
        guard gemmaDownloadTask == nil, installed else { return }
        gemmaDownloadFailed = false
        gemmaUpdateFailed = false
        gemmaDownloadProgress = 0
        gemmaDownloadTask = Task { [weak self] in
            guard let self else { return }
            do {
                try Task.checkCancellation()
                try await update { progress in
                    if self.gemmaDownloadProgress != progress { self.gemmaDownloadProgress = progress }
                }
                try Task.checkCancellation()
                await onUpdated()
            } catch {
                if !Task.isCancelled && !(error is CancellationError) { self.gemmaUpdateFailed = true }
            }
            self.gemmaDownloadTask = nil
            self.gemmaDownloadProgress = nil
        }
    }

    func cancelGemmaDownload() {
        gemmaDownloadTask?.cancel()
    }

    func shutdown() {
        #if DEBUG
            isShutDown = true
        #endif
        gemmaDownloadTask?.cancel()
        secureInputTask?.cancel()
        secureInputTask = nil
        close()
        voiceHotkey.unregister()
        textHotkey.unregister()
        pickHotkey.unregister()
        observers.removeAll()
    }

    private func startSecureInputMonitorIfNeeded() {
        guard secureInputTask == nil else { return }
        secureInputTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, self.session.phase != .idle else { break }
                if self.handleSecureInput(isEnabled: IsSecureEventInputEnabled()) { break }
                do {
                    try await Task.sleep(for: .milliseconds(250))
                } catch {
                    break
                }
            }
            self?.secureInputTask = nil
        }
    }

    @discardableResult
    func handleSecureInput(isEnabled: Bool) -> Bool {
        guard isEnabled, session.phase != .idle else { return false }
        if isPicking {
            picker.cancel(notify: false)
            isPicking = false
        }
        if selectedTarget != nil { selectedTarget = nil }
        voiceConversation.cancel()
        accessibility.clear()
        mute()
        clearPrediction(resetContext: true)
        if !draft.isEmpty { draft = "" }
        marker?.reset()
        session.stopForSecureInput()
        #if DEBUG
            syncDebugCursorPreview()
        #endif
        reveal(autoListen: false)
        return true
    }

    func setScreenLocked(_ value: Bool) {
        locked = value
        if value { close() }
        #if DEBUG
            syncDebugCursorPreview()
        #endif
    }

    private func registerShortcut() {
        voiceHotkey.unregister()
        textHotkey.unregister()
        pickHotkey.unregister()
        hotkeyIssue = nil
        guard options.enabled else { return }
        let voiceIssue = register(voiceHotkey, preset: options.hotkey) { [weak self] in self?.activateVoiceShortcut() }
        let textIssue = register(textHotkey, preset: options.textHotkey) { [weak self] in self?.activateTextShortcut() }
        let pickIssue = register(pickHotkey, preset: options.pickHotkey) { [weak self] in self?.activatePickShortcut() }
        hotkeyIssue = voiceIssue ?? textIssue ?? pickIssue
    }

    private func register(
        _ manager: GlobalHotkeyManager,
        preset: VoiceInputHotkeyPreset,
        action: @escaping () -> Void
    ) -> String? {
        guard !GlobalHotkeyManager.isSystemShortcut(preset) else {
            return AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", Self.name)
        }
        switch manager.register(hotkey: preset, onKeyDown: action, onKeyUp: {}) {
        case .registered:
            return nil
        case .inputMonitoringPermissionRequired:
            return AppLocalization.text("%@快捷键需要输入监控权限", Self.name)
        case .registrationFailed:
            return AppLocalization.text("%@快捷键与系统或其他应用冲突，未能启用", Self.name)
        }
    }

    private func activateVoiceShortcut() {
        guard options.enabled, !locked else { return }
        if isPicking { cancelPicking() }
        if isPresented, listening {
            toggleVoice()
        } else {
            reveal(mode: .voiceOnly, autoListen: true)
        }
    }

    private func activateTextShortcut() {
        guard options.enabled, !locked else { return }
        if isPicking { cancelPicking() }
        if listening { toggleVoice() }
        reveal(mode: .composer, autoListen: false)
    }

    func activatePickShortcut() {
        guard options.enabled, !locked else { return }
        if isPicking {
            cancelPicking()
            return
        }
        if selected != nil {
            startPicking()
        } else {
            reveal(mode: .composer, autoListen: false)
        }
    }

    func runComputerUse(
        _ instruction: String,
        model: AgentChatModel,
        chat: AgentChatSession,
        autoApproveSteps: Bool
    ) async -> (succeeded: Bool, summary: String) {
        guard !options.enabled, !locked, !isPicking, session.phase == .idle, assistantRunToken == nil,
              computerUseModel == nil, !Task.isCancelled else { return (false, GlideError.unresolved.message) }
        guard chat.bot != nil, chat.model == model,
              AgentChatModel.available(in: store.state).contains(where: model.matches)
        else { return (false, GlideError.model.message) }
        guard !IsSecureEventInputEnabled() else { return (false, GlideError.secure.message) }
        guard let app = Self.userFacingApplication(), let screen = WindowPlacement.screenUnderMouse(),
              let id = ScreenshotCaptureService.displayID(for: screen) else { return (false, GlideError.changed.message) }
        computerUseModel = model
        targetApplication = app
        targetWindow = nil
        display = id
        defer {
            computerUseModel = nil
            targetApplication = nil
            targetWindow = nil
            accessibility.clear()
            releaseDisplay()
        }
        return await AgentComputerUse.run(instruction, in: session, reviewingIn: chat, autoApproveSteps: autoApproveSteps)
    }

    func runFromAssistant(_ instruction: String, autoApproveSteps: Bool) async -> (succeeded: Bool, summary: String) {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, options.enabled, !locked, selected != nil, session.phase == .idle, !isPicking,
              computerUseModel == nil, assistantRunToken == nil, !Task.isCancelled else {
            return (false, AppLocalization.text("请先启用并配置 Glider，确保没有其他桌面任务。"))
        }
        if let window = selectedTarget?.targetWindow {
            targetWindow = window
            targetApplication = NSRunningApplication(processIdentifier: window.pid)
            display = window.displayID ?? display
        } else {
            targetApplication = Self.userFacingApplication()
            targetWindow = nil
        }
        guard targetApplication != nil else {
            return (false, GlideError.changed.message)
        }
        if display == nil {
            guard let screen = WindowPlacement.screenUnderMouse(),
                  let id = ScreenshotCaptureService.displayID(for: screen) else {
                return (false, AppLocalization.text("请先启用并配置 Glider，确保没有其他桌面任务。"))
            }
            display = id
            presentationPoint = NSEvent.mouseLocation
            monitorInput()
        }
        let token = UUID()
        assistantRunToken = token
        session.submit(trimmed, autoApproveSteps: autoApproveSteps)
        let running = session.task
        await withTaskCancellationHandler {
            await running?.value
        } onCancel: {
            Task { @MainActor [weak self] in
                guard let self, self.assistantRunToken == token else { return }
                self.stop()
            }
        }
        if assistantRunToken == token {
            assistantRunToken = nil
        }
        if !isPresented, session.phase == .idle {
            releaseDisplay()
        }
        let succeeded = session.lastRunSucceeded
        let summary = session.message.isEmpty
            ? AppLocalization.text(succeeded ? "已完成" : "操作失败")
            : session.message
        return (succeeded, summary)
    }

    func preview(_ instruction: String) -> Bool {
        guard session.phase == .idle, !isPresented, !isPicking, draft.isEmpty else { return false }
        reveal(autoListen: false)
        guard isPresented else { return false }
        draft = instruction
        return true
    }

    private func reveal(mode: GlidePresentationMode = .composer, autoListen: Bool = true) {
        let start = ContinuousClock.now
        guard options.enabled, !locked, selected != nil else { return }
        let wasPresented = isPresented
        if !wasPresented, session.phase == .idle {
            if let window = selectedTarget?.targetWindow {
                targetWindow = window
                targetApplication = NSRunningApplication(processIdentifier: window.pid)
                display = window.displayID ?? display
            } else {
                targetApplication = Self.userFacingApplication()
                targetWindow = nil
            }
        }
        if display == nil {
            guard let screen = WindowPlacement.screenUnderMouse(),
                  let id = ScreenshotCaptureService.displayID(for: screen) else { return }
            display = id
        }
        if presentationPoint == nil {
            presentationPoint = NSEvent.mouseLocation
        }
        if globalMonitor == nil && localMonitor == nil {
            monitorInput()
        }
        presentationMode = mode
        if !wasPresented { isPresented = true }
        if executionChoice?.isGemma == true, isGemmaInstalled() {
            GlideInference.warmUp()
        }
        refreshPrediction(allowLocalModel: true)
        if autoListen, !listening {
            startListening()
        }
        Self.logger.info("reveal voice=\(autoListen, privacy: .public) duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
    }

    func updateIslandPlacement(_ placement: GlideIslandPlacement) {
        guard islandPlacement != placement else { return }
        islandPlacement = placement
    }

    func switchToComposer() {
        presentationMode = .composer
        if !isPresented {
            reveal(mode: .composer, autoListen: false)
        }
    }

    private func completeVoiceTurn(hasMessage: Bool) {
        let next = voiceConversation.completeTurn(hasMessage: hasMessage, mode: presentationMode)
        if next.reveal {
            if !isPresented, !isPicking {
                reveal(mode: next.mode, autoListen: next.autoListen)
            } else if isPresented, next.autoListen, !listening {
                startListening()
            }
        }
    }

    private func dismiss() {
        guard isPresented else { return }
        clearPrediction()
        onWillDismiss()
        isPresented = false
    }

    func startPicking() {
        guard options.enabled, !locked, selected != nil else { return }
        let wasPresented = isPresented
        let wasListening = voiceConversation.shouldHandleTranscript(listening: listening)
        reopenOnPickerCancel = wasPresented
        dismiss()
        mute()
        isPicking = true
        let visualStyle = settingsStore?.settings.islandVisualStyle ?? .frosted
        let surfaceTone = SystemAppearanceObserver.shared.surfaceTone(for: settingsStore?.settings.appearanceMode ?? .system)
        picker.begin(visualStyle: visualStyle, surfaceTone: surfaceTone) { [weak self] selection in
            guard let self else { return }
            let shouldReopenOnCancel = reopenOnPickerCancel
            reopenOnPickerCancel = false
            isPicking = false
            if let selection {
                selectedTarget = selection
                display = selection.display
                if let window = selection.targetWindow {
                    targetWindow = window
                    targetApplication = NSRunningApplication(processIdentifier: window.pid)
                    display = window.displayID ?? display
                }
                presentationPoint = NSEvent.mouseLocation
                reveal(mode: .composer, autoListen: wasListening)
            } else if shouldReopenOnCancel {
                reveal(mode: .composer, autoListen: false)
            }
        }
    }

    func cancelPicking() {
        guard isPicking else { return }
        let shouldReopen = reopenOnPickerCancel
        reopenOnPickerCancel = false
        picker.cancel(notify: false)
        isPicking = false
        if shouldReopen {
            reveal(mode: .composer, autoListen: false)
        }
    }

    func clearSelection() {
        selectedTarget = nil
    }

    func minimize() {
        voiceConversation.cancel()
        if isPicking {
            picker.cancel(notify: false)
            isPicking = false
        }
        if session.phase == .idle {
            close()
        } else {
            dismiss()
            mute()
        }
    }

    func close() {
        let start = ContinuousClock.now
        dismiss()
        stop()
        clearPrediction(resetContext: true)
        releaseDisplay()
        Self.logger.info("close duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
    }

    private func releaseDisplay() {
        if let globalMonitor { NSEvent.removeMonitor(globalMonitor) }
        if let localMonitor { NSEvent.removeMonitor(localMonitor) }
        globalMonitor = nil
        localMonitor = nil
        presentationPoint = nil
        display = nil
    }

    func stop() {
        voiceConversation.cancel()
        if isPicking {
            picker.cancel(notify: false)
            isPicking = false
        }
        if selectedTarget != nil { selectedTarget = nil }
        accessibility.clear()
        mute()
        clearPrediction()
        if !draft.isEmpty { draft = "" }
        marker?.reset()
        session.stop()
        #if DEBUG
            syncDebugCursorPreview()
        #endif
    }

    func send() {
        let trimmed = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasListening = voiceConversation.shouldHandleTranscript(listening: listening)
        if session.phase != .idle, let control = GlideFastCommand.control(trimmed) {
            draft = ""
            if control == .stop { close(); return }
            // A spoken "continue" must never approve a pending sensitive step.
            if control == .resume, session.phase == .paused { resumeSession(); return }
            if control == .pause { session.pause() }
            if listening {
                mute()
                if wasListening { startListening() }
            }
            return
        }
        guard selected != nil, !trimmed.isEmpty else { return }
        voiceConversation.submittedWhileListening(wasListening)
        let hasTarget = selectedTarget != nil
        let frontApp = NSWorkspace.shared.frontmostApplication
        if let window = selectedTarget?.targetWindow {
            targetWindow = window
            targetApplication = NSRunningApplication(processIdentifier: window.pid)
            display = window.displayID ?? display
        } else {
            targetApplication = Self.userFacingApplication(previous: targetApplication)
            targetWindow = nil
        }
        let targetBundleID = predictionTarget?()?.bundleID ?? targetApplication?.bundleIdentifier ?? ""
        if !targetBundleID.isEmpty, !options.isAppBlocked(targetBundleID) {
            lastPredictionBundleID = targetBundleID
            predictionHistory.record(
                command: trimmed,
                bundleID: targetBundleID,
                previousCommand: lastCompletedCommand
            )
            predictionHistory.save(to: defaults, key: Self.predictionHistoryKey)
        }
        lastSubmittedCommand = trimmed
        clearPrediction()
        mute()
        draft = ""
        let selection = selectedTarget
        selectedTarget = nil
        if let host = hostWindow(), host.isKeyWindow {
            host.resignKey()
        }
        Self.logger.info("submit len=\(trimmed.count, privacy: .public) hasTarget=\(hasTarget, privacy: .public) mutedVoice=\(wasListening, privacy: .public) targetPID=\(self.targetApplication?.processIdentifier ?? 0, privacy: .public) targetBundle=\(self.targetApplication?.bundleIdentifier ?? "", privacy: .public) frontPID=\(frontApp?.processIdentifier ?? 0, privacy: .public)")
        session.submit(trimmed, selection: selection)
        updateInputAfterSubmission(wasListening: wasListening)
    }

    func resumeSession() {
        let wasListening = voiceConversation.shouldHandleTranscript(listening: listening)
        mute()
        if let host = hostWindow(), host.isKeyWindow {
            host.resignKey()
        }
        Self.logger.info("resume mutedVoice=\(wasListening, privacy: .public)")
        session.resume()
        updateInputAfterSubmission(wasListening: wasListening)
    }

    private func updateInputAfterSubmission(wasListening: Bool) {
        // Keep the Glider input island docked so the user can keep chatting, typing, or interrupting.
        if wasListening, !listening {
            startListening()
        }
    }

    func toggleVoice() {
        if listening {
            voiceStart?.cancel()
            voiceStart = nil
            voiceConversation.cancel()
            utterance?.cancel()
            voiceConversation.beginFinalizing()
            let draftAtStop = draft
            utterance = Task { [weak self] in
                guard let self else { return }
                let rawTranscript = await voice.stopAndWaitForFinalTranscript()
                guard !Task.isCancelled else { return }
                voiceConversation.finishFinalizing()
                let transcript = rawTranscript.trimmingCharacters(in: .whitespacesAndNewlines)
                listening = false
                utterance = nil
                if !transcript.isEmpty, draft == draftAtStop { draft = transcript }
            }
        } else if selected != nil {
            startListening()
        }
    }

    private func startListening() {
        listening = true
        voiceStart = Task { [weak self] in
            // Let SwiftUI present the island before AVAudioEngine prepares its input device.
            await Task.yield()
            guard !Task.isCancelled, let self, listening else { return }
            let start = ContinuousClock.now
            voice.start()
            Self.logger.info("voice start duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
            voiceStart = nil
        }
    }

    private func mute() {
        voiceStart?.cancel()
        voiceStart = nil
        utterance?.cancel()
        utterance = nil
        voiceConversation.finishFinalizing()
        guard listening else { return }
        listening = false
        let start = ContinuousClock.now
        voice.cancel()
        Self.logger.info("voice cancel duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
    }

    private func heard(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard voiceConversation.shouldHandleTranscript(listening: listening), !trimmed.isEmpty else { return }
        if session.phase == .working, trimmed.count >= 2 || GlideFastCommand.control(trimmed) == .stop {
            Self.logger.info("pause reason=voice chars=\(trimmed.count, privacy: .public)")
            session.pause()
        }
        utterance?.cancel()
        utterance = Task { [weak self] in
            let final = await GlideVoiceTurnState.settleAndFinalize(partial: trimmed) { [weak self] in
                guard let self, listening else { return "" }
                voiceConversation.beginFinalizing()
                let transcript = await voice.stopAndWaitForFinalTranscript()
                guard !Task.isCancelled else { return "" }
                voiceConversation.finishFinalizing()
                return transcript
            }
            guard let self, let final, listening else { return }
            draft = final
            send()
        }
    }

    private func monitorInput() {
        let mask: NSEvent.EventTypeMask = [.keyDown]
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handle(event) == true ? nil : event
        }
    }

    @discardableResult
    func acceptPrediction() -> Bool {
        guard isPresented, session.phase == .idle, !predictedAction.isEmpty else { return false }
        let accepted = predictedAction
        clearPrediction()
        draft = accepted
        return true
    }

    func refreshPrediction(
        allowLocalModel: Bool,
        application: NSRunningApplication? = nil,
        window: GlideWindow? = nil,
        phase: GlideSession.Phase? = nil
    ) {
        let currentPhase = phase ?? session.phase
        guard let lastCompleted = lastCompletedCommand, !lastCompleted.isEmpty else {
            clearPrediction()
            return
        }
        if let target = resolvedPredictionTarget(overrideApplication: application), !target.bundleID.isEmpty {
            if options.isAppBlocked(target.bundleID) {
                clearPrediction()
                return
            }
            lastPredictionBundleID = target.bundleID
        }
        refreshInstantPrediction(phase: currentPhase)
        guard allowLocalModel,
              isPresented,
              currentPhase == .idle,
              !listening,
              voice.errorDescription == nil,
              draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !secureInputEnabled(),
              executionChoice?.isGemma == true,
              isGemmaInstalled(),
              let target = resolvedPredictionTarget(overrideApplication: application),
              !options.isAppBlocked(target.bundleID),
              !GlideInput.requiresReview(bundleIdentifier: target.bundleID.isEmpty ? nil : target.bundleID) else {
            return
        }
        predictionTask?.cancel()
        predictionGeneration &+= 1
        let generation = predictionGeneration
        let recent = predictionHistory.recentCommands(for: target.bundleID)
        let languageCode = language.language.rawValue
        let customPredictor = localModelPredictor
        predictionTask = Task { [weak self] in
            guard let self else { return }
            let rawPrediction: String?
            if let customPredictor {
                rawPrediction = await customPredictor(target.appName, target.bundleID, recent, languageCode)
            } else {
                rawPrediction = await runDefaultLocalModelPrediction(
                    appName: target.appName,
                    bundleID: target.bundleID,
                    recentCommands: recent,
                    languageCode: languageCode,
                    application: application,
                    window: window
                )
            }
            guard !Task.isCancelled, generation == self.predictionGeneration else {
                return
            }
            self.predictionTask = nil
            guard self.isPresented,
                  self.session.phase == .idle,
                  !self.listening,
                  self.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !self.secureInputEnabled() else {
                return
            }
            self.localModelPrediction = rawPrediction
            self.refreshInstantPrediction()
        }
    }

    private func refreshInstantPrediction(
        draft currentDraft: String? = nil,
        phase: GlideSession.Phase? = nil
    ) {
        guard let lastCompleted = lastCompletedCommand,
              !lastCompleted.isEmpty,
              isPresented,
              (phase ?? session.phase) == .idle,
              !listening,
              voice.errorDescription == nil else {
            if !predictedAction.isEmpty { predictedAction = "" }
            return
        }
        let bundleID = resolvedPredictionTarget()?.bundleID ?? lastPredictionBundleID
        guard !options.isAppBlocked(bundleID) else {
            if !predictedAction.isEmpty { predictedAction = "" }
            return
        }
        let next = GlideActionPredictor.predict(
            draft: currentDraft ?? draft,
            bundleID: bundleID,
            lastCompletedCommand: lastCompletedCommand,
            history: predictionHistory,
            modelPrediction: localModelPrediction
        ) ?? ""
        if predictedAction != next {
            predictedAction = next
        }
    }

    private func clearPrediction(resetContext: Bool = false) {
        predictionTask?.cancel()
        predictionTask = nil
        predictionGeneration &+= 1
        localModelPrediction = nil
        if !predictedAction.isEmpty { predictedAction = "" }
        if resetContext {
            lastSubmittedCommand = nil
            lastCompletedCommand = nil
        }
    }

    private func resolvedPredictionTarget(
        overrideApplication: NSRunningApplication? = nil
    ) -> (appName: String, bundleID: String)? {
        if let injected = predictionTarget?() { return injected }
        guard let application = overrideApplication ?? targetApplication, !application.isTerminated else { return nil }
        return (application.localizedName ?? "", application.bundleIdentifier ?? "")
    }

    private func runDefaultLocalModelPrediction(
        appName: String,
        bundleID: String,
        recentCommands: [String],
        languageCode: String,
        application: NSRunningApplication? = nil,
        window: GlideWindow? = nil
    ) async -> String? {
        let resolvedApplication = application ?? targetApplication
        let resolvedWindowID = application != nil ? window?.id : (window?.id ?? targetWindow?.id)
        guard !secureInputEnabled(),
              let resolvedApplication,
              !resolvedApplication.isTerminated,
              let resolved = try? GlideWindow.resolve(
                  pid: resolvedApplication.processIdentifier,
                  windowID: resolvedWindowID
              ).window,
              let snapshot = try? await GlideAccessibility().capture(in: resolved, name: appName),
              !secureInputEnabled() else {
            return nil
        }
        let elements = snapshot.elements.compactMap { item -> GlideInferenceRequest.Element? in
            guard !item.isSecure else { return nil }
            return .init(id: item.index, role: item.axRole, label: item.title, x: Int(item.center.x), y: Int(item.center.y))
        }
        return await GlideInference.shared.predictNextAction(
            app: appName,
            bundleID: bundleID,
            elements: elements,
            recentCommands: recentCommands,
            languageCode: languageCode
        )
    }

    static func shouldAcceptPredictionOnTab(
        isGliderFocused: Bool,
        isPresented: Bool,
        phase: GlideSession.Phase,
        hasPrediction: Bool,
        hasModifiers: Bool,
        repeating: Bool
    ) -> Bool {
        isGliderFocused && isPresented && phase == .idle && hasPrediction && !hasModifiers && !repeating
    }

    static func shouldCloseOnEscape(
        isGliderFocused: Bool,
        isPresented: Bool,
        phase: GlideSession.Phase,
        repeating: Bool
    ) -> Bool {
        isGliderFocused && !repeating && (isPresented || phase != .idle)
    }

    @discardableResult
    func handle(_ event: NSEvent) -> Bool {
        guard !isPicking else { return false }
        if event.cgEvent?.getIntegerValueField(.eventSourceUserData) == GlideInput.tag {
            return false
        }
        if event.type == .keyDown, event.keyCode == kVK_Tab {
            let modifiers = event.modifierFlags.intersection([.command, .option, .control, .shift])
            guard let host = hostWindow(),
                  Self.shouldAcceptPredictionOnTab(
                      isGliderFocused: host.isKeyWindow || event.window === host,
                      isPresented: isPresented,
                      phase: session.phase,
                      hasPrediction: !predictedAction.isEmpty,
                      hasModifiers: !modifiers.isEmpty,
                      repeating: event.isARepeat
                  ) else { return false }
            return acceptPrediction()
        }
        if event.type == .keyDown, event.keyCode == kVK_Escape {
            guard let host = hostWindow(),
                  Self.shouldCloseOnEscape(
                      isGliderFocused: host.isKeyWindow || event.window === host,
                      isPresented: isPresented,
                      phase: session.phase,
                      repeating: event.isARepeat
                  ) else { return false }
            close()
            return true
        }
        return false
    }

    static func selectUserFacingPID(
        frontmostPID: pid_t?,
        frontmostIsRegularAndAlive: Bool,
        ownPID: pid_t,
        onScreenWindows: [[String: Any]]?,
        isRegularAlive: (pid_t) -> Bool
    ) -> pid_t? {
        var visiblePIDs: [pid_t] = []
        if let onScreenWindows {
            for window in onScreenWindows {
                guard let pid = window[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID,
                      (window[kCGWindowLayer as String] as? Int) == 0,
                      (window[kCGWindowAlpha as String] as? Double ?? 0) > 0.01 else { continue }
                if let boundsDict = window[kCGWindowBounds as String] as? NSDictionary,
                   let bounds = CGRect(dictionaryRepresentation: boundsDict),
                   bounds.width < 40 || bounds.height < 40 {
                    continue
                }
                guard isRegularAlive(pid) else { continue }
                visiblePIDs.append(pid)
            }
        }
        if let frontmostPID, frontmostPID != ownPID, frontmostIsRegularAndAlive {
            if onScreenWindows == nil || visiblePIDs.contains(frontmostPID) {
                return frontmostPID
            }
        }
        if let firstVisible = visiblePIDs.first {
            return firstVisible
        }
        if let frontmostPID, frontmostPID != ownPID, frontmostIsRegularAndAlive {
            return frontmostPID
        }
        return nil
    }

    static func selectTargetPID(
        frontmostPID: pid_t?,
        frontmostIsRegularAndAlive: Bool,
        previousPID: pid_t?,
        previousIsAlive: Bool,
        ownPID: pid_t,
        onScreenWindows: [[String: Any]]?,
        isRegularAlive: (pid_t) -> Bool
    ) -> pid_t? {
        // Prefer the frontmost app, then the previous target, but only while it still shows a window.
        let preferred: pid_t? = if let frontmostPID, frontmostPID != ownPID, frontmostIsRegularAndAlive {
            frontmostPID
        } else if let previousPID, previousIsAlive {
            previousPID
        } else {
            nil
        }
        return selectUserFacingPID(
            frontmostPID: preferred,
            frontmostIsRegularAndAlive: preferred != nil,
            ownPID: ownPID,
            onScreenWindows: onScreenWindows,
            isRegularAlive: isRegularAlive
        )
    }

    private static func userFacingApplication(previous: NSRunningApplication? = nil) -> NSRunningApplication? {
        let ownPID = getpid()
        let frontmost = NSWorkspace.shared.frontmostApplication
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let windows = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]]
        let pid = selectTargetPID(
            frontmostPID: frontmost?.processIdentifier,
            frontmostIsRegularAndAlive: frontmost.map { !$0.isTerminated && $0.activationPolicy == .regular } ?? false,
            previousPID: previous?.processIdentifier,
            previousIsAlive: previous.map { !$0.isTerminated } ?? false,
            ownPID: ownPID,
            onScreenWindows: windows,
            isRegularAlive: { candidatePID in
                guard let app = NSRunningApplication(processIdentifier: candidatePID) else { return false }
                return !app.isTerminated && app.activationPolicy == .regular
            }
        )
        return pid.flatMap { NSRunningApplication(processIdentifier: $0) }
    }
}

final class GlideStreamCollector: @unchecked Sendable {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private let start = ContinuousClock.now
    private var byteCount = 0
    private let lock = NSLock()
    private let onStep: @Sendable (GlideStep) -> Void
    private var parser = GlideLineBuffer()
    private var response = ""
    private var emittedCount = 0
    private var buffered = false

    init(onStep: @escaping @Sendable (GlideStep) -> Void) {
        self.onStep = onStep
    }

    func push(_ delta: String) {
        lock.withLock {
            if byteCount == 0 {
                Self.logger.notice("model firstDelta=\(String(describing: self.start.duration(to: .now)), privacy: .public)")
            }
            byteCount += delta.utf8.count
            guard byteCount <= 32_768 else { return }
            response += delta
            guard !buffered else { return }
            emitLocked(parser.push(delta))
        }
    }

    func finish(fallback: String) throws -> String {
        try lock.withLock {
            guard byteCount <= 32_768 else { throw GlideError.invalidStep }
            if !buffered { emitLocked(parser.finish()) }
            let reply = response.isEmpty ? fallback : response
            if emittedCount == 0 {
                for step in try GlideStep.parseModelResponseBatch(reply) { onStep(step) }
            } else if buffered {
                // A partial stream may already have changed the target. Never replay it.
                throw GlideError.invalidStep
            }
            return reply.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private func emitLocked(_ lines: [String]) {
        for line in lines {
            guard emittedCount < 4, let step = try? GlideStep.parse(line) else {
                buffered = true
                return
            }
            emittedCount += 1
            onStep(step)
        }
    }
}

extension GlideRuntime {
    static func systemPrompt(
        skills: [GlideSkill],
        frontAppName: String,
        frontBundleID: String,
        userInstruction: String
    ) -> String {
        var prompt = GlideStep.prompt
        let skillSection = GlideSkill.promptSection(
            for: skills,
            frontAppName: frontAppName,
            frontBundleID: frontBundleID,
            instruction: userInstruction
        )
        if !skillSection.isEmpty {
            prompt += "\n\n" + skillSection
        }
        return prompt
    }

    static func live(
        screen: GlideScreen,
        accessibility: GlideAccessibility,
        choice: GlidePlugin.Choice,
        store: AIAgentStore,
        skills: [GlideSkill] = [],
        sessionConfiguration: URLSessionConfiguration = .ephemeral
    ) throws -> Self {
        // Glide streams real-time NDJSON actions and cannot stall inside an unbounded local reasoning pass.
        guard case let .http(endpoint, kind, model, key, effort, local, _) = try AppModel.voicePostProcessingTarget(
            for: choice.id, store: store, allowedProtocols: AgentChannelProtocol.allCases
        ) else { throw GlideError.model }
        let network = URLSession(configuration: sessionConfiguration)
        let client = AIChatClient(session: network)
        func prompt(for messages: [AIOutboundMessage]) -> String {
            let userInstruction = messages.first { $0.role == .user }?.content ?? ""
            return Self.systemPrompt(
                skills: skills,
                frontAppName: screen.frontAppName,
                frontBundleID: screen.frontBundleID,
                userInstruction: userInstruction
            )
        }
        return Self(
            capture: { try await screen.capture(waitForChange: false) },
            captureObservation: { waitForChange in
                try await screen.captureObservation(
                    waitForChange: waitForChange,
                    accessibility: accessibility,
                    maxLongEdge: local ? 960 : 1280
                )
            },
            captureAnnotatedObservation: { waitForChange, selectionRect, pointerMarker in
                try await screen.captureObservation(
                    waitForChange: waitForChange,
                    accessibility: accessibility,
                    selectionRect: selectionRect,
                    pointerMarker: pointerMarker,
                    maxLongEdge: local ? 960 : 1280
                )
            },
            captureChanged: { try await screen.capture(waitForChange: true) },
            plan: { messages in
                try await client.complete(endpoint: endpoint, protocolKind: kind, model: model, systemPrompt: prompt(for: messages),
                                          messages: messages, apiKey: key, effort: effort, localInference: local,
                                          maxOutputTokens: 256).content
            },
            planStream: { messages, onStep in
                let collector = GlideStreamCollector(onStep: onStep)
                let response = try await client.stream(
                    endpoint: endpoint, protocolKind: kind, model: model, systemPrompt: prompt(for: messages),
                    messages: messages, apiKey: key, effort: effort, localInference: local,
                    maxOutputTokens: 256
                ) { delta in
                    collector.push(delta)
                }
                return try collector.finish(fallback: response.content)
            },
            target: { action in
                try await screen.target(for: action, accessibility: accessibility)
            },
            perform: { action in
                try await screen.perform(action, accessibility: accessibility)
            },
            pointerLocation: { action in
                switch action {
                case .press(let id), .fill(let id, _):
                    accessibility.latest?.element(id: id)?.info.center
                default:
                    action.start
                }
            },
            refreshObservation: {
                screen.refreshObservation()
            },
            windowActionConfirmed: { screen.windowActionConfirmed($0) },
            targetBundleID: { screen.targetBundleID },
            finish: {
                screen.stop()
                network.invalidateAndCancel()
            }
        )
    }
}
