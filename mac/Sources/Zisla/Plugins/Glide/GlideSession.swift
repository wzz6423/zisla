import Combine
import Foundation
import OSLog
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
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private let prepareLocal: (([GlideLocalAction]) throws -> GlideLocalPlan.Perform)?
    private let parseLocal: (String) -> [GlideLocalAction]
    private var localPlan: GlideLocalPlan?
    private var stage = "start"
    enum Phase: Equatable {
        case idle, working, paused, review(GlideStep)
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var message = ""
    private(set) var lastRunSucceeded = false
    private(set) var task: Task<Void, Never>?
    private var approval: CheckedContinuation<Bool, Never>?
    private var autoApproveSteps = false
    private var history: [AIOutboundMessage] = []
    private var attempted: [String] = []
    private var pendingPrefixLaunch = false
    private var remaining = 0
    private let runtime: () throws -> GlideRuntime
    private let highlight: (GlideStep.Action?) -> Void
    private let launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)?
    var speed = GlideOptions.Speed.balanced

    init(
        runtime: @escaping () throws -> GlideRuntime,
        launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)? = nil,
        prepareLocal: (([GlideLocalAction]) throws -> GlideLocalPlan.Perform)? = nil,
        parseLocal: @escaping (String) -> [GlideLocalAction] = { GlideLocalAction.parse($0) },
        highlight: @escaping (GlideStep.Action?) -> Void
    ) {
        self.runtime = runtime
        self.launch = launch
        self.prepareLocal = prepareLocal
        self.parseLocal = parseLocal
        self.highlight = highlight
    }

    func submit(_ instruction: String, autoApproveSteps: Bool = false) {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if phase == .working { recordAttempted() }
        cancel()
        var recent = Array(history.suffix(6))
        while recent.first?.role == .assistant { recent.removeFirst() }
        if recent.last?.role == .user { recent.removeLast() }
        recent.append(.init(role: .user, content: String(text.prefix(4000))))
        history = recent
        localPlan = nil
        pendingPrefixLaunch = true
        lastRunSucceeded = false
        self.autoApproveSteps = autoApproveSteps
        remaining = 32
        run()
    }

    func pause() {
        guard phase == .working else { return }
        recordAttempted()
        cancel(pausing: true)
        phase = .paused
        message = AppLocalization.text("已暂停")
    }

    private func recordAttempted() {
        guard !attempted.isEmpty else { return }
        history.append(.init(role: .assistant, content: "Actions attempted before interruption:\n" + attempted.joined(separator: "\n")))
        history.append(.init(role: .user, content: "Inspect the new screen. Verify the outcome before continuing the original request."))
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
        localPlan = nil
        pendingPrefixLaunch = false
        autoApproveSteps = false
        history.removeAll()
        // The island observes the idle transition synchronously to present completed results.
        if !message.isEmpty { message = "" }
        if phase != .idle { phase = .idle }
    }

    func stopForSecureInput() {
        guard phase != .idle else { return }
        cancel()
        localPlan = nil
        pendingPrefixLaunch = false
        autoApproveSteps = false
        history.removeAll()
        message = GlideError.secure.message
        phase = .idle
    }

    private func cancel(pausing: Bool = false) {
        task?.cancel()
        if !pausing { task = nil }
        attempted.removeAll()
        approval?.resume(returning: false)
        approval = nil
        highlight(nil)
    }

    private func run() {
        phase = .working
        message = ""
        task = Task { [previous = task] in
            // A dispatched AX action can succeed after cancellation. Let it settle before resuming.
            await previous?.value
            let start = ContinuousClock.now
            do {
                try Task.checkCancellation()
                // Clear only after cancellation passes so pausing before routing still launches the app on resume.
                let shouldLaunchPrefix = pendingPrefixLaunch
                pendingPrefixLaunch = false
                stage = "route"
                if localPlan == nil, let prepareLocal, let input = history.last?.content {
                    let actions = parseLocal(input)
                    if !actions.isEmpty {
                        localPlan = try GlideLocalPlan(pending: actions[...], perform: prepareLocal(actions))
                    }
                }
                var completedLocally = false
                var launchedPrefix = false
                if localPlan != nil {
                    try await executeLocal()
                    completedLocally = true
                } else if let launch, let last = history.last, last.role == .user {
                    stage = "launch"
                    if let command = GlideLaunchCommand.parse(last.content) {
                        Self.logger.notice("launch command=\(command.logName, privacy: .public)")
                        completedLocally = try await launch(command)
                    }
                    if !completedLocally, shouldLaunchPrefix, let app = GlideLaunchCommand.firstApp(in: last.content) {
                        Self.logger.notice("launch prefix=\(app.logName, privacy: .public)")
                        launchedPrefix = try await launch(app)
                    }
                }
                try Task.checkCancellation()
                if completedLocally {
                    localPlan = nil
                    history.removeLast()
                } else {
                    stage = "modelSetup"
                    let runtime = try runtime()
                    defer { runtime.finish() }
                    try await execute(using: runtime, waitForInitialChange: launchedPrefix)
                }
                Self.logger.notice("finished local=\(completedLocally) duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
                lastRunSucceeded = true
            } catch {
                guard !Task.isCancelled else { return }
                attempted.removeAll()
                let code = Self.failureCode(error)
                Self.logger.error("failed stage=\(self.stage, privacy: .public) reason=\(code, privacy: .public) duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
                highlight(nil)
                if let action = localPlan?.pending.first {
                    if case .launch = action, let error = error as? GlideError {
                        message = error.message
                    } else {
                        message = AppLocalization.text("操作失败：%@", action.title)
                    }
                    localPlan = nil
                } else if let error = error as? GlideError {
                    message = error.message
                } else if case AIChatClientError.http(let code) = error {
                    message = AppLocalization.text("模型请求失败（HTTP %ld）", code)
                } else {
                    message = AppLocalization.text("操作失败")
                }
            }
            guard !Task.isCancelled else { return }
            autoApproveSteps = false
            phase = .idle
            task = nil
        }
    }

    nonisolated static func failureCode(_ error: Error) -> String {
        switch error {
        case let error as GlideError: error.rawValue
        case AIChatClientError.http(let status): "http_\(status)"
        case AIChatClientError.invalidResponse: "invalidResponse"
        case AIChatClientError.invalidEndpoint: "invalidEndpoint"
        case let error as URLError: "network_\(error.code.rawValue)"
        default: "other"
        }
    }

    private func confirm(_ step: GlideStep) async throws {
        let accepted = await withCheckedContinuation { continuation in
            approval = continuation
            phase = .review(step)
        }
        guard accepted else { throw CancellationError() }
        try Task.checkCancellation()
    }

    private func executeLocal() async throws {
        while let plan = localPlan, let action = plan.pending.first {
            try Task.checkCancellation()
            let step = GlideStep(local: action)
            stage = step.action.logName
            Self.logger.notice("local action=\(self.stage, privacy: .public) remaining=\(plan.pending.count)")
            message = step.message
            highlight(step.action)
            if case .search = action, !autoApproveSteps { try await confirm(step) }
            try await plan.perform(action)
            plan.pending.removeFirst()
            try Task.checkCancellation()
        }
        highlight(nil)
        message = ""
    }

    private struct StaleTarget: Error {}

    private func execute(using runtime: GlideRuntime, waitForInitialChange: Bool) async throws {
        var retryingTarget = false
        var waitForScreenChange = waitForInitialChange
        var lastWait: GlideObservation?
        var identicalWaits = 0
        while remaining > 0 {
            stage = "capture"
            let start = ContinuousClock.now
            let observation: GlideObservation
            if let captureObservation = runtime.captureObservation {
                observation = try await captureObservation(waitForScreenChange)
            } else {
                let image = try await (waitForScreenChange ? (runtime.captureChanged ?? runtime.capture)() : runtime.capture())
                observation = GlideObservation(jpeg: image, axContext: "")
            }
            try Task.checkCancellation()
            if waitForScreenChange, let lastWait, lastWait.jpeg == observation.jpeg, lastWait.axContext == observation.axContext {
                identicalWaits += 1
                if identicalWaits >= 3 {
                    // Let slow apps finish loading without resending the same image to the model.
                    guard identicalWaits < 18 else { throw GlideError.limit }
                    try await runtime.sleep(.seconds(1))
                    try Task.checkCancellation()
                    continue
                }
            } else { identicalWaits = 0 }
            // Only the current frame and AX snapshot leave the process. Past turns contain text alone.
            var messages = history
            messages[messages.count - 1].jpeg = observation.jpeg
            if !observation.axContext.isEmpty {
                messages[messages.count - 1].content += "\n\n<AX snapshot>\n" + observation.axContext
            }
            stage = "plan"
            let count = messages.count
            Self.logger.notice("plan frameBytes=\(observation.jpeg.count) axBytes=\(observation.axContext.utf8.count) messages=\(count) capture=\(String(describing: start.duration(to: .now)), privacy: .public)")
            let outcome: (reply: String, ended: Bool, waited: Bool)
            do {
                if let planStream = runtime.planStream {
                    outcome = try await executeStreamingTurn(messages: messages, planStream: planStream, using: runtime)
                } else {
                    let reply = try await runtime.plan(messages)
                    try Task.checkCancellation()
                    let steps = try GlideStep.parseModelResponseBatch(reply)
                    var ended = false
                    for step in steps {
                        ended = try await perform(step, using: runtime)
                        if ended { break }
                    }
                    outcome = (reply, ended, steps.last?.action == .wait)
                }
                retryingTarget = false
            } catch is StaleTarget {
                guard !retryingTarget || !attempted.isEmpty else { throw GlideError.changed }
                retryingTarget = true
                let summary = attempted.isEmpty
                    ? "The target changed before any input was sent. Recheck the current screen."
                    : "Actions attempted before screen changed:\n" + attempted.joined(separator: "\n")
                outcome = (summary, false, false)
            }
            try Task.checkCancellation()
            history.append(.init(role: .assistant, content: outcome.reply))
            attempted.removeAll(keepingCapacity: true)
            if outcome.ended { return }
            history.append(.init(role: .user, content: "Check the new screen and continue the last request."))
            lastWait = outcome.waited ? observation : nil
            waitForScreenChange = true
            highlight(nil)
            try await runtime.sleep(.milliseconds(40))
            try Task.checkCancellation()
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
                if try await perform(step, using: runtime) {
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
        stage = step.action.logName
        Self.logger.notice("action=\(self.stage, privacy: .public) remaining=\(self.remaining)")
        message = step.message
        highlight(step.action)
        switch step.action {
        case .point, .draw, .done:
            return true
        case .wait:
            try await runtime.sleep(.milliseconds(350))
        default:
            do {
                let target = try runtime.target(step.action)
                if !autoApproveSteps, target.requiresReview || step.needsReview(target: target.label) {
                    try await confirm(step)
                } else if speed.delay > .zero {
                    try await runtime.sleep(speed.delay)
                }
                try Task.checkCancellation()
                guard try runtime.target(step.action) == target else { throw GlideError.changed }
            } catch GlideError.changed {
                throw StaleTarget()
            }
            attempted.append("\(step.action.logName): \(step.message)")
            try await runtime.perform(step.action)
            try Task.checkCancellation()
            runtime.refreshObservation?()
        }
        return false
    }
}
