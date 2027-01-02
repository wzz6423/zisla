import Darwin
import Foundation
import os

enum LidClosedDisplaySessionMode: String, Sendable {
    case manual
    case timed
}

protocol LidClosedDisplaySession: AnyObject, Sendable {
    func setMode(_ mode: LidClosedDisplaySessionMode) throws
    func stop() throws
    func cancel()
}

final class PMSetLidClosedDisplaySession: LidClosedDisplaySession, @unchecked Sendable {
    enum RestoreError: Error, Equatable {
        case rejected
        case unconfirmed
    }

    private let lock = NSLock()
    private var pipe: UnsafeMutablePointer<FILE>?
    private var pendingRestoreReply: [UInt8]?

    static func start(mode: LidClosedDisplaySessionMode) throws -> PMSetLidClosedDisplaySession {
        try LidClosedDisplayAuthorization.shared.authorize()
        return try LidClosedDisplaySessionProcess.shared.start(mode: mode)
    }

    init(pipe: UnsafeMutablePointer<FILE>) throws {
        self.pipe = pipe
        let descriptor = fileno(pipe)
        var timeout = timeval(tv_sec: 5, tv_usec: 0)
        var reply: [UInt8] = []
        // An inherited connection would keep the helper and its lock alive after the app exits.
        guard fcntl(descriptor, F_SETFD, FD_CLOEXEC) == 0,
              setsockopt(descriptor, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout.size(ofValue: timeout))) == 0,
              try Self.readLine(from: descriptor, into: &reply) == "ready"
        else {
            throw CocoaError(.executableRuntimeMismatch)
        }
    }

    deinit {
        if let pipe { fclose(pipe) }
    }

    func setMode(_ mode: LidClosedDisplaySessionMode) throws {
        try lock.withLock {
            guard let pipe else { throw CocoaError(.executableRuntimeMismatch) }
            guard pendingRestoreReply == nil else { throw RestoreError.unconfirmed }
            try sendCommand(mode == .manual ? UInt8(ascii: "m") : UInt8(ascii: "t"), to: fileno(pipe))
        }
    }

    func stop() throws {
        try lock.withLock {
            guard let pipe else { return }
            let descriptor = fileno(pipe)
            if pendingRestoreReply == nil {
                try sendCommand(UInt8(ascii: "s"), to: descriptor)
            }
            // A timeout does not say whether the helper restored sleep. Drain that reply before sending anything else.
            var bytes = pendingRestoreReply ?? []
            let reply: String
            do {
                reply = try Self.readLine(from: descriptor, into: &bytes)
            } catch {
                pendingRestoreReply = bytes
                throw RestoreError.unconfirmed
            }
            if reply == "failed" {
                pendingRestoreReply = nil
                throw RestoreError.rejected
            }
            guard reply == "restored" else {
                pendingRestoreReply = []
                throw RestoreError.unconfirmed
            }
            pendingRestoreReply = nil
            fclose(pipe)
            self.pipe = nil
        }
    }

    func cancel() {
        lock.lock()
        defer { lock.unlock() }
        if let pipe { fclose(pipe) }
        pipe = nil
    }

    private func sendCommand(_ command: UInt8, to descriptor: Int32) throws {
        // A one-byte command cannot be partially queued when the socket is full.
        var byte = command
        guard send(descriptor, &byte, 1, MSG_NOSIGNAL | MSG_DONTWAIT) == 1 else { throw CocoaError(.fileWriteUnknown) }
    }

    private static func readLine(from descriptor: Int32, into bytes: inout [UInt8]) throws -> String {
        while bytes.count < 32 {
            var byte: UInt8 = 0
            guard recv(descriptor, &byte, 1, 0) == 1 else {
                throw CocoaError(.fileReadUnknown)
            }
            if byte == 10 { return String(decoding: bytes, as: UTF8.self) }
            bytes.append(byte)
        }
        throw CocoaError(.fileReadCorruptFile)
    }

    static func applyManual(disabled: Bool) throws {
        try LidClosedDisplayAuthorization.shared.authorize()
        try LidClosedDisplaySessionProcess.shared.applyManual(disabled: disabled)
    }

    static func parseSleepDisabled(from output: String) throws -> Bool {
        var inHeader = false
        var seen = false
        var value = false
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line == "System-wide power settings:" {
                inHeader = true
                continue
            }
            if line == "Currently in use:" {
                break
            }
            guard inHeader else { continue }
            let fields = line.split(whereSeparator: \.isWhitespace)
            guard fields.first == "SleepDisabled" else { continue }
            guard !seen, fields.count == 2, fields[1] == "0" || fields[1] == "1" else {
                throw CocoaError(.fileReadCorruptFile)
            }
            seen = true
            value = fields[1] == "1"
        }
        guard inHeader else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return value
    }

    static func readSleepDisabled(pmsetPath: String = "/usr/bin/pmset") throws -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: pmsetPath)
        process.arguments = ["-g"]
        process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
        let outputPipe = Pipe()
        process.standardOutput = outputPipe
        process.standardError = FileHandle.nullDevice
        process.standardInput = FileHandle.nullDevice
        let completed = DispatchGroup()
        completed.enter()
        process.terminationHandler = { _ in completed.leave() }
        try process.run()

        let limit = 65_536
        let readerDone = DispatchGroup()
        let collected = OSAllocatedUnfairLock(initialState: Data())
        readerDone.enter()
        DispatchQueue.global(qos: .utility).async {
            let handle = outputPipe.fileHandleForReading
            defer {
                try? handle.close()
                readerDone.leave()
            }
            var buffer = Data()
            while buffer.count <= limit {
                guard let chunk = try? handle.read(upToCount: min(8_192, limit + 1 - buffer.count)),
                      !chunk.isEmpty else { break }
                buffer.append(chunk)
            }
            let snapshot = buffer
            collected.withLock { $0 = snapshot }
        }

        if completed.wait(timeout: .now() + 5) == .timedOut {
            process.terminate()
            _ = completed.wait(timeout: .now() + 1)
            _ = readerDone.wait(timeout: .now() + 1)
            throw CocoaError(.executableRuntimeMismatch)
        }
        _ = readerDone.wait(timeout: .now() + 1)
        let data = collected.withLock { $0 }
        guard process.terminationReason == .exit, process.terminationStatus == 0,
              data.count <= limit,
              let output = String(data: data, encoding: .utf8) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return try parseSleepDisabled(from: output)
    }

    static let manualScript = #"""
    export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
    read_state() {
        settings=$(/usr/bin/pmset -g) || return 1
        printf '%s\n' "$settings" | /usr/bin/awk '
            /^System-wide power settings:$/ { header = 1; next }
            /^Currently in use:$/ { exit }
            header && $1 == "SleepDisabled" {
                if (seen++ || NF != 2 || $2 !~ /^[01]$/) { invalid = 1; exit }
                value = $2
            }
            END { if (!header || invalid) exit 1; print seen ? value : 0 }
        '
    }
    case "$1" in
        0|1) target=$1 ;;
        *) exit 1 ;;
    esac
    initial=$(read_state) || exit 1
    if [ "$target" = 1 ]; then
        rollback_enable() {
            [ "$initial" = 1 ] || /usr/bin/sudo -n -- /usr/bin/pmset -a disablesleep 0 >/dev/null
        }
        trap 'rollback_enable' EXIT
        /usr/bin/sudo -n -- /usr/bin/pmset -a disablesleep 1 >/dev/null || exit 1
        current=$(read_state) || exit 1
        [ "$current" = 1 ] || exit 1
        trap - EXIT
    else
        /usr/bin/sudo -n -- /usr/bin/pmset -a disablesleep 0 >/dev/null || exit 1
        current=$(read_state) || exit 1
        [ "$current" = 0 ] || exit 1
    fi
    """#

    static let script = #"""
    export PATH=/usr/bin:/bin:/usr/sbin:/sbin LC_ALL=C
    read_state() {
        settings=$(/usr/bin/pmset -g) || return 1
        printf '%s\n' "$settings" | /usr/bin/awk '
            /^System-wide power settings:$/ { header = 1; next }
            /^Currently in use:$/ { exit }
            header && $1 == "SleepDisabled" {
                if (seen++ || NF != 2 || $2 !~ /^[01]$/) { invalid = 1; exit }
                value = $2
            }
            END { if (!header || invalid) exit 1; print seen ? value : 0 }
        '
    }
    initial=$(read_state) || exit 1
    restore() {
        /usr/bin/sudo -n -- /usr/bin/pmset -a disablesleep 0 >/dev/null || return 1
        current=$(read_state) || return 1
        [ "$current" = 0 ]
    }
    rollback_enable() {
        [ "$initial" = 1 ] || restore
    }
    # An empty value preserves a manual request on disconnect. A timed request rolls back only its own change.
    timed_restore=
    if [ "$1" = timed ]; then timed_restore=$initial; fi
    restore_timed() {
        [ "$timed_restore" != 0 ] || restore || restore
    }
    restore_request() {
        if [ -z "$timed_restore" ]; then restore; else restore_timed; fi
    }
    trap 'rollback_enable' EXIT
    if [ "$timed_restore" != 1 ]; then
        /usr/bin/sudo -n -- /usr/bin/pmset -a disablesleep 1 >/dev/null || exit 1
        current=$(read_state) || exit 1
        [ "$current" = 1 ] || exit 1
    fi
    trap '' PIPE
    printf 'ready\n' || exit 1
    trap 'restore_timed || exit 1' EXIT
    while IFS= read -r -n 1 request; do
        case "$request" in
            m)
                timed_restore=
                ;;
            t)
                # An explicit manual disable restores normal sleep when the remaining timer ends.
                timed_restore=0
                ;;
            s)
                if restore_request; then
                    trap - EXIT
                    printf 'restored\n'
                    exit 0
                fi
                printf 'failed\n' || exit 1
                ;;
            *) exit 1 ;;
        esac
    done
    """#
}

final class LidClosedDisplaySessionProcess: @unchecked Sendable {
    static let shared = LidClosedDisplaySessionProcess()

    private let lock = NSLock()
    private let script: String
    private let manualScript: String
    private let lockPath: String
    private var completed: DispatchGroup?

    init(
        script: String = PMSetLidClosedDisplaySession.script,
        manualScript: String = PMSetLidClosedDisplaySession.manualScript,
        lockPath: String = "/usr/bin/pmset"
    ) {
        self.script = script
        self.manualScript = manualScript
        self.lockPath = lockPath
    }

    func applyManual(disabled: Bool) throws {
        try lock.withLock {
            guard completed?.wait(timeout: .now() + 1) != .timedOut else { throw CocoaError(.fileLocking) }
            let descriptor = open(lockPath, O_RDONLY | O_CLOEXEC)
            guard descriptor >= 0 else { throw CocoaError(.fileLocking) }
            let leaseLock = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileLocking) }
            defer { flock(leaseLock.fileDescriptor, LOCK_UN) }

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-p", "-c", "exec 2>/dev/null\n" + manualScript, "zisla-keep-awake-manual", disabled ? "1" : "0"]
            process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
            process.standardInput = FileHandle.nullDevice
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            let done = DispatchGroup()
            done.enter()
            process.terminationHandler = { _ in done.leave() }
            try process.run()
            if done.wait(timeout: .now() + 5) == .timedOut {
                process.terminate()
                _ = done.wait(timeout: .now() + 1)
                throw CocoaError(.executableRuntimeMismatch)
            }
            guard process.terminationReason == .exit, process.terminationStatus == 0 else {
                throw CocoaError(.fileWriteNoPermission)
            }
        }
    }

    func start(mode: LidClosedDisplaySessionMode = .manual) throws -> PMSetLidClosedDisplaySession {
        try lock.withLock {
            guard completed?.wait(timeout: .now() + 1) != .timedOut else { throw CocoaError(.fileLocking) }
            // An advisory lock on the read-only system executable serializes all app instances.
            let descriptor = open(lockPath, O_RDONLY | O_CLOEXEC)
            guard descriptor >= 0 else { throw CocoaError(.fileLocking) }
            let leaseLock = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
            guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 else { throw CocoaError(.fileLocking) }

            var descriptors: [Int32] = [-1, -1]
            guard socketpair(AF_UNIX, SOCK_STREAM, 0, &descriptors) == 0 else { throw CocoaError(.fileReadUnknown) }
            let child = FileHandle(fileDescriptor: descriptors[1], closeOnDealloc: true)
            defer { try? child.close() }
            guard let pipe = fdopen(descriptors[0], "r+") else {
                close(descriptors[0])
                throw CocoaError(.fileReadUnknown)
            }
            var ownsPipe = true
            defer { if ownsPipe { fclose(pipe) } }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/bin/bash")
            process.arguments = ["-p", "-c", "exec 3>&2\nexec 2>/dev/null\n" + script, "zisla-keep-awake", mode.rawValue]
            process.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "LC_ALL": "C"]
            process.standardInput = child
            process.standardOutput = child
            process.standardError = leaseLock
            let completed = DispatchGroup()
            completed.enter()
            process.terminationHandler = { _ in
                // Concurrent spawns can briefly inherit the lock even with CLOEXEC.
                flock(leaseLock.fileDescriptor, LOCK_UN)
                completed.leave()
            }
            try process.run()
            self.completed = completed
            try child.close()
            ownsPipe = false
            do {
                return try PMSetLidClosedDisplaySession(pipe: pipe)
            } catch {
                // Wait briefly for a helper that already exited before signaling its process group.
                if completed.wait(timeout: .now() + 0.5) == .timedOut {
                    process.terminate()
                    _ = completed.wait(timeout: .now() + 1)
                }
                throw error
            }
        }
    }
}
