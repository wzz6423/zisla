import AppKit
import Combine
import Darwin
import Foundation
import ZislaCore

public enum AIUsageHistoryState: Equatable, Sendable {
    case idle
    case loading
    case loaded
    case failed(String)
}

@MainActor
public final class AIStateMonitor: ObservableObject {
    private final class RefreshCancellation: @unchecked Sendable {
        private let lock = NSLock()
        private var cancelled = false

        var isCancelled: Bool { lock.withLock { cancelled } }
        func cancel() { lock.withLock { cancelled = true } }
    }

    private final class RefreshDependencies: @unchecked Sendable {
        let repository: AIStateRepository
        let activityDetectors: [any AIActivityDetecting]
        let usageDetectors: [any AIUsageDetecting]
        let providers: Set<AIProvider>
        let cancellation: RefreshCancellation

        init(
            repository: AIStateRepository,
            activityDetectors: [any AIActivityDetecting],
            usageDetectors: [any AIUsageDetecting],
            providers: Set<AIProvider>,
            cancellation: RefreshCancellation
        ) {
            self.repository = repository
            self.activityDetectors = activityDetectors
            self.usageDetectors = usageDetectors
            self.providers = providers
            self.cancellation = cancellation
        }
    }

    private enum PersistedRefreshResult: Sendable {
        case success(AIState, [String: AITaskResponse], AIStateStorageChangeToken)
        case unchanged
        case corruptedState
        case failure(String)

        var changedPersistedState: Bool {
            switch self {
            case .success:
                true
            case .unchanged, .corruptedState, .failure:
                false
            }
        }
    }

    private struct ActivityDetection: Sendable {
        let tasks: [AIProgressTask]?
        let fileURLs: [URL]
    }

    private enum DetectorRefreshResult: Sendable {
        case tasks([Int: ActivityDetection], usageChanged: Bool)
        case state(AIState, activities: [Int: ActivityDetection])
        case corruptedState
        case failure(String)
    }

    private enum UsageHistoryLoadResult: Sendable {
        case samples(AIUsageHistory)
        case corruptedState
        case failure(String)
    }

    public static let defaultActiveTaskTTL: TimeInterval = 30 * 60
    public static let defaultDetectorRefreshInterval: TimeInterval = 60
    public static let defaultUsageRefreshInterval: TimeInterval = 5 * 60
    private static let usageHistoryWeeks = 24
    private static let modelDownloadTaskIDs: Set<String> = [
        "dev.wzz.zisla.glider-model-download", "dev.wzz.zisla.lipsense-model-download",
    ]

    @Published public private(set) var state: AIState = .empty
    @Published public private(set) var pendingTaskResponses: [String: AITaskResponse] = [:]
    public var inAppTasks: [String: AIProgressTask] = [:] {
        didSet {
            guard oldValue != inAppTasks else { return }
            state.tasks = mergedTasks()
        }
    }

    @Published public private(set) var errorDescription: String?
    @Published public private(set) var usageHistoryState: AIUsageHistoryState = .idle
    @Published public private(set) var failedUsageProviders: Set<AIProvider> = []
    @Published public private(set) var accountBalances: [AIAccountBalance] = []
    @Published public private(set) var accountBalanceCredentialStatuses: [AIAccountBalance] = []
    @Published public private(set) var isRefreshingAccountBalances = false
    @Published public private(set) var usageHistoryRevision: UInt64 = 0
    @Published public private(set) var isClearingUsageHistory = false
    @Published public private(set) var availableProviders: Set<AIProvider> = []
    @Published public private(set) var availableGeminiSources: Set<AIAccountBalanceGeminiSource> = []

    private let repository: AIStateRepository
    private var activityDetectors: [any AIActivityDetecting]
    private var usageDetectors: [any AIUsageDetecting]
    private var usesDefaultDetectors = false
    private var monitoredProviders = Set(AIProvider.allCases)
    private var configuredDefaultProviders: Set<AIProvider> = []
    private var refreshCancellation = RefreshCancellation()
    private let subscriptionUsageDetector: (any AISubscriptionUsageDetecting)?
    private let accountBalanceDetector: (any AIAccountBalanceDetecting)?
    private let accountBalanceNotificationCenter: NotificationCenter
    private var accountBalanceObservers: [NSObjectProtocol] = []
    private var accountBalanceProviders: Set<AIProvider> = []
    private var accountBalanceQoderRegions: Set<AIAccountBalanceQoderRegion> = [.global]
    private var accountBalanceAntigravityGroups = Set(AIAccountBalanceAntigravityGroup.allCases)
    private var accountBalanceGeminiSources = Set(AIAccountBalanceGeminiSource.allCases)
    private var accountBalanceTask: Task<Void, Never>?
    private var accountBalanceCredentialTask: Task<Void, Never>?
    private var accountBalanceGeneration: UInt64 = 0
    private var accountBalanceCredentialGeneration: UInt64 = 0
    private var lastAccountBalanceRefreshAt = Date.distantPast
    private var accountBalanceSuspended = false
    private var subscriptionUsageTask: Task<Void, Never>?
    private var subscriptionUsageCancellation: RefreshCancellation?
    private var subscriptionUsageGeneration: UInt64 = 0
    private var lastSubscriptionRefreshAt = Date.distantPast
    private var source: DispatchSourceFileSystemObject?
    private var databaseSource: DispatchSourceFileSystemObject?
    private var walSource: DispatchSourceFileSystemObject?
    private var stateFileReloadTask: Task<Void, Never>?
    private var activityFileSources: [URL: DispatchSourceFileSystemObject] = [:]
    private var activityFileReloadTask: Task<Void, Never>?
    private var activityFileDetectorIndices: [URL: Set<Int>] = [:]
    private var activityFilePendingDetectorIndices: Set<Int> = []
    private var activityFilePendingURLs: Set<URL> = []
    private var detectedTasks: [Int: [AIProgressTask]] = [:]
    private var detectedActivityFileURLs: [Int: [URL]] = [:]
    private var usageHistoryLoadInFlight = false
    private var usageHistoryLoadPending = false
    private var usageHistoryGeneration: UInt64 = 0
    private var usageHistoryClearGeneration: UInt64 = 0
    private var memoryPressureSource: DispatchSourceMemoryPressure?
    private var descriptor: Int32 = -1
    private(set) var activityTimer: Timer?
    private(set) var usageTimer: Timer?
    private var nextActivityDetectorIndex = 0
    private let activeTaskTTL: TimeInterval
    private let detectorRefreshInterval: TimeInterval
    private let usageRefreshInterval: TimeInterval
    private let now: () -> Date
    #if DEBUG
        private let debugEnvironment: [String: String]
        private var debugUsageHistoryCleared = false
    #endif
    private let refreshQueue = DispatchQueue(
        label: "dev.wzz.zisla.ai-state-refresh",
        qos: .utility
    )
    private var persistedReloadInFlight = false
    private var persistedReloadPending = false
    private var detectorRefreshInFlight = false
    private var detectorRefreshPendingIndices: Set<Int> = []
    private var detectorRefreshPendingFileURLs: Set<URL>?
    private var detectorRefreshPendingAllowsUsageScan = false
    private var refreshGeneration: UInt64 = 0
    private var usageHistoryRequested = false
    private var usageHistoryIsLoaded = false
    private var lastUsageRefreshAt = Date.distantPast
    private var persistedStorageChangeToken: AIStateStorageChangeToken?
    private var persistedReloadPendingForce = false
    private var persistedReloadPendingRefreshDetectorsAfterLoad = false
    private var persistedReloadPendingRefreshDetectorsWhenUnchanged = false
    private var persistedTasks: [AIProgressTask] = []

    public convenience init(
        directoryURL: URL = AppPaths.applicationSupport,
        activeTaskTTL: TimeInterval = AIStateMonitor.defaultActiveTaskTTL,
        now: @escaping () -> Date = Date.init
    ) {
        self.init(
            directoryURL: directoryURL,
            activityDetectors: [],
            usageDetectors: [],
            subscriptionUsageDetector: AISubscriptionUsageService(),
            accountBalanceDetector: AIAccountBalanceService(),
            activeTaskTTL: activeTaskTTL,
            now: now
        )
        usesDefaultDetectors = true
        availableProviders = []
        availableGeminiSources = []
    }

    public convenience init(
        directoryURL: URL = AppPaths.applicationSupport,
        codexSessionsDirectory: URL?,
        activeTaskTTL: TimeInterval = AIStateMonitor.defaultActiveTaskTTL,
        now: @escaping () -> Date = Date.init
    ) {
        let detectors: [any AIActivityDetecting] = codexSessionsDirectory.map {
            [CodexSessionActivityDetector(sessionsDirectory: $0)]
        } ?? []
        self.init(
            directoryURL: directoryURL,
            activityDetectors: detectors,
            usageDetectors: [],
            activeTaskTTL: activeTaskTTL,
            now: now
        )
    }

    public init(
        directoryURL: URL = AppPaths.applicationSupport,
        activityDetectors: [any AIActivityDetecting],
        usageDetectors: [any AIUsageDetecting] = [],
        subscriptionUsageDetector: (any AISubscriptionUsageDetecting)? = nil,
        accountBalanceDetector: (any AIAccountBalanceDetecting)? = nil,
        accountBalanceNotificationCenter: NotificationCenter = NSWorkspace.shared.notificationCenter,
        activeTaskTTL: TimeInterval = AIStateMonitor.defaultActiveTaskTTL,
        detectorRefreshInterval: TimeInterval = AIStateMonitor.defaultDetectorRefreshInterval,
        usageRefreshInterval: TimeInterval = AIStateMonitor.defaultUsageRefreshInterval,
        availableProviders: Set<AIProvider> = Set(AIProvider.allCases),
        availableGeminiSources: Set<AIAccountBalanceGeminiSource> = Set(AIAccountBalanceGeminiSource.allCases),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        now: @escaping () -> Date = Date.init
    ) {
        repository = AIStateRepository(directoryURL: directoryURL)
        self.availableProviders = availableProviders
        self.availableGeminiSources = availableGeminiSources
        self.activityDetectors = activityDetectors
        self.usageDetectors = usageDetectors
        self.subscriptionUsageDetector = subscriptionUsageDetector
        self.accountBalanceDetector = accountBalanceDetector
        self.accountBalanceNotificationCenter = accountBalanceNotificationCenter
        self.activeTaskTTL = max(0, activeTaskTTL)
        self.detectorRefreshInterval = max(1, detectorRefreshInterval)
        self.usageRefreshInterval = max(1, usageRefreshInterval)
        self.now = now
        #if DEBUG
            debugEnvironment = environment
        #endif
    }

    static func defaultActivityDetectors(providers: Set<AIProvider> = Set(AIProvider.allCases)) -> [any AIActivityDetecting] {
        let factories: [(AIProvider, () -> any AIActivityDetecting)] = [
            (.codex, { CodexSessionActivityDetector() }),
            (.claude, { ClaudeSessionActivityDetector(maxTranscriptFiles: 12, initialTailBytes: 256 * 1_024) }),
            (.copilot, { CopilotSessionActivityDetector(maxTranscriptFiles: 4, maxCLISessions: 4) }),
            (.kimi, { KimiSessionActivityDetector(maxSessionFiles: 4, initialTailBytes: 256 * 1_024) }),
            (.gemini, { GeminiSessionActivityDetector(
                maxSessionFiles: 4,
                initialTailBytes: 256 * 1_024,
                maximumLegacyJSONBytes: 256 * 1_024
            ) }),
            (.gemini, { GeminiDesktopSessionActivityDetector(maxChats: 4) }),
            (.grok, { GrokSessionActivityDetector(maxSessionFiles: 4, initialTailBytes: 256 * 1_024) }),
            (.cursor, { CursorSessionActivityDetector() }),
            (.qwen, { QwenSessionActivityDetector(maxRuntimeFiles: 4, initialTailBytes: 256 * 1_024) }),
            (.coder, { QoderSessionActivityDetector(maxLogFiles: 4, initialTailBytes: 256 * 1_024) }),
            (.zcode, { ZCodeSessionActivityDetector() }),
            (.zed, { ZedSessionActivityDetector() }),
            (.delta, { DeltaSessionActivityDetector() }),
            (.orca, { OrcaSessionActivityDetector() }),
            (.trae, { TraeSessionActivityDetector(maxLogFiles: 4, tailBytes: 256 * 1_024) }),
            (.opencode, { OpenCodeSessionActivityDetector(maxSessions: 4) }),
            (.antigravity, { AntigravitySessionActivityDetector(maxSessions: 4) }),
            (.pi, { PiSessionActivityDetector(maxSessionFiles: 4) }),
            (.pi, { RakazoActivityDetector() }),
            (.harness, { HarnessSessionActivityDetector(maxFiles: 4) }),
            (.harness, { HarnessSessionActivityDetector(
                dataRoot: HarnessSessionActivityDetector.deepSeekDataRoot(),
                sourceName: HarnessSessionActivityDetector.deepSeekSourceName,
                maxFiles: 4
            ) }),
            (.workbuddy, { WorkBuddySessionActivityDetector() }),
            (.workbuddyAI, { WorkBuddyAISessionActivityDetector() }),
        ]
        return factories.filter { providers.contains($0.0) || $0.0 == .codex && providers.contains(.gpt) }.map { $0.1() }
    }

    static func defaultUsageDetectors(providers: Set<AIProvider> = Set(AIProvider.allCases)) -> [any AIUsageDetecting] {
        var detectors: [any AIUsageDetecting] = []
        if !providers.intersection([.codex, .claude, .gemini, .grok, .qwen, .pi, .muse, .coder, .copilot]).isEmpty {
            detectors.append(AIUsageLogDetector(qoderRoots: providers.contains(.coder) ? nil : [], enabledProviders: providers))
        }
        if providers.contains(.pi) { detectors.append(RakazoUsageDetector()) }
        if providers.contains(.antigravity) { detectors.append(AntigravityUsageDetector()) }
        if providers.contains(.zed) { detectors.append(ZedUsageLogDetector()) }
        if providers.contains(.delta) { detectors.append(DeltaSessionActivityDetector()) }
        if providers.contains(.orca) { detectors.append(OrcaSessionActivityDetector()) }
        if providers.contains(.zcode) { detectors.append(ZCodeUsageDetector()) }
        return detectors
    }

    public func configureMonitoredProviders(_ providers: Set<AIProvider>) {
        let available = usesDefaultDetectors ? Self.locallyAvailableProviders() : availableProviders
        let geminiSources = usesDefaultDetectors ? Self.locallyAvailableGeminiSources() : availableGeminiSources
        guard monitoredProviders != providers || availableProviders != available || availableGeminiSources != geminiSources else { return }
        let wasRunning = source != nil
        stop()
        monitoredProviders = providers
        availableProviders = available
        availableGeminiSources = geminiSources
        let tasks = mergedTasks()
        if tasks != state.tasks { state.tasks = tasks }
        if wasRunning { start() }
    }

    public func refreshAvailableProviders() {
        guard usesDefaultDetectors else { return }
        availableGeminiSources = Self.locallyAvailableGeminiSources()
        updateAvailableProviders(Self.locallyAvailableProviders())
    }

    func updateAvailableProviders(_ available: Set<AIProvider>) {
        guard availableProviders != available else { return }
        let wasRunning = source != nil
        stop()
        availableProviders = available
        let tasks = mergedTasks()
        if tasks != state.tasks { state.tasks = tasks }
        if wasRunning { start() }
    }

    private var activeActivityDetectorIndices: Set<Int> {
        let providers = monitoredProviders.intersection(availableProviders)
        guard !providers.isEmpty else { return [] }
        return Set(activityDetectors.indices.filter { index in
            let provider = Self.detectorProviders(activityDetectors[index])
            return provider == nil || !provider!.isDisjoint(with: providers)
        })
    }

    private nonisolated static func detectorProviders(_ detector: Any) -> Set<AIProvider>? {
        switch detector {
        case is CodexSessionActivityDetector: [.codex, .gpt]
        case is ClaudeSessionActivityDetector: [.claude]
        case is CopilotSessionActivityDetector: [.copilot]
        case is KimiSessionActivityDetector: [.kimi]
        case is GeminiSessionActivityDetector, is GeminiDesktopSessionActivityDetector: [.gemini]
        case is GrokSessionActivityDetector: [.grok]
        case is CursorSessionActivityDetector: [.cursor]
        case is QwenSessionActivityDetector: [.qwen]
        case is QoderSessionActivityDetector: [.coder]
        case is ZCodeSessionActivityDetector, is ZCodeUsageDetector: [.zcode]
        case is ZedSessionActivityDetector, is ZedUsageLogDetector: [.zed]
        case is DeltaSessionActivityDetector: [.delta]
        case is OrcaSessionActivityDetector: [.orca]
        case is TraeSessionActivityDetector: [.trae]
        case is OpenCodeSessionActivityDetector: [.opencode]
        case is PiSessionActivityDetector, is RakazoActivityDetector, is RakazoUsageDetector: [.pi]
        case is HarnessSessionActivityDetector: [.harness]
        case is WorkBuddySessionActivityDetector: [.workbuddy]
        case is WorkBuddyAISessionActivityDetector: [.workbuddyAI]
        case is AntigravitySessionActivityDetector, is AntigravityUsageDetector: [.antigravity]
        default: nil
        }
    }

    private func prepareDefaultDetectors() {
        guard usesDefaultDetectors else { return }
        let providers = monitoredProviders.intersection(availableProviders)
        guard providers != configuredDefaultProviders || activityDetectors.isEmpty && usageDetectors.isEmpty else { return }
        activityDetectors.removeAll()
        usageDetectors.removeAll()
        activityDetectors = Self.defaultActivityDetectors(providers: providers)
        usageDetectors = Self.defaultUsageDetectors(providers: providers)
        configuredDefaultProviders = providers
    }

    static func locallyAvailableGeminiSources(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileExists: (String) -> Bool = FileManager.default.fileExists(atPath:),
        executableExists: (URL) -> Bool = { FileManager.default.isExecutableFile(atPath: $0.path) }
    ) -> Set<AIAccountBalanceGeminiSource> {
        let directories = AIAgentCLIService.executableSearchDirectories(environment: environment, homeDirectory: home)
        func hasExecutable(_ name: String) -> Bool {
            directories.contains { executableExists($0.appendingPathComponent(name)) }
        }
        func absDir(_ key: String, fallback: String) -> String {
            if let value = environment[key]?.trimmingCharacters(in: .whitespacesAndNewlines), value.hasPrefix("/") {
                return value
            }
            return home.appendingPathComponent(fallback).path
        }
        var sources: Set<AIAccountBalanceGeminiSource> = [.cli, .app]
        if hasExecutable("amp") || fileExists(absDir("XDG_DATA_HOME", fallback: ".local/share") + "/amp")
            || fileExists("/Applications/Amp.app") || fileExists(home.appendingPathComponent("Applications/Amp.app").path) {
            sources.insert(.amp)
        }
        if hasExecutable("fx") || fileExists(absDir("FX_HOME", fallback: ".fx")) {
            sources.insert(.fx)
        }
        if hasExecutable("hermes") || fileExists(absDir("HERMES_HOME", fallback: ".hermes")) {
            sources.insert(.hermes)
        }
        if hasExecutable("omp") || executableExists(home.appendingPathComponent(".bun/bin/omp"))
            || fileExists(home.appendingPathComponent(".omp").path) {
            sources.insert(.omp)
        }
        if hasExecutable("openclaw") || fileExists(absDir("OPENCLAW_STATE_DIR", fallback: ".openclaw"))
            || fileExists("/Applications/OpenClaw.app") || fileExists(home.appendingPathComponent("Applications/OpenClaw.app").path) {
            sources.insert(.openclaw)
        }
        return sources
    }

    static func locallyAvailableProviders(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        fileExists: (String) -> Bool = FileManager.default.fileExists(atPath:),
        executableExists: (URL) -> Bool = { FileManager.default.isExecutableFile(atPath: $0.path) }
    ) -> Set<AIProvider> {
        let commands: [AIProvider: [String]] = [
            .codex: ["codex"], .claude: ["claude"], .gemini: ["gemini"], .grok: ["grok"],
            .copilot: ["copilot"], .kimi: ["kimi"], .qwen: ["qwen"], .coder: ["qodercli"],
            .zcode: ["zcode"], .zed: ["zed"], .opencode: ["opencode"], .harness: ["harnext", "dsh"],
            .pi: ["pi"], .muse: ["muse"], .antigravity: ["antigravity", "agy"],
        ]
        let directories = AIAgentCLIService.executableSearchDirectories(environment: environment, homeDirectory: home)
        var providers = Set(commands.compactMap { provider, names in
            names.contains { name in directories.contains { executableExists($0.appendingPathComponent(name)) } } ? provider : nil
        })
        for editor in ["Code", "Code - Insiders", "VSCodium", "Cursor", "Windsurf"] {
            if fileExists("/Applications/\(editor).app"),
               fileExists(home.appendingPathComponent("Library/Application Support/\(editor)/User/globalStorage/github.copilot-chat").path) {
                providers.insert(.copilot)
            }
        }
        let applications: [AIProvider: [String]] = [
            .codex: ["Codex"], .claude: ["Claude"], .gemini: ["Gemini"], .gpt: ["ChatGPT"],
            .antigravity: ["Antigravity", "Gemini", "Antigravity IDE"], .cursor: ["Grok Build", "Cursor"],
            .grokBot: ["Grok Bot"], .zed: ["Zed"], .zcode: ["ZCode"], .opencode: ["OpenCode"],
            .delta: ["Delta"], .orca: ["Orca"], .coder: ["Qoder", "Qoder CN", "QoderWork", "QoderWork CN"], .pi: ["Rakazo"],
            .trae: ["TRAE", "TRAE SOLO CN"], .workbuddy: ["WorkBuddy"], .workbuddyAI: ["WorkBuddy AI"],
        ]
        for (provider, names) in applications where names.contains(where: { name in
            fileExists("/Applications/\(name).app") || fileExists(home.appendingPathComponent("Applications/\(name).app").path)
        }) { providers.insert(provider) }
        if locallyAvailableGeminiSources(home: home, environment: environment, fileExists: fileExists,
                                         executableExists: executableExists).contains(where: \.isThirdPartyUltraAgent) {
            providers.insert(.gemini)
        }
        return providers
    }

    /// Establishes one watcher lifecycle; persisted tasks load before their first activity-detector refresh.
    public func start() {
        guard source == nil else { return }
        stop()
        prepareDefaultDetectors()
        do {
            try FileManager.default.createDirectory(
                at: repository.directoryURL,
                withIntermediateDirectories: true
            )
            descriptor = open(repository.directoryURL.path, O_EVTONLY)
            guard descriptor >= 0 else {
                errorDescription = AppLocalization.text("无法监听 AI 状态目录")
                return
            }

            let watcherGeneration = refreshGeneration
            let watcher = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor,
                eventMask: [.write, .rename, .delete],
                queue: .main
            )
            watcher.setEventHandler { [weak self] in
                guard let self, self.refreshGeneration == watcherGeneration else { return }
                self.refreshStateFileWatchers(generation: watcherGeneration)
                self.scheduleStateFileReload()
            }
            let fileDescriptor = descriptor
            watcher.setCancelHandler {
                close(fileDescriptor)
            }
            source = watcher
            watcher.resume()
            refreshStateFileWatchers(generation: watcherGeneration)
            // Load persisted tasks first; the completion schedules one activity refresh with the
            // loaded task snapshot, while usage log scans remain on the throttled timer.
            schedulePersistedReload(refreshDetectorsAfterLoad: true, refreshDetectorsWhenUnchanged: true)
            scheduleSubscriptionUsageRefresh()
            observeAccountBalanceLifecycle()
            scheduleAccountBalanceRefresh()

            let pressureQueue = refreshQueue
            let memoryPressure = DispatchSource.makeMemoryPressureSource(
                eventMask: [.warning, .critical],
                queue: pressureQueue
            )
            memoryPressure.setEventHandler { @Sendable in
                Self.scheduleAllocatorRelief(on: pressureQueue)
            }
            memoryPressureSource = memoryPressure
            memoryPressure.resume()

            let activeIndices = activeActivityDetectorIndices.sorted()
            if !activeIndices.isEmpty {
                let slotInterval = detectorRefreshInterval / Double(activeIndices.count)
                let timer = Timer(timeInterval: slotInterval, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.refreshGeneration == watcherGeneration else { return }
                        let slot = self.nextActivityDetectorIndex
                        self.nextActivityDetectorIndex = (slot + 1) % activeIndices.count
                        self.scheduleDetectorRefresh(detectorIndices: [activeIndices[slot]], allowUsageScan: false)
                    }
                }
                timer.tolerance = slotInterval * 0.1
                activityTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
            if activityDetectors.isEmpty || !usageDetectors.isEmpty
                || subscriptionUsageDetector != nil || accountBalanceDetector != nil {
                let checkInterval = min(detectorRefreshInterval, usageRefreshInterval)
                let timer = Timer(fire: Date(timeIntervalSinceNow: checkInterval),
                                  interval: checkInterval, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.refreshGeneration == watcherGeneration else { return }
                        self.scheduleDetectorRefresh(detectorIndices: [], allowUsageScan: true)
                        self.scheduleSubscriptionUsageRefresh()
                        self.scheduleAccountBalanceRefresh()
                    }
                }
                timer.tolerance = checkInterval * 0.1
                usageTimer = timer
                RunLoop.main.add(timer, forMode: .common)
            }
        } catch {
            errorDescription = error.localizedDescription
        }
    }

    isolated deinit {
        accountBalanceTask?.cancel()
        accountBalanceCredentialTask?.cancel()
        accountBalanceObservers.forEach { accountBalanceNotificationCenter.removeObserver($0) }
    }

    /// Invalidates pending refresh generations before releasing observers, watchers, and timers.
    public func stop() {
        refreshCancellation.cancel()
        refreshCancellation = RefreshCancellation()
        cancelAccountBalanceRefresh()
        accountBalanceCredentialTask?.cancel()
        accountBalanceCredentialTask = nil
        accountBalanceObservers.forEach { accountBalanceNotificationCenter.removeObserver($0) }
        accountBalanceObservers.removeAll()
        accountBalanceSuspended = false
        lastAccountBalanceRefreshAt = .distantPast
        accountBalances = []
        refreshGeneration &+= 1
        subscriptionUsageGeneration &+= 1
        subscriptionUsageCancellation?.cancel()
        subscriptionUsageCancellation = nil
        subscriptionUsageTask?.cancel()
        subscriptionUsageTask = nil
        lastSubscriptionRefreshAt = .distantPast
        failedUsageProviders = []
        persistedReloadInFlight = false
        persistedReloadPending = false
        persistedReloadPendingForce = false
        persistedReloadPendingRefreshDetectorsAfterLoad = false
        persistedReloadPendingRefreshDetectorsWhenUnchanged = false
        stateFileReloadTask?.cancel()
        stateFileReloadTask = nil
        activityFileReloadTask?.cancel()
        activityFileReloadTask = nil
        activityFileSources.values.forEach { $0.cancel() }
        activityFileSources.removeAll()
        activityFileDetectorIndices.removeAll()
        activityFilePendingDetectorIndices.removeAll()
        activityFilePendingURLs.removeAll()
        detectedTasks.removeAll()
        detectedActivityFileURLs.removeAll()
        detectorRefreshInFlight = false
        detectorRefreshPendingIndices.removeAll()
        detectorRefreshPendingFileURLs = nil
        detectorRefreshPendingAllowsUsageScan = false
        lastUsageRefreshAt = .distantPast
        persistedTasks.removeAll()
        pendingTaskResponses.removeAll()
        persistedStorageChangeToken = nil
        usageHistoryGeneration &+= 1
        usageHistoryLoadInFlight = false
        usageHistoryLoadPending = false
        unloadUsageHistory()
        databaseSource?.cancel()
        databaseSource = nil
        walSource?.cancel()
        walSource = nil
        source?.cancel()
        source = nil
        memoryPressureSource?.cancel()
        memoryPressureSource = nil
        descriptor = -1
        activityTimer?.invalidate()
        activityTimer = nil
        usageTimer?.invalidate()
        usageTimer = nil
        nextActivityDetectorIndex = 0
        if usesDefaultDetectors {
            activityDetectors.removeAll()
            usageDetectors.removeAll()
            configuredDefaultProviders.removeAll()
        }
    }

    public func reload(includeUsageSamples: Bool = true) {
        prepareDefaultDetectors()
        usageHistoryGeneration &+= 1
        usageHistoryLoadInFlight = false
        usageHistoryLoadPending = false
        usageHistoryRequested = includeUsageSamples
        usageHistoryState = includeUsageSamples ? .loading : .idle
        let dependencies = refreshDependencies()
        applyPersisted(
            refreshQueue.sync {
                Self.loadPersistedState(
                    using: dependencies,
                    after: nil,
                    includeUsageSamples: includeUsageSamples
                )
            },
            includesUsageSamples: includeUsageSamples
        )
        applyDetector(refreshQueue.sync {
            Self.detectState(
                using: dependencies,
                detectorIndices: activeActivityDetectorIndices,
                detectsUsage: !dependencies.usageDetectors.isEmpty,
                loadsUsageHistory: includeUsageSamples
            )
        })
    }

    /// Loads usage history in the background when the line chart or heatmap appears.
    public func loadUsageHistory() {
        usageHistoryRequested = true
        guard !usageHistoryIsLoaded, !usageHistoryLoadInFlight else { return }
        requestUsageHistoryLoad()
    }

    /// Immediately releases historical samples that are no longer needed for the normal state display after leaving the AI panel.
    public func unloadUsageHistory() {
        guard usageHistoryRequested || usageHistoryIsLoaded || usageHistoryLoadInFlight || !state.usageSamples.isEmpty
            || !state.modelUsageSamples.isEmpty else {
            return
        }
        usageHistoryRequested = false
        usageHistoryIsLoaded = false
        usageHistoryGeneration &+= 1
        usageHistoryLoadInFlight = false
        usageHistoryLoadPending = false
        usageHistoryState = .idle
        let shouldRelieveMemory = !state.usageSamples.isEmpty || !state.modelUsageSamples.isEmpty
        state.usageSamples.removeAll(keepingCapacity: false)
        state.modelUsageSamples.removeAll(keepingCapacity: false)
        if shouldRelieveMemory {
            Self.scheduleAllocatorRelief(on: refreshQueue)
        }
    }

    /// A separate window owns its snapshot, so reading it cannot request or unload the island's history.
    public func readUsageHistory() async throws -> AIUsageHistory {
        try Task.checkCancellation()
        guard !isClearingUsageHistory else { throw CancellationError() }
        let generation = usageHistoryClearGeneration
        #if DEBUG
            if let history = debugUsageHistory() { return history }
        #endif
        let repository = repository
        let history: AIUsageHistory = try await withCheckedThrowingContinuation { continuation in
            refreshQueue.async {
                do { continuation.resume(returning: try repository.loadUsageHistory()) }
                catch { continuation.resume(throwing: error) }
            }
        }
        try Task.checkCancellation()
        guard generation == usageHistoryClearGeneration else { throw CancellationError() }
        return history
    }

    /// Serializes clearing with local scans and invalidates older panel reads before they can publish.
    public func clearUsageHistory() async throws {
        guard !isClearingUsageHistory else { throw CancellationError() }
        isClearingUsageHistory = true
        usageHistoryClearGeneration &+= 1
        usageHistoryGeneration &+= 1
        usageHistoryLoadInFlight = false
        usageHistoryLoadPending = false
        subscriptionUsageTask?.cancel()
        subscriptionUsageTask = nil
        subscriptionUsageGeneration &+= 1
        subscriptionUsageCancellation?.cancel()
        subscriptionUsageCancellation = nil
        lastSubscriptionRefreshAt = .distantPast
        do {
            #if DEBUG
                if debugUsageHistory() != nil { debugUsageHistoryCleared = true }
                else { try await clearPersistedUsageHistory() }
            #else
                try await clearPersistedUsageHistory()
            #endif
            state.usageSamples.removeAll(keepingCapacity: false)
            state.modelUsageSamples.removeAll(keepingCapacity: false)
            usageHistoryIsLoaded = usageHistoryRequested
            usageHistoryState = usageHistoryRequested ? .loaded : .idle
            usageHistoryRevision &+= 1
            errorDescription = nil
            isClearingUsageHistory = false
        } catch {
            isClearingUsageHistory = false
            if usageHistoryRequested { requestUsageHistoryLoad(force: true) }
            throw error
        }
    }

    private func clearPersistedUsageHistory() async throws {
        let repository = repository
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            refreshQueue.async {
                do {
                    try repository.clearUsageHistory()
                    continuation.resume()
                } catch { continuation.resume(throwing: error) }
            }
        }
    }

    #if DEBUG
        /// A cleared preview stays empty for this process; restarting restores the environment fixture.
        private func debugUsageHistory() -> AIUsageHistory? {
            guard let history = AIModelUsageDebug.history(environment: debugEnvironment, now: now()) else { return nil }
            return debugUsageHistoryCleared ? AIUsageHistory() : history
        }
    #endif

    /// Schedules a background refresh for interactive paths, avoiding a full decode of large state files on the main thread.
    public func refresh() {
        prepareDefaultDetectors()
        scheduleAccountBalanceRefresh()
        scheduleSubscriptionUsageRefresh()
        schedulePersistedReload(
            refreshDetectorsAfterLoad: true,
            refreshDetectorsWhenUnchanged: true
        )
    }

    /// Invalidates old provider/region work and removes stale selection immediately, before the next query completes.
    public func configureAccountBalanceProviders(_ providers: Set<AIProvider>, qoderRegions: Set<AIAccountBalanceQoderRegion> = [.global],
                                                 antigravityGroups: Set<AIAccountBalanceAntigravityGroup> = Set(AIAccountBalanceAntigravityGroup.allCases),
                                                 geminiSources: Set<AIAccountBalanceGeminiSource> = Set(AIAccountBalanceGeminiSource.allCases)) {
        #if DEBUG
            let fixtures = AIAccountBalanceDebug.balances(environment: debugEnvironment, now: now())
            let providers = fixtures.map { Set($0.flatMap(\.providers)) } ?? providers
            let qoderRegions: Set<AIAccountBalanceQoderRegion> = fixtures == nil ? qoderRegions : [.global]
        #endif
        let providersChanged = accountBalanceProviders != providers
        let regionsChanged = accountBalanceQoderRegions != qoderRegions
        let antigravityChanged = accountBalanceAntigravityGroups != antigravityGroups
        let geminiChanged = accountBalanceGeminiSources != geminiSources
        guard providersChanged || regionsChanged || antigravityChanged || geminiChanged else { return }
        accountBalanceProviders = providers
        accountBalanceQoderRegions = qoderRegions
        accountBalanceAntigravityGroups = antigravityGroups
        accountBalanceGeminiSources = geminiSources
        guard providersChanged || (regionsChanged && providers.contains(.coder))
            || (antigravityChanged && providers.contains(.antigravity)) || (geminiChanged && providers.contains(.gemini)) else { return }
        cancelAccountBalanceRefresh()
        accountBalances = accountBalances.compactMap { balance in
            guard balance.matchesAntigravityGroups(antigravityGroups), balance.matchesGeminiSources(geminiSources) else { return nil }
            if balance.providers.contains(.coder) {
                guard let region = balance.qoderRegion, qoderRegions.contains(region) else { return nil }
            }
            var row = balance
            row.providers = row.providers.filter { providers.contains($0) }
            return row.providers.isEmpty ? nil : row
        }
        lastAccountBalanceRefreshAt = .distantPast
        scheduleAccountBalanceRefresh()
    }

    /// Bypasses quota throttling after a saved credential change while preserving the running/awake boundary.
    public func refreshAccountBalancesAfterCredentialChange() {
        cancelAccountBalanceRefresh()
        lastAccountBalanceRefreshAt = .distantPast
        scheduleAccountBalanceRefresh()
    }

    public func setOpenAIQuotaProxy(url: String, enabled: Bool) {
        guard let service = accountBalanceDetector as? AIAccountBalanceService,
              service.setOpenAIQuotaProxy(url: url, enabled: enabled),
              !accountBalanceProviders.isDisjoint(with: [.codex, .gpt]) else { return }
        refreshAccountBalancesAfterCredentialChange()
    }

    /// Requests Keychain access only after the user chooses a provider's authorization control.
    public func authorizeAccountBalanceKeychainAndRefresh(for provider: AIProvider,
                                                          qoderRegion: AIAccountBalanceQoderRegion? = nil) {
        guard accountBalanceProviders.contains(provider) else { return }
        cancelAccountBalanceRefresh()
        lastAccountBalanceRefreshAt = .distantPast
        scheduleAccountBalanceRefresh(authorizing: (provider, qoderRegion))
    }

    public func isMonitoringAccountBalance(_ provider: AIProvider) -> Bool {
        accountBalanceProviders.contains(provider)
    }

    public func refreshAccountBalanceCredentials() async {
        guard let detector = accountBalanceDetector else { return }
        accountBalanceCredentialGeneration &+= 1
        let generation = accountBalanceCredentialGeneration
        accountBalanceCredentialTask?.cancel()
        let providers = availableProviders
        let task = Task { @MainActor [weak self] in
            defer {
                if let self, self.accountBalanceCredentialGeneration == generation {
                    self.accountBalanceCredentialTask = nil
                }
            }
            guard !Task.isCancelled else { return }
            let work = Task.detached(priority: .utility) {
                await detector.credentialStatuses(for: providers)
            }
            let rows = await withTaskCancellationHandler {
                await work.value
            } onCancel: {
                work.cancel()
            }
            guard !Task.isCancelled, let self,
                  self.availableProviders == providers,
                  self.accountBalanceCredentialGeneration == generation else { return }
            let shouldRetrySelectedQueries = rows.contains { self.credentialDidBecomeAvailable($0) }
            self.accountBalanceCredentialStatuses = rows
            if shouldRetrySelectedQueries { self.refreshAccountBalancesAfterCredentialChange() }
        }
        accountBalanceCredentialTask = task
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func credentialDidBecomeAvailable(_ row: AIAccountBalance) -> Bool {
        guard row.status == .available,
              !accountBalanceProviders.isDisjoint(with: row.providers),
              let previous = accountBalanceCredentialStatuses.first(where: { $0.id == row.id }),
              previous.status != .available else { return false }
        if let region = row.qoderRegion, !accountBalanceQoderRegions.contains(region) { return false }
        if let group = row.quotaGroup.flatMap(AIAccountBalanceAntigravityGroup.init(rawValue:)),
           !accountBalanceAntigravityGroups.contains(group) { return false }
        if let source = row.quotaGroup.flatMap(AIAccountBalanceGeminiSource.init(rawValue:)),
           !accountBalanceGeminiSources.contains(source) { return false }
        return true
    }

    public func canQueryAccountBalance(_ provider: AIProvider, qoderRegion: AIAccountBalanceQoderRegion? = nil,
                                       geminiSource: AIAccountBalanceGeminiSource? = nil) -> Bool {
        availableProviders.contains(provider) && accountBalanceCredentialStatuses.contains {
            $0.providers.contains(provider) && $0.status == .available
                && (qoderRegion == nil || $0.qoderRegion == qoderRegion)
                && (geminiSource == nil || $0.quotaGroup == geminiSource?.rawValue)
        }
    }

    /// Advances the publication generation as cancellation alone cannot prevent a late detector completion.
    private func cancelAccountBalanceRefresh() {
        accountBalanceGeneration &+= 1
        accountBalanceTask?.cancel()
        accountBalanceTask = nil
        isRefreshingAccountBalances = false
    }

    /// Suspends quota reads during sleep and forces a fresh generation on wake without retaining the monitor.
    private func observeAccountBalanceLifecycle() {
        guard accountBalanceDetector != nil else { return }
        for (name, suspended) in [(NSWorkspace.willSleepNotification, true), (NSWorkspace.didWakeNotification, false)] {
            let token = accountBalanceNotificationCenter.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    guard let self else { return }
                    self.accountBalanceSuspended = suspended
                    self.cancelAccountBalanceRefresh()
                    if !suspended {
                        self.lastAccountBalanceRefreshAt = .distantPast
                        self.scheduleAccountBalanceRefresh()
                    }
                }
            }
            accountBalanceObservers.append(token)
        }
    }

    /// Queries only while running, awake, selected, and past the throttle, with one quota task in flight.
    /// Cancellation reaches detached work; only the captured configuration generation may publish ephemeral balances.
    private func scheduleAccountBalanceRefresh(authorizing: AIAccountBalanceService.KeychainAuthorization? = nil) {
        var providers = accountBalanceProviders.intersection(availableProviders)
        if accountBalanceQoderRegions.isEmpty { providers.remove(.coder) }
        if accountBalanceAntigravityGroups.isEmpty { providers.remove(.antigravity) }
        let geminiSources = accountBalanceGeminiSources.intersection(availableGeminiSources)
        if geminiSources.isEmpty { providers.remove(.gemini) }
        guard source != nil, !accountBalanceSuspended, !providers.isEmpty,
              let detector = accountBalanceDetector, accountBalanceTask == nil,
              now().timeIntervalSince(lastAccountBalanceRefreshAt) >= usageRefreshInterval else { return }
        lastAccountBalanceRefreshAt = now()
        let generation = accountBalanceGeneration
        let qoderRegions = accountBalanceQoderRegions
        let antigravityGroups = accountBalanceAntigravityGroups
        isRefreshingAccountBalances = true
        accountBalanceTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let work = Task.detached(priority: .utility) { [providers] in
                if let authorizing, let service = detector as? AIAccountBalanceService {
                    return try await service.accountBalances(for: providers, qoderRegions: qoderRegions, geminiSources: geminiSources,
                                                             authorizing: authorizing)
                }
                return try await detector.accountBalances(for: providers, qoderRegions: qoderRegions, geminiSources: geminiSources)
            }
            let result = await withTaskCancellationHandler { await work.result } onCancel: { work.cancel() }
            guard !Task.isCancelled, let self, self.accountBalanceGeneration == generation else { return }
            self.accountBalanceTask = nil
            self.isRefreshingAccountBalances = false
            switch result {
            case let .success(balances):
                self.accountBalances = balances.filter { $0.matchesAntigravityGroups(antigravityGroups) && $0.matchesGeminiSources(geminiSources) }
            case .failure:
                self.accountBalances = AIAccountBalanceCatalog.queryGroups(for: providers, qoderRegions: qoderRegions).map { group in
                    let selected = group.providers.filter { providers.contains($0) }
                    var balance = AIAccountBalanceCatalog.placeholder(for: selected, qoderRegion: group.qoderRegion)
                    if balance.status == .notSignedIn || balance.status == .additionalCredentialsRequired { balance.status = .unavailable }
                    return balance
                }.flatMap(AIAccountBalanceCatalog.antigravityBalances).flatMap { balance in
                    guard balance.providers == [.gemini] else { return [balance] }
                    return AIAccountBalanceGeminiSource.allCases.filter(geminiSources.contains).map { source in
                        var row = balance
                        row.id += ":" + source.rawValue
                        row.quotaGroup = source.rawValue
                        return row
                    }
                }.filter { $0.matchesAntigravityGroups(antigravityGroups) }
            }
        }
    }

    /// Refreshes loaded history for metadata-only writes while rejecting results from an obsolete generation.
    private func scheduleSubscriptionUsageRefresh() {
        guard monitoredProviders.intersection(availableProviders).contains(.cursor), !isClearingUsageHistory,
              let detector = subscriptionUsageDetector, subscriptionUsageTask == nil,
              now().timeIntervalSince(lastSubscriptionRefreshAt) >= usageRefreshInterval else { return }
        lastSubscriptionRefreshAt = now()
        subscriptionUsageGeneration &+= 1
        let generation = subscriptionUsageGeneration
        let cancellation = RefreshCancellation()
        subscriptionUsageCancellation = cancellation
        let repository = repository
        let queue = refreshQueue
        subscriptionUsageTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let work = Task.detached(priority: .utility) { await detector.subscriptionUsage() }
            let result = await withTaskCancellationHandler {
                await work.value
            } onCancel: { work.cancel() }
            guard !Task.isCancelled, let self, self.subscriptionUsageGeneration == generation else { return }
            defer { if self.subscriptionUsageGeneration == generation { self.subscriptionUsageTask = nil } }
            self.failedUsageProviders = result.failedUsageProviders
            if !result.usageSamples.isEmpty {
                do {
                    let changed = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Bool, any Error>) in
                        queue.async {
                            do {
                                guard !cancellation.isCancelled else { throw CancellationError() }
                                let previous = repository.storageChangeToken()
                                let count = try repository.recordDetectedUsage(result.usageSamples, scanIsComplete: false)
                                continuation.resume(returning: count > 0 || previous != repository.storageChangeToken())
                            } catch { continuation.resume(throwing: error) }
                        }
                    }
                    guard !Task.isCancelled, self.subscriptionUsageGeneration == generation else { return }
                    guard result.failedUsageProviders.isEmpty else { return }
                    await detector.usageDidPersist(result)
                    guard !Task.isCancelled, self.subscriptionUsageGeneration == generation else { return }
                    if changed, self.usageHistoryRequested { self.requestUsageHistoryLoad(force: true) }
                } catch {
                    guard !Task.isCancelled, self.subscriptionUsageGeneration == generation else { return }
                    self.errorDescription = error.localizedDescription
                }
            } else if result.failedUsageProviders.isEmpty,
                      !Task.isCancelled, self.subscriptionUsageGeneration == generation {
                await detector.usageDidPersist(result)
            }
        }
    }

    /// Refreshes only currently active sessions. Historical usage logs are deliberately excluded.
    public func refreshActiveTasks() {
        prepareDefaultDetectors()
        scheduleDetectorRefresh(allowUsageScan: false)
    }

    @discardableResult
    public func submitTaskResponse(
        for task: AIProgressTask,
        decision: AITaskResponseDecision,
        message: String? = nil
    ) async throws -> AITaskResponse {
        let response = AITaskResponse(
            taskID: task.id,
            provider: task.provider,
            decision: decision,
            message: message,
            createdAt: now()
        )
        let generation = refreshGeneration
        let previousToken = persistedStorageChangeToken
        let repository = repository
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            refreshQueue.async {
                do {
                    try repository.enqueueTaskResponse(response)
                    continuation.resume()
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
        guard refreshGeneration == generation else { return response }
        if persistedStorageChangeToken == previousToken {
            pendingTaskResponses[task.id] = response
            errorDescription = nil
        }
        return response
    }

    /// Coalesces forced reads and loads both ledgers off the main thread without reviving an unloaded panel.
    private func requestUsageHistoryLoad(force: Bool = false) {
        guard usageHistoryRequested, !isClearingUsageHistory else { return }
        if usageHistoryLoadInFlight {
            usageHistoryLoadPending = usageHistoryLoadPending || force
            return
        }

        usageHistoryLoadInFlight = true
        usageHistoryState = .loading
        usageHistoryGeneration &+= 1
        let historyGeneration = usageHistoryGeneration
        let monitorGeneration = refreshGeneration
        #if DEBUG
            if let history = debugUsageHistory() {
                applyUsageHistory(.samples(history), historyGeneration: historyGeneration,
                                  monitorGeneration: monitorGeneration)
                return
            }
        #endif
        let repository = repository
        let usageHistoryStart = usageHistoryStartDate(endingAt: now())
        let monitor = self
        refreshQueue.async { [weak monitor] in
            let result: UsageHistoryLoadResult
            do {
                result = .samples(try repository.loadUsageHistory(startingAt: usageHistoryStart))
            } catch AIStateRepositoryError.corruptedState {
                result = .corruptedState
            } catch {
                result = .failure(error.localizedDescription)
            }
            Task { @MainActor [weak monitor] in
                monitor?.applyUsageHistory(
                    result,
                    historyGeneration: historyGeneration,
                    monitorGeneration: monitorGeneration
                )
            }
        }
    }

    /// Accepts only the current panel generation and retains the last valid snapshot when a read fails.
    private func applyUsageHistory(
        _ result: UsageHistoryLoadResult,
        historyGeneration: UInt64,
        monitorGeneration: UInt64
    ) {
        guard usageHistoryGeneration == historyGeneration else { return }
        usageHistoryLoadInFlight = false
        guard refreshGeneration == monitorGeneration, usageHistoryRequested else { return }

        switch result {
        case let .samples(history):
            if state.usageSamples != history.usageSamples {
                state.usageSamples = history.usageSamples
            }
            if state.modelUsageSamples != history.modelUsageSamples {
                state.modelUsageSamples = history.modelUsageSamples
            }
            usageHistoryIsLoaded = true
            usageHistoryState = .loaded
            errorDescription = nil
        case .corruptedState:
            usageHistoryState = .failed(AppLocalization.text("AI 状态文件已损坏，已保留上一次有效数据"))
            errorDescription = AppLocalization.text("AI 状态文件已损坏，已保留上一次有效数据")
        case let .failure(message):
            usageHistoryState = .failed(message)
            errorDescription = message
        }

        guard usageHistoryLoadPending else { return }
        usageHistoryLoadPending = false
        requestUsageHistoryLoad()
    }

    private func refreshStateFileWatchers(generation: UInt64) {
        guard refreshGeneration == generation else { return }
        if databaseSource != nil, !FileManager.default.fileExists(atPath: repository.databaseURL.path) {
            databaseSource?.cancel()
            databaseSource = nil
        }
        if walSource != nil, !FileManager.default.fileExists(atPath: repository.databaseWALURL.path) {
            walSource?.cancel()
            walSource = nil
        }
        startStateFileWatcher(
            at: repository.databaseURL,
            generation: generation,
            isWAL: false
        )
        startStateFileWatcher(
            at: repository.databaseWALURL,
            generation: generation,
            isWAL: true
        )
    }

    private func startStateFileWatcher(at url: URL, generation: UInt64, isWAL: Bool) {
        guard (isWAL ? walSource : databaseSource) == nil,
              FileManager.default.fileExists(atPath: url.path) else {
            return
        }
        let fileDescriptor = open(url.path, O_EVTONLY)
        guard fileDescriptor >= 0 else { return }

        let watcher = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fileDescriptor,
            eventMask: [.write, .rename, .delete],
            queue: .main
        )
        watcher.setEventHandler { [weak self] in
            guard let self, self.refreshGeneration == generation else { return }
            let event = watcher.data
            if event.contains(.rename) || event.contains(.delete) {
                self.rebindStateFileWatcher(generation: generation, isWAL: isWAL)
            }
            self.scheduleStateFileReload()
        }
        watcher.setCancelHandler {
            close(fileDescriptor)
        }
        if isWAL {
            walSource = watcher
        } else {
            databaseSource = watcher
        }
        watcher.resume()
    }

    private func rebindStateFileWatcher(generation: UInt64, isWAL: Bool) {
        guard refreshGeneration == generation else { return }
        if isWAL {
            walSource?.cancel()
            walSource = nil
        } else {
            databaseSource?.cancel()
            databaseSource = nil
        }
        startStateFileWatcher(
            at: isWAL ? repository.databaseWALURL : repository.databaseURL,
            generation: generation,
            isWAL: isWAL
        )
    }

    private func refreshActivityFileWatchers() {
        guard source != nil else { return }
        activityFileDetectorIndices.removeAll(keepingCapacity: true)
        for (index, urls) in detectedActivityFileURLs {
            for url in urls {
                activityFileDetectorIndices[url.standardizedFileURL, default: []].insert(index)
            }
        }
        let paths = Set(activityFileDetectorIndices.keys)
        for url in Array(activityFileSources.keys) where !paths.contains(url) {
            activityFileSources.removeValue(forKey: url)?.cancel()
        }
        let generation = refreshGeneration
        for url in paths where activityFileSources[url] == nil {
            let descriptor = open(url.path, O_EVTONLY)
            guard descriptor >= 0 else { continue }
            let watcher = DispatchSource.makeFileSystemObjectSource(
                fileDescriptor: descriptor, eventMask: [.write, .rename, .delete], queue: .main
            )
            watcher.setEventHandler { [weak self] in
                guard let self, self.refreshGeneration == generation else { return }
                if let events = self.activityFileSources[url]?.data, !events.intersection([.rename, .delete]).isEmpty {
                    self.activityFileSources.removeValue(forKey: url)?.cancel()
                }
                self.activityFilePendingDetectorIndices.formUnion(self.activityFileDetectorIndices[url] ?? [])
                self.activityFilePendingURLs.insert(url)
                // Flush a burst at a fixed deadline so a continuously growing log cannot starve activity updates.
                guard self.activityFileReloadTask == nil else { return }
                self.activityFileReloadTask = Task { [weak self] in
                    do {
                        try await Task.sleep(for: .milliseconds(250))
                    } catch {
                        return
                    }
                    guard let self, self.refreshGeneration == generation else { return }
                    self.activityFileReloadTask = nil
                    let indices = self.activityFilePendingDetectorIndices
                    let changedURLs = self.activityFilePendingURLs
                    self.activityFilePendingDetectorIndices.removeAll()
                    self.activityFilePendingURLs.removeAll()
                    self.scheduleDetectorRefresh(detectorIndices: indices, allowUsageScan: false,
                                                 changedFileURLs: changedURLs)
                }
            }
            watcher.setCancelHandler { close(descriptor) }
            activityFileSources[url] = watcher
            watcher.resume()
        }
    }

    private func scheduleStateFileReload() {
        // Flush bursts at a fixed deadline so continuous directory or WAL events cannot starve reloads.
        guard stateFileReloadTask == nil else { return }
        let generation = refreshGeneration
        stateFileReloadTask = Task { @MainActor [weak self] in
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return
            }
            guard let self, self.refreshGeneration == generation else { return }
            self.stateFileReloadTask = nil
            // File changes only reconcile persisted tasks. Activity detectors are refreshed by
            // the page-entry path and the throttled timer, so a noisy SQLite/WAL writer cannot
            // turn every state update into a full session scan.
            self.schedulePersistedReload(refreshDetectorsAfterLoad: false)
        }
    }

    /// Reconciles tasks lazily; watcher changes refresh model history only while the AI panel requests it.
    private func schedulePersistedReload(
        refreshDetectorsAfterLoad: Bool = true,
        force: Bool = false,
        refreshDetectorsWhenUnchanged: Bool = false
    ) {
        guard !persistedReloadInFlight else {
            persistedReloadPending = true
            persistedReloadPendingForce = persistedReloadPendingForce || force
            persistedReloadPendingRefreshDetectorsAfterLoad =
                persistedReloadPendingRefreshDetectorsAfterLoad || refreshDetectorsAfterLoad
            persistedReloadPendingRefreshDetectorsWhenUnchanged =
                persistedReloadPendingRefreshDetectorsWhenUnchanged || refreshDetectorsWhenUnchanged
            return
        }
        persistedReloadInFlight = true
        let generation = refreshGeneration
        let dependencies = refreshDependencies()
        // Historical samples have their own lazy read path; persisted reloads only reconcile
        // tasks and notices so a watcher event cannot pull the whole usage table into memory.
        let includesUsageSamples = false
        let storageChangeToken = force ? nil : persistedStorageChangeToken
        let completion: @MainActor @Sendable (PersistedRefreshResult) -> Void = { [weak self] result in
            guard let self, self.refreshGeneration == generation else { return }
            self.persistedReloadInFlight = false
            self.applyPersisted(result, includesUsageSamples: includesUsageSamples)
            if result.changedPersistedState, self.usageHistoryRequested {
                self.requestUsageHistoryLoad(force: true)
            }
            if refreshDetectorsAfterLoad,
               result.changedPersistedState || refreshDetectorsWhenUnchanged {
                self.scheduleDetectorRefresh(allowUsageScan: false)
            }
            if self.persistedReloadPending {
                self.persistedReloadPending = false
                let pendingForce = self.persistedReloadPendingForce
                self.persistedReloadPendingForce = false
                let pendingRefreshDetectorsAfterLoad =
                    self.persistedReloadPendingRefreshDetectorsAfterLoad
                self.persistedReloadPendingRefreshDetectorsAfterLoad = false
                let pendingRefreshDetectorsWhenUnchanged =
                    self.persistedReloadPendingRefreshDetectorsWhenUnchanged
                self.persistedReloadPendingRefreshDetectorsWhenUnchanged = false
                self.schedulePersistedReload(
                    refreshDetectorsAfterLoad: pendingRefreshDetectorsAfterLoad,
                    force: pendingForce,
                    refreshDetectorsWhenUnchanged: pendingRefreshDetectorsWhenUnchanged
                )
            }
        }

        refreshQueue.async {
            let result = Self.loadPersistedState(
                using: dependencies,
                after: storageChangeToken,
                includeUsageSamples: includesUsageSamples
            )
            Task { @MainActor in completion(result) }
        }
    }

    private func scheduleDetectorRefresh(
        detectorIndices: Set<Int>? = nil, allowUsageScan: Bool, changedFileURLs: Set<URL>? = nil
    ) {
        let indices = (detectorIndices ?? activeActivityDetectorIndices).intersection(activeActivityDetectorIndices)
        guard !detectorRefreshInFlight else {
            if detectorRefreshPendingIndices.isEmpty {
                detectorRefreshPendingFileURLs = changedFileURLs
            } else if let pending = detectorRefreshPendingFileURLs, let changedFileURLs {
                detectorRefreshPendingFileURLs = pending.union(changedFileURLs)
            } else {
                detectorRefreshPendingFileURLs = nil
            }
            detectorRefreshPendingIndices.formUnion(indices)
            detectorRefreshPendingAllowsUsageScan =
                detectorRefreshPendingAllowsUsageScan || allowUsageScan
            return
        }
        let detectsUsage = allowUsageScan && !isClearingUsageHistory && !monitoredProviders.isEmpty && !usageDetectors.isEmpty
            && now().timeIntervalSince(lastUsageRefreshAt) >= usageRefreshInterval
        guard !indices.isEmpty || detectsUsage else {
            let tasks = mergedTasks()
            if tasks != state.tasks { state.tasks = tasks }
            return
        }
        detectorRefreshInFlight = true
        let generation = refreshGeneration
        let dependencies = refreshDependencies()
        if detectsUsage { lastUsageRefreshAt = now() }
        let completion: @MainActor @Sendable (DetectorRefreshResult) -> Void = { [weak self] result in
            guard let self, self.refreshGeneration == generation else { return }
            self.detectorRefreshInFlight = false
            self.applyDetector(result)
            if !self.detectorRefreshPendingIndices.isEmpty || self.detectorRefreshPendingAllowsUsageScan {
                let pendingIndices = self.detectorRefreshPendingIndices
                let pendingFileURLs = self.detectorRefreshPendingFileURLs
                self.detectorRefreshPendingIndices.removeAll()
                self.detectorRefreshPendingFileURLs = nil
                let pendingAllowsUsageScan = self.detectorRefreshPendingAllowsUsageScan
                self.detectorRefreshPendingAllowsUsageScan = false
                self.scheduleDetectorRefresh(detectorIndices: pendingIndices, allowUsageScan: pendingAllowsUsageScan,
                                             changedFileURLs: pendingFileURLs)
            }
        }

        refreshQueue.async {
            let result = Self.detectState(
                using: dependencies,
                detectorIndices: indices,
                detectsUsage: detectsUsage,
                loadsUsageHistory: false,
                changedFileURLs: changedFileURLs
            )
            // Page-entry refreshes inspect active tasks only; forcing allocator pressure relief
            // there can invalidate the just-composited Liquid Glass surface. Reclaim memory only
            // when this pass actually scanned usage history.
            if detectsUsage { Self.scheduleAllocatorRelief(on: self.refreshQueue) }
            Task { @MainActor in completion(result) }
        }
    }

    private nonisolated static func scheduleAllocatorRelief(on queue: DispatchQueue) {
        queue.async {
            autoreleasepool { _ = malloc_zone_pressure_relief(nil, 0) }
            queue.asyncAfter(deadline: .now() + .milliseconds(100)) {
                autoreleasepool { _ = malloc_zone_pressure_relief(nil, 0) }
            }
        }
    }

    private func refreshDependencies() -> RefreshDependencies {
        let providers = monitoredProviders.intersection(availableProviders)
        return RefreshDependencies(
            repository: repository,
            activityDetectors: activityDetectors,
            usageDetectors: providers.isEmpty ? [] : usageDetectors.filter {
                Self.detectorProviders($0).map { !$0.isDisjoint(with: providers) } ?? true
            },
            providers: providers,
            cancellation: refreshCancellation
        )
    }

    private func usageHistoryStartDate(endingAt date: Date) -> Date {
        let calendar = Calendar.current
        let endDay = calendar.startOfDay(for: date)
        let weekday = calendar.component(.weekday, from: endDay)
        let daysFromWeekStart = (weekday - calendar.firstWeekday + 7) % 7
        guard let lastWeekStart = calendar.date(byAdding: .day, value: -daysFromWeekStart, to: endDay),
              let gridStart = calendar.date(
                  byAdding: .day,
                  value: -(Self.usageHistoryWeeks - 1) * 7,
                  to: lastWeekStart
              ) else {
            return endDay
        }
        return gridStart
    }

    private nonisolated static func latestTaskResponses(from responses: [AITaskResponse]) -> [String: AITaskResponse] {
        var latest: [String: AITaskResponse] = [:]
        for response in responses {
            latest[response.taskID] = response
        }
        return latest
    }

    private nonisolated static func loadPersistedState(
        using dependencies: RefreshDependencies,
        after storageChangeToken: AIStateStorageChangeToken?,
        includeUsageSamples: Bool
    ) -> PersistedRefreshResult {
        do {
            let previous = dependencies.repository.storageChangeToken()
            guard previous != storageChangeToken else { return .unchanged }
            let (state, responses, token) = try dependencies.repository.loadStateAndTaskResponses(
                includeUsageSamples: includeUsageSamples
            )
            return .success(state, latestTaskResponses(from: responses), token)
        } catch AIStateRepositoryError.corruptedState {
            return .corruptedState
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    /// Releases each detected batch only after persistence; incremental batches retain source high-water marks.
    private nonisolated static func detectState(
        using dependencies: RefreshDependencies,
        detectorIndices: Set<Int>,
        detectsUsage: Bool,
        loadsUsageHistory: Bool,
        changedFileURLs: Set<URL>? = nil
    ) -> DetectorRefreshResult {
        do {
            var usageChanged = false
            if detectsUsage {
                for detector in dependencies.usageDetectors {
                    guard !dependencies.cancellation.isCancelled else { return .tasks([:], usageChanged: usageChanged) }
                    let changed = try autoreleasepool { () throws -> Bool in
                        detector.configureEnabledProviders(dependencies.providers)
                        guard let samples = try? detector.usageSamples(), !dependencies.cancellation.isCancelled else { return false }
                        let previous = dependencies.repository.storageChangeToken()
                        let sourceProviders = Self.detectorProviders(detector)
                        let persistedSamples = sourceProviders == [.orca]
                            ? samples
                            : samples.filter { dependencies.providers.contains($0.provider) }
                        let count = try dependencies.repository.recordDetectedUsage(
                            persistedSamples, scanIsComplete: false
                        )
                        guard !dependencies.cancellation.isCancelled else { return false }
                        detector.usageDidPersist()
                        return count > 0 || previous != dependencies.repository.storageChangeToken()
                    }
                    usageChanged = usageChanged || changed
                }
            }
            var activities: [Int: ActivityDetection] = [:]
            for index in detectorIndices.sorted() {
                guard !dependencies.cancellation.isCancelled else { return .tasks([:], usageChanged: usageChanged) }
                let detector = dependencies.activityDetectors[index]
                activities[index] = autoreleasepool {
                    ActivityDetection(tasks: try? detector.taskUpdates(changedFileURLs: changedFileURLs),
                                      fileURLs: detector.activityFileURLs)
                }
            }
            if loadsUsageHistory, usageChanged {
                let next = try dependencies.repository.load(includeUsageSamples: true)
                return .state(next, activities: activities)
            }
            return .tasks(activities, usageChanged: usageChanged)
        } catch AIStateRepositoryError.corruptedState {
            return .corruptedState
        } catch {
            return .failure(error.localizedDescription)
        }
    }

    private func mergedTasks() -> [AIProgressTask] {
        var tasks = persistedTasks

        for index in activityDetectors.indices {
            for task in detectedTasks[index] ?? [] {
                if let index = tasks.firstIndex(where: { $0.id == task.id }) {
                    tasks[index] = task
                } else {
                    tasks.append(task)
                }
            }
        }

        let currentTime = now()
        let providers = monitoredProviders.intersection(availableProviders)
        tasks.removeAll { task in
            guard providers.contains(task.provider) else { return true }
            guard task.status.isActive else { return false }
            return currentTime.timeIntervalSince(task.updatedAt) > activeTaskTTL
        }
        // In-process work ends explicitly, independently of external provider availability and log age.
        if !inAppTasks.isEmpty {
            tasks.removeAll { inAppTasks[$0.id] != nil }
            tasks.append(contentsOf: inAppTasks.values.sorted { $0.id < $1.id })
        }
        tasks.removeAll { $0.provider == .harness && Self.modelDownloadTaskIDs.contains($0.id) }
        #if DEBUG
            let debugTasks = AITaskInlineApprovalDebug.previewTasks(
                environment: debugEnvironment,
                isDebugBuild: true,
                now: currentTime
            )
            if !debugTasks.isEmpty {
                let debugIDs = Set(debugTasks.map(\.id))
                tasks.removeAll { debugIDs.contains($0.id) }
                tasks.append(contentsOf: debugTasks)
            }
        #endif
        return tasks
    }

    /// Preserves requested histories during task-only reloads and releases both arrays after panel exit.
    private func applyPersisted(
        _ result: PersistedRefreshResult,
        includesUsageSamples: Bool,
        updatesPersistedTasks: Bool = true
    ) {
        switch result {
        case let .success(nextState, pendingResponses, storageChangeToken):
            var next = nextState
            if updatesPersistedTasks { persistedTasks = nextState.tasks }
            if pendingTaskResponses != pendingResponses { pendingTaskResponses = pendingResponses }
            next.tasks = mergedTasks()
            let keepsExistingUsageSamples = !includesUsageSamples && usageHistoryRequested
            let keepsLoadedUsageSamples = keepsExistingUsageSamples || (includesUsageSamples && usageHistoryRequested)
            if keepsExistingUsageSamples {
                next.usageSamples = state.usageSamples
                next.modelUsageSamples = state.modelUsageSamples
            } else if !keepsLoadedUsageSamples {
                next.usageSamples.removeAll(keepingCapacity: false)
                next.modelUsageSamples.removeAll(keepingCapacity: false)
            }
            #if DEBUG
                if includesUsageSamples, usageHistoryRequested,
                   let history = debugUsageHistory() {
                    next.usageSamples = history.usageSamples
                    next.modelUsageSamples = history.modelUsageSamples
                }
            #endif
            if next != state { state = next }
            if includesUsageSamples && usageHistoryRequested {
                usageHistoryIsLoaded = true
                usageHistoryState = .loaded
            } else if !usageHistoryRequested {
                usageHistoryIsLoaded = false
            }
            persistedStorageChangeToken = storageChangeToken
            errorDescription = nil
        case .unchanged:
            break
        case .corruptedState:
            errorDescription = AppLocalization.text("AI 状态文件已损坏，已保留上一次有效数据")
        case let .failure(message):
            errorDescription = message
        }
    }

    private func applyDetector(_ result: DetectorRefreshResult) {
        switch result {
        case let .tasks(activities, usageChanged):
            applyActivityDetections(activities)
            let tasks = mergedTasks()
            if tasks != state.tasks { state.tasks = tasks }
            errorDescription = nil
            if usageChanged, usageHistoryRequested {
                requestUsageHistoryLoad(force: true)
            }
        case let .state(next, activities):
            applyActivityDetections(activities)
            applyPersisted(
                .success(next, pendingTaskResponses, repository.storageChangeToken()),
                includesUsageSamples: true,
                updatesPersistedTasks: false
            )
        case .corruptedState:
            errorDescription = AppLocalization.text("AI 状态文件已损坏，已保留上一次有效数据")
        case let .failure(message):
            errorDescription = message
        }
    }

    private func applyActivityDetections(_ activities: [Int: ActivityDetection]) {
        for (index, activity) in activities {
            // A failed read is not a completion signal; keep the last snapshot subject to the normal task TTL.
            if let tasks = activity.tasks { detectedTasks[index] = tasks }
            detectedActivityFileURLs[index] = activity.fileURLs
        }
        refreshActivityFileWatchers()
    }

}
