import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
struct GlideRuntime {
    var capture: () async throws -> Data
    var plan: ([AIOutboundMessage]) async throws -> String
    var target: (GlideStep.Action) throws -> GlideTarget
    var perform: (GlideStep.Action) async throws -> Void
    var finish: () -> Void
    var sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

struct GlideTarget: Equatable {
    let pid: pid_t
    let label: String
    let requiresReview: Bool
    let identity: CFHashCode
}

@MainActor
final class GlideSession: ObservableObject {
    enum Phase: Equatable {
        case idle, working, paused, review(GlideStep)
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var message = ""
    private(set) var task: Task<Void, Never>?
    private var approval: CheckedContinuation<Bool, Never>?
    private var history: [AIOutboundMessage] = []
    private var remaining = 0
    private let runtime: () throws -> GlideRuntime
    private let highlight: (GlideStep.Action?) -> Void
    var speed = GlideOptions.Speed.balanced

    init(runtime: @escaping () throws -> GlideRuntime, highlight: @escaping (GlideStep.Action?) -> Void) {
        self.runtime = runtime
        self.highlight = highlight
    }

    func submit(_ instruction: String) {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        cancel()
        var recent = Array(history.suffix(6))
        while recent.first?.role == .assistant { recent.removeFirst() }
        if recent.last?.role == .user { recent.removeLast() }
        recent.append(.init(role: .user, content: String(text.prefix(4000))))
        history = recent
        remaining = 32
        run()
    }

    func pause() {
        guard phase == .working else { return }
        cancel()
        phase = .paused
        message = AppLocalization.text("已暂停")
    }

    func resume() {
        if phase == .paused {
            run()
        } else if case .review = phase {
            approval?.resume(returning: true)
            approval = nil
            phase = .working
        }
    }

    func stop() {
        cancel()
        history.removeAll()
        phase = .idle
        message = ""
    }

    private func cancel() {
        task?.cancel()
        task = nil
        approval?.resume(returning: false)
        approval = nil
        highlight(nil)
    }

    private func run() {
        phase = .working
        message = ""
        task = Task {
            do {
                try Task.checkCancellation()
                let runtime = try runtime()
                defer { runtime.finish() }
                try await execute(using: runtime)
            } catch {
                guard !Task.isCancelled else { return }
                highlight(nil)
                if let error = error as? GlideError {
                    message = error.message
                } else if case AIChatClientError.http(let code) = error {
                    message = AppLocalization.text("模型请求失败（HTTP %ld）", code)
                } else {
                    message = AppLocalization.text("操作失败")
                }
            }
            guard !Task.isCancelled else { return }
            phase = .idle
            task = nil
        }
    }

    private func execute(using runtime: GlideRuntime) async throws {
        while remaining > 0 {
            let image = try await runtime.capture()
            try Task.checkCancellation()
            // Only the current frame leaves the process. Past turns contain text alone.
            var messages = history
            messages[messages.count - 1].jpeg = image
            let reply = try await runtime.plan(messages)
            try Task.checkCancellation()
            let step = try GlideStep.parse(reply)
            remaining -= 1
            message = step.message
            highlight(step.action)
            switch step.action {
            case .point, .draw, .done:
                history.append(.init(role: .assistant, content: reply))
                return
            case .wait:
                try await runtime.sleep(.milliseconds(600))
            default:
                let target = try runtime.target(step.action)
                if target.requiresReview || step.needsReview(target: target.label) {
                    let accepted = await withCheckedContinuation { continuation in
                        approval = continuation
                        phase = .review(step)
                    }
                    guard accepted else { throw CancellationError() }
                } else {
                    try await runtime.sleep(speed.delay)
                }
                try Task.checkCancellation()
                guard try runtime.target(step.action) == target else { throw GlideError.changed }
                try await runtime.perform(step.action)
                try Task.checkCancellation()
            }
            history.append(.init(role: .assistant, content: reply))
            history.append(.init(role: .user, content: "Check the new screen and continue the last request."))
            highlight(nil)
            try await runtime.sleep(.milliseconds(160))
            try Task.checkCancellation()
        }
        throw GlideError.limit
    }
}
