import Darwin
import Foundation
import ZislaCore

public struct AppleShortcut: Identifiable, Hashable, Sendable {
    public let id: UUID
    public let name: String

    public init(id: UUID, name: String) {
        self.id = id
        self.name = name
    }
}

public struct AppleShortcutService: Sendable {
    static let maximumErrorBytes = 4096
    static let maximumErrorMessageLength = 200
    private static let shortcutsExecutableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
    private static let readerDrainGrace: DispatchTimeInterval = .milliseconds(250)

    enum Failure: LocalizedError, Equatable {
        case list(detail: String? = nil)
        case run(detail: String? = nil)

        var errorDescription: String? {
            let base = switch self {
            case .list: AppLocalization.text("无法读取 Apple 快捷指令")
            case .run: AppLocalization.text("无法运行 Apple 快捷指令")
            }
            guard let detail else { return base }
            return "\(base): \(detail)"
        }

        private var detail: String? {
            switch self {
            case let .list(detail), let .run(detail): detail
            }
        }
    }

    typealias Runner = @Sendable ([String], TimeInterval, Int) async throws -> AIAgentProcessOutput
    typealias PTYOpener = @Sendable () -> Result<(master: Int32, slave: Int32), POSIXError>
    typealias DescriptorCloser = @Sendable (Int32) -> Int32

    private let listRunner: Runner
    private let runRunner: Runner

    public init() {
        self.init(
            listRunner: { arguments, timeout, outputLimit in
                try await AIAgentProcessRunner.run(
                    executableURL: Self.shortcutsExecutableURL,
                    arguments: arguments,
                    standardInput: nil,
                    timeout: timeout,
                    maximumOutputBytes: outputLimit,
                    maximumErrorBytes: Self.maximumErrorBytes
                )
            },
            runRunner: { arguments, timeout, _ in
                try await Self.runWithPTY(
                    executableURL: Self.shortcutsExecutableURL,
                    arguments: arguments,
                    timeout: timeout,
                    maximumErrorBytes: Self.maximumErrorBytes
                )
            }
        )
    }

    init(runner: @escaping Runner) {
        self.init(listRunner: runner, runRunner: runner)
    }

    init(listRunner: @escaping Runner, runRunner: @escaping Runner) {
        self.listRunner = listRunner
        self.runRunner = runRunner
    }

    public func list() async throws -> [AppleShortcut] {
        let data = try await execute(
            ["list", "--show-identifiers"],
            timeout: 5,
            outputLimit: 1_048_576,
            runner: listRunner,
            makeFailure: { .list(detail: $0) }
        )
        var seen: Set<UUID> = []
        return String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline).compactMap { line in
            guard line.last == ")",
                  let delimiter = line.range(of: " (", options: .backwards),
                  let id = UUID(uuidString: String(line[delimiter.upperBound..<line.index(before: line.endIndex)]))
            else { return nil }
            let name = String(line[..<delimiter.lowerBound])
            guard !name.trimmingCharacters(in: .whitespaces).isEmpty, seen.insert(id).inserted else { return nil }
            return AppleShortcut(id: id, name: name)
        }
    }

    public func run(_ shortcut: AppleShortcut) async throws {
        _ = try await execute(
            ["run", shortcut.id.uuidString],
            timeout: 300,
            outputLimit: 0,
            runner: runRunner,
            makeFailure: { .run(detail: $0) }
        )
    }

    private func execute(
        _ arguments: [String],
        timeout: TimeInterval,
        outputLimit: Int,
        runner: Runner,
        makeFailure: (String?) -> Failure
    ) async throws -> Data {
        let output: AIAgentProcessOutput
        do {
            output = try await runner(arguments, timeout, outputLimit)
        } catch is CancellationError {
            throw CancellationError()
        } catch let failure as Failure {
            throw failure
        } catch {
            throw makeFailure(nil)
        }
        guard !output.didTimeout else { throw makeFailure(nil) }
        guard output.status == 0 else {
            throw makeFailure(Self.sanitizedErrorDetail(from: output.standardError))
        }
        return output.standardOutput
    }

    /// Runs a command with a pseudo-terminal attached to both stdin and stdout so `/usr/bin/shortcuts run`
    /// observes `isatty(0) == 1` and `isatty(1) == 1` instead of treating empty piped stdin as shortcut input.
    static func runWithPTY(
        executableURL: URL,
        arguments: [String],
        timeout: TimeInterval,
        maximumErrorBytes: Int = AppleShortcutService.maximumErrorBytes,
        openPTY: @escaping PTYOpener = defaultOpenPTY,
        closeDescriptor: @escaping DescriptorCloser = Darwin.close
    ) async throws -> AIAgentProcessOutput {
        let state = PTYProcessState()
        let process = Process()

        return try await withTaskCancellationHandler {
            try Task.checkCancellation()
            return try await withCheckedThrowingContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let result = Result {
                        try executeWithPTY(
                            process: process,
                            state: state,
                            executableURL: executableURL,
                            arguments: arguments,
                            timeout: timeout,
                            maximumErrorBytes: maximumErrorBytes,
                            openPTY: openPTY,
                            closeDescriptor: closeDescriptor
                        )
                    }
                    if state.wasCancelled() {
                        continuation.resume(throwing: CancellationError())
                    } else {
                        continuation.resume(with: result)
                    }
                }
            }
        } onCancel: {
            state.markCancelled()
            terminate(process, state: state, escalationDelay: 0.5)
        }
    }

    private static func defaultOpenPTY() -> Result<(master: Int32, slave: Int32), POSIXError> {
        var masterFD: Int32 = -1
        var slaveFD: Int32 = -1
        guard openpty(&masterFD, &slaveFD, nil, nil, nil) == 0 else {
            return .failure(POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO))
        }
        return .success((masterFD, slaveFD))
    }

    private static func executeWithPTY(
        process: Process,
        state: PTYProcessState,
        executableURL: URL,
        arguments: [String],
        timeout: TimeInterval,
        maximumErrorBytes: Int,
        openPTY: PTYOpener,
        closeDescriptor: @escaping DescriptorCloser
    ) throws -> AIAgentProcessOutput {
        let pty: (master: Int32, slave: Int32)
        switch openPTY() {
        case let .success(pair):
            pty = pair
        case let .failure(error):
            throw Failure.run(detail: "openpty failed (\(String(cString: strerror(error.code.rawValue))))")
        }

        let descriptors = PTYDescriptors(master: pty.master, slave: pty.slave, closeDescriptor: closeDescriptor)
        defer { descriptors.closeAll() }

        var errorFDs: [Int32] = [-1, -1]
        guard Darwin.pipe(&errorFDs) == 0 else {
            throw Failure.run(detail: "pipe failed (\(String(cString: strerror(errno))))")
        }
        descriptors.setErrorPipe(read: errorFDs[0], write: errorFDs[1])

        var stopFDs: [Int32] = [-1, -1]
        guard Darwin.pipe(&stopFDs) == 0 else {
            throw Failure.run(detail: "pipe failed (\(String(cString: strerror(errno))))")
        }
        descriptors.setStopPipe(read: stopFDs[0], write: stopFDs[1])
        descriptors.setCloseOnExecAll()

        let slaveHandle = FileHandle(fileDescriptor: pty.slave, closeOnDealloc: false)
        let errorWriteHandle = FileHandle(fileDescriptor: errorFDs[1], closeOnDealloc: false)
        process.executableURL = executableURL
        process.arguments = arguments
        process.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        process.standardInput = slaveHandle
        process.standardOutput = slaveHandle
        process.standardError = errorWriteHandle

        guard !state.wasCancelled() else { throw CancellationError() }
        try process.run()
        state.markLaunched()
        // Close parent copies of child-facing descriptors immediately so EOF/EIO arrives when the child exits.
        descriptors.closeChildEnds()

        if state.wasCancelled() {
            terminate(process, state: state, escalationDelay: 0.5)
        }

        let readers = DispatchGroup()
        let stopReadFD = stopFDs[0]
        let masterFD = pty.master
        let errorReadFD = errorFDs[0]
        let errorLimit = max(1, maximumErrorBytes)

        readers.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                descriptors.closeMaster()
                readers.leave()
            }
            drainDescriptor(masterFD, stopFD: stopReadFD) { _, _ in }
        }

        readers.enter()
        DispatchQueue.global(qos: .userInitiated).async {
            defer {
                descriptors.closeErrorRead()
                readers.leave()
            }
            var captured = Data()
            drainDescriptor(errorReadFD, stopFD: stopReadFD) { buffer, count in
                let remaining = errorLimit - captured.count
                guard remaining > 0 else { return }
                captured.append(buffer, count: min(count, remaining))
            }
            state.setErrorData(captured)
        }

        let timeoutWork = DispatchWorkItem {
            guard state.isActive() else { return }
            state.markTimedOut()
            terminate(process, state: state, escalationDelay: 3)
        }
        DispatchQueue.global().asyncAfter(deadline: .now() + timeout, execute: timeoutWork)

        process.waitUntilExit()
        state.markExited()
        timeoutWork.cancel()

        // Closing the stop pipe wakes readers cleanly if a descendant keeps the PTY or stderr open.
        if readers.wait(timeout: .now() + readerDrainGrace) == .timedOut {
            descriptors.closeStopWrite()
            readers.wait()
        }

        guard !state.wasCancelled() else { throw CancellationError() }
        let (errorData, didTimeout) = state.takeResults()
        return AIAgentProcessOutput(
            status: process.terminationStatus,
            standardOutput: Data(),
            standardError: String(decoding: errorData, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines),
            didTimeout: didTimeout
        )
    }

    private static func drainDescriptor(
        _ fd: Int32,
        stopFD: Int32,
        consume: (UnsafePointer<UInt8>, Int) -> Void
    ) {
        var buffer = [UInt8](repeating: 0, count: 64 * 1024)
        var pollFDs = [
            pollfd(fd: fd, events: Int16(POLLIN), revents: 0),
            pollfd(fd: stopFD, events: Int16(POLLIN), revents: 0),
        ]
        let readyMask = Int16(POLLIN) | Int16(POLLHUP) | Int16(POLLERR)
        while true {
            pollFDs[0].revents = 0
            pollFDs[1].revents = 0
            let polled = poll(&pollFDs, 2, -1)
            if polled < 0 {
                if errno == EINTR { continue }
                break
            }
            if (pollFDs[0].revents & readyMask) != 0 {
                let count = buffer.withUnsafeMutableBytes { rawBuffer -> Int in
                    guard let base = rawBuffer.baseAddress else { return 0 }
                    return Darwin.read(fd, base, rawBuffer.count)
                }
                if count > 0 {
                    buffer.withUnsafeBufferPointer { pointer in
                        guard let base = pointer.baseAddress else { return }
                        consume(base, count)
                    }
                    continue
                }
                if count < 0 && errno == EINTR {
                    continue
                }
                // On macOS, reading a PTY master after the slave closes yields either EOF (0) or EIO.
                break
            }
            if (pollFDs[1].revents & readyMask) != 0 {
                break
            }
        }
    }

    private static func terminate(
        _ process: Process,
        state: PTYProcessState,
        escalationDelay: TimeInterval
    ) {
        guard state.isActive(), process.isRunning else { return }
        process.terminate()
        DispatchQueue.global().asyncAfter(deadline: .now() + escalationDelay) {
            guard state.isActive(), process.isRunning else { return }
            Darwin.kill(process.processIdentifier, SIGKILL)
        }
    }

    static func sanitizedErrorDetail(from rawError: String) -> String? {
        // Strip non-whitespace control characters before collapsing whitespace so stderr stays single-line and safe in UI banners.
        let cleanedScalars = rawError.unicodeScalars.filter { scalar in
            (scalar.value >= 0x20 && scalar.value != 0x7F)
                || scalar == "\n" || scalar == "\r" || scalar == "\t"
        }
        let collapsed = String(String.UnicodeScalarView(cleanedScalars))
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !collapsed.isEmpty else { return nil }
        guard collapsed.count > maximumErrorMessageLength else { return collapsed }
        return String(collapsed.prefix(maximumErrorMessageLength)) + "…"
    }
}

private final class PTYDescriptors: @unchecked Sendable {
    private let lock = NSLock()
    private let closeDescriptor: @Sendable (Int32) -> Int32
    private var master: Int32
    private var slave: Int32
    private var errorRead: Int32 = -1
    private var errorWrite: Int32 = -1
    private var stopRead: Int32 = -1
    private var stopWrite: Int32 = -1

    init(master: Int32, slave: Int32, closeDescriptor: @escaping @Sendable (Int32) -> Int32) {
        self.master = master
        self.slave = slave
        self.closeDescriptor = closeDescriptor
    }

    func setErrorPipe(read: Int32, write: Int32) {
        lock.withLock {
            errorRead = read
            errorWrite = write
        }
    }

    func setStopPipe(read: Int32, write: Int32) {
        lock.withLock {
            stopRead = read
            stopWrite = write
        }
    }

    func setCloseOnExecAll() {
        lock.withLock {
            for fd in [master, slave, errorRead, errorWrite, stopRead, stopWrite] where fd >= 0 {
                let flags = fcntl(fd, F_GETFD)
                if flags >= 0 {
                    _ = fcntl(fd, F_SETFD, flags | FD_CLOEXEC)
                }
            }
        }
    }

    func closeChildEnds() {
        lock.withLock {
            close(&slave)
            close(&errorWrite)
        }
    }

    func closeMaster() {
        lock.withLock { close(&master) }
    }

    func closeErrorRead() {
        lock.withLock { close(&errorRead) }
    }

    func closeStopWrite() {
        lock.withLock { close(&stopWrite) }
    }

    func closeAll() {
        lock.withLock {
            close(&master)
            close(&slave)
            close(&errorRead)
            close(&errorWrite)
            close(&stopRead)
            close(&stopWrite)
        }
    }

    private func close(_ fd: inout Int32) {
        guard fd >= 0 else { return }
        let value = fd
        fd = -1
        _ = closeDescriptor(value)
    }
}

private final class PTYProcessState: @unchecked Sendable {
    private let lock = NSLock()
    private var launched = false
    private var exited = false
    private var cancelled = false
    private var timedOut = false
    private var errorData = Data()

    func markLaunched() {
        lock.withLock { launched = true }
    }

    func markExited() {
        lock.withLock { exited = true }
    }

    func isActive() -> Bool {
        lock.withLock { launched && !exited }
    }

    func markCancelled() {
        lock.withLock { cancelled = true }
    }

    func wasCancelled() -> Bool {
        lock.withLock { cancelled }
    }

    func markTimedOut() {
        lock.withLock { timedOut = true }
    }

    func setErrorData(_ data: Data) {
        lock.withLock { errorData = data }
    }

    func takeResults() -> (Data, Bool) {
        lock.withLock { (errorData, timedOut) }
    }
}
