import AppKit
import Foundation
import Security
import ZislaCore

final class RakazoNativeDatabase {
    typealias Command = (URL, [String], Data?) throws -> AIAgentProcessOutput

    private struct SystemStatus: Decodable {
        struct Paths: Decodable { let appRoot: String }
        let status: String
        let paths: Paths?
    }

    private enum RuntimeState {
        case running, unregistered, unavailable
    }

    private struct NativePorts: Decodable {
        let database: String
        let postgres: Int
    }

    private struct DatabaseContainer: Decodable {
        struct Configuration: Decodable {
            struct Image: Decodable { let reference: String }
            struct Mount: Decodable { let source: String; let destination: String }
            struct InitProcess: Decodable { let executable: String; let arguments: [String] }
            struct Port: Decodable {
                let hostAddress: String
                let hostPort: Int
                let containerPort: Int
                let count: Int
                let proto: String
            }

            let image: Image
            let mounts: [Mount]
            let initProcess: InitProcess
            let publishedPorts: [Port]
            let publishedSockets: [Socket]

            struct Socket: Decodable {}
        }

        struct Status: Decodable {
            let state: String
            let startedDate: String?
        }

        let id: String
        let configuration: Configuration
        let status: Status
    }

    private struct VolumeStamp: Equatable {
        let device: dev_t
        let inode: ino_t
        let seconds: Int
        let nanoseconds: Int

        init?(url: URL) {
            var metadata = stat()
            guard lstat(url.path, &metadata) == 0,
                  metadata.st_mode & S_IFMT == S_IFREG, metadata.st_size > 0 else { return nil }
            device = metadata.st_dev
            inode = metadata.st_ino
            seconds = metadata.st_mtimespec.tv_sec
            nanoseconds = metadata.st_mtimespec.tv_nsec
        }
    }

    private static let containerName = "rakazo-postgres"
    private static let maximumOutputBytes = 1_024 * 1_024
    private static let apiLabel = "com.apple.container.apiserver"
    // Matches the pinned native image shipped by Rakazo Desktop.
    private static let postgresImage = "docker.io/library/postgres@sha256:e17e86066e5ef83e0952a9347f5c792b7ece00972e2aa787a6986f471b3dd3d5"

    let stack: URL
    private let offlineLockFile: URL
    private let fileManager: FileManager
    private let trustedRuntime: (URL) -> Bool
    private let desktopIsRunning: () -> Bool
    private let command: Command
    private var offlineCache: (stamp: VolumeStamp, samples: [AIUsageSample])?

    init(
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        fileManager: FileManager = .default,
        trustedRuntime: @escaping (URL) -> Bool = RakazoNativeDatabase.isTrustedRuntime,
        desktopIsRunning: @escaping () -> Bool = RakazoNativeDatabase.isDesktopRunning,
        command: Command? = nil
    ) {
        stack = Self.stackDirectory(home: home)
        offlineLockFile = home.appendingPathComponent("Library/Caches/dev.wzz.zisla/rakazo-usage.lock")
        self.fileManager = fileManager
        self.trustedRuntime = trustedRuntime
        self.desktopIsRunning = desktopIsRunning
        self.command = command ?? { executable, arguments, input in
            try AIAgentProcessRunner.runSynchronously(
                executableURL: executable, arguments: arguments, standardInput: input,
                environment: ["HOME": home.path, "PATH": "/usr/bin:/bin:/usr/sbin:/sbin"],
                workingDirectoryURL: home, timeout: arguments.first == "stop" ? 35 : 10,
                maximumOutputBytes: Self.maximumOutputBytes, maximumErrorBytes: 4_096
            )
        }
    }

    static func stackDirectory(home: URL) -> URL {
        home.appendingPathComponent("Library/Application Support/Rakazo/stack", isDirectory: true)
    }

    static func isDesktopRunning() -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: "dev.rakazo.desktop").isEmpty
    }

    func readOnline(_ sql: String) throws -> Data? {
        guard let runtime = trustedCLI(), try runtimeState(runtime) == .running,
              try databaseIsRunning(runtime) else { return nil }
        return try sqlOutput(sql, runtime: runtime)
    }

    func withUsageReader(_ read: ((String) throws -> Data) throws -> [AIUsageSample]) throws -> [AIUsageSample]? {
        guard let runtime = trustedCLI() else { return nil }
        let state = try runtimeState(runtime)
        guard state != .unavailable else { return nil }
        let readSQL: (String) throws -> Data = { try self.sqlOutput($0, runtime: runtime) }
        if state == .running, try databaseIsRunning(runtime) { return try read(readSQL) }

        guard !desktopIsRunning(), let ports = nativePorts() else { return nil }
        let volume = vmRoot.appendingPathComponent("volumes/\(Self.containerName)/volume.img")
        guard VolumeStamp(url: volume) != nil else { return nil }
        let descriptor = try openOfflineLock()
        defer { close(descriptor) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0,
              let initialVolume = VolumeStamp(url: volume) else { return nil }
        if let offlineCache, offlineCache.stamp == initialVolume { return offlineCache.samples }

        switch try runtimeState(runtime) {
        case .unavailable: return nil
        case .unregistered:
            guard try bootstrapInitializedRuntime(runtime) else { return nil }
        case .running: break
        }
        guard !desktopIsRunning(), let container = try inspectDatabase(runtime),
              matchesNativeDatabase(container, port: ports.postgres, volume: volume) else { return nil }
        if container.status.state == "running" { return try read(readSQL) }
        guard container.status.state == "stopped" else { return nil }

        _ = try successfulOutput(command(runtime, ["start", Self.containerName], nil))
        guard let active = try inspectDatabase(runtime), active.status.state == "running",
              let generation = active.status.startedDate, generation != container.status.startedDate else {
            throw CocoaError(.fileReadUnknown)
        }

        let result = Result {
            try waitForDatabase(runtime)
            return try read(readSQL)
        }
        let restored = Result { try restoreStoppedDatabase(runtime, generation: generation) }
        let value = try result.get()
        if try restored.get(), let stamp = VolumeStamp(url: volume) {
            offlineCache = (stamp, value)
        }
        return value
    }

    private var vmRoot: URL { stack.appendingPathComponent("vm", isDirectory: true) }

    private func trustedCLI() -> URL? {
        let versions = try? fileManager.contentsOfDirectory(
            at: stack.appendingPathComponent("runtime", isDirectory: true),
            includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]
        )
        return (versions ?? []).filter { $0.lastPathComponent.hasPrefix("container-") }
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedDescending }
            .map { $0.appendingPathComponent("bin/container") }
            .first { fileManager.isExecutableFile(atPath: $0.path) && trustedRuntime($0) }
    }

    private func runtimeState(_ runtime: URL) throws -> RuntimeState {
        let result = try command(runtime, ["system", "status", "--format", "json"], nil)
        guard !result.didTimeout else { throw CocoaError(.fileReadUnknown) }
        if result.status != 0 {
            let state = try? JSONDecoder().decode(SystemStatus.self, from: result.standardOutput)
            return state?.status == "unregistered" ? .unregistered : .unavailable
        }
        let status = try JSONDecoder().decode(SystemStatus.self, from: result.standardOutput)
        guard status.status == "running", let path = status.paths?.appRoot,
              matchesPath(path, vmRoot) else { return .unavailable }
        return .running
    }

    private func databaseIsRunning(_ runtime: URL) throws -> Bool {
        let output = try successfulOutput(command(runtime, ["list", "--quiet"], nil))
        return String(decoding: output, as: UTF8.self).split(whereSeparator: \.isNewline).contains { $0 == Self.containerName }
    }

    private func nativePorts() -> NativePorts? {
        let url = stack.appendingPathComponent(".native-ports")
        let descriptor = open(url.path, O_RDONLY | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor)
        defer { try? file.close() }
        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG else { return nil }
        guard let data = try? file.read(upToCount: 257), data.count <= 256,
              let ports = try? JSONDecoder().decode(NativePorts.self, from: data),
              ports.database == "ours", (1...65_535).contains(ports.postgres) else { return nil }
        return ports
    }

    private func openOfflineLock() throws -> Int32 {
        // Keep the lock outside the database volume, which Virtualization must attach exclusively.
        try fileManager.createDirectory(at: offlineLockFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        let descriptor = open(offlineLockFile.path, O_RDWR | O_CREAT | O_NONBLOCK | O_NOFOLLOW | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else { throw CocoaError(.fileWriteUnknown) }
        var metadata = stat()
        guard fstat(descriptor, &metadata) == 0, metadata.st_mode & S_IFMT == S_IFREG,
              metadata.st_uid == getuid() else {
            close(descriptor)
            throw CocoaError(.fileWriteUnknown)
        }
        return descriptor
    }

    private func bootstrapInitializedRuntime(_ runtime: URL) throws -> Bool {
        guard fileManager.fileExists(atPath: vmRoot.appendingPathComponent("apiserver/apiserver.plist").path),
              !desktopIsRunning() else { return false }
        let installRoot = runtime.deletingLastPathComponent().deletingLastPathComponent()
        let executable = installRoot.appendingPathComponent("bin/container-apiserver")
        guard fileManager.isExecutableFile(atPath: executable.path), trustedRuntime(executable) else { return false }
        // The normal system start can fetch a missing VM image, so only register the installed daemon.
        let plist: [String: Any] = [
            "Label": Self.apiLabel,
            "ProgramArguments": [executable.path, "start"],
            "EnvironmentVariables": [
                "CONTAINER_APP_ROOT": vmRoot.path,
                "CONTAINER_INSTALL_ROOT": installRoot.path,
                "CONTAINER_LOG_ROOT": stack.appendingPathComponent("vm-logs").path,
            ],
            "LimitLoadToSessionType": ["Aqua", "Background", "System"],
            "RunAtLoad": true,
            "MachServices": [Self.apiLabel: true],
        ]
        let directory = fileManager.temporaryDirectory.appendingPathComponent("zisla-rakazo-\(UUID().uuidString)")
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? fileManager.removeItem(at: directory) }
        let file = directory.appendingPathComponent("apiserver.plist")
        try PropertyListSerialization.data(fromPropertyList: plist, format: .xml, options: 0).write(to: file)
        _ = try command(URL(fileURLWithPath: "/bin/launchctl"), ["bootstrap", "gui/\(getuid())", file.path], nil)
        // Another application may have registered this global service while the plist was prepared.
        return try runtimeState(runtime) == .running
    }

    private func inspectDatabase(_ runtime: URL) throws -> DatabaseContainer? {
        let result = try command(runtime, ["inspect", Self.containerName], nil)
        guard !result.didTimeout else { throw CocoaError(.fileReadUnknown) }
        guard result.status == 0 else { return nil }
        let output = try successfulOutput(result)
        return try JSONDecoder().decode([DatabaseContainer].self, from: output).first { $0.id == Self.containerName }
    }

    private func matchesNativeDatabase(_ container: DatabaseContainer, port: Int, volume: URL) -> Bool {
        let config = container.configuration
        guard config.image.reference == Self.postgresImage,
              config.initProcess.executable == "docker-entrypoint.sh", config.initProcess.arguments == ["postgres"],
              config.mounts.count == 1, let mount = config.mounts.first,
              mount.destination == "/var/lib/postgresql/data", matchesPath(mount.source, volume),
              config.publishedSockets.isEmpty, config.publishedPorts.count == 1,
              let published = config.publishedPorts.first else { return false }
        return published.hostAddress == "127.0.0.1" && published.hostPort == port
            && published.containerPort == 5432 && published.proto == "tcp" && published.count == 1
    }

    private func waitForDatabase(_ runtime: URL) throws {
        for _ in 0..<12 {
            let result = try command(runtime, [
                "exec", Self.containerName, "pg_isready", "-q", "-U", "rakazo", "-d", "rakazo",
            ], nil)
            guard !result.didTimeout else { break }
            if result.status == 0 { return }
            Thread.sleep(forTimeInterval: 0.25)
        }
        throw CocoaError(.fileReadUnknown)
    }

    private func restoreStoppedDatabase(_ runtime: URL, generation: String) throws -> Bool {
        guard !desktopIsRunning(), try runtimeState(runtime) == .running,
              let database = try inspectDatabase(runtime), database.status.state == "running",
              database.status.startedDate == generation, !desktopIsRunning() else { return false }
        _ = try successfulOutput(command(runtime, ["stop", "--time", "30", Self.containerName], nil))
        return true
    }

    private func sqlOutput(_ sql: String, runtime: URL) throws -> Data {
        // Socket authentication needs no credentials. Bypass user psql startup files.
        try successfulOutput(command(runtime, [
            "exec", "--interactive", Self.containerName, "psql", "-X", "-qAt",
            "-v", "ON_ERROR_STOP=1", "-U", "rakazo", "-d", "rakazo",
        ], Data(sql.utf8)))
    }

    private func successfulOutput(_ result: AIAgentProcessOutput) throws -> Data {
        guard result.status == 0, !result.didTimeout else { throw CocoaError(.fileReadUnknown) }
        guard result.standardOutput.count < Self.maximumOutputBytes else { throw CocoaError(.fileReadTooLarge) }
        return result.standardOutput
    }

    private func matchesPath(_ path: String, _ expected: URL) -> Bool {
        URL(fileURLWithPath: path).resolvingSymlinksInPath().standardizedFileURL.path ==
            expected.resolvingSymlinksInPath().standardizedFileURL.path
    }

    static func isTrustedRuntime(_ url: URL) -> Bool {
        let identifier = url.lastPathComponent == "container" ? "cli" : "apiserver"
        var code: SecStaticCode?
        var requirement: SecRequirement?
        let rule = "anchor apple generic and identifier \"com.apple.container.\(identifier)\" "
            + "and certificate leaf[subject.OU] = \"UPBK2H6LZM\""
        let flags = SecCSFlags(rawValue: kSecCSStrictValidate | kSecCSCheckAllArchitectures)
        return SecStaticCodeCreateWithPath(url as CFURL, [], &code) == errSecSuccess
            && SecRequirementCreateWithString(rule as CFString, [], &requirement) == errSecSuccess
            && code.map { SecStaticCodeCheckValidity($0, flags, requirement) } == errSecSuccess
    }
}
