import Darwin
import Foundation

struct MediaRemoteAdapterEvent: Decodable, Sendable {
    var type: String
    var diff: Bool
    var payload: MediaRemoteAdapterPayload
}

struct MediaRemoteAdapterPayload: Decodable, Sendable {
    var title: String?
    var artist: String?
    var album: String?
    var artworkData: String?
    var duration: Double?
    var elapsedTime: Double?
    var timestamp: String?
    var playing: Bool?
    var playbackRate: Double?
    var processIdentifier: pid_t?
    var bundleIdentifier: String?
    var parentApplicationBundleIdentifier: String?
    var mediaType: String?
    var isVideosApp: Bool?
    var repeatMode: Int?
    var shuffleMode: Int?
    var isInWishList: Bool?
    var isLiked: Bool?
    var supportsWishlisting: Bool?
    var supportsIsLiked: Bool?
}

@MainActor
protocol MediaRemoteAdapterControlling: AnyObject {
    var isListening: Bool { get }
    func start(
        onEvent: @escaping @MainActor (MediaRemoteAdapterEvent) -> Void,
        onTermination: @escaping @MainActor () -> Void
    ) -> Bool
    func stop()
    func run(_ arguments: [String]) -> Bool
    func fetchNowPlayingInfo(
        completion: @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void
    ) -> Bool
    func fetchNowPlayingInfo(
        bundleIdentifier: String,
        completion: @escaping @MainActor ([MediaRemoteAdapterPayload]) -> Void
    ) -> Bool
    func runSequence(
        _ commands: [[String]],
        completion: @escaping @MainActor (Bool) -> Void
    ) -> Bool
}

@MainActor
final class MediaRemoteAdapterClient: MediaRemoteAdapterControlling {
    nonisolated static let parentLifecycleEnvironmentKey = "MEDIAREMOTEADAPTER_PARENT_LIFECYCLE"
    private nonisolated static let terminationEscalationDelay: UInt64 = 1_000_000_000

    private let commandQueue = DispatchQueue(label: "dev.wzz.zisla.media-command")
    private let commandLifecycle = CommandLifecycleState()
    private let makeCommandProcess: (@Sendable ([String]) -> Process?)?
    private let commandTimeout: TimeInterval
    private var listener: Process?
    private var listenerPipe: Pipe?
    private var listenerLifecyclePipe: Pipe?
    private var listenerStreamContinuation: AsyncStream<Data>.Continuation?
    private var listenerStreamTask: Task<Void, Never>?
    private var listenerToken: UUID?

    init(
        makeCommandProcess: (@Sendable ([String]) -> Process?)? = nil,
        commandTimeout: TimeInterval = 15
    ) {
        self.makeCommandProcess = makeCommandProcess
        self.commandTimeout = commandTimeout
    }

    var isListening: Bool {
        listener?.isRunning == true
    }

    func start(
        onEvent: @escaping @MainActor (MediaRemoteAdapterEvent) -> Void,
        onTermination: @escaping @MainActor () -> Void
    ) -> Bool {
        if isListening { return true }
        guard let resources = MediaRemoteAdapterResources.locate() else { return false }

        let token = UUID()
        let pipe = Pipe()
        let lifecyclePipe = Pipe()
        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        let streamTask = Self.startStreamConsumer(stream: stream) { [weak self, token] event in
            guard let self, self.listenerToken == token else { return }
            onEvent(event)
        }
        let process = Self.configuredProcess(
            resources: resources,
            arguments: Self.streamArguments()
        )
        process.standardOutput = pipe
        process.standardInput = lifecyclePipe
        process.environment = Self.parentLifecycleEnvironment()
        process.terminationHandler = { [weak self] _ in
            pipe.fileHandleForReading.readabilityHandler = nil
            continuation.finish()
            Self.closePipe(lifecyclePipe)
            Task { @MainActor [weak self, token] in
                guard let self, self.listenerToken == token else { return }
                self.listener = nil
                self.listenerPipe = nil
                self.listenerLifecyclePipe = nil
                self.listenerStreamContinuation = nil
                self.listenerStreamTask = nil
                self.listenerToken = nil
                onTermination()
            }
        }
        pipe.fileHandleForReading.readabilityHandler = { handle in
            let data = handle.availableData
            guard !data.isEmpty else {
                handle.readabilityHandler = nil
                continuation.finish()
                return
            }
            continuation.yield(data)
        }

        do {
            try process.run()
            listener = process
            listenerPipe = pipe
            listenerLifecyclePipe = lifecyclePipe
            listenerStreamContinuation = continuation
            listenerStreamTask = streamTask
            listenerToken = token
            return true
        } catch {
            pipe.fileHandleForReading.readabilityHandler = nil
            continuation.finish()
            streamTask.cancel()
            Self.closePipe(lifecyclePipe)
            return false
        }
    }

    func stop() {
        let listenerProcess = self.listener
        let lifecyclePipe = self.listenerLifecyclePipe
        let streamContinuation = self.listenerStreamContinuation
        let streamTask = self.listenerStreamTask
        listenerToken = nil
        listenerPipe?.fileHandleForReading.readabilityHandler = nil
        streamContinuation?.finish()
        streamTask?.cancel()
        Self.closePipe(lifecyclePipe)
        if let listenerProcess, listenerProcess.isRunning {
            Self.terminate(listenerProcess)
        }
        self.listener = nil
        listenerPipe = nil
        self.listenerLifecyclePipe = nil
        self.listenerStreamContinuation = nil
        self.listenerStreamTask = nil

        for process in commandLifecycle.incrementGenerationAndDrainProcesses() where process.isRunning {
            Self.terminate(process)
        }
    }

    nonisolated static func startStreamConsumer(
        stream: AsyncStream<Data>,
        onEvent: @escaping @MainActor (MediaRemoteAdapterEvent) -> Void
    ) -> Task<Void, Never> {
        Task.detached(priority: .userInitiated) {
            var decoder = MediaRemoteAdapterStreamDecoder()
            for await chunk in stream {
                if Task.isCancelled { break }
                let events = decoder.append(chunk)
                guard !events.isEmpty else { continue }
                // Await main-actor delivery per chunk so rapid state flips stay FIFO.
                await MainActor.run {
                    guard !Task.isCancelled else { return }
                    for event in events {
                        onEvent(event)
                    }
                }
            }
        }
    }

    func run(_ arguments: [String]) -> Bool {
        let generation = commandLifecycle.currentGeneration()
        let process: Process
        if let makeCommandProcess {
            guard let custom = makeCommandProcess(arguments) else { return false }
            process = custom
        } else {
            guard let resources = MediaRemoteAdapterResources.locate() else { return false }
            process = Self.configuredProcess(resources: resources, arguments: arguments)
        }
        let token = UUID()
        process.standardOutput = FileHandle.nullDevice
        process.terminationHandler = { [commandLifecycle] _ in
            commandLifecycle.unregister(token)
        }
        guard commandLifecycle.register(process, for: token, expectedGeneration: generation) else {
            return false
        }
        do {
            try process.run()
            if !commandLifecycle.isCurrent(generation) {
                Self.terminate(process)
                commandLifecycle.unregister(token)
                return false
            }
            return true
        } catch {
            commandLifecycle.unregister(token)
            return false
        }
    }

    func fetchNowPlayingInfo(
        completion: @escaping @MainActor (MediaRemoteAdapterPayload?) -> Void
    ) -> Bool {
        guard let resources = MediaRemoteAdapterResources.locate() else { return false }
        let generation = commandLifecycle.currentGeneration()
        let commandLifecycle = self.commandLifecycle
        commandQueue.async {
            guard commandLifecycle.isCurrent(generation) else {
                Task { @MainActor in completion(nil) }
                return
            }
            let output = try? AIAgentProcessRunner.runSynchronously(
                executableURL: URL(fileURLWithPath: "/usr/bin/perl"),
                arguments: [resources.scriptURL.path, resources.frameworkURL.path, "get"],
                standardInput: Data(),
                workingDirectoryURL: URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
                timeout: 15,
                maximumOutputBytes: 16 * 1_024 * 1_024,
                maximumErrorBytes: 64 * 1_024
            )
            let payload = output.flatMap {
                !$0.didTimeout && $0.status == 0
                    ? Self.decodeNowPlayingInfo($0.standardOutput)
                    : nil
            }
            Task { @MainActor in completion(payload) }
        }
        return true
    }

    func fetchNowPlayingInfo(
        bundleIdentifier: String,
        completion: @escaping @MainActor ([MediaRemoteAdapterPayload]) -> Void
    ) -> Bool {
        guard let arguments = Self.bundleNowPlayingArguments(bundleIdentifier: bundleIdentifier),
              let resources = MediaRemoteAdapterResources.locate() else { return false }
        commandQueue.async {
            let output = try? AIAgentProcessRunner.runSynchronously(
                executableURL: URL(fileURLWithPath: "/usr/bin/perl"),
                arguments: [resources.scriptURL.path, resources.frameworkURL.path] + arguments,
                standardInput: Data(),
                workingDirectoryURL: URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
                timeout: 15,
                maximumOutputBytes: 16 * 1_024 * 1_024,
                maximumErrorBytes: 64 * 1_024
            )
            let payloads = output.map {
                !$0.didTimeout && $0.status == 0
                    ? Self.decodeNowPlayingInfoList($0.standardOutput)
                    : []
            } ?? []
            Task { @MainActor in completion(payloads) }
        }
        return true
    }

    func runSequence(
        _ commands: [[String]],
        completion: @escaping @MainActor (Bool) -> Void
    ) -> Bool {
        guard !commands.isEmpty else { return false }
        let buildProcess: @Sendable ([String]) -> Process?
        if let makeCommandProcess {
            buildProcess = makeCommandProcess
        } else {
            guard let resources = MediaRemoteAdapterResources.locate() else { return false }
            buildProcess = { arguments in
                Self.configuredProcess(resources: resources, arguments: arguments)
            }
        }
        let generation = commandLifecycle.currentGeneration()
        let commandLifecycle = self.commandLifecycle
        let commandTimeout = self.commandTimeout
        commandQueue.async {
            var succeeded = true
            for arguments in commands {
                guard commandLifecycle.isCurrent(generation),
                      let process = buildProcess(arguments)
                else {
                    succeeded = false
                    break
                }
                process.standardOutput = FileHandle.nullDevice
                process.standardError = FileHandle.nullDevice
                process.standardInput = FileHandle.nullDevice
                let token = UUID()
                guard commandLifecycle.register(process, for: token, expectedGeneration: generation) else {
                    succeeded = false
                    break
                }
                defer { commandLifecycle.unregister(token) }
                do {
                    try process.run()
                } catch {
                    succeeded = false
                    break
                }
                if !commandLifecycle.isCurrent(generation) {
                    Self.terminate(process)
                    succeeded = false
                    break
                }
                let timedOut = LockedFlag()
                let timeoutWork = DispatchWorkItem { [weak process] in
                    guard let process, process.isRunning else { return }
                    timedOut.mark()
                    Self.terminate(process)
                }
                DispatchQueue.global(qos: .utility).asyncAfter(
                    deadline: .now() + commandTimeout,
                    execute: timeoutWork
                )
                process.waitUntilExit()
                timeoutWork.cancel()
                guard !timedOut.isMarked,
                      commandLifecycle.isCurrent(generation),
                      process.terminationReason == .exit,
                      process.terminationStatus == 0
                else {
                    succeeded = false
                    break
                }
            }
            Task { @MainActor in completion(succeeded) }
        }
        return true
    }

    nonisolated private static func configuredProcess(
        resources: MediaRemoteAdapterResources,
        arguments: [String]
    ) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/perl")
        process.arguments = [resources.scriptURL.path, resources.frameworkURL.path] + arguments
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        return process
    }

    nonisolated static func parentLifecycleEnvironment() -> [String: String] {
        var environment = ProcessInfo.processInfo.environment
        environment[parentLifecycleEnvironmentKey] = "1"
        return environment
    }

    nonisolated private static func terminate(_ process: Process) {
        guard process.isRunning else { return }
        process.terminate()
        let processIdentifier = process.processIdentifier
        Task.detached(priority: .utility) { [process] in
            try? await Task.sleep(nanoseconds: Self.terminationEscalationDelay)
            guard process.isRunning else { return }
            _ = Darwin.kill(processIdentifier, SIGKILL)
        }
    }

    private nonisolated static func closePipe(_ pipe: Pipe?) {
        guard let pipe else { return }
        try? pipe.fileHandleForWriting.close()
        try? pipe.fileHandleForReading.close()
    }

    nonisolated static func streamArguments() -> [String] {
        ["stream", "--no-diff", "--debounce=80", "--no-artwork"]
    }

    nonisolated static func bundleNowPlayingArguments(bundleIdentifier: String) -> [String]? {
        guard !bundleIdentifier.isEmpty,
              bundleIdentifier.utf8.count <= 256,
              bundleIdentifier.trimmingCharacters(in: .whitespacesAndNewlines) == bundleIdentifier,
              !bundleIdentifier.unicodeScalars.contains(where: { $0.value < 0x20 || $0.value == 0x7F })
        else { return nil }
        return ["get", "--bundle-id=\(bundleIdentifier)"]
    }

    nonisolated static func decodeNowPlayingInfo(_ data: Data) -> MediaRemoteAdapterPayload? {
        try? JSONDecoder().decode(MediaRemoteAdapterPayload.self, from: data)
    }

    nonisolated static func decodeNowPlayingInfoList(_ data: Data) -> [MediaRemoteAdapterPayload] {
        (try? JSONDecoder().decode([MediaRemoteAdapterPayload].self, from: data)) ?? []
    }
}

private final class CommandLifecycleState: @unchecked Sendable {
    private let lock = NSLock()
    private var stopGeneration: UInt64 = 0
    private var commandProcesses: [UUID: Process] = [:]

    func currentGeneration() -> UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return stopGeneration
    }

    func isCurrent(_ generation: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopGeneration == generation
    }

    func register(_ process: Process, for token: UUID, expectedGeneration generation: UInt64) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard stopGeneration == generation else { return false }
        commandProcesses[token] = process
        return true
    }

    func unregister(_ token: UUID) {
        lock.lock()
        commandProcesses.removeValue(forKey: token)
        lock.unlock()
    }

    func incrementGenerationAndDrainProcesses() -> [Process] {
        lock.lock()
        defer { lock.unlock() }
        stopGeneration &+= 1
        let processes = Array(commandProcesses.values)
        commandProcesses.removeAll()
        return processes
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var marked = false

    var isMarked: Bool {
        lock.lock()
        defer { lock.unlock() }
        return marked
    }

    func mark() {
        lock.lock()
        marked = true
        lock.unlock()
    }
}

private struct MediaRemoteAdapterStreamDecoder {
    private var buffer = Data()

    mutating func append(_ data: Data) -> [MediaRemoteAdapterEvent] {
        buffer.append(data)
        var events: [MediaRemoteAdapterEvent] = []
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = Data(buffer[..<newline])
            buffer.removeSubrange(...newline)
            guard !line.isEmpty,
                  let event = try? JSONDecoder().decode(MediaRemoteAdapterEvent.self, from: line)
            else { continue }
            events.append(event)
        }
        return events
    }
}

private struct MediaRemoteAdapterResources: Sendable {
    var scriptURL: URL
    var frameworkURL: URL

    static func locate() -> Self? {
        let fileManager = FileManager.default
        if let scriptURL = Bundle.main.resourceURL?
            .appendingPathComponent("MediaRemoteAdapter/mediaremote-adapter.pl"),
           let frameworkURL = Bundle.main.privateFrameworksURL?
               .appendingPathComponent("MediaRemoteAdapter.framework"),
           fileManager.fileExists(atPath: scriptURL.path),
           fileManager.fileExists(atPath: frameworkURL.path) {
            return Self(scriptURL: scriptURL, frameworkURL: frameworkURL)
        }

        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let scriptURL = root.appendingPathComponent(
            "Resources/MediaRemoteAdapter/mediaremote-adapter.pl"
        )
        let frameworkURL = root.appendingPathComponent("Vendor/MediaRemoteAdapter.framework")
        guard fileManager.fileExists(atPath: scriptURL.path),
              fileManager.fileExists(atPath: frameworkURL.path) else { return nil }
        return Self(scriptURL: scriptURL, frameworkURL: frameworkURL)
    }
}
