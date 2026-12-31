import AppKit
import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class DevPortsPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.dev-ports"
    nonisolated static let titleKey = "Harbor"
    nonisolated static let subtitleKey = "查看本机开发服务器监听端口，快速打开浏览器、定位项目目录或安全停止进程。"
    nonisolated static let symbol = "network"

    @Published private(set) var entries: [DevPortEntry] = []
    @Published private(set) var isScanning = false
    @Published private(set) var lastScanError: String?
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var statusMessage: String?
    @Published var searchQuery = ""

    private let settingsStore: FeatureSettingsStore
    private let notices: SideNoticeQueue
    private let scanner: DevPortsScanner
    private let terminationGuard: DevPortTerminationGuard
    private let openURL: (URL) -> Void
    private let copyString: (String) -> Void
    private let revealURL: (URL) -> Void
    private let sleeper: @Sendable (Duration) async throws -> Void

    private var cancellables: Set<AnyCancellable> = []
    private var scanTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var statusDismissTask: Task<Void, Never>?
    private var scanGeneration: UInt64 = 0
    private var lifecycleGeneration: UInt64 = 0
    private var isModuleVisible = false

    init(
        settingsStore: FeatureSettingsStore,
        notices: SideNoticeQueue,
        scanner: DevPortsScanner = .live,
        terminationGuard: DevPortTerminationGuard = .live,
        openURL: @escaping (URL) -> Void = { NSWorkspace.shared.open($0) },
        copyString: @escaping (String) -> Void = { value in
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.setString(value, forType: .string)
        },
        revealURL: @escaping (URL) -> Void = { url in
            NSWorkspace.shared.activateFileViewerSelecting([url])
        },
        sleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
    ) {
        self.settingsStore = settingsStore
        self.notices = notices
        self.scanner = scanner
        self.terminationGuard = terminationGuard
        self.openURL = openURL
        self.copyString = copyString
        self.revealURL = revealURL
        self.sleeper = sleeper

        settingsStore.$settings
            .map { StateKey(enabled: $0.devPortsEnabled, settings: $0.devPortsSettings.normalized(), sideNoticesEnabled: $0.sideNoticesEnabled) }
            .removeDuplicates()
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.handleSettingsChanged()
                }
            }
            .store(in: &cancellables)
    }

    private struct StateKey: Equatable {
        let enabled: Bool
        let settings: DevPortsSettings
        let sideNoticesEnabled: Bool
    }

    var isEnabled: Bool {
        get { settingsStore.settings.devPortsEnabled }
        set {
            settingsStore.settings.devPortsEnabled = newValue
            handleSettingsChanged()
        }
    }

    var settings: DevPortsSettings {
        settingsStore.settings.devPortsSettings.normalized()
    }

    var badgeEntries: [DevPortEntry] {
        DevPortsScanner.filter(entries, settings: settings, query: "")
    }

    var filteredEntries: [DevPortEntry] {
        DevPortsScanner.filter(entries, settings: settings, query: searchQuery)
    }

    func moduleDidAppear() {
        isModuleVisible = true
        guard isEnabled else { return }
        refresh()
        reconcileRefreshSchedule()
    }

    func moduleDidDisappear() {
        isModuleVisible = false
        reconcileRefreshSchedule()
    }

    func refresh() {
        guard isEnabled else {
            resetStateAndClearBadge()
            return
        }
        scanTask?.cancel()
        scanGeneration &+= 1
        let generation = scanGeneration
        let activeScanner = scanner
        isScanning = true
        lastScanError = nil

        scanTask = Task { [weak self] in
            let scanned = await Task.detached(priority: .utility) {
                guard !Task.isCancelled else { return Optional<[DevPortEntry]>.none }
                return activeScanner.scan()
            }.value
            guard let self, !Task.isCancelled, self.scanGeneration == generation, self.isEnabled else { return }
            self.scanTask = nil
            self.isScanning = false
            if let scanned {
                self.entries = scanned
                self.lastUpdatedAt = Date()
                self.lastScanError = nil
            } else {
                self.lastScanError = "无法扫描监听端口"
            }
            self.updateCollapsedBadge()
        }
    }

    func openInBrowser(_ entry: DevPortEntry) {
        guard let url = entry.localURL else { return }
        openURL(url)
    }

    func copyURL(_ entry: DevPortEntry) {
        guard let url = entry.localURL else { return }
        copyString(url.absoluteString)
        setStatusMessage(AppLocalization.format("已复制 %@", locale: AppLocalization.currentLanguage.locale, [url.absoluteString]))
    }

    func revealProjectFolder(_ entry: DevPortEntry) {
        guard let url = DevPortsScanner.validatedDirectoryURL(for: entry.workingDirectory) else { return }
        revealURL(url)
    }

    @discardableResult
    func stopProcess(_ entry: DevPortEntry) async -> DevPortTerminationResult {
        let generation = lifecycleGeneration
        let guardService = terminationGuard
        let activeSleeper = sleeper
        let port = entry.port
        let pid = entry.pid
        let commandName = entry.commandName

        let result = await Task.detached(priority: .userInitiated) {
            guardService.terminate(port: port, pid: pid, commandName: commandName)
        }.value

        guard !Task.isCancelled, isEnabled, lifecycleGeneration == generation else {
            return result
        }

        switch result {
        case .terminated:
            setStatusMessage(AppLocalization.format(
                "已发送停止信号给 %@ (PID %ld)",
                locale: AppLocalization.currentLanguage.locale,
                [commandName, Int(pid)]
            ))
            entries.removeAll { $0.id == entry.id }
            updateCollapsedBadge()
            for _ in 0..<8 {
                let stillListening = await Task.detached(priority: .utility) {
                    guard !Task.isCancelled else { return false }
                    return guardService.isListening(port: port, pid: pid)
                }.value
                guard !Task.isCancelled, isEnabled, lifecycleGeneration == generation else { return result }
                if !stillListening { break }
                do {
                    try await activeSleeper(.milliseconds(100))
                } catch {
                    return result
                }
                guard !Task.isCancelled, isEnabled, lifecycleGeneration == generation else { return result }
            }
            refresh()
        case let .rejected(reason):
            setStatusMessage(AppLocalization.string(
                Self.rejectionMessageKey(for: reason),
                locale: AppLocalization.currentLanguage.locale
            ))
        }
        return result
    }

    func ignorePort(_ port: Int) {
        guard (1...65535).contains(port) else { return }
        var updated = settingsStore.settings.devPortsSettings
        updated.ignoredPorts.append(port)
        settingsStore.settings.devPortsSettings = updated.normalized()
    }

    func unignorePort(_ port: Int) {
        var updated = settingsStore.settings.devPortsSettings
        updated.ignoredPorts.removeAll { $0 == port }
        settingsStore.settings.devPortsSettings = updated.normalized()
    }

    func updatePortRange(minPort: Int, maxPort: Int) {
        var updated = settingsStore.settings.devPortsSettings
        updated.minPort = minPort
        updated.maxPort = maxPort
        settingsStore.settings.devPortsSettings = updated.normalized()
    }

    func shutdown() {
        isModuleVisible = false
        resetStateAndClearBadge()
    }

    static func rejectionMessageKey(for reason: DevPortTerminationRejection) -> String {
        switch reason {
        case .protectedPID, .protectedProcess:
            "已阻止停止受保护的系统进程"
        case .selfProcess:
            "不能停止 zisla 自身进程"
        case .runningAsRoot, .uidMismatch:
            "仅允许停止当前用户拥有的进程"
        case .portChanged, .identityChanged:
            "进程或端口状态已变化，请刷新后重试"
        case .processNotFound:
            "未找到目标进程"
        case .invalidPort:
            "无效的端口号"
        case .signalFailed:
            "停止进程失败"
        }
    }

    private func handleSettingsChanged() {
        guard isEnabled else {
            resetStateAndClearBadge()
            return
        }
        updateCollapsedBadge()
        if settings.showCollapsedBadge && lastUpdatedAt == nil && !isScanning {
            refresh()
        }
        reconcileRefreshSchedule()
    }

    private func reconcileRefreshSchedule() {
        refreshTask?.cancel()
        refreshTask = nil

        let interval = settings.refreshIntervalSeconds
        let shouldPoll = isEnabled && interval > 0 && (isModuleVisible || settings.showCollapsedBadge)
        guard shouldPoll else { return }

        let activeSleeper = sleeper
        refreshTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await activeSleeper(.seconds(interval))
                guard !Task.isCancelled, let self, self.isEnabled else { return }
                self.refresh()
            }
        }
    }

    private func setStatusMessage(_ message: String) {
        statusDismissTask?.cancel()
        statusMessage = message
        let generation = lifecycleGeneration
        let activeSleeper = sleeper
        statusDismissTask = Task { [weak self] in
            do {
                try await activeSleeper(.seconds(3))
            } catch {
                return
            }
            guard !Task.isCancelled, let self, self.lifecycleGeneration == generation, self.isEnabled else { return }
            self.statusMessage = nil
            self.statusDismissTask = nil
        }
    }

    private func resetStateAndClearBadge() {
        lifecycleGeneration &+= 1
        refreshTask?.cancel()
        refreshTask = nil
        scanTask?.cancel()
        scanTask = nil
        statusDismissTask?.cancel()
        statusDismissTask = nil
        scanGeneration &+= 1
        isScanning = false
        entries = []
        lastScanError = nil
        lastUpdatedAt = nil
        statusMessage = nil
        clearCollapsedBadge()
    }

    private func updateCollapsedBadge() {
        let count = badgeEntries.count
        guard isEnabled, settings.showCollapsedBadge, count > 0 else {
            clearCollapsedBadge()
            return
        }
        let detail = String(count)
        let title = Self.titleKey
        let updates = [NoticeSide.left, .right].map { side in
            IslandNotice(
                id: "\(DevPortsScanner.noticeIDPrefix)\(side.rawValue)",
                title: title,
                detail: detail,
                kind: .info,
                side: side,
                symbolName: Self.symbol
            )
        }
        for notice in updates where !notices.updateIfPresent(notice) {
            notices.enqueue(notice, expiresAfter: nil)
        }
    }

    private func clearCollapsedBadge() {
        notices.removeAll(withIDPrefix: DevPortsScanner.noticeIDPrefix)
    }
}
