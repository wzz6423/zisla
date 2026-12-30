import Darwin
import Foundation
import ZislaCore

public enum DevPortRuntimeHint: String, CaseIterable, Equatable, Sendable {
    case nextjs
    case vite
    case node
    case bun
    case deno
    case uvicorn
    case django
    case flask
    case python
    case rails
    case ruby
    case go
    case rust
    case swift
    case docker
    case java
    case php
    case postgres
    case redis
    case generic

    public var displayName: String {
        switch self {
        case .nextjs: "Next.js"
        case .vite: "Vite"
        case .node: "Node.js"
        case .bun: "Bun"
        case .deno: "Deno"
        case .uvicorn: "Uvicorn"
        case .django: "Django"
        case .flask: "Flask"
        case .python: "Python"
        case .rails: "Rails"
        case .ruby: "Ruby"
        case .go: "Go"
        case .rust: "Rust"
        case .swift: "Swift"
        case .docker: "Docker"
        case .java: "Java"
        case .php: "PHP"
        case .postgres: "PostgreSQL"
        case .redis: "Redis"
        case .generic: "TCP"
        }
    }

    public var symbolName: String {
        switch self {
        case .nextjs, .vite, .node, .bun, .deno: "globe"
        case .uvicorn, .django, .flask, .python, .rails, .ruby, .go, .rust, .swift, .java, .php: "chevron.left.forwardslash.chevron.right"
        case .docker: "shippingbox"
        case .postgres, .redis: "cylinder"
        case .generic: "network"
        }
    }
}

public struct RawListeningSocket: Equatable, Sendable {
    public let pid: pid_t
    public let uid: uid_t?
    public let commandName: String
    public let port: UInt16
    public let endpoints: [String]

    public init(pid: pid_t, uid: uid_t?, commandName: String, port: UInt16, endpoints: [String]) {
        self.pid = pid
        self.uid = uid
        self.commandName = commandName
        self.port = port
        self.endpoints = endpoints
    }

    public var primaryBindAddress: String {
        endpoints.first ?? "*"
    }
}

public struct DevPortEntry: Identifiable, Equatable, Sendable {
    public let pid: pid_t
    public let uid: uid_t?
    public let commandName: String
    public let port: UInt16
    public let bindAddress: String
    public let endpoints: [String]
    public let runtimeHint: DevPortRuntimeHint
    public let workingDirectory: String?
    public let executablePath: String?
    public let isSystemPort: Bool

    public var id: String { "\(pid):\(port)" }

    public var localURL: URL? {
        URL(string: "http://localhost:\(port)")
    }

    public init(
        pid: pid_t,
        uid: uid_t?,
        commandName: String,
        port: UInt16,
        bindAddress: String,
        endpoints: [String],
        runtimeHint: DevPortRuntimeHint,
        workingDirectory: String? = nil,
        executablePath: String? = nil,
        isSystemPort: Bool
    ) {
        self.pid = pid
        self.uid = uid
        self.commandName = commandName
        self.port = port
        self.bindAddress = bindAddress
        self.endpoints = endpoints
        self.runtimeHint = runtimeHint
        self.workingDirectory = workingDirectory
        self.executablePath = executablePath
        self.isSystemPort = isSystemPort
    }
}

public enum DevPortsParser {
    public static let defaultMaxOutputBytes = 2 * 1024 * 1024

    public static func parseListeningPorts(from data: Data, maxBytes: Int = defaultMaxOutputBytes) -> [RawListeningSocket]? {
        guard data.count <= maxBytes, !data.contains(0) else { return nil }
        return parseListeningPorts(from: String(decoding: data, as: UTF8.self))
    }

    public static func parseListeningPorts(from output: String) -> [RawListeningSocket] {
        struct RecordKey: Hashable {
            let pid: pid_t
            let port: UInt16
        }
        struct RecordValue {
            var uid: uid_t?
            var commandName: String
            var endpoints: Set<String>
        }

        var currentPID: pid_t?
        var currentUID: uid_t?
        var currentCommand = ""
        var merged: [RecordKey: RecordValue] = [:]

        for rawLine in output.split(whereSeparator: { $0 == "\n" || $0 == "\r" }) {
            guard let tag = rawLine.first else { continue }
            let value = String(rawLine.dropFirst())
            switch tag {
            case "p":
                // Reset the whole record so malformed PIDs cannot attribute later lines to the previous process.
                currentUID = nil
                currentCommand = ""
                if let parsed = pid_t(value), parsed > 0 {
                    currentPID = parsed
                } else {
                    currentPID = nil
                }
            case "u":
                guard currentPID != nil else { continue }
                if let parsed = uid_t(value) {
                    currentUID = parsed
                } else {
                    currentUID = nil
                }
            case "c":
                guard currentPID != nil else { continue }
                currentCommand = value.trimmingCharacters(in: .controlCharacters)
            case "n":
                guard let pid = currentPID, let parsed = parseEndpoint(value) else { continue }
                let key = RecordKey(pid: pid, port: parsed.port)
                if var existing = merged[key] {
                    existing.endpoints.insert(parsed.host)
                    merged[key] = existing
                } else {
                    merged[key] = RecordValue(uid: currentUID, commandName: currentCommand, endpoints: [parsed.host])
                }
            default:
                continue
            }
        }

        return merged.map { key, value in
            RawListeningSocket(
                pid: key.pid,
                uid: value.uid,
                commandName: value.commandName,
                port: key.port,
                endpoints: value.endpoints.sorted()
            )
        }
        .sorted {
            if $0.port != $1.port { return $0.port < $1.port }
            return $0.pid < $1.pid
        }
    }

    static func parseEndpoint(_ raw: String) -> (host: String, port: UInt16)? {
        var trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix(" (LISTEN)") {
            trimmed = String(trimmed.dropLast(" (LISTEN)".count))
        }
        guard !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace || $0.isNewline || $0.asciiValue.map { $0 < 32 } == true })
        else { return nil }

        let host: String
        let portSlice: Substring
        if trimmed.hasPrefix("[") {
            guard let closeIndex = trimmed.firstIndex(of: "]") else { return nil }
            let afterBracket = trimmed.index(after: closeIndex)
            guard afterBracket < trimmed.endIndex, trimmed[afterBracket] == ":" else { return nil }
            let inner = trimmed[trimmed.index(after: trimmed.startIndex)..<closeIndex]
            guard !inner.isEmpty else { return nil }
            host = "[\(inner)]"
            portSlice = trimmed[trimmed.index(after: afterBracket)...]
        } else {
            let parts = trimmed.split(separator: ":", omittingEmptySubsequences: false)
            guard parts.count == 2, !parts[0].isEmpty else { return nil }
            host = String(parts[0])
            portSlice = parts[1]
        }

        guard !portSlice.isEmpty,
              portSlice.allSatisfy({ $0.isASCII && $0.isNumber }),
              let port = UInt16(portSlice),
              port > 0
        else { return nil }
        return (host, port)
    }
}

public enum DevPortFrameworkDetector {
    public static let systemProcessNames: Set<String> = [
        "launchd",
        "windowserver",
        "finder",
        "dock",
        "loginwindow",
        "systemuiserver",
        "controlcenter",
        "kernel_task",
        "rapportd",
        "airplayxpchelper",
        "mdnsresponder",
        "sharingd",
        "identityservicesd",
        "bluetoothd",
        "screensharingd",
        "remoted",
        "cupsd",
    ]

    public static func detect(
        commandName: String,
        executablePath: String? = nil,
        commandLine: String? = nil
    ) -> DevPortRuntimeHint {
        let lowerCommand = commandName.lowercased()
        let lowerBase = executablePath.map { ($0 as NSString).lastPathComponent.lowercased() } ?? ""
        let lowerArgs = commandLine?.lowercased() ?? ""
        let combined = "\(lowerCommand) \(lowerBase) \(lowerArgs)"

        if containsToken(combined, matching: ["next-server", "/.bin/next", " next dev", " next start"]) {
            return .nextjs
        }
        if containsToken(combined, matching: ["/.bin/vite", " vite", "vite.js"]) || lowerCommand == "vite" {
            return .vite
        }
        if containsToken(combined, matching: ["uvicorn"]) { return .uvicorn }
        if containsToken(combined, matching: ["manage.py runserver", "django"]) { return .django }
        if containsToken(combined, matching: ["flask run", "/flask"]) || lowerCommand == "flask" { return .flask }
        if containsToken(combined, matching: ["rails server", "rails s", "puma", "bin/rails"]) { return .rails }
        if lowerCommand.hasPrefix("bun") || lowerBase == "bun" { return .bun }
        if lowerCommand.hasPrefix("deno") || lowerBase == "deno" { return .deno }
        if lowerCommand.hasPrefix("node") || lowerBase == "node" { return .node }
        if lowerCommand.hasPrefix("python") || lowerBase.hasPrefix("python") { return .python }
        if lowerCommand.hasPrefix("ruby") || lowerBase.hasPrefix("ruby") { return .ruby }
        if lowerCommand.contains("docker") || lowerCommand.contains("vpnkit") || lowerBase.contains("docker") { return .docker }
        if lowerCommand.hasPrefix("postgres") || lowerBase.hasPrefix("postgres") { return .postgres }
        if lowerCommand.hasPrefix("redis") || lowerBase.hasPrefix("redis") { return .redis }
        if lowerCommand.hasPrefix("java") || lowerBase == "java" { return .java }
        if lowerCommand.hasPrefix("php") || lowerBase.hasPrefix("php") { return .php }
        if lowerCommand == "go" || lowerBase == "go" || lowerArgs.contains("go run") || lowerArgs.contains("__debug_bin") {
            return .go
        }
        if lowerCommand.hasPrefix("cargo") || lowerArgs.contains("/target/debug/") || lowerArgs.contains("/target/release/") {
            return .rust
        }
        if lowerCommand.hasPrefix("swift") || lowerBase.hasPrefix("swift") || lowerArgs.contains("/.build/") {
            return .swift
        }
        return .generic
    }

    public static func isSystemListener(port: UInt16, commandName: String, executablePath: String? = nil) -> Bool {
        if port < 1024 { return true }
        let normalizedCommand = commandName.lowercased()
        let normalizedBase = executablePath.map { ($0 as NSString).lastPathComponent.lowercased() }
        if systemProcessNames.contains(normalizedCommand) { return true }
        if let normalizedBase, systemProcessNames.contains(normalizedBase) { return true }
        return false
    }

    private static func containsToken(_ haystack: String, matching needles: [String]) -> Bool {
        needles.contains { haystack.contains($0) }
    }
}

public struct DevPortProcessIdentity: Equatable, Sendable {
    public let pid: pid_t
    public let realUID: uid_t
    public let effectiveUID: uid_t
    public let savedUID: uid_t
    public let startedAtSeconds: UInt64
    public let startedAtMicroseconds: UInt64
    public let executablePath: String

    public var processName: String {
        (executablePath as NSString).lastPathComponent
    }

    public init(
        pid: pid_t,
        realUID: uid_t,
        effectiveUID: uid_t,
        savedUID: uid_t,
        startedAtSeconds: UInt64,
        startedAtMicroseconds: UInt64,
        executablePath: String
    ) {
        self.pid = pid
        self.realUID = realUID
        self.effectiveUID = effectiveUID
        self.savedUID = savedUID
        self.startedAtSeconds = startedAtSeconds
        self.startedAtMicroseconds = startedAtMicroseconds
        self.executablePath = executablePath
    }
}

public enum DevPortTerminationRejection: Error, Equatable, Sendable {
    case invalidPort
    case runningAsRoot
    case protectedPID
    case selfProcess
    case processNotFound
    case uidMismatch
    case protectedProcess
    case portChanged
    case identityChanged
    case signalFailed
}

public enum DevPortTerminationResult: Equatable, Sendable {
    case terminated
    case rejected(DevPortTerminationRejection)
}

public struct DevPortTerminationGuard: Sendable {
    public static let protectedProcessNames: Set<String> = [
        "launchd",
        "windowserver",
        "finder",
        "dock",
        "loginwindow",
        "systemuiserver",
        "controlcenter",
        "kernel_task",
    ]

    let currentUID: uid_t
    let ownPID: pid_t
    let listeningPIDs: @Sendable (UInt16) -> Set<pid_t>
    let processIdentity: @Sendable (pid_t) -> DevPortProcessIdentity?
    let sendTermination: @Sendable (pid_t) -> Bool

    public init(
        currentUID: uid_t,
        ownPID: pid_t,
        listeningPIDs: @escaping @Sendable (UInt16) -> Set<pid_t>,
        processIdentity: @escaping @Sendable (pid_t) -> DevPortProcessIdentity?,
        sendTermination: @escaping @Sendable (pid_t) -> Bool
    ) {
        self.currentUID = currentUID
        self.ownPID = ownPID
        self.listeningPIDs = listeningPIDs
        self.processIdentity = processIdentity
        self.sendTermination = sendTermination
    }

    public static let live = Self(
        currentUID: getuid(),
        ownPID: getpid(),
        listeningPIDs: { port in
            guard let data = CodexSessionActivityDetector.runProcessOutput(
                executableURL: URL(fileURLWithPath: DevPortsScanner.lsofExecutablePath),
                arguments: ["-nP", "-a", "-iTCP:\(port)", "-sTCP:LISTEN", "-F", "pcun"],
                timeout: 2,
                maximumOutputBytes: 64 * 1024,
                requireSuccessfulExit: false
            ), let sockets = DevPortsParser.parseListeningPorts(from: data, maxBytes: 64 * 1024) else {
                return []
            }
            return Set(sockets.filter { $0.port == port }.map(\.pid))
        },
        processIdentity: { pid in
            guard let info = CodexSessionActivityDetector.processInfo(for: pid) else { return nil }
            let path = DevPortsScanner.executablePath(for: pid) ?? ""
            return DevPortProcessIdentity(
                pid: pid_t(exactly: info.pbi_pid) ?? 0,
                realUID: info.pbi_ruid,
                effectiveUID: info.pbi_uid,
                savedUID: info.pbi_svuid,
                startedAtSeconds: info.pbi_start_tvsec,
                startedAtMicroseconds: info.pbi_start_tvusec,
                executablePath: path
            )
        },
        sendTermination: { pid in
            getuid() == geteuid() && kill(pid, SIGTERM) == 0
        }
    )

    public func validate(pid: pid_t, port: UInt16, commandName: String) -> Result<DevPortProcessIdentity, DevPortTerminationRejection> {
        guard port > 0 else { return .failure(.invalidPort) }
        guard currentUID != 0 else { return .failure(.runningAsRoot) }
        guard pid > 1 else { return .failure(.protectedPID) }
        guard pid != ownPID else { return .failure(.selfProcess) }
        guard !Self.isProtectedProcessName(commandName) else { return .failure(.protectedProcess) }
        guard let identity = processIdentity(pid), identity.pid == pid else { return .failure(.processNotFound) }
        guard identity.realUID == currentUID,
              identity.effectiveUID == currentUID,
              identity.savedUID == currentUID
        else { return .failure(.uidMismatch) }
        guard !Self.isProtectedProcessName(identity.processName) else { return .failure(.protectedProcess) }
        guard identity.startedAtSeconds > 0 else { return .failure(.identityChanged) }
        return .success(identity)
    }

    public func terminate(port: UInt16, pid: pid_t, commandName: String) -> DevPortTerminationResult {
        let initial: DevPortProcessIdentity
        switch validate(pid: pid, port: port, commandName: commandName) {
        case let .success(identity):
            initial = identity
        case let .failure(reason):
            return .rejected(reason)
        }

        // Re-verify the live socket binding and process identity immediately before signalling to avoid PID reuse races.
        guard listeningPIDs(port).contains(pid) else { return .rejected(.portChanged) }
        guard let confirmed = processIdentity(pid), confirmed == initial else { return .rejected(.identityChanged) }
        return sendTermination(pid) ? .terminated : .rejected(.signalFailed)
    }

    public static func isProtectedProcessName(_ name: String) -> Bool {
        protectedProcessNames.contains(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
    }
}

public struct DevPortsScanner: Sendable {
    public static let noticeIDPrefix = "plugin-dev-ports-"
    public static let lsofExecutablePath = "/usr/sbin/lsof"
    public static let lsofArguments = ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcun"]
    public static let defaultTimeoutSeconds: TimeInterval = 3

    let currentUID: uid_t
    let runLsof: @Sendable () -> Data?
    let resolveExecutablePath: @Sendable (pid_t) -> String?
    let resolveWorkingDirectory: @Sendable (pid_t) -> String?
    let resolveCommandLine: @Sendable (pid_t) -> String?

    public init(
        currentUID: uid_t = getuid(),
        runLsof: @escaping @Sendable () -> Data?,
        resolveExecutablePath: @escaping @Sendable (pid_t) -> String? = { _ in nil },
        resolveWorkingDirectory: @escaping @Sendable (pid_t) -> String? = { _ in nil },
        resolveCommandLine: @escaping @Sendable (pid_t) -> String? = { _ in nil }
    ) {
        self.currentUID = currentUID
        self.runLsof = runLsof
        self.resolveExecutablePath = resolveExecutablePath
        self.resolveWorkingDirectory = resolveWorkingDirectory
        self.resolveCommandLine = resolveCommandLine
    }

    public static let live = Self(
        currentUID: getuid(),
        runLsof: {
            // lsof exits with status 1 when no TCP sockets are listening, so do not require exit 0 here.
            CodexSessionActivityDetector.runProcessOutput(
                executableURL: URL(fileURLWithPath: lsofExecutablePath),
                arguments: lsofArguments,
                timeout: defaultTimeoutSeconds,
                maximumOutputBytes: DevPortsParser.defaultMaxOutputBytes,
                requireSuccessfulExit: false
            )
        },
        resolveExecutablePath: executablePath(for:),
        resolveWorkingDirectory: currentWorkingDirectory(for:),
        resolveCommandLine: commandLine(for:)
    )

    public func scan() -> [DevPortEntry]? {
        guard let data = runLsof(),
              let sockets = DevPortsParser.parseListeningPorts(from: data)
        else { return nil }

        return sockets.map { socket in
            let isSameUser = socket.uid == currentUID
            let execPath = isSameUser ? resolveExecutablePath(socket.pid) : nil
            let cwd = isSameUser ? Self.validatedDirectoryURL(for: resolveWorkingDirectory(socket.pid))?.path : nil
            let cmdLine = isSameUser ? resolveCommandLine(socket.pid) : nil
            let hint = DevPortFrameworkDetector.detect(
                commandName: socket.commandName,
                executablePath: execPath,
                commandLine: cmdLine
            )
            let isSystem = DevPortFrameworkDetector.isSystemListener(
                port: socket.port,
                commandName: socket.commandName,
                executablePath: execPath
            )
            return DevPortEntry(
                pid: socket.pid,
                uid: socket.uid,
                commandName: socket.commandName,
                port: socket.port,
                bindAddress: socket.primaryBindAddress,
                endpoints: socket.endpoints,
                runtimeHint: hint,
                workingDirectory: cwd,
                executablePath: execPath,
                isSystemPort: isSystem
            )
        }
    }

    public static func filter(_ entries: [DevPortEntry], settings: DevPortsSettings, query: String = "") -> [DevPortEntry] {
        let normalized = settings.normalized()
        let ignored = Set(normalized.ignoredPorts)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return entries.filter { entry in
            let port = Int(entry.port)
            if ignored.contains(port) { return false }
            if !normalized.showSystemPorts {
                if entry.isSystemPort { return false }
                if port < normalized.minPort || port > normalized.maxPort { return false }
            }
            if !trimmedQuery.isEmpty {
                let haystack = [
                    String(port),
                    ":\(port)",
                    entry.commandName,
                    entry.runtimeHint.displayName,
                    entry.bindAddress,
                    entry.workingDirectory ?? "",
                ].joined(separator: "\n").lowercased()
                return haystack.contains(trimmedQuery)
            }
            return true
        }
        .sorted {
            if $0.port != $1.port { return $0.port < $1.port }
            return $0.pid < $1.pid
        }
    }

    public static func validatedDirectoryURL(for rawPath: String?) -> URL? {
        guard let rawPath, rawPath.hasPrefix("/"), !rawPath.contains("\0") else { return nil }
        var isDirectory: ObjCBool = false
        let standardized = URL(fileURLWithPath: rawPath).standardizedFileURL
        guard FileManager.default.fileExists(atPath: standardized.path, isDirectory: &isDirectory),
              isDirectory.boolValue
        else { return nil }
        return standardized
    }

    static func executablePath(for pid: pid_t) -> String? {
        guard pid > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let end = buffer.firstIndex(of: 0) ?? buffer.endIndex
        let path = String(decoding: buffer[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        return path.hasPrefix("/") ? path : nil
    }

    static func currentWorkingDirectory(for pid: pid_t) -> String? {
        guard pid > 0 else { return nil }
        var info = proc_vnodepathinfo()
        let size = Int32(MemoryLayout<proc_vnodepathinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &info, size) == size else { return nil }
        return withUnsafeBytes(of: info.pvi_cdir.vip_path) { raw in
            let bytes = raw.prefix { $0 != 0 }
            let path = String(decoding: bytes, as: UTF8.self)
            return path.hasPrefix("/") ? path : nil
        }
    }

    static func commandLine(for pid: pid_t) -> String? {
        guard pid > 0 else { return nil }
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size, size <= 64 * 1024 else {
            return nil
        }
        var buffer = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buffer, &size, nil, 0) == 0, size > MemoryLayout<Int32>.size else {
            return nil
        }
        let argc = buffer.prefix(4).withUnsafeBytes { $0.loadUnaligned(as: Int32.self) }
        guard argc > 0, argc <= 128 else { return nil }
        var index = MemoryLayout<Int32>.size
        // Skip executable path and trailing NUL padding before argv entries.
        while index < size && buffer[index] != 0 { index += 1 }
        while index < size && buffer[index] == 0 { index += 1 }
        var args: [String] = []
        var collected = 0
        while index < size && collected < Int(argc) && args.count < 16 {
            let start = index
            while index < size && buffer[index] != 0 { index += 1 }
            if index > start {
                args.append(String(decoding: buffer[start..<index], as: UTF8.self))
            }
            collected += 1
            index += 1
        }
        return args.isEmpty ? nil : args.joined(separator: " ")
    }
}
