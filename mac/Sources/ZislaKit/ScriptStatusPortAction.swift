import Darwin
import Foundation

package struct ScriptStatusPortAction: Sendable {
    struct Identity: Equatable, Sendable {
        let pid: pid_t
        let realUID: uid_t
        let effectiveUID: uid_t
        let savedUID: uid_t
        let startedAtSeconds: UInt64
        let startedAtMicroseconds: UInt64
        let executablePath: String
    }

    package struct Listener: Equatable, Sendable {
        package let port: UInt16
        fileprivate let identity: Identity
        package var pid: pid_t { identity.pid }
        package var processName: String { (identity.executablePath as NSString).lastPathComponent }
    }

    let currentUID: uid_t
    let ownPID: pid_t
    let listeningPID: @Sendable (UInt16) -> pid_t?
    let processIdentity: @Sendable (pid_t) -> Identity?
    let sendTermination: @Sendable (pid_t) -> Bool

    package static let live = Self(
        currentUID: getuid(),
        ownPID: getpid(),
        listeningPID: { port in
            guard let data = CodexSessionActivityDetector.runProcessOutput(
                executableURL: URL(fileURLWithPath: "/usr/sbin/lsof"),
                arguments: ["-nP", "-a", "-iTCP:\(port)", "-sTCP:LISTEN", "-Fp"],
                timeout: 1, maximumOutputBytes: 16 * 1024, requireSuccessfulExit: true
            ) else { return nil }
            return singlePID(in: data)
        },
        processIdentity: { pid in
            guard let info = CodexSessionActivityDetector.processInfo(for: pid) else { return nil }
            var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
            guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
            let executablePath = String(decoding: path.prefix(while: { $0 != 0 }).map { UInt8(bitPattern: $0) }, as: UTF8.self)
            return Identity(
                pid: pid_t(exactly: info.pbi_pid) ?? 0,
                realUID: info.pbi_ruid, effectiveUID: info.pbi_uid, savedUID: info.pbi_svuid,
                startedAtSeconds: info.pbi_start_tvsec, startedAtMicroseconds: info.pbi_start_tvusec,
                executablePath: executablePath
            )
        },
        sendTermination: { pid in getuid() == geteuid() && kill(pid, SIGTERM) == 0 }
    )

    package func listener(on port: UInt16) -> Listener? {
        guard port > 0, currentUID != 0,
              let pid = listeningPID(port), pid > 1, pid != ownPID,
              let identity = processIdentity(pid), identity.pid == pid,
              identity.realUID == currentUID, identity.effectiveUID == currentUID, identity.savedUID == currentUID,
              identity.startedAtSeconds > 0, identity.executablePath.hasPrefix("/")
        else { return nil }
        return Listener(port: port, identity: identity)
    }

    package func terminate(_ confirmed: Listener) -> Bool {
        guard listener(on: confirmed.port) == confirmed,
              processIdentity(confirmed.pid) == confirmed.identity else { return false }
        return sendTermination(confirmed.pid)
    }

    static func singlePID(in data: Data) -> pid_t? {
        guard data.last == 10, let output = String(data: data, encoding: .utf8) else { return nil }
        var pids: Set<pid_t> = []
        var hasSocket = false
        for field in output.split(separator: "\n") {
            switch field.first {
            case "p":
                guard let pid = pid_t(field.dropFirst()), pid > 1 else { return nil }
                pids.insert(pid)
            case "f":
                // lsof emits a separate field for each descriptor, including IPv4 and IPv6.
                guard !pids.isEmpty, let descriptor = Int(field.dropFirst()), descriptor >= 0 else { return nil }
                hasSocket = true
            default:
                return nil
            }
        }
        return hasSocket && pids.count == 1 ? pids.first : nil
    }
}
