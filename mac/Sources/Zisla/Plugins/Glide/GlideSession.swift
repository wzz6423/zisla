import Combine
import Foundation
import ZislaCore
import ZislaKit

@MainActor
struct GlideRuntime {
    var capture: () async throws -> Data
    var captureObservation: ((Bool) async throws -> GlideObservation)? = nil
    var captureChanged: (() async throws -> Data)? = nil
    var plan: ([AIOutboundMessage]) async throws -> String
    var planStream: (([AIOutboundMessage], @escaping @Sendable (GlideStep) -> Void) async throws -> String)? = nil
    var target: (GlideStep.Action) throws -> GlideTarget
    var perform: (GlideStep.Action) async throws -> Void
    var refreshObservation: (() -> Void)? = nil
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
    private let launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)?
    var speed = GlideOptions.Speed.balanced

    init(
        runtime: @escaping () throws -> GlideRuntime,
        launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)? = nil,
        highlight: @escaping (GlideStep.Action?) -> Void
    ) {
        self.runtime = runtime
        self.launch = launch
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
        run(newInstruction: true)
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
        // The island observes the idle transition synchronously to present completed results.
        message = ""
        phase = .idle
    }

    private func cancel() {
        task?.cancel()
        task = nil
        approval?.resume(returning: false)
        approval = nil
        highlight(nil)
    }

    private func run(newInstruction: Bool = false) {
        phase = .working
        message = ""
        task = Task {
            do {
                try Task.checkCancellation()
                var completedLocally = false
                var launchedPrefix = false
                if let launch, let last = history.last, last.role == .user {
                    if let command = GlideLaunchCommand.parse(last.content) {
                        completedLocally = try await launch(command)
                    } else if newInstruction, let app = GlideLaunchCommand.firstApp(in: last.content) {
                        launchedPrefix = try await launch(app)
                    }
                }
                try Task.checkCancellation()
                if completedLocally {
                    history.removeLast()
                } else {
                    let runtime = try runtime()
                    defer { runtime.finish() }
                    try await execute(using: runtime, waitForInitialChange: launchedPrefix)
                }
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

    private func execute(using runtime: GlideRuntime, waitForInitialChange: Bool) async throws {
        var waitForScreenChange = waitForInitialChange
        while remaining > 0 {
            let observation: GlideObservation
            if let captureObservation = runtime.captureObservation {
                observation = try await captureObservation(waitForScreenChange)
            } else {
                let image = try await (waitForScreenChange ? (runtime.captureChanged ?? runtime.capture)() : runtime.capture())
                observation = GlideObservation(jpeg: image, axContext: "")
            }
            waitForScreenChange = false
            try Task.checkCancellation()
            // Only the current frame and AX snapshot leave the process. Past turns contain text alone.
            var messages = history
            messages[messages.count - 1].jpeg = observation.jpeg
            if !observation.axContext.isEmpty {
                messages[messages.count - 1].content += "\n\n" + observation.axContext
            }
            if let planStream = runtime.planStream {
                let outcome = try await executeStreamingTurn(messages: messages, planStream: planStream, using: runtime)
                try Task.checkCancellation()
                history.append(.init(role: .assistant, content: outcome.reply))
                if outcome.ended { return }
                waitForScreenChange = outcome.waited
                history.append(.init(role: .user, content: "Check the new screen and continue the last request."))
                highlight(nil)
                try await runtime.sleep(.milliseconds(40))
                try Task.checkCancellation()
            } else {
                let reply = try await runtime.plan(messages)
                try Task.checkCancellation()
                let step = try GlideStep.parse(reply)
                let ended = try await perform(step, using: runtime)
                try Task.checkCancellation()
                history.append(.init(role: .assistant, content: reply))
                if ended { return }
                waitForScreenChange = step.action == .wait
                history.append(.init(role: .user, content: "Check the new screen and continue the last request."))
                highlight(nil)
                try await runtime.sleep(.milliseconds(40))
                try Task.checkCancellation()
            }
        }
        throw GlideError.limit
    }

    private func executeStreamingTurn(
        messages: [AIOutboundMessage],
        planStream: @escaping ([AIOutboundMessage], @escaping @Sendable (GlideStep) -> Void) async throws -> String,
        using runtime: GlideRuntime
    ) async throws -> (reply: String, ended: Bool, waited: Bool) {
        let (stream, continuation) = AsyncStream<Result<GlideStep, Error>>.makeStream()
        let producer = Task { @MainActor in
            do {
                let raw = try await planStream(messages) { step in
                    continuation.yield(.success(step))
                }
                continuation.finish()
                return raw
            } catch {
                continuation.yield(.failure(error))
                continuation.finish()
                return ""
            }
        }
        defer { producer.cancel() }

        return try await withTaskCancellationHandler {
            var executedCount = 0
            var waited = false
            for await item in stream {
                try Task.checkCancellation()
                let step = try item.get()
                executedCount += 1
                waited = step.action == .wait
                let ended = try await perform(step, using: runtime)
                if ended {
                    producer.cancel()
                    let reply = await producer.value
                    return (reply.isEmpty ? step.message : reply, true, false)
                }
                if remaining <= 0 { throw GlideError.limit }
            }
            try Task.checkCancellation()
            let reply = await producer.value
            guard executedCount > 0, !reply.isEmpty else { throw GlideError.invalidStep }
            return (reply, false, waited)
        } onCancel: {
            producer.cancel()
        }
    }

    private func perform(_ step: GlideStep, using runtime: GlideRuntime) async throws -> Bool {
        remaining -= 1
        message = step.message
        highlight(step.action)
        switch step.action {
        case .point, .draw, .done:
            return true
        case .wait:
            try await runtime.sleep(.milliseconds(350))
        default:
            let target = try runtime.target(step.action)
            if target.requiresReview || step.needsReview(target: target.label) {
                let accepted = await withCheckedContinuation { continuation in
                    approval = continuation
                    phase = .review(step)
                }
                guard accepted else { throw CancellationError() }
            } else if speed.delay > .zero {
                try await runtime.sleep(speed.delay)
            }
            try Task.checkCancellation()
            guard try runtime.target(step.action) == target else { throw GlideError.changed }
            try await runtime.perform(step.action)
            runtime.refreshObservation?()
            try Task.checkCancellation()
        }
        return false
    }
}
