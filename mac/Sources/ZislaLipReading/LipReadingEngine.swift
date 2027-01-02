import CLipReadingORT
import Foundation
import LipflowKit

public enum LipReadingError: LocalizedError, Equatable, Sendable {
    case loadFailed(String)
    case inferenceFailed(String)
    case invalidVocabulary
    case invalidFrameCount(Int)

    public var errorDescription: String? {
        switch self {
        case let .loadFailed(message):
            "Failed to load lip reading model: \(message)"
        case let .inferenceFailed(message):
            "Lip reading inference failed: \(message)"
        case .invalidVocabulary:
            "Invalid lip reading vocabulary file."
        case let .invalidFrameCount(count):
            "Lip reading requires 10 to 500 frames, got \(count)."
        }
    }
}

public protocol LipReadingInferenceSession: Sendable {
    func recognize(crops: [UInt8]) throws -> String
    func recognize(crops: [UInt8], runID: UInt64) throws -> String
    func cancelCurrentInference()
    func cancelInference(runID: UInt64)
    func unload()
}

public extension LipReadingInferenceSession {
    func recognize(crops: [UInt8], runID _: UInt64) throws -> String {
        try recognize(crops: crops)
    }

    func cancelCurrentInference() {}

    func cancelInference(runID _: UInt64) {
        cancelCurrentInference()
    }
}

public final class LipReadingONNXSession: LipReadingInferenceSession, @unchecked Sendable {
    public static let expectedVocabularySize = 5049
    public static let minimumFrames = 10
    public static let maximumFrames = 500

    private let stateLock = NSLock()
    private let runLock = NSLock()
    private var handle: UnsafeMutableRawPointer?
    private var isUnloading = false
    private var activeRunID: UInt64 = 0
    private var nextRunID: UInt64 = 0
    private let tokens: Tokens

    public static func recommendedIntraThreads() -> Int32 {
        var perfCores: Int32 = 0
        var size = MemoryLayout<Int32>.size
        if sysctlbyname("hw.perflevel0.physicalcpu", &perfCores, &size, nil, 0) == 0, perfCores > 0 {
            return min(max(perfCores, 2), 6)
        }
        return Int32(min(max(ProcessInfo.processInfo.activeProcessorCount / 2, 2), 6))
    }

    public static func decodeTokenIDs(_ ids: [Int32], tokens: Tokens) -> String {
        let collapsed = CTCGreedy.collapse(ids.map(Int.init), blank: tokens.blank)
        let filtered = collapsed.filter { id in
            id != tokens.eos && id >= 0 && id < tokens.count && tokens.list[id] != "<unk>"
        }
        return tokens.text(for: filtered)
    }

    public init(
        dylibURL: URL,
        modelURL: URL,
        tokensURL: URL,
        language: LipReadingLanguage = .english,
        intraThreads: Int32 = LipReadingONNXSession.recommendedIntraThreads()
    ) throws {
        switch language {
        case .english:
            let list = try JSONDecoder().decode([String].self, from: Data(contentsOf: tokensURL))
            guard list.count == Self.expectedVocabularySize else { throw LipReadingError.invalidVocabulary }
            tokens = Tokens(list)
        case .mandarin:
            let units = try Tokens(contentsOf: tokensURL)
            guard units.count == 4468, units.list.first == "<unk>" else { throw LipReadingError.invalidVocabulary }
            tokens = Tokens(["<blank>"] + units.list + ["<eos>"])
        }

        var errorBuffer = [CChar](repeating: 0, count: 512)
        let loaded = dylibURL.path.withCString { dylibPath in
            modelURL.path.withCString { modelPath in
                zisla_lip_ort_load(dylibPath, modelPath, intraThreads, &errorBuffer, errorBuffer.count)
            }
        }
        guard let loaded else {
            let bytes = errorBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let message = String(decoding: bytes, as: UTF8.self)
            throw LipReadingError.loadFailed(message)
        }
        handle = loaded
    }

    deinit {
        unload()
    }

    private func allocateRunID() -> UInt64 {
        stateLock.withLock {
            nextRunID &+= 1
            if nextRunID == 0 { nextRunID = 1 }
            return nextRunID
        }
    }

    public func cancelCurrentInference() {
        stateLock.withLock {
            guard let handle, activeRunID != 0 else { return }
            zisla_lip_ort_cancel(handle, activeRunID)
        }
    }

    public func cancelInference(runID: UInt64) {
        stateLock.withLock {
            guard let handle else { return }
            zisla_lip_ort_cancel(handle, runID)
        }
    }

    public func recognize(crops: [UInt8]) throws -> String {
        try recognize(crops: crops, runID: allocateRunID())
    }

    public func recognize(crops: [UInt8], runID: UInt64) throws -> String {
        let frameStride = MouthCrops.crop * MouthCrops.crop
        let frameCount = crops.count / frameStride
        guard (Self.minimumFrames...Self.maximumFrames).contains(frameCount),
              crops.count == frameCount * frameStride else {
            throw LipReadingError.invalidFrameCount(frameCount)
        }
        let video = Normalize.frames(crops, count: frameCount)
        var tokenIDs = [Int32](repeating: 0, count: frameCount)
        var errorBuffer = [CChar](repeating: 0, count: 512)

        let status: Int32 = runLock.withLock {
            let activeHandle: UnsafeMutableRawPointer? = stateLock.withLock {
                guard !isUnloading, let handle else { return nil }
                activeRunID = runID
                return handle
            }
            guard let activeHandle else { return -100 }
            defer {
                stateLock.withLock {
                    if activeRunID == runID {
                        activeRunID = 0
                    }
                }
            }
            return video.withUnsafeBufferPointer { videoPointer in
                tokenIDs.withUnsafeMutableBufferPointer { idsPointer in
                    zisla_lip_ort_run(
                        activeHandle,
                        runID,
                        videoPointer.baseAddress,
                        Int64(frameCount),
                        idsPointer.baseAddress,
                        Int64(tokens.count),
                        &errorBuffer,
                        errorBuffer.count
                    )
                }
            }
        }
        guard status == 0 else {
            let bytes = errorBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
            let message = String(decoding: bytes, as: UTF8.self)
            throw LipReadingError.inferenceFailed(message.isEmpty ? "status \(status)" : message)
        }
        return Self.decodeTokenIDs(tokenIDs, tokens: tokens)
    }

    public func unload() {
        stateLock.withLock {
            isUnloading = true
            if let handle, activeRunID != 0 {
                zisla_lip_ort_cancel(handle, activeRunID)
            }
        }
        let takenHandle: UnsafeMutableRawPointer? = runLock.withLock {
            stateLock.withLock {
                let current = handle
                handle = nil
                activeRunID = 0
                return current
            }
        }
        if let takenHandle {
            zisla_lip_ort_unload(takenHandle)
        }
    }
}

public actor LipReadingModelLifecycle {
    public static let initialIdleUnloadDelay: TimeInterval = 30
    public static let reuseBackoffWindow: TimeInterval = 30
    public static let maximumIdleUnloadDelay: TimeInterval = 300

    public typealias SessionFactory = @Sendable () throws -> any LipReadingInferenceSession
    public typealias Clock = @Sendable () -> Date
    public typealias Sleeper = @Sendable (TimeInterval) async throws -> Void
    public typealias StateObserver = @Sendable (Bool, TimeInterval) -> Void

    private let sessionFactory: SessionFactory
    private let initialDelay: TimeInterval
    private let reuseWindow: TimeInterval
    private let maximumDelay: TimeInterval
    private let now: Clock
    private let sleep: Sleeper
    private let onStateChange: StateObserver?

    private var session: (any LipReadingInferenceSession)?
    private var loadingTask: (generation: UInt64, task: Task<any LipReadingInferenceSession, Error>)?
    private var unloadTask: Task<Void, Never>?
    private var activeOperations = 0
    private var currentIdleUnloadDelay: TimeInterval
    private var lastReleasedAt: Date?
    private var loadGeneration: UInt64 = 0
    private var unloadGeneration: UInt64 = 0
    private var nextRunID: UInt64 = 0
    #if DEBUG
        private var beforeReturningRecognitionResultForTesting: (@Sendable () async -> Void)?
    #endif

    deinit {
        unloadTask?.cancel()
        loadingTask?.task.cancel()
    }

    public init(
        initialDelay: TimeInterval = LipReadingModelLifecycle.initialIdleUnloadDelay,
        reuseWindow: TimeInterval = LipReadingModelLifecycle.reuseBackoffWindow,
        maximumDelay: TimeInterval = LipReadingModelLifecycle.maximumIdleUnloadDelay,
        now: @escaping Clock = { Date() },
        sleep: @escaping Sleeper = { seconds in
            try await Task.sleep(for: .seconds(seconds))
        },
        onStateChange: StateObserver? = nil,
        sessionFactory: @escaping SessionFactory
    ) {
        self.sessionFactory = sessionFactory
        self.initialDelay = initialDelay
        self.reuseWindow = reuseWindow
        self.maximumDelay = maximumDelay
        self.now = now
        self.sleep = sleep
        self.onStateChange = onStateChange
        currentIdleUnloadDelay = initialDelay
    }

    public var isLoaded: Bool {
        session != nil
    }

    public var idleUnloadDelay: TimeInterval {
        currentIdleUnloadDelay
    }

    public func warmUp() async throws {
        cancelScheduledUnload()
        _ = try await ensureSession()
        if activeOperations == 0 {
            scheduleIdleUnload()
        }
    }

    public func recognize(crops: [UInt8]) async throws -> String {
        cancelScheduledUnload()
        let startedAt = now()
        let wasLoaded = session != nil
        activeOperations += 1
        var acquiredSession = false
        defer {
            activeOperations = max(0, activeOperations - 1)
            if acquiredSession {
                lastReleasedAt = now()
            }
            if activeOperations == 0, session != nil {
                scheduleIdleUnload()
            }
        }
        let activeSession = try await ensureSession()
        acquiredSession = true
        try Task.checkCancellation()
        updateDelayForUse(at: startedAt, wasLoaded: wasLoaded)
        let runID = allocateRunID()
        let runState = RecognitionRunState()
        #if DEBUG
            let beforeReturn = beforeReturningRecognitionResultForTesting
        #endif
        let recognitionTask = Task.detached(priority: .userInitiated) {
            let result: String
            do {
                result = try activeSession.recognize(crops: crops, runID: runID)
            } catch {
                runState.markCompleted()
                throw error
            }
            // Mark completed before returning so late cancellation cannot target this or a later run.
            runState.markCompleted()
            #if DEBUG
                if let beforeReturn {
                    await beforeReturn()
                }
            #endif
            return result
        }
        return try await withTaskCancellationHandler {
            try await recognitionTask.value
        } onCancel: {
            guard runState.shouldCancel() else { return }
            recognitionTask.cancel()
            activeSession.cancelInference(runID: runID)
        }
    }

    #if DEBUG
        func setBeforeReturningRecognitionResultForTesting(_ hook: (@Sendable () async -> Void)?) {
            beforeReturningRecognitionResultForTesting = hook
        }
    #endif

    private func allocateRunID() -> UInt64 {
        nextRunID &+= 1
        if nextRunID == 0 { nextRunID = 1 }
        return nextRunID
    }

    public func unloadNow() async {
        cancelScheduledUnload()
        loadGeneration &+= 1
        loadingTask?.task.cancel()
        loadingTask = nil
        let oldSession = session
        session = nil
        currentIdleUnloadDelay = initialDelay
        lastReleasedAt = nil
        notifyState()
        if let oldSession {
            await Self.unloadOffActor(oldSession)
        }
    }

    private func updateDelayForUse(at timestamp: Date, wasLoaded: Bool) {
        guard let previousRelease = lastReleasedAt else {
            currentIdleUnloadDelay = initialDelay
            return
        }
        let elapsed = timestamp.timeIntervalSince(previousRelease)
        // Double retention only when reused before unloading or within the reuse window.
        if wasLoaded || (elapsed >= 0 && elapsed <= reuseWindow) {
            currentIdleUnloadDelay = min(maximumDelay, currentIdleUnloadDelay * 2)
        } else {
            currentIdleUnloadDelay = initialDelay
        }
        notifyState()
    }

    private func ensureSession() async throws -> any LipReadingInferenceSession {
        if let session {
            return session
        }
        if let loadingTask {
            return try await Self.awaitLoad(loadingTask.task)
        }
        try Task.checkCancellation()
        let generation = loadGeneration
        let factory = sessionFactory
        let task = Task.detached(priority: .userInitiated) { [weak self] () throws -> any LipReadingInferenceSession in
            let created: any LipReadingInferenceSession
            do {
                created = try factory()
            } catch {
                await self?.failLoad(generation: generation)
                throw error
            }
            guard let self else {
                await Self.unloadOffActor(created)
                throw CancellationError()
            }
            return try await self.finishLoad(created, generation: generation)
        }
        loadingTask = (generation, task)
        return try await Self.awaitLoad(task)
    }

    private func finishLoad(
        _ created: any LipReadingInferenceSession,
        generation: UInt64
    ) async throws -> any LipReadingInferenceSession {
        if loadingTask?.generation == generation {
            loadingTask = nil
        }
        guard generation == loadGeneration else {
            await Self.unloadOffActor(created)
            throw CancellationError()
        }
        session = created
        notifyState()
        // A sole caller cancelled while loading never reaches its post-load scheduleIdleUnload().
        if activeOperations == 0 {
            scheduleIdleUnload()
        }
        return created
    }

    private static func unloadOffActor(_ session: any LipReadingInferenceSession) async {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                session.unload()
                continuation.resume()
            }
        }
    }

    private func failLoad(generation: UInt64) {
        if loadingTask?.generation == generation {
            loadingTask = nil
        }
    }

    private static func awaitLoad(
        _ task: Task<any LipReadingInferenceSession, Error>
    ) async throws -> any LipReadingInferenceSession {
        let waiter = LoadWaiter()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard waiter.attach(continuation) else { return }
                Task {
                    do {
                        let value = try await task.value
                        waiter.finish(.success(value))
                    } catch {
                        waiter.finish(.failure(error))
                    }
                }
            }
        } onCancel: {
            waiter.finish(.failure(CancellationError()))
        }
    }

    private func cancelScheduledUnload() {
        unloadGeneration &+= 1
        unloadTask?.cancel()
        unloadTask = nil
    }

    private func scheduleIdleUnload() {
        cancelScheduledUnload()
        let generation = unloadGeneration
        let delay = currentIdleUnloadDelay
        let sleeper = sleep
        unloadTask = Task { [weak self] in
            do {
                try await sleeper(delay)
            } catch {
                return
            }
            await self?.unloadIfIdle(generation: generation)
        }
    }

    private func unloadIfIdle(generation: UInt64) {
        guard generation == unloadGeneration, activeOperations == 0 else { return }
        unloadTask = nil
        if let session {
            session.unload()
            self.session = nil
        }
        notifyState()
    }

    private func notifyState() {
        onStateChange?(session != nil, currentIdleUnloadDelay)
    }
}

private final class RecognitionRunState: @unchecked Sendable {
    private let lock = NSLock()
    private var completed = false

    func markCompleted() {
        lock.withLock { completed = true }
    }

    func shouldCancel() -> Bool {
        lock.withLock { !completed }
    }
}

private final class LoadWaiter: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<any LipReadingInferenceSession, Error>?
    private var result: Result<any LipReadingInferenceSession, Error>?

    func attach(_ continuation: CheckedContinuation<any LipReadingInferenceSession, Error>) -> Bool {
        let pending: Result<any LipReadingInferenceSession, Error>? = lock.withLock {
            if let result {
                return result
            }
            self.continuation = continuation
            return nil
        }
        if let pending {
            continuation.resume(with: pending)
            return false
        }
        return true
    }

    func finish(_ result: Result<any LipReadingInferenceSession, Error>) {
        let active: CheckedContinuation<any LipReadingInferenceSession, Error>? = lock.withLock {
            guard self.result == nil else { return nil }
            self.result = result
            let current = continuation
            continuation = nil
            return current
        }
        active?.resume(with: result)
    }
}

public enum LipReadingFusion {
    public static func select(_ candidates: [String], visual: String) -> String {
        guard let primary = candidates.first else { return "" }
        guard candidates.count >= 2 else { return primary }
        if visual.unicodeScalars.contains(where: { $0.properties.isIdeographic }) {
            guard visual.unicodeScalars.filter({ $0.properties.isIdeographic }).count >= 2 else { return primary }
            func normalized(_ text: String) -> String {
                let simplified = text.applyingTransform(StringTransform("Traditional-Simplified"), reverse: false) ?? text
                return simplified.filter { !$0.isPunctuation && !$0.isWhitespace }
            }
            let target = normalized(visual)
            let matches = candidates.filter { normalized($0) == target }
            return matches.count == 1 ? matches[0] : primary
        }
        let visualWords = WordErrorRate.words(visual)
        guard visualWords.count >= 2 else { return primary }

        let scores = candidates.map { candidate in
            WordErrorRate.errors(hypothesis: candidate, reference: visual).errors
        }
        let primaryErrors = scores[0]
        guard let bestErrors = scores.min(),
              bestErrors < primaryErrors,
              bestErrors < visualWords.count else {
            return primary
        }
        let bestIndices = scores.indices.filter { scores[$0] == bestErrors }
        guard bestIndices.count == 1, let winnerIndex = bestIndices.first else {
            return primary
        }
        return candidates[winnerIndex]
    }
}
