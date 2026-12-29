import Combine
import Foundation
import ZislaCore
import ZislaKit

enum AgentComputerUse: Equatable {
    case glider
    case builtIn(AgentChatModel)

    var isBuiltIn: Bool {
        if case .builtIn = self { return true }
        return false
    }

    static func route(
        isOrbit: Bool,
        model: AgentChatModel?,
        state: AIAgentState,
        gliderEnabled: Bool,
        gliderConfigured: Bool
    ) -> Self? {
        if gliderEnabled { return gliderConfigured ? .glider : nil }
        guard isOrbit, let model, AgentChatModel.available(in: state).contains(where: model.matches) else { return nil }
        return .builtIn(model)
    }

    @MainActor
    static func run(
        _ instruction: String,
        in session: GlideSession,
        reviewingIn chat: AgentChatSession,
        autoApproveSteps: Bool
    ) async -> (succeeded: Bool, summary: String) {
        guard !Task.isCancelled, session.phase == .idle else { return (false, GlideError.unresolved.message) }
        // Clear any prior screen history so another bot's desktop context cannot leak into this request.
        session.stop()
        let observer = session.$phase.sink { phase in
            if case .review(let step) = phase { chat.review(step, in: session) }
        }
        defer {
            observer.cancel()
            chat.finishReview(in: session)
            session.stop()
        }
        session.submit(instruction, autoApproveSteps: autoApproveSteps)
        let running = session.task
        await withTaskCancellationHandler {
            await running?.value
        } onCancel: {
            Task { @MainActor in
                if session.task == running { session.stop() }
            }
        }
        let succeeded = session.lastRunSucceeded && !Task.isCancelled
        let summary = session.message.isEmpty ? AppLocalization.text(succeeded ? "已完成" : "操作失败") : session.message
        return (succeeded, summary)
    }
}
