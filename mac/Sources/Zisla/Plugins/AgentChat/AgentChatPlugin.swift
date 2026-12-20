import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class AgentChatPlugin: NSObject, ObservableObject, NSWindowDelegate {
    nonisolated static let id = "dev.zisla.agent-chat"
    nonisolated static let titleKey = "智能体对话"
    nonisolated static let symbol = "bubble.left.and.text.bubble.right"

    struct Options: Codable, Equatable {
        var enabled = false
        var model: AIModelConfigurationReference?
    }

    private let defaults: UserDefaults
    private weak var monitor: AIStateMonitor?
    var configureModels: (() -> Void)?

    @Published var options: Options {
        didSet {
            defaults.set(try? JSONEncoder().encode(options), forKey: Self.id)
            if !options.enabled {
                close()
            } else if options.model != oldValue.model, selected.turns.isEmpty {
                selected.model = nil
            }
        }
    }

    @Published private(set) var sessions: [AgentChatSession]
    @Published var selected: AgentChatSession
    private var window: NSWindow?

    init(defaults: UserDefaults = .standard, monitor: AIStateMonitor? = nil) {
        self.defaults = defaults
        self.monitor = monitor
        options = defaults.data(forKey: Self.id).flatMap { try? JSONDecoder().decode(Options.self, from: $0) } ?? Options()
        let initial = AgentChatSession()
        sessions = [initial]
        selected = initial
        super.init()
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

    func open(model: AppModel) {
        guard options.enabled else { return }
        if window == nil {
            let window = AgentChatWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 620),
                                         styleMask: [.titled, .closable, .miniaturizable, .resizable],
                                         backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.minSize = NSSize(width: 680, height: 480)
            window.delegate = self
            window.contentView = NSHostingView(rootView: AppLanguageEnvironment(
                languageStore: model.languageStore,
                content: AgentChatView(plugin: self, model: model)
                    .onReceive(model.languageStore.$language) { [weak window] language in
                        window?.title = AppLocalization.string(Self.titleKey, language: language)
                    }
            ))
            WindowPlacement.center(window, on: WindowPlacement.screenUnderMouse())
            self.window = window
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        if let window {
            window.close()
        } else {
            for chat in sessions { chat.stop() }
        }
    }

    func windowWillClose(_ notification: Notification) {
        for chat in sessions { chat.stop() }
        window?.contentView = nil
        window = nil
    }
}

private final class AgentChatWindow: NSWindow {
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        TextEditingCommands.performKeyEquivalent(with: event, in: self) || super.performKeyEquivalent(with: event)
    }
}
