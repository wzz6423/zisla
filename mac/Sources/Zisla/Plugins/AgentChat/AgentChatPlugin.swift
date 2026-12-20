import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
final class AgentChatPlugin: ObservableObject {
    nonisolated static let id = "dev.zisla.agent-chat"
    nonisolated static let titleKey = IslandModuleOrder.agentChat.title
    nonisolated static let symbol = "bubble.left.and.text.bubble.right"

    struct Options: Codable, Equatable {
        var enabled = false
        var model: AIModelConfigurationReference?
    }

    private let defaults: UserDefaults
    private weak var monitor: AIStateMonitor?

    @Published var options: Options {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: Self.id)
            if !options.enabled {
                stopAll()
            } else if options.model != oldValue.model, selected.turns.isEmpty {
                selected.model = nil
            }
        }
    }

    @Published private(set) var sessions: [AgentChatSession]
    @Published var selected: AgentChatSession

    init(defaults: UserDefaults = .standard, monitor: AIStateMonitor? = nil) {
        self.defaults = defaults
        self.monitor = monitor
        options = defaults.data(forKey: Self.id).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
        let initial = AgentChatSession()
        sessions = [initial]
        selected = initial
        observe(initial)
    }

    private func observe(_ chat: AgentChatSession) {
        chat.progressChanged = { [weak self] in self?.updateProgress() }
    }

    private func updateProgress() {
        guard let monitor else { return }
        let active = sessions.filter { $0.run != nil }
        guard !active.isEmpty else {
            monitor.inAppTasks[Self.id] = nil
            return
        }
        let waiting = active.contains { $0.proposedNote != nil }
        let now = Date()
        monitor.inAppTasks[Self.id] = AIProgressTask(
            id: Self.id, provider: .harness, title: AppLocalization.text(Self.titleKey),
            detail: AppLocalization.text(waiting ? "正在等待操作" : "正在工作"), progress: nil,
            status: waiting ? .blocked : .running, updatedAt: now,
            startedAt: monitor.inAppTasks[Self.id]?.startedAt ?? now
        )
    }

    func newChat(model: AgentChatModel?) {
        let chat = AgentChatSession(model: model)
        observe(chat)
        sessions.insert(chat, at: 0)
        selected = chat
    }

    func remove(_ chat: AgentChatSession) {
        chat.stop()
        sessions.removeAll { $0 === chat }
        if sessions.isEmpty {
            newChat(model: nil)
        } else if selected === chat {
            selected = sessions[0]
        }
    }

    func defaultModel(in state: AIAgentState) -> AgentChatModel? {
        let available = AgentChatModel.available(in: state)
        guard let preference = options.model else { return available.first }
        return available.first { $0.reference == preference }
    }

    func selectDefaultModelIfNeeded(in state: AIAgentState) {
        if selected.model == nil && selected.turns.isEmpty {
            selected.model = defaultModel(in: state)
        }
    }

    func stopAll() {
        for chat in sessions { chat.stop() }
    }
}
