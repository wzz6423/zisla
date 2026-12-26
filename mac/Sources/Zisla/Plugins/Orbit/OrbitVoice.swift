import AVFoundation
import SwiftUI
import ZislaCore
import ZislaKit

@MainActor
final class OrbitVoice: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    enum Mode { case dictation, conversation, meeting }
    let input: VoiceInputController
    private lazy var speaker: AVSpeechSynthesizer = {
        let synthesizer = AVSpeechSynthesizer()
        synthesizer.delegate = self
        return synthesizer
    }()
    @Published private(set) var mode: Mode?
    @Published private(set) var speaking = false
    private var settle: Task<Void, Never>?
    private var prefix = ""
    private var pendingID: UUID?
    private var speech: AVSpeechUtterance?
    private weak var activeChat: AgentChatSession?
    private(set) var isSubmittingVoice = false

    init(lipReading: LipReadingPlugin? = nil) {
        let controller = VoiceInputController(transcriptOnly: true)
        controller.lipReading = lipReading
        input = controller
        super.init()
    }

    func begin(_ mode: Mode, chat: AgentChatSession) {
        guard chat.run == nil else { return }
        if self.mode != nil || speaking { stop(); return }
        self.mode = mode
        activeChat = chat
        prefix = chat.draft.isEmpty ? "" : chat.draft + "\n"
        if mode == .meeting {
            prefix += AppLocalization.text("请将以下会议转写整理为会议纪要、决定和待办事项。") + "\n"
        }
        input.start()
    }

    func heard(_ text: String, chat: AgentChatSession, submit: @escaping () -> Void) {
        guard let mode, !speaking, !text.isEmpty, chat.run == nil else { return }
        chat.draft = prefix + text
        guard mode == .conversation else { return }
        settle?.cancel()
        settle = Task { [weak self] in
            do { try await Task.sleep(for: .milliseconds(1350)) } catch { return }
            guard let self else { return }
            _ = await self.input.stopAndWaitForFinalTranscript()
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
        guard mode != nil else {
            if speaking { stop() }
            return
        }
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
        speak(answer)
    }

    func speak(_ text: String) {
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: AppLocalization.currentLanguage.locale.identifier)
        speaking = true
        speech = utterance
        speaker.speak(utterance)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let id = ObjectIdentifier(utterance)
        Task { @MainActor [weak self] in
            guard let self, let speech, ObjectIdentifier(speech) == id else { return }
            self.speech = nil
            speaking = false
            if mode == .conversation {
                prefix = ""
                input.start()
            }
        }
    }

    func stop() {
        settle?.cancel()
        settle = nil
        pendingID = nil
        mode = nil
        activeChat = nil
        prefix = ""
        speech = nil
        if speaking { speaker.stopSpeaking(at: .immediate) }
        speaking = false
        input.cancel()
    }
}
