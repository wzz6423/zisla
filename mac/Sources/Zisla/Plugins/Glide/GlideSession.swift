import Combine
import Foundation
import OSLog
import ZislaCore
import ZislaKit

@MainActor
struct GlideRuntime {
    var capture: () async throws -> Data
    var captureObservation: ((Bool) async throws -> GlideObservation)? = nil
    var captureAnnotatedObservation: ((Bool, CGRect?, CGPoint?) async throws -> GlideObservation)? = nil
    var captureChanged: (() async throws -> Data)? = nil
    var plan: ([AIOutboundMessage]) async throws -> String
    var planStream: (([AIOutboundMessage], @escaping @Sendable (GlideStep) -> Void) async throws -> String)? = nil
    var target: (GlideStep.Action) async throws -> GlideTarget
    var perform: (GlideStep.Action) async throws -> Void
    var pointerLocation: ((GlideStep.Action) -> CGPoint?)? = nil
    var refreshObservation: (() -> Void)? = nil
    var windowActionConfirmed: ((GlideWindowButton) -> Bool)? = nil
    var targetBundleID: (() -> String?)? = nil
    var finish: () -> Void
    var sleep: (Duration) async throws -> Void = { try await Task.sleep(for: $0) }
}

struct GlideTarget: Equatable {
    let pid: pid_t
    let label: String
    let requiresReview: Bool
    let identity: CFHashCode
    var windowButton: GlideWindowButton?
    var role: String = ""
    var bundleID: String = ""
    var hasUnsavedChanges: Bool = false
}

@MainActor
final class GlideSession: ObservableObject {
    private static let logger = Logger(subsystem: "dev.wzz.zisla", category: "Glide")
    private let applications: @MainActor () -> [GlideLaunchCommand.Application]
    private var clickPlan: GlideClickPlan?
    var isClicking: Bool { clickPlan != nil }
    private var stage = "start"
    enum Phase: Equatable {
        case idle, working, paused, review(GlideStep)
    }

    @Published private(set) var phase = Phase.idle
    @Published private(set) var message = ""
    private(set) var lastRunSucceeded = false
    private(set) var task: Task<Void, Never>?
    private(set) var inference = GlideInferenceContext()
    private var approval: CheckedContinuation<Bool, Never>?
    private var autoApproveSteps = false
    private var history: [AIOutboundMessage] = []
    private var attempted: [String] = []
    private var pendingPrefixLaunch = false
    private var windowTasks: ArraySlice<GlideLaunchCommand.WindowTask> = []
    private var remaining = 0
    private let runtime: () throws -> GlideRuntime
    private let highlight: (GlideStep.Action?) -> Void
    private let launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)?
    private let minimize: (@MainActor (GlideLaunchCommand.MinimizePlan) async throws -> Void)?
    var speed = GlideOptions.Speed.balanced
    var approvalMode = GlideOptions.ApprovalMode.smart
    var blockedBundleIdentifiers: Set<String> = []

    nonisolated static func isBlocked(bundleIdentifier: String?, in blocked: Set<String>) -> Bool {
        guard !blocked.isEmpty,
              let normalized = bundleIdentifier?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
              !normalized.isEmpty else { return false }
        return blocked.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalized }
    }

    private func ensureNotBlocked(_ bundleIdentifier: String?) throws {
        if Self.isBlocked(bundleIdentifier: bundleIdentifier, in: blockedBundleIdentifiers) {
            throw GlideError.blockedApp
        }
    }

    init(
        runtime: @escaping () throws -> GlideRuntime,
        launch: (@MainActor (GlideLaunchCommand) async throws -> Bool)? = nil,
        minimize: (@MainActor (GlideLaunchCommand.MinimizePlan) async throws -> Void)? = nil,
        applications: @escaping @MainActor () -> [GlideLaunchCommand.Application] = { [] },
        highlight: @escaping (GlideStep.Action?) -> Void
    ) {
        self.runtime = runtime
        self.launch = launch
        self.minimize = minimize
        self.applications = applications
        self.highlight = highlight
    }

    func submit(_ instruction: String, selection: GlideSelection? = nil) {
        let trimmed = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        let prompt = [selection?.promptContext, trimmed].compactMap { $0 }.joined(separator: "\n")
        submit(
            prompt,
            autoApproveSteps: false,
            clicks: GlideClickPlan(trimmed, selection: selection),
            taskOverride: selection == nil ? nil : trimmed,
            selection: selection
        )
    }

    func submit(
        _ instruction: String,
        autoApproveSteps: Bool,
        clicks: GlideClickPlan? = nil,
        taskOverride: String? = nil,
        selection: GlideSelection? = nil
    ) {
        let text = instruction.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        let previous = isClicking || !attempted.isEmpty ? task : nil
        if phase == .working { recordAttempted() }
        cancel()
        var recent = Array(history.suffix(6))
        while recent.first?.role == .assistant { recent.removeFirst() }
        if recent.last?.role == .user { recent.removeLast() }
        let cleanTask = (taskOverride ?? text).trimmingCharacters(in: .whitespacesAndNewlines)
        inference.task = String((cleanTask.isEmpty ? text : cleanTask).prefix(4000))
        inference.selection = selection
        recent.append(.init(role: .user, content: String(text.prefix(4000))))
        history = recent
        clickPlan = clicks
        pendingPrefixLaunch = true
        lastRunSucceeded = false
        self.autoApproveSteps = autoApproveSteps
        remaining = 32
        run(after: previous)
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
            run(after: task)
        } else if case .review = phase {
            approval?.resume(returning: true)
            approval = nil
            phase = .working
        }
    }

    func stop() {
        cancel()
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
        pendingPrefixLaunch = false
        autoApproveSteps = false
        history.removeAll()
        message = GlideError.secure.message
        phase = .idle
    }

    private func cancel(pausing: Bool = false) {
        task?.cancel()
        if !pausing {
            task = nil
            clickPlan = nil
            windowTasks = []
            inference = GlideInferenceContext()
        }
        attempted.removeAll()
        approval?.resume(returning: false)
        approval = nil
        highlight(nil)
    }

    private func run(after previous: Task<Void, Never>?) {
        phase = .working
        message = ""
        task = Task {
            // A dispatched AX action can succeed after cancellation. Let it settle before resuming.
            await previous?.value
            let start = ContinuousClock.now
            do {
                try Task.checkCancellation()
                stage = "route"
                var single: GlideLaunchCommand.WindowTask?
                var minimizePlan: GlideLaunchCommand.MinimizePlan?
                if pendingPrefixLaunch, clickPlan == nil, windowTasks.isEmpty {
                    let apps = applications()
                    if minimize != nil, let plan = GlideLaunchCommand.minimizePlan(in: inference.task, applications: apps) {
                        minimizePlan = plan
                    } else if launch != nil {
                        windowTasks = GlideLaunchCommand.windowTasks(in: inference.task, applications: apps)[...]
                        if windowTasks.isEmpty {
                            single = GlideLaunchCommand.task(in: inference.task, applications: apps)
                        }
                    }
                }
                if let clickPlan {
                    let runtime = try runtime()
                    defer { runtime.finish() }
                    try await executeClicks(clickPlan, using: runtime)
                    history.removeLast()
                } else if let minimizePlan, let minimize {
                    stage = "minimize"
                    try await minimize(minimizePlan)
                    try Task.checkCancellation()
                    pendingPrefixLaunch = false
                    history.removeLast()
                } else if !windowTasks.isEmpty, let launch {
                    while let part = windowTasks.first {
                        let opening = pendingPrefixLaunch
                        if opening {
                            stage = "launch"
                            guard try await launch(part.app) else { throw GlideError.launch }
                            try Task.checkCancellation()
                            pendingPrefixLaunch = false
                            message = ""
                            highlight(nil)
                            // AX IDs, observations and completed steps belong to a single window.
                            inference = GlideInferenceContext()
                            inference.task = part.goal
                            history = part.goal.isEmpty ? [] : [.init(role: .user, content: part.goal)]
                        }
                        if !part.goal.isEmpty {
                            try await executeWindow(afterLaunch: opening)
                            try Task.checkCancellation()
                        }
                        windowTasks.removeFirst()
                        pendingPrefixLaunch = true
                    }
                } else {
                    var launched = false
                    if let single, let launch {
                        stage = "launch"
                        launched = try await launch(single.app)
                        try Task.checkCancellation()
                        if launched {
                            inference.task = single.goal
                        } else if !single.goal.isEmpty {
                            throw GlideError.launch
                        }
                    }
                    pendingPrefixLaunch = false
                    if launched && inference.task.isEmpty {
                        history.removeLast()
                    } else {
                        try await executeWindow(afterLaunch: launched)
                    }
                }
                try Task.checkCancellation()
                Self.logger.notice("finished duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
                lastRunSucceeded = true
            } catch {
                guard !Task.isCancelled else { return }
                attempted.removeAll()
                let code = Self.failureCode(error)
                Self.logger.error("failed stage=\(self.stage, privacy: .public) reason=\(code, privacy: .public) duration=\(String(describing: start.duration(to: .now)), privacy: .public)")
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
            autoApproveSteps = false
            clickPlan = nil
            windowTasks = []
            inference = GlideInferenceContext()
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

    // An app can finish launching before Accessibility publishes its window. Only retry reads, never input.
    private func readWindow<Value>(
        retries: Int, refresh: (() -> Void)? = nil, _ read: @MainActor () async throws -> Value
    ) async throws -> Value {
        for _ in 0..<retries {
            do { return try await read() }
            catch GlideError.changed {
                try await Task.sleep(for: .milliseconds(100))
                refresh?()
            }
        }
        return try await read()
    }

    private struct StaleTarget: Error {}

    private func executeWindow(afterLaunch: Bool) async throws {
        stage = "modelSetup"
        let runtime = try await readWindow(retries: afterLaunch ? 40 : 6) { try self.runtime() }
        defer { runtime.finish() }
        try ensureNotBlocked(runtime.targetBundleID?())
        try await execute(using: runtime, waitForInitialChange: afterLaunch)
    }

    private func executeClicks(_ plan: GlideClickPlan, using runtime: GlideRuntime) async throws {
        // A pause can race with the final dispatched click, which settles before resume.
        if plan.target != nil, plan.remaining == 0 { return }
        try ensureNotBlocked(runtime.targetBundleID?())
        stage = "capture"
        guard let frame = try await runtime.captureObservation?(false) else { throw GlideError.unresolved }
        try Task.checkCancellation()
        try ensureNotBlocked(frame.bundleID)
        let step = try await frame.clickStep(for: plan)
        stage = step.action.logName
        message = step.message
        highlight(step.action)
        while plan.remaining != 0 {
            try Task.checkCancellation()
            try ensureNotBlocked(runtime.targetBundleID?())
            _ = try await performInput(step, using: runtime, clicks: plan)
            if plan.remaining == 0 { break }
            // Even at the fastest speed each click must leave time for new input and cancellation.
            try await runtime.sleep(.milliseconds(40))
        }
        highlight(nil)
        message = ""
    }

    nonisolated static func detectCycle(in signatures: [String]) -> Int {
        for length in 1...3 where signatures.count >= length * 2 {
            let tail = signatures.suffix(length)
            let previous = signatures.dropLast(length).suffix(length)
            if Array(tail) == Array(previous) { return length }
        }
        return 0
    }

    nonisolated static func compactedMessages(
        _ history: [AIOutboundMessage],
        maxTrailingMessages: Int = 4
    ) -> [AIOutboundMessage] {
        guard maxTrailingMessages >= 1, history.count > maxTrailingMessages + 1 else {
            return history
        }
        let first = history[0]
        let dropped = history[1..<(history.count - maxTrailingMessages)]
        let earlierSteps = dropped.compactMap { message -> String? in
            guard message.role == .assistant else { return nil }
            let trimmed = message.content.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : String(trimmed.prefix(120))
        }
        var trailing = Array(history.suffix(maxTrailingMessages))
        if !earlierSteps.isEmpty {
            let summary = "Earlier actions: " + earlierSteps.suffix(3).joined(separator: " | ")
            trailing[0] = AIOutboundMessage(
                role: trailing[0].role,
                content: summary + "\n" + trailing[0].content,
                jpeg: trailing[0].jpeg
            )
        }
        return [first] + trailing
    }

    nonisolated static func shouldRejectPrematurePlaybackDone(
        task: String,
        elements: [GlideInferenceRequest.Element],
        nudgeCount: Int
    ) -> Bool {
        guard nudgeCount == 0, GlideInferenceRequest.isPlaybackRequest(task) else { return false }
        if case .paused = GlideMediaPlaybackState.detect(in: elements) {
            return true
        }
        return false
    }

    private func execute(using runtime: GlideRuntime, waitForInitialChange: Bool) async throws {
        var retryingTarget = false
        var waitForScreenChange = waitForInitialChange
        var canRecheckPlan = waitForInitialChange
        var lastWait: GlideObservation?
        var previousObservation: GlideObservation?
        var recentSignatures: [String] = []
        var lastPointerPoint: CGPoint?
        var lastActionWasWait = false
        var identicalWaits = 0
        var playbackNudgeCount = 0
        var isFirstObservation = true
        while remaining > 0 {
            try ensureNotBlocked(runtime.targetBundleID?())
            stage = "capture"
            let start = ContinuousClock.now
            let isVisualModel = runtime.planStream != nil
            let selectionRect = (isFirstObservation && isVisualModel) ? inference.selection?.targetRect : nil
            let pointerMarker = isVisualModel ? lastPointerPoint : nil
            let usedAnnotatedCapture = runtime.captureAnnotatedObservation != nil
            let observation = try await readWindow(retries: (waitForScreenChange || (isFirstObservation && waitForInitialChange)) ? 2 : 0) {
                if let captureAnnotated = runtime.captureAnnotatedObservation {
                    return try await captureAnnotated(waitForScreenChange, selectionRect, pointerMarker)
                }
                if let captureObservation = runtime.captureObservation {
                    return try await captureObservation(waitForScreenChange)
                }
                let image = try await (waitForScreenChange ? (runtime.captureChanged ?? runtime.capture)() : runtime.capture())
                return GlideObservation(jpeg: image, axContext: "")
            }
            isFirstObservation = false
            try Task.checkCancellation()
            try ensureNotBlocked(observation.bundleID)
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
            let screenUnchanged = waitForScreenChange && previousObservation.map {
                $0.jpeg == observation.jpeg && $0.axContext == observation.axContext
            } == true
            inference.screenUnchanged = screenUnchanged
            inference.playbackStillPaused = playbackNudgeCount > 0
            // Only the current frame and AX snapshot leave the process. Past turns contain text alone.
            var messages = Self.compactedMessages(history)
            if isVisualModel, !usedAnnotatedCapture, let lastPointerPoint {
                messages[messages.count - 1].jpeg = GlideScreen.annotatePointerMarker(in: observation.jpeg, at: lastPointerPoint)
            } else {
                messages[messages.count - 1].jpeg = observation.jpeg
            }
            let needsReflection = isVisualModel && !lastActionWasWait && (screenUnchanged || Self.detectCycle(in: recentSignatures) > 0)
            if needsReflection, messages.count > 1 {
                if GlideInferenceRequest.isPlaybackRequest(inference.task) {
                    messages[messages.count - 1].content = "The previous action did not start playback or is repeating. Do NOT repeat it or single-click an album cover thumbnail; try doubleClick on the song row title/center, press the visible Play button, or press space."
                } else {
                    messages[messages.count - 1].content = "The previous action did not visibly change the screen or is repeating. Do NOT repeat it; inspect the current screen and try a different control, exit any detail/overlay view (collapse/back/Escape), or reveal navigation."
                }
            }
            if !observation.axContext.isEmpty {
                messages[messages.count - 1].content += "\n\n<AX snapshot>\n" + observation.axContext
            }
            previousObservation = observation
            stage = "plan"
            let count = messages.count
            Self.logger.notice("plan frameBytes=\(observation.jpeg.count) axBytes=\(observation.axContext.utf8.count) messages=\(count) capture=\(String(describing: start.duration(to: .now)), privacy: .public)")
            let outcome: (reply: String, ended: Bool, waited: Bool, endedWithDone: Bool)
            do {
                if let planStream = runtime.planStream {
                    let streamed = try await executeStreamingTurn(
                        messages: messages, planStream: planStream, using: runtime,
                        recentSignatures: &recentSignatures, lastPointerPoint: &lastPointerPoint
                    )
                    outcome = (streamed.reply, streamed.ended, streamed.waited, streamed.endedWithDone)
                } else {
                    let reply: String
                    do {
                        reply = try await runtime.plan(messages)
                    } catch GlideError.unresolved where canRecheckPlan {
                        canRecheckPlan = false
                        try await runtime.sleep(.milliseconds(200))
                        try Task.checkCancellation()
                        continue
                    }
                    try Task.checkCancellation()
                    let steps = try GlideStep.parseModelResponseBatch(reply)
                    var ended = false
                    var endedWithDone = false
                    for step in steps {
                        ended = try await perform(step, using: runtime, recentSignatures: &recentSignatures, lastPointerPoint: &lastPointerPoint)
                        if ended {
                            endedWithDone = step.action == .done
                            break
                        }
                    }
                    outcome = (reply, ended, steps.last?.action == .wait, endedWithDone)
                }
                retryingTarget = false
            } catch is StaleTarget {
                guard !retryingTarget || !attempted.isEmpty else { throw GlideError.changed }
                retryingTarget = true
                let summary = attempted.isEmpty
                    ? "The target changed before any input was sent. Recheck the current screen."
                    : "Actions attempted before screen changed:\n" + attempted.joined(separator: "\n")
                outcome = (summary, false, false, false)
            }
            try Task.checkCancellation()
            history.append(.init(role: .assistant, content: outcome.reply))
            canRecheckPlan = !attempted.isEmpty
            attempted.removeAll(keepingCapacity: true)
            if outcome.ended {
                if outcome.endedWithDone,
                   Self.shouldRejectPrematurePlaybackDone(
                       task: inference.task,
                       elements: observation.elements,
                       nudgeCount: playbackNudgeCount
                   ) {
                    playbackNudgeCount += 1
                    history.append(.init(
                        role: .user,
                        content: "Playback has not started yet (the window still shows a paused Play control). Do NOT report done yet: click the visible Play button, double-click the selected song row, or press space to start playback."
                    ))
                    lastActionWasWait = false
                    lastWait = nil
                    waitForScreenChange = true
                    highlight(nil)
                    continue
                }
                return
            }
            history.append(.init(role: .user, content: "Check the new screen and continue the last request."))
            lastActionWasWait = outcome.waited
            lastWait = outcome.waited ? observation : nil
            waitForScreenChange = true
            highlight(nil)
        }
        throw GlideError.limit
    }

    private func executeStreamingTurn(
        messages: [AIOutboundMessage],
        planStream: @escaping ([AIOutboundMessage], @escaping @Sendable (GlideStep) -> Void) async throws -> String,
        using runtime: GlideRuntime,
        recentSignatures: inout [String],
        lastPointerPoint: inout CGPoint?
    ) async throws -> (reply: String, ended: Bool, waited: Bool, endedWithDone: Bool) {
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
                if try await perform(step, using: runtime, recentSignatures: &recentSignatures, lastPointerPoint: &lastPointerPoint) {
                    producer.cancel()
                    let reply = await producer.value
                    return (reply.isEmpty ? step.message : reply, true, false, step.action == .done)
                }
                if remaining <= 0 { throw GlideError.limit }
            }
            try Task.checkCancellation()
            let reply = await producer.value
            guard executedCount > 0, !reply.isEmpty else { throw GlideError.invalidStep }
            return (reply, false, waited, false)
        } onCancel: {
            producer.cancel()
        }
    }

    private func perform(
        _ step: GlideStep,
        using runtime: GlideRuntime,
        recentSignatures: inout [String],
        lastPointerPoint: inout CGPoint?
    ) async throws -> Bool {
        remaining -= 1
        stage = step.action.logName
        Self.logger.notice("action=\(self.stage, privacy: .public) remaining=\(self.remaining)")
        message = step.message
        highlight(step.action)
        switch step.action {
        case .point, .draw, .done:
            return true
        case .wait:
            try await runtime.sleep(.milliseconds(250))
        default:
            if case .key(let key) = step.action,
               !GlideInferenceRequest.allowsShortcut(key.rawValue, in: inference.task) {
                throw GlideError.unresolved
            }
            let point = runtime.pointerLocation?(step.action) ?? step.action.start
            if try await performInput(step, using: runtime) {
                highlight(nil)
                return true
            }
            let signature: String = if let point {
                "\(step.action.logName):\(Int(point.x.rounded())):\(Int(point.y.rounded())):\(step.message)"
            } else {
                "\(step.action.logName):\(step.message)"
            }
            recentSignatures.append(signature)
            if recentSignatures.count > 12 { recentSignatures.removeFirst(recentSignatures.count - 12) }
            lastPointerPoint = point
        }
        return false
    }

    nonisolated static func requiresConfirmation(
        mode: GlideOptions.ApprovalMode,
        autoApproveSteps: Bool,
        target: GlideTarget,
        step: GlideStep
    ) -> Bool {
        guard !autoApproveSteps else { return false }
        switch mode {
        case .smart: return target.requiresReview || step.needsReview(target: target.label)
        case .direct: return step.isHighImpact(target: target)
        }
    }

    nonisolated static func targetMatchesAfterCheck(
        previous: GlideTarget,
        current: GlideTarget,
        action: GlideStep.Action,
        didConfirm: Bool
    ) -> Bool {
        if current == previous { return true }
        guard current.pid == previous.pid,
              current.windowButton == previous.windowButton,
              current.requiresReview == previous.requiresReview else { return false }
        // Never silently drift from a routine target onto a high-impact target (e.g. Delete/Pay/Send in .direct mode).
        if !GlideStep.isHighImpact(action: action, target: previous),
           GlideStep.isHighImpact(action: action, target: current) {
            return false
        }
        switch action {
        case .click, .scroll, .drag:
            if !previous.requiresReview {
                return previous.label.isEmpty || current.label == previous.label
            }
            return didConfirm && previous.windowButton != .close && !previous.label.isEmpty && current.label == previous.label
        case .key(let key):
            guard !previous.requiresReview, !GlideStep.destructiveKeys.contains(key) else { return false }
            if key == .enter || key == .space {
                return current.label == previous.label
            }
            return true
        default:
            return false
        }
    }

    private func performInput(_ step: GlideStep, using runtime: GlideRuntime, clicks: GlideClickPlan? = nil) async throws -> Bool {
        // An OCR-only label must still match the frame that established its location.
        let visualRepeat = clicks != nil && clicks?.point == nil && step.action.start != nil
        let refresh = visualRepeat ? nil : runtime.refreshObservation
        let target: GlideTarget
        let windowButton: GlideWindowButton?
        try ensureNotBlocked(runtime.targetBundleID?())
        do {
            if let pinned = clicks?.target {
                target = pinned
            } else {
                target = try await runtime.target(step.action)
            }
            try ensureNotBlocked(target.bundleID)
            windowButton = switch step.action {
            case .press, .click: target.windowButton
            case .key(.minimize): .minimize
            default: nil
            }
            if windowButton == .close, !GlideWindowButton.requestsClose(inference.task) {
                throw GlideError.unresolved
            }
            clicks?.target = target
            var didConfirm = false
            if Self.requiresConfirmation(mode: approvalMode, autoApproveSteps: autoApproveSteps, target: target, step: step) {
                try await confirm(step)
                didConfirm = true
                // Refresh observation after user review pause so focus dimming or caret blink does not falsely trip drift checks.
                refresh?()
            } else if speed.delay > .zero {
                try await runtime.sleep(speed.delay)
            }
            try Task.checkCancellation()
            try ensureNotBlocked(runtime.targetBundleID?())
            let canRetryRead = clicks?.target != nil || !target.requiresReview
            var current = try await readWindow(retries: canRetryRead ? 1 : 0, refresh: refresh) {
                try await runtime.target(step.action)
            }
            try ensureNotBlocked(current.bundleID)
            if !Self.targetMatchesAfterCheck(previous: target, current: current, action: step.action, didConfirm: didConfirm) {
                if !target.requiresReview {
                    try await runtime.sleep(.milliseconds(60))
                    refresh?()
                    current = try await runtime.target(step.action)
                    try ensureNotBlocked(current.bundleID)
                }
                guard Self.targetMatchesAfterCheck(previous: target, current: current, action: step.action, didConfirm: didConfirm) else {
                    Self.logger.notice("targetChanged stage=\(step.action.logName, privacy: .public) reason=mismatch prevPid=\(target.pid) currPid=\(current.pid) review=\(target.requiresReview ? 1 : 0)")
                    throw GlideError.changed
                }
            }
        } catch GlideError.changed where clicks == nil {
            throw StaleTarget()
        }
        try ensureNotBlocked(runtime.targetBundleID?())
        if clicks == nil { attempted.append("\(step.action.logName): \(step.message)") }
        try await runtime.perform(step.action)
        clicks?.remaining? -= 1
        try Task.checkCancellation()
        // A closed or minimized window can no longer pass the next capture checks.
        if clicks == nil, let windowButton, let confirmed = runtime.windowActionConfirmed {
            for _ in 0..<12 {
                try await runtime.sleep(.milliseconds(50))
                try Task.checkCancellation()
                if confirmed(windowButton) { return true }
            }
            throw GlideError.unresolved
        }
        refresh?()
        return false
    }
}
