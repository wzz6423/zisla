import Foundation
import ZislaCore

extension GlideGemma {
    static let reference = AIModelConfigurationReference.local(UUID(uuidString: "9CF581B1-E5D2-45EC-90B2-278C95D36D8B")!)

    static var root: URL {
        LegacyAppDataMigration.applicationSupport.appending(path: "Glider/models", directoryHint: .isDirectory)
    }

    static var executable: URL? {
        #if arch(arm64)
            if #available(macOS 27.0, *),
               let url = Bundle.main.url(forAuxiliaryExecutable: "GliderInference"),
               FileManager.default.isExecutableFile(atPath: url.path) { return url }
        #endif
        return nil
    }

    static var isInstalled: Bool {
        isInstalled(in: root)
    }

    static func install(updating: Bool = false, progress: @MainActor @Sendable (Int) -> Void) async throws {
        guard let executable else { throw GlideError.model }
        let worker = try GlideInferenceWorker(executable: executable, root: root, command: updating ? "update" : "install")
        defer { worker.stop() }
        try await withTaskCancellationHandler {
            for try await line in worker.output.bytes.lines {
                try Task.checkCancellation()
                guard let percent = Int(line), (0...100).contains(percent) else { throw GlideError.model }
                if percent == 100, isInstalled { return }
                await progress(percent)
            }
            throw GlideError.model
        } onCancel: { worker.stop() }
    }
}

struct GlideInferenceIdleBackoff: Equatable, Sendable {
    static let initialSeconds = 120
    static let maximumSeconds = 300
    private(set) var seconds = initialSeconds

    mutating func didReuseAfterUnload() {
        seconds = min(seconds * 2, Self.maximumSeconds)
    }
}

struct GlideSearchEntry {
    let target: GlideTarget
    let text: String

    func matches(_ current: GlideTarget, value: String?) -> Bool {
        current.pid == target.pid && current.identity == target.identity && value == text
    }
}

@MainActor
final class GlideInferenceContext {
    var task = ""
    var selection: GlideSelection?
    var observation: GlideObservation?
    var pendingHistory = ""
    var done: [String] = []
    var searchOrigin: CGPoint?
    var screenUnchanged = false
    var playbackStillPaused = false
    private var lastEntry: GlideSearchEntry?
    private var resultWaits = 0
    private(set) var replacement: GlideSearchEntry?

    func nextStep(_ reply: GlideInferenceReply) throws -> String {
        replacement = nil
        pendingHistory = ""
        // A live search can repaint the input well before its first result arrives.
        if lastEntry != nil, resultWaits < 2,
           reply.step == nil || reply.replacingQuery != nil || reply.history.hasPrefix("scroll ") {
            resultWaits += 1
            return #"["wait","…",false]"#
        }
        guard let step = reply.step else { throw GlideError.unresolved }
        if let query = reply.replacingQuery {
            guard let lastEntry, lastEntry.text == query else { throw GlideError.changed }
            replacement = lastEntry
        }
        pendingHistory = reply.history
        return step
    }

    func didPerform(_ action: GlideStep.Action, target: GlideTarget) {
        guard !pendingHistory.isEmpty else { return }
        if GlideInferenceRequest.isSearchTriggerClick(pendingHistory) {
            searchOrigin = action.start
        }
        switch action {
        case .fill(_, let text), .type(let text):
            lastEntry = GlideSearchEntry(target: target, text: text)
        default:
            lastEntry = nil
        }
        resultWaits = 0
        replacement = nil
        done.append(pendingHistory)
        pendingHistory = ""
    }
}

@MainActor
extension GlideRuntime {
    static func gemma(screen: GlideScreen, accessibility: GlideAccessibility, context: GlideInferenceContext) -> Self {
        Self(
            capture: { try await screen.capture(waitForChange: false) },
            captureObservation: { waitForChange in
                let observation = try await screen.captureObservation(waitForChange: waitForChange, accessibility: accessibility)
                context.observation = observation
                return observation
            },
            captureAnnotatedObservation: { waitForChange, selectionRect, pointerMarker in
                let observation = try await screen.captureObservation(
                    waitForChange: waitForChange,
                    accessibility: accessibility,
                    selectionRect: selectionRect,
                    pointerMarker: pointerMarker
                )
                context.observation = observation
                return observation
            },
            plan: { _ in
                guard let observation = context.observation else { throw GlideError.unresolved }
                let response = try await GlideInference.shared.plan(
                    task: context.task,
                    done: context.done,
                    observation: observation,
                    searchOrigin: context.searchOrigin,
                    screenUnchanged: context.screenUnchanged,
                    selectedRect: context.selection?.targetRect,
                    selectedLabel: context.selection?.label,
                    playbackStillPaused: context.playbackStillPaused
                )
                return try context.nextStep(response)
            },
            target: { action in try await screen.target(for: action, accessibility: accessibility) },
            perform: { action in
                let target = try await screen.perform(action, accessibility: accessibility, replacing: context.replacement)
                context.didPerform(action, target: target)
            },
            refreshObservation: { screen.refreshObservation() },
            windowActionConfirmed: { screen.windowActionConfirmed($0) },
            targetBundleID: { screen.targetBundleID },
            finish: {
                context.observation = nil
                screen.stop()
            }
        )
    }
}

private final class GlideInferenceWorker: Sendable {
    let process = Process()
    let input: FileHandle
    let output: FileHandle

    init(executable: URL, root: URL, command: String) throws {
        let stdin = Pipe()
        let stdout = Pipe()
        input = stdin.fileHandleForWriting
        output = stdout.fileHandleForReading
        _ = fcntl(input.fileDescriptor, F_SETNOSIGPIPE, 1)
        process.executableURL = executable
        process.arguments = [command, root.path]
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let proxy = GlideNetworkConfiguration.current
        process.environment = ProcessInfo.processInfo.environment.merging([
            "GLIDER_PROXY_URL": proxy.url,
            "GLIDER_PROXY_ENABLED": proxy.enabled ? "1" : "0",
        ]) { _, new in new }
        try process.run()
    }

    func stop() {
        if process.isRunning { process.terminate() }
    }
}

actor GlideInference {
    static let shared = GlideInference()
    private var worker: GlideInferenceWorker?
    private var idle: Task<Void, Never>?
    private var idleBackoff = GlideInferenceIdleBackoff()
    private var unloaded = false
    private var workerWarmed = false
    private var activeMode: GlideInferenceRequest.Mode?
    private var predictWaiters: [UUID: CheckedContinuation<Void, Never>] = [:]
    private let idleDurationOverride: Duration?

    init(idleDuration: Duration? = nil) {
        self.idleDurationOverride = idleDuration
    }

    nonisolated static func warmUp() {
        Task.detached { await shared.prepare() }
    }

    nonisolated static func shutDown(resetBackoff: Bool = true) {
        Task.detached { await shared.stop(resetBackoff: resetBackoff) }
    }

    func prepare(executable: URL? = GlideGemma.executable, root: URL = GlideGemma.root) {
        guard activeMode == nil, let executable else { return }
        if worker == nil || worker?.process.isRunning != true {
            worker = try? GlideInferenceWorker(executable: executable, root: root, command: "serve")
            unloaded = false
            workerWarmed = false
        }
        scheduleUnload()
    }

    func stop(resetBackoff: Bool = false) {
        idle?.cancel()
        idle = nil
        worker?.stop()
        worker = nil
        unloaded = false
        workerWarmed = false
        activeMode = nil
        resumePredictWaiters()
        if resetBackoff { idleBackoff = GlideInferenceIdleBackoff() }
    }

    private func cancelPredictWaiter(_ id: UUID) {
        predictWaiters.removeValue(forKey: id)?.resume()
    }

    private func resumePredictWaiters() {
        let pending = Array(predictWaiters.values)
        predictWaiters.removeAll()
        for waiter in pending { waiter.resume() }
    }

    private func waitForInFlightPredict() async throws {
        guard activeMode == .predict else { return }
        let id = UUID()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                guard activeMode == .predict, !Task.isCancelled else {
                    continuation.resume()
                    return
                }
                predictWaiters[id] = continuation
            }
        } onCancel: {
            Task { [weak self] in
                await self?.cancelPredictWaiter(id)
            }
        }
        try Task.checkCancellation()
    }

    private func scheduleUnload() {
        idle?.cancel()
        guard let worker else { return }
        let delay = idleDurationOverride ?? .seconds(idleBackoff.seconds)
        idle = Task { [weak self, worker] in
            do { try await Task.sleep(for: delay) } catch { return }
            await self?.unloadIfIdle(worker)
        }
    }

    private func unloadIfIdle(_ worker: GlideInferenceWorker) {
        guard self.worker === worker, activeMode == nil else { return }
        worker.stop()
        self.worker = nil
        idle = nil
        unloaded = true
    }

    func predictNextAction(
        app: String,
        bundleID: String,
        elements: [GlideInferenceRequest.Element],
        recentCommands: [String],
        languageCode: String
    ) async -> String? {
        guard let executable = GlideGemma.executable else { return nil }
        guard idle != nil, activeMode == nil, let worker, worker.process.isRunning else { return nil }
        let request = GlideInferenceRequest(
            task: "",
            app: app,
            bundleID: bundleID,
            elements: Array(elements.prefix(24)),
            image: nil,
            done: [],
            mode: .predict,
            languageCode: languageCode,
            recentCommands: Array(recentCommands.prefix(3))
        )
        return (try? await exchange(request, executable: executable, root: GlideGemma.root, timeout: workerWarmed ? .seconds(4) : .seconds(12)))?.prediction
    }

    func plan(task: String, done: [String], observation: GlideObservation,
              searchOrigin: CGPoint? = nil, screenUnchanged: Bool = false,
              selectedRect: CGRect? = nil, selectedLabel: String? = nil,
              playbackStillPaused: Bool = false) async throws -> GlideInferenceReply {
        guard let executable = GlideGemma.executable else { throw GlideError.model }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = directory.appendingPathComponent("window.jpg")
        try observation.jpeg.write(to: image)
        let request = GlideInferenceRequest(
            task: task, app: observation.appName, bundleID: observation.bundleID,
            elements: observation.elements, image: image, done: done, searchOrigin: searchOrigin,
            screenUnchanged: screenUnchanged ? true : nil,
            selectedRect: selectedRect,
            selectedLabel: selectedLabel,
            playbackStillPaused: playbackStillPaused ? true : nil
        )
        return try await exchange(request, executable: executable, root: GlideGemma.root)
    }

    func exchange(_ request: GlideInferenceRequest, executable: URL, root: URL, timeout: Duration = .seconds(120)) async throws -> GlideInferenceReply {
        try Task.checkCancellation()
        let requestMode = request.mode ?? .step
        if requestMode == .predict {
            // Never abort an active request for a speculative prediction turn.
            guard activeMode == nil else { throw GlideError.inference }
        } else {
            while activeMode == .predict {
                try await waitForInFlightPredict()
            }
            try Task.checkCancellation()
        }
        // Only a worker waiting for the next turn may be reused. A cancelled request can still have a reply in its pipe.
        if activeMode != nil || idle == nil || worker?.process.isRunning != true {
            let wasUnloaded = unloaded
            stop()
            if wasUnloaded { idleBackoff.didReuseAfterUnload() }
            worker = try GlideInferenceWorker(executable: executable, root: root, command: "serve")
            unloaded = false
            workerWarmed = false
        }
        idle?.cancel()
        idle = nil
        guard let worker else { throw GlideError.model }
        activeMode = requestMode
        let deadline = Task {
            try await Task.sleep(for: timeout)
            worker.stop()
        }
        defer { deadline.cancel() }
        do {
            let reply = try await withTaskCancellationHandler {
                try worker.input.write(contentsOf: JSONEncoder().encode(request) + [0x0A])
                var lines = worker.output.bytes.lines.makeAsyncIterator()
                guard let line = try await lines.next(), line.utf8.count <= 32_768 else { throw GlideError.inference }
                return try JSONDecoder().decode(GlideInferenceReply.self, from: Data(line.utf8))
            } onCancel: { worker.stop() }
            try Task.checkCancellation()
            guard self.worker === worker else { throw CancellationError() }
            workerWarmed = true
            activeMode = nil
            scheduleUnload()
            resumePredictWaiters()
            return reply
        } catch {
            if self.worker === worker {
                stop()
            } else if self.worker == nil {
                activeMode = nil
                resumePredictWaiters()
            }
            try Task.checkCancellation()
            throw GlideError.inference
        }
    }
}
