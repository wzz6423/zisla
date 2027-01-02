import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class OrbitVoice: ObservableObject {
    enum Mode { case dictation, conversation, meeting }
    let input: VoiceInputController
    @Published private(set) var mode: Mode?
    private var settle: Task<Void, Never>?
    private let settleDelay: Duration
    private var prefix = ""
    private var pendingID: UUID?
    private weak var activeChat: AgentChatSession?
    private(set) var isSubmittingVoice = false

    init(
        lipReading: LipReadingPlugin? = nil,
        input: VoiceInputController? = nil,
        settleDelay: Duration = .milliseconds(1350)
    ) {
        if let input {
            self.input = input
        } else {
            let controller = VoiceInputController(transcriptOnly: true)
            controller.lipReading = lipReading
            self.input = controller
        }
        self.settleDelay = settleDelay
    }

    func begin(_ mode: Mode, chat: AgentChatSession) {
        guard chat.run == nil else { return }
        if self.mode != nil { stop(); return }
        self.mode = mode
        activeChat = chat
        prefix = chat.draft.isEmpty ? "" : chat.draft + "\n"
        if mode == .meeting {
            prefix += AppLocalization.text("请将以下会议转写整理为会议纪要、决定和待办事项。") + "\n"
        }
        input.start()
    }

    func heard(_ text: String, chat: AgentChatSession, submit: @escaping () -> Void) {
        guard let mode, !text.isEmpty, chat.run == nil else { return }
        chat.draft = prefix + text
        guard mode == .conversation else { return }
        settle?.cancel()
        let settleDelay = settleDelay
        settle = Task { [weak self] in
            do { try await Task.sleep(for: settleDelay) } catch { return }
            guard let self else { return }
            _ = await self.input.stopAndWaitForFinalTranscript()
            guard !Task.isCancelled, self.mode == .conversation, self.activeChat === chat else { return }
            guard !self.input.transcript.isEmpty else { self.stop(); return }
            chat.draft = self.prefix + self.input.transcript
            guard chat.canSend else { self.stop(); return }
            self.isSubmittingVoice = true
            submit()
            self.isSubmittingVoice = false
            if chat.run != nil { self.pendingID = chat.turns.last?.id } else { self.stop() }
        }
    }

    func finishInput() async {
        guard mode != nil else { return }
        settle?.cancel()
        settle = nil
        let chat = activeChat
        _ = await input.stopAndWaitForFinalTranscript()
        if let chat, !input.transcript.isEmpty { chat.draft = prefix + input.transcript }
        mode = nil
        prefix = ""
        activeChat = nil
    }

    func finished(_ turn: AgentChatSession.Turn?) {
        guard mode == .conversation, let pendingID else { return }
        self.pendingID = nil
        guard turn?.id == pendingID, let answer = turn?.answer, !answer.isEmpty else { stop(); return }
        prefix = ""
        input.start()
    }

    func stop() {
        settle?.cancel()
        settle = nil
        pendingID = nil
        mode = nil
        activeChat = nil
        prefix = ""
        input.cancel()
    }
}
