import Combine
import Foundation
import SwiftUI
import ZislaCore
import ZislaKit

protocol ShortcutsPanelClient: Sendable {
    func list() async throws -> [AppleShortcut]
    func run(_ shortcut: AppleShortcut) async throws
}

extension AppleShortcutService: ShortcutsPanelClient {}

enum ShortcutsPanelExecutionState: Equatable {
    case idle
    case running
    case succeeded
    case failed(String)
}

enum ShortcutsPanelFeedbackEvent: Equatable {
    case running(id: UUID, name: String, symbol: String)
    case completed(id: UUID, name: String)
    case failed(id: UUID, name: String, message: String)
    case cleared(id: UUID)
    case clearedAll
}

extension ShortcutsPanelAccent {
    var color: Color {
        switch self {
        case .blue: Color(nsColor: .systemBlue)
        case .purple: Color(nsColor: .systemPurple)
        case .pink: Color(nsColor: .systemPink)
        case .red: Color(nsColor: .systemRed)
        case .orange: Color(nsColor: .systemOrange)
        case .yellow: Color(nsColor: .systemYellow)
        case .green: Color(nsColor: .systemGreen)
        case .teal: Color(nsColor: .systemTeal)
        case .indigo: Color(nsColor: .systemIndigo)
        case .gray: Color(nsColor: .systemGray)
        }
    }
}

@MainActor
final class ShortcutsPanelPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.shortcuts-panel"
    nonisolated static let titleKey = "Relay"
    nonisolated static let subtitleKey = "在灵动岛中固定并一键运行常用 Apple 快捷指令。"
    nonisolated static let symbol = "square.stack.3d.up.fill"
    nonisolated static let noticeIDPrefix = "plugin.shortcuts-panel.run."
    nonisolated static let feedbackResetDelay: Duration = .seconds(3)

    @Published private(set) var configuration: ShortcutsPanelConfiguration
    @Published private(set) var availableShortcuts: [AppleShortcut]?
    @Published private(set) var isRefreshing = false
    @Published private(set) var refreshError: String?
    @Published private(set) var executionStates: [UUID: ShortcutsPanelExecutionState] = [:]
    @Published private(set) var latestRunError: String?
    @Published private(set) var persistenceError: String?
    @Published var searchQuery = ""

    private let settingsStore: FeatureSettingsStore
    private let store: ShortcutsPanelStore
    private let client: any ShortcutsPanelClient
    private let onFeedback: (ShortcutsPanelFeedbackEvent) -> Void
    private let feedbackResetDelay: Duration
    private let feedbackResetSleeper: @Sendable (Duration) async throws -> Void

    private var settingsCancellable: AnyCancellable?
    private var refreshTask: Task<Void, Never>?
    private var refreshToken: UUID?
    private var runningTasks: [UUID: Task<Void, Never>] = [:]
    private var runningTokens: [UUID: UUID] = [:]
    private var resetTasks: [UUID: Task<Void, Never>] = [:]
    private var resetTokens: [UUID: UUID] = [:]
    private var latestRunErrorPinID: UUID?

    static func defaultStorageURL() -> URL {
        AppPaths.applicationSupport
            .appendingPathComponent("ShortcutsPanel", isDirectory: true)
            .appendingPathComponent("pins.json")
    }

    init(
        settingsStore: FeatureSettingsStore,
        store: ShortcutsPanelStore = ShortcutsPanelStore(fileURL: ShortcutsPanelPlugin.defaultStorageURL()),
        client: any ShortcutsPanelClient = AppleShortcutService(),
        feedbackResetDelay: Duration = ShortcutsPanelPlugin.feedbackResetDelay,
        feedbackResetSleeper: @escaping @Sendable (Duration) async throws -> Void = { try await Task.sleep(for: $0) },
        onFeedback: @escaping (ShortcutsPanelFeedbackEvent) -> Void = { _ in }
    ) {
        self.settingsStore = settingsStore
        self.store = store
        self.client = client
        self.feedbackResetDelay = feedbackResetDelay
        self.feedbackResetSleeper = feedbackResetSleeper
        self.onFeedback = onFeedback
        configuration = settingsStore.settings.shortcutsPanelEnabled ? store.load() : ShortcutsPanelConfiguration()

        settingsCancellable = settingsStore.$settings
            .map(\.shortcutsPanelEnabled)
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                self.objectWillChange.send()
                if enabled {
                    self.configuration = self.store.load()
                } else {
                    self.shutdown()
                }
            }
    }

    var isEnabled: Bool {
        get { settingsStore.settings.shortcutsPanelEnabled }
        set { settingsStore.settings.shortcutsPanelEnabled = newValue }
    }

    var availableIDs: Set<UUID>? {
        availableShortcuts.map { Set($0.map(\.id)) }
    }

    var shouldAutoRefresh: Bool {
        isEnabled && availableShortcuts == nil && !isRefreshing
    }

    var filteredPins: [PinnedShortcut] {
        Self.filter(configuration.pins, query: searchQuery, name: \.name)
    }

    func filteredAvailable(query: String) -> [AppleShortcut] {
        Self.filter(availableShortcuts ?? [], query: query, name: \.name)
    }

    func isMissing(_ pin: PinnedShortcut) -> Bool {
        ShortcutsPanelConfiguration.isMissing(pin: pin, availableIDs: availableIDs)
    }

    func executionState(for id: UUID) -> ShortcutsPanelExecutionState {
        executionStates[id] ?? .idle
    }

    func dismissRunError() {
        latestRunError = nil
        latestRunErrorPinID = nil
    }

    func isPinned(id: UUID) -> Bool {
        configuration.pins.contains { $0.id == id }
    }

    func pin(_ shortcut: AppleShortcut) {
        guard configuration.pin(id: shortcut.id, name: shortcut.name) else { return }
        persist()
    }

    func unpin(id: UUID) {
        guard configuration.unpin(id: id) else { return }
        cancelExecution(for: id)
        persist()
    }

    func movePin(id: UUID, to destinationID: UUID) {
        guard configuration.movePin(id: id, to: destinationID) else { return }
        persist()
    }

    func movePin(id: UUID, offset: Int) {
        guard configuration.movePin(id: id, offset: offset) else { return }
        persist()
    }

    func updatePin(id: UUID, symbol: String? = nil, accent: ShortcutsPanelAccent? = nil) {
        guard configuration.updatePin(id: id, symbol: symbol, accent: accent) else { return }
        persist()
    }

    @discardableResult
    func refreshShortcuts() -> Task<Void, Never>? {
        guard isEnabled, !isRefreshing else { return nil }
        let token = UUID()
        refreshToken = token
        isRefreshing = true
        refreshError = nil
        let task = Task { [weak self, client] in
            do {
                let shortcuts = try await client.list()
                guard let self, self.refreshToken == token, !Task.isCancelled else { return }
                self.refreshToken = nil
                self.refreshTask = nil
                self.isRefreshing = false
                self.availableShortcuts = shortcuts
                let namesByID = Dictionary(uniqueKeysWithValues: shortcuts.map { ($0.id, $0.name) })
                if self.configuration.syncAvailableNames(namesByID) {
                    self.persist()
                }
            } catch is CancellationError {
                guard let self, self.refreshToken == token else { return }
                self.refreshToken = nil
                self.refreshTask = nil
                self.isRefreshing = false
            } catch {
                guard let self, self.refreshToken == token else { return }
                self.refreshToken = nil
                self.refreshTask = nil
                self.isRefreshing = false
                self.refreshError = error.localizedDescription
            }
        }
        refreshTask = task
        return task
    }

    @discardableResult
    func run(_ pin: PinnedShortcut) -> Task<Void, Never>? {
        guard isEnabled, runningTasks[pin.id] == nil else { return nil }
        cancelReset(for: pin.id)
        dismissRunError()

        if isMissing(pin) {
            let message = AppLocalization.text("快捷指令不存在或已被删除")
            executionStates[pin.id] = .failed(message)
            latestRunError = message
            latestRunErrorPinID = pin.id
            onFeedback(.failed(id: pin.id, name: pin.name, message: message))
            scheduleReset(for: pin.id)
            return nil
        }

        let token = UUID()
        runningTokens[pin.id] = token
        executionStates[pin.id] = .running
        onFeedback(.running(id: pin.id, name: pin.name, symbol: pin.symbol))
        let shortcut = AppleShortcut(id: pin.id, name: pin.name)
        let task = Task { [weak self, client] in
            do {
                try await client.run(shortcut)
                guard let self, self.runningTokens[pin.id] == token else { return }
                self.runningTokens[pin.id] = nil
                self.runningTasks[pin.id] = nil
                self.executionStates[pin.id] = .succeeded
                self.onFeedback(.completed(id: pin.id, name: pin.name))
                self.scheduleReset(for: pin.id)
            } catch is CancellationError {
                guard let self, self.runningTokens[pin.id] == token else { return }
                self.runningTokens[pin.id] = nil
                self.runningTasks[pin.id] = nil
                self.executionStates[pin.id] = .idle
                self.onFeedback(.cleared(id: pin.id))
            } catch {
                guard let self, self.runningTokens[pin.id] == token else { return }
                self.runningTokens[pin.id] = nil
                self.runningTasks[pin.id] = nil
                let message = error.localizedDescription
                self.executionStates[pin.id] = .failed(message)
                self.latestRunError = message
                self.latestRunErrorPinID = pin.id
                self.onFeedback(.failed(id: pin.id, name: pin.name, message: message))
                self.scheduleReset(for: pin.id)
            }
        }
        runningTasks[pin.id] = task
        return task
    }

    func shutdown() {
        refreshToken = nil
        refreshTask?.cancel()
        refreshTask = nil
        isRefreshing = false
        refreshError = nil
        dismissRunError()
        persistenceError = nil
        searchQuery = ""
        availableShortcuts = nil

        for task in runningTasks.values { task.cancel() }
        runningTasks.removeAll()
        runningTokens.removeAll()
        for task in resetTasks.values { task.cancel() }
        resetTasks.removeAll()
        resetTokens.removeAll()
        executionStates.removeAll()
        onFeedback(.clearedAll)
    }

    private func cancelExecution(for id: UUID) {
        runningTokens[id] = nil
        runningTasks[id]?.cancel()
        runningTasks[id] = nil
        cancelReset(for: id)
        if latestRunErrorPinID == id {
            dismissRunError()
        }
        executionStates[id] = nil
        onFeedback(.cleared(id: id))
    }

    private func cancelReset(for id: UUID) {
        resetTokens[id] = nil
        resetTasks[id]?.cancel()
        resetTasks[id] = nil
    }

    private func scheduleReset(for id: UUID) {
        cancelReset(for: id)
        let token = UUID()
        resetTokens[id] = token
        let delay = feedbackResetDelay
        let sleeper = feedbackResetSleeper
        resetTasks[id] = Task { [weak self] in
            do {
                try await sleeper(delay)
            } catch {
                return
            }
            guard let self, !Task.isCancelled, self.resetTokens[id] == token else { return }
            self.resetTokens[id] = nil
            self.resetTasks[id] = nil
            self.executionStates[id] = .idle
            if self.latestRunErrorPinID == id {
                self.dismissRunError()
            }
        }
    }

    private func persist() {
        do {
            try store.save(configuration)
            persistenceError = nil
        } catch {
            persistenceError = AppLocalization.text("无法保存快捷指令配置")
        }
    }

    private static func filter<Item>(_ items: [Item], query: String, name: (Item) -> String) -> [Item] {
        let terms = query.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return items }
        let options: String.CompareOptions = [.caseInsensitive, .diacriticInsensitive, .widthInsensitive]
        return items.filter { item in
            let title = name(item)
            return terms.allSatisfy { title.range(of: $0, options: options) != nil }
        }
    }
}
