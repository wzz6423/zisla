import AppKit
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class AgentChatPlugin: NSObject, ObservableObject, NSWindowDelegate {
    nonisolated static let id = "dev.zisla.agent-chat"
    nonisolated static let titleKey = "智能体对话"
    nonisolated static let symbol = "bubble.left.and.text.bubble.right"
    nonisolated static let directoryItem = BuiltInOfficialPlugin(
        id: id, titleKey: titleKey, symbol: symbol, keywords: ["Agent Chat"]
    )
    static let shared = AgentChatPlugin()

    @Published private(set) var sessions: [AgentChatSession]
    @Published var selected: AgentChatSession
    private var window: NSWindow?

    override init() {
        let initial = AgentChatSession()
        sessions = [initial]
        selected = initial
    }

    func newChat(model: AgentChatModel?) {
        let chat = AgentChatSession(model: model)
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

    func selectDefaultModelIfNeeded(in state: AIAgentState) {
        if selected.model == nil && selected.turns.isEmpty {
            selected.model = AgentChatModel.available(in: state).first
        }
    }

    func open(model: AppModel) {
        selectDefaultModelIfNeeded(in: model.aiAgent.store.state)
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
