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
        let attributes = try? FileManager.default.attributesOfItem(atPath: root.appendingPathComponent(filename).path)
        return attributes?[.type] as? FileAttributeType == .typeRegular && attributes?[.size] as? Int64 == bytes
    }

    static func install(progress: @MainActor @Sendable (Int) -> Void) async throws {
        guard let executable else { throw GlideError.model }
        let worker = try GlideInferenceWorker(executable: executable, root: root, command: "install")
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
    static let initialSeconds = 30
    static let maximumSeconds = 300
    private(set) var seconds = initialSeconds

    mutating func didReuseAfterUnload() {
        seconds = min(seconds * 2, Self.maximumSeconds)
    }
}

@MainActor
private final class GlideInferenceContext {
    var observation: GlideObservation?
    var pendingHistory = ""
    var done: [String] = []
}

@MainActor
extension GlideRuntime {
    static func gemma(screen: GlideScreen, accessibility: GlideAccessibility) -> Self {
        let context = GlideInferenceContext()
        return Self(
            capture: { try await screen.capture(waitForChange: false) },
            captureObservation: { waitForChange in
                let observation = try await screen.captureObservation(waitForChange: waitForChange, accessibility: accessibility)
                context.observation = observation
                return observation
            },
            plan: { messages in
                guard let observation = context.observation,
                      let task = messages.last(where: {
                          $0.role == .user && !$0.content.hasPrefix("Check the new screen")
                      })?.content.components(separatedBy: "\n\n<AX snapshot>").first else {
                    throw GlideError.unresolved
                }
                let response = try await GlideInference.shared.plan(task: task, done: context.done, observation: observation)
                context.pendingHistory = response.history
                guard let step = response.step else { throw GlideError.unresolved }
                return step
            },
            target: { action in try screen.target(for: action, accessibility: accessibility) },
            perform: { action in
                try await screen.perform(action, accessibility: accessibility)
                if !context.pendingHistory.isEmpty {
                    context.done.append(context.pendingHistory)
                    context.pendingHistory = ""
                }
            },
            refreshObservation: { screen.refreshObservation() },
            finish: { screen.stop() }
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

    nonisolated static func warmUp() {
        Task.detached { await shared.prepare() }
    }

    nonisolated static func shutDown(resetBackoff: Bool = true) {
        Task.detached { await shared.stop(resetBackoff: resetBackoff) }
    }

    func prepare() {
        guard let executable = GlideGemma.executable else { return }
        if worker == nil {
            worker = try? GlideInferenceWorker(executable: executable, root: GlideGemma.root, command: "serve")
            unloaded = false
        }
        scheduleUnload()
    }

    func stop(resetBackoff: Bool = false) {
        idle?.cancel()
        idle = nil
        worker?.stop()
        worker = nil
        unloaded = false
        if resetBackoff { idleBackoff = GlideInferenceIdleBackoff() }
    }

    private func scheduleUnload() {
        idle?.cancel()
        guard let worker else { return }
        let seconds = idleBackoff.seconds
        idle = Task { [weak self, worker] in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            await self?.unloadIfIdle(worker)
        }
    }

    private func unloadIfIdle(_ worker: GlideInferenceWorker) {
        guard self.worker === worker else { return }
        worker.stop()
        self.worker = nil
        idle = nil
        unloaded = true
    }

    func plan(task: String, done: [String], observation: GlideObservation) async throws -> GlideInferenceReply {
        guard let executable = GlideGemma.executable else { throw GlideError.model }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let image = directory.appendingPathComponent("window.jpg")
        try observation.jpeg.write(to: image)
        let request = GlideInferenceRequest(
            task: task, app: observation.appName, bundleID: observation.bundleID,
            elements: observation.elements, image: image, done: done
        )
        return try await exchange(request, executable: executable, root: GlideGemma.root)
    }

    func exchange(_ request: GlideInferenceRequest, executable: URL, root: URL, timeout: Duration = .seconds(120)) async throws -> GlideInferenceReply {
        try Task.checkCancellation()
        // Only a worker waiting for the next turn may be reused. A cancelled request can still have a reply in its pipe.
        if idle == nil || worker?.process.isRunning != true {
            let wasUnloaded = unloaded
            stop()
            if wasUnloaded { idleBackoff.didReuseAfterUnload() }
            worker = try GlideInferenceWorker(executable: executable, root: root, command: "serve")
            unloaded = false
        }
        idle?.cancel()
        idle = nil
        guard let worker else { throw GlideError.model }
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
            scheduleUnload()
            return reply
        } catch {
            if self.worker === worker { stop() }
            try Task.checkCancellation()
            throw GlideError.inference
        }
    }
}
