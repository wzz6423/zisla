import Combine
import Darwin
import Foundation
import Security
import ZislaCore

public struct LiveActivityServerConfiguration: Codable, Equatable, Sendable {
    public var httpEnabled: Bool
    public var httpPort: UInt16

    public init(httpEnabled: Bool = false, httpPort: UInt16 = LiveActivityPaths.defaultHTTPPort) {
        self.httpEnabled = httpEnabled
        self.httpPort = httpPort
    }
}

public enum LiveActivityServerError: Error, Equatable, Sendable {
    case invalidSocketPath
    case unsafeSocketPath
    case socketAlreadyInUse
    case nonLoopbackHostRejected
    case bindFailed(Int32)
    case listenFailed(Int32)
    case tokenFailure
    case configurationFailure
}

/// Manages the local Unix domain socket (`0600`) and optional opt-in loopback (`127.0.0.1`) HTTP JSON API.
@MainActor
public final class LiveActivityServer: ObservableObject {
    public static let defaultMaxConcurrentClients = 16
    public static let defaultRateLimitRequests = 120
    public static let defaultRateLimitWindowSeconds: TimeInterval = 10

    @Published public private(set) var isSocketRunning = false
    @Published public private(set) var isHTTPRunning = false
    @Published public private(set) var httpEnabled = false
    @Published public private(set) var boundHTTPPort: UInt16?
    @Published public private(set) var lastError: String?
    @Published public private(set) var bearerToken: String

    public let directoryURL: URL
    public let socketURL: URL
    public let tokenURL: URL
    public let configURL: URL

    public var httpEndpointURL: URL? {
        guard isHTTPRunning, let port = boundHTTPPort else { return nil }
        return URL(string: "http://127.0.0.1:\(port)/v1/live-activities")
    }

    private let httpHost: String
    private let repository: AIStateRepository
    private var configuration: LiveActivityServerConfiguration
    private let transport: LiveActivityTransport
    private var onActivitiesChanged: (@MainActor ([LiveActivityRecord]) -> Void)?

    public init(
        directoryURL: URL = AppPaths.applicationSupport,
        repository: AIStateRepository? = nil,
        httpHost: String = "127.0.0.1",
        defaultHTTPPort: UInt16 = LiveActivityPaths.defaultHTTPPort,
        maxConcurrentClients: Int = LiveActivityServer.defaultMaxConcurrentClients,
        rateLimitRequests: Int = LiveActivityServer.defaultRateLimitRequests,
        rateLimitWindowSeconds: TimeInterval = LiveActivityServer.defaultRateLimitWindowSeconds,
        onActivitiesChanged: (@MainActor ([LiveActivityRecord]) -> Void)? = nil
    ) {
        self.directoryURL = directoryURL
        socketURL = LiveActivityPaths.socketURL(in: directoryURL)
        tokenURL = LiveActivityPaths.tokenURL(in: directoryURL)
        configURL = LiveActivityPaths.configURL(in: directoryURL)
        self.httpHost = httpHost
        let resolvedRepository = repository ?? AIStateRepository(directoryURL: directoryURL)
        self.repository = resolvedRepository
        self.onActivitiesChanged = onActivitiesChanged

        let loadedConfig = (try? LiveActivitySecureFiles.loadConfiguration(from: configURL))
            ?? LiveActivityServerConfiguration(httpEnabled: false, httpPort: defaultHTTPPort)
        configuration = loadedConfig
        httpEnabled = loadedConfig.httpEnabled

        let initialToken = loadedConfig.httpEnabled
            ? ((try? LiveActivitySecureFiles.loadOrCreateToken(at: tokenURL)) ?? "")
            : (LiveActivitySecureFiles.loadExistingToken(at: tokenURL) ?? "")
        bearerToken = initialToken

        transport = LiveActivityTransport(
            directoryURL: directoryURL,
            socketURL: socketURL,
            httpHost: httpHost,
            repository: resolvedRepository,
            bearerToken: initialToken,
            maxConcurrentClients: maxConcurrentClients,
            rateLimitRequests: rateLimitRequests,
            rateLimitWindowSeconds: rateLimitWindowSeconds
        )
        transport.setChangeHandler { [weak self] records in
            Task { @MainActor [weak self] in
                self?.onActivitiesChanged?(records)
            }
        }
    }

    isolated deinit {
        transport.stopAll()
    }

    public func setOnActivitiesChanged(_ handler: (@MainActor ([LiveActivityRecord]) -> Void)?) {
        onActivitiesChanged = handler
    }

    public nonisolated static func isLoopbackHost(_ host: String) -> Bool {
        host == "127.0.0.1"
    }

    /// Compares two strings in constant time over UTF-8 bytes without returning early on length or byte mismatch.
    public nonisolated static func constantTimeEquals(_ lhs: String, _ rhs: String) -> Bool {
        let a = Array(lhs.utf8)
        let b = Array(rhs.utf8)
        let maxCount = max(a.count, b.count)
        var diff: UInt8 = a.count == b.count ? 0 : 1
        for index in 0..<maxCount {
            let x = index < a.count ? a[index] : 0
            let y = index < b.count ? b[index] : 0
            diff |= x ^ y
        }
        return diff == 0
    }

    @discardableResult
    public func start() -> Bool {
        lastError = nil
        do {
            if !isSocketRunning {
                try transport.startUnixSocket()
                isSocketRunning = true
            }
            if configuration.httpEnabled, !isHTTPRunning {
                if bearerToken.isEmpty {
                    let token = try LiveActivitySecureFiles.loadOrCreateToken(at: tokenURL)
                    bearerToken = token
                    transport.updateBearerToken(token)
                }
                let port = try transport.startHTTP(port: configuration.httpPort)
                boundHTTPPort = port
                isHTTPRunning = true
            }
            return true
        } catch {
            lastError = "\(error)"
            return false
        }
    }

    public func stop() {
        transport.stopAll()
        isSocketRunning = false
        isHTTPRunning = false
        boundHTTPPort = nil
    }

    public func setHTTPEnabled(_ enabled: Bool) throws {
        lastError = nil
        var nextConfig = configuration
        nextConfig.httpEnabled = enabled
        if enabled {
            do {
                guard Self.isLoopbackHost(httpHost) else {
                    throw LiveActivityServerError.nonLoopbackHostRejected
                }
                if bearerToken.isEmpty {
                    let token = try LiveActivitySecureFiles.loadOrCreateToken(at: tokenURL)
                    bearerToken = token
                    transport.updateBearerToken(token)
                }
                var startedPort: UInt16?
                if !isHTTPRunning {
                    startedPort = try transport.startHTTP(port: configuration.httpPort)
                }
                do {
                    try LiveActivitySecureFiles.saveConfiguration(nextConfig, to: configURL)
                } catch {
                    if startedPort != nil {
                        transport.stopHTTP()
                    }
                    throw error
                }
                if let startedPort {
                    boundHTTPPort = startedPort
                    isHTTPRunning = true
                }
                configuration = nextConfig
                httpEnabled = true
            } catch {
                lastError = "\(error)"
                throw error
            }
        } else {
            do {
                try LiveActivitySecureFiles.saveConfiguration(nextConfig, to: configURL)
                transport.stopHTTP()
                isHTTPRunning = false
                boundHTTPPort = nil
                configuration = nextConfig
                httpEnabled = false
            } catch {
                lastError = "\(error)"
                throw error
            }
        }
    }

    @discardableResult
    public func rotateToken() throws -> String {
        let token = try LiveActivitySecureFiles.rotateToken(at: tokenURL)
        bearerToken = token
        transport.updateBearerToken(token)
        return token
    }

    @discardableResult
    public func pushLocal(_ payload: LiveActivityPayload, at now: Date = .now) throws -> LiveActivityRecord {
        let record = try repository.pushLiveActivity(payload, at: now)
        let all = try repository.loadLiveActivities(at: now)
        onActivitiesChanged?(all)
        return record
    }

    @discardableResult
    public func removeLocal(id: String, at now: Date = .now) throws -> Bool {
        let removed = try repository.removeLiveActivity(id: id)
        let all = try repository.loadLiveActivities(at: now)
        onActivitiesChanged?(all)
        return removed
    }
}

private enum LiveActivitySecureFiles {
    static func ensurePrivateDirectory(_ directoryURL: URL) throws {
        var info = stat()
        if lstat(directoryURL.path, &info) != 0 {
            guard errno == ENOENT else { throw LiveActivityServerError.unsafeSocketPath }
            try FileManager.default.createDirectory(
                at: directoryURL,
                withIntermediateDirectories: true,
                attributes: [.posixPermissions: NSNumber(value: 0o700)]
            )
            guard lstat(directoryURL.path, &info) == 0 else {
                throw LiveActivityServerError.unsafeSocketPath
            }
        }
        guard (info.st_mode & S_IFMT) == S_IFDIR, info.st_uid == getuid() else {
            throw LiveActivityServerError.unsafeSocketPath
        }
        if (info.st_mode & 0o077) != 0 {
            guard chmod(directoryURL.path, 0o700) == 0 else {
                throw LiveActivityServerError.unsafeSocketPath
            }
        }
    }

    static func loadExistingToken(at url: URL) -> String? {
        guard let existing = readRegularPrivateFile(at: url, maximumBytes: 256) else { return nil }
        let token = String(decoding: existing, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard token.count >= 32, token.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
            return nil
        }
        return token
    }

    static func loadOrCreateToken(at url: URL) throws -> String {
        try ensurePrivateDirectory(url.deletingLastPathComponent())
        if let token = loadExistingToken(at: url) {
            return token
        }
        return try rotateToken(at: url)
    }

    static func rotateToken(at url: URL) throws -> String {
        try ensurePrivateDirectory(url.deletingLastPathComponent())
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else {
            throw LiveActivityServerError.tokenFailure
        }
        let token = bytes.map { String(format: "%02x", $0) }.joined()
        try writePrivateFileAtomically(Data(token.utf8), to: url, error: .tokenFailure)
        return token
    }

    static func loadConfiguration(from url: URL) throws -> LiveActivityServerConfiguration {
        guard let data = readRegularPrivateFile(at: url, maximumBytes: 4096) else {
            throw LiveActivityServerError.configurationFailure
        }
        return try JSONDecoder().decode(LiveActivityServerConfiguration.self, from: data)
    }

    static func saveConfiguration(_ configuration: LiveActivityServerConfiguration, to url: URL) throws {
        try ensurePrivateDirectory(url.deletingLastPathComponent())
        let data = try JSONEncoder().encode(configuration)
        try writePrivateFileAtomically(data, to: url, error: .configurationFailure)
    }

    private static func readRegularPrivateFile(at url: URL, maximumBytes: Int) -> Data? {
        let fd = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK)
        guard fd >= 0 else { return nil }
        defer { close(fd) }
        var info = stat()
        guard fstat(fd, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFREG,
              info.st_uid == getuid(),
              info.st_nlink == 1,
              (info.st_mode & 0o077) == 0,
              info.st_size >= 0, info.st_size <= maximumBytes
        else { return nil }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        return try? handle.read(upToCount: maximumBytes)
    }

    private static func writePrivateFileAtomically(
        _ data: Data,
        to destination: URL,
        error failure: LiveActivityServerError
    ) throws {
        var existing = stat()
        if lstat(destination.path, &existing) == 0 {
            guard (existing.st_mode & S_IFMT) == S_IFREG,
                  existing.st_uid == getuid(),
                  existing.st_nlink == 1
            else { throw failure }
        }
        let tempURL = destination.deletingLastPathComponent()
            .appendingPathComponent(".\(destination.lastPathComponent).\(UUID().uuidString).tmp", isDirectory: false)
        let fd = open(tempURL.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { throw failure }
        var keepTemp = false
        defer {
            close(fd)
            if !keepTemp { unlink(tempURL.path) }
        }
        guard fchmod(fd, 0o600) == 0 else { throw failure }
        let wrote = data.withUnsafeBytes { raw -> Bool in
            guard let base = raw.baseAddress else { return true }
            var offset = 0
            while offset < raw.count {
                let n = Darwin.write(fd, base.advanced(by: offset), raw.count - offset)
                if n < 0 {
                    if errno == EINTR { continue }
                    return false
                }
                if n == 0 { return false }
                offset += n
            }
            return true
        }
        guard wrote, fsync(fd) == 0, rename(tempURL.path, destination.path) == 0 else {
            throw failure
        }
        keepTemp = true
    }
}

private final class LiveActivityTransport: @unchecked Sendable {
    private let maximumHeaderBytes = 8 * 1024

    private let directoryURL: URL
    private let socketURL: URL
    private let httpHost: String
    private let repository: AIStateRepository
    private let maxConcurrentClients: Int
    private let rateLimitRequests: Int
    private let rateLimitWindowSeconds: TimeInterval

    private let stateLock = NSLock()
    private var bearerToken: String
    private var boundSocketIdentity: (dev: dev_t, ino: ino_t)?
    private var boundHTTPPort: UInt16?
    private var activeClients = 0
    private var requestTimestamps: [Date] = []
    private var onChange: (@Sendable ([LiveActivityRecord]) -> Void)?

    private let acceptQueue = DispatchQueue(label: "dev.zisla.live-activity.accept")
    private let clientQueue = DispatchQueue(label: "dev.zisla.live-activity.client", attributes: .concurrent)

    private var unixSource: DispatchSourceRead?
    private var httpSource: DispatchSourceRead?
    private var httpCancelDone: DispatchSemaphore?

    init(
        directoryURL: URL,
        socketURL: URL,
        httpHost: String,
        repository: AIStateRepository,
        bearerToken: String,
        maxConcurrentClients: Int,
        rateLimitRequests: Int,
        rateLimitWindowSeconds: TimeInterval
    ) {
        self.directoryURL = directoryURL
        self.socketURL = socketURL
        self.httpHost = httpHost
        self.repository = repository
        self.bearerToken = bearerToken
        self.maxConcurrentClients = max(1, maxConcurrentClients)
        self.rateLimitRequests = max(1, rateLimitRequests)
        self.rateLimitWindowSeconds = max(0.1, rateLimitWindowSeconds)
    }

    func setChangeHandler(_ handler: (@Sendable ([LiveActivityRecord]) -> Void)?) {
        stateLock.withLock { onChange = handler }
    }

    func updateBearerToken(_ token: String) {
        stateLock.withLock { bearerToken = token }
    }

    func startUnixSocket() throws {
        try LiveActivitySecureFiles.ensurePrivateDirectory(directoryURL)
        guard var address = LiveActivityPaths.makeUnixAddress(path: socketURL.path) else {
            throw LiveActivityServerError.invalidSocketPath
        }
        try prepareSocketPath(address: address)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw LiveActivityServerError.bindFailed(errno) }
        configureListeningSocket(fd)

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        guard bindResult == 0 else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.bindFailed(code)
        }
        guard chmod(socketURL.path, 0o600) == 0 else {
            let code = errno
            close(fd)
            unlink(socketURL.path)
            throw LiveActivityServerError.bindFailed(code)
        }
        var info = stat()
        guard lstat(socketURL.path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFSOCK,
              info.st_uid == getuid(),
              (info.st_mode & 0o777) == 0o600
        else {
            close(fd)
            unlink(socketURL.path)
            throw LiveActivityServerError.unsafeSocketPath
        }
        guard listen(fd, 16) == 0 else {
            let code = errno
            close(fd)
            unlink(socketURL.path)
            throw LiveActivityServerError.listenFailed(code)
        }

        stateLock.withLock {
            boundSocketIdentity = (info.st_dev, info.st_ino)
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: acceptQueue)
        source.setEventHandler { [weak self] in
            self?.acceptLoop(listenFD: fd, isHTTP: false)
        }
        source.setCancelHandler {
            close(fd)
        }
        stateLock.withLock { unixSource = source }
        source.resume()
    }

    func startHTTP(port: UInt16) throws -> UInt16 {
        guard LiveActivityServer.isLoopbackHost(httpHost) else {
            throw LiveActivityServerError.nonLoopbackHostRejected
        }
        // Wait only on restart after an asynchronous stopHTTP() so rapid off->on toggles reuse the port cleanly.
        if let previousDone = stateLock.withLock({ () -> DispatchSemaphore? in
            guard httpSource == nil else { return nil }
            let done = httpCancelDone
            httpCancelDone = nil
            return done
        }) {
            _ = previousDone.wait(timeout: .now() + 1)
        }
        let fd = socket(AF_INET, SOCK_STREAM, 0)
        guard fd >= 0 else { throw LiveActivityServerError.bindFailed(errno) }
        var reuse: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &reuse, socklen_t(MemoryLayout<Int32>.size))
        configureListeningSocket(fd)

        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = port.bigEndian
        address.sin_addr.s_addr = INADDR_LOOPBACK.bigEndian

        let bindResult = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard bindResult == 0 else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.bindFailed(code)
        }

        var bound = sockaddr_in()
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        guard withUnsafeMutablePointer(to: &bound, { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                getsockname(fd, $0, &length)
            }
        }) == 0 else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.bindFailed(code)
        }
        let actualPort = UInt16(bigEndian: bound.sin_port)

        guard listen(fd, 16) == 0 else {
            let code = errno
            close(fd)
            throw LiveActivityServerError.listenFailed(code)
        }

        let done = DispatchSemaphore(value: 0)
        stateLock.withLock {
            boundHTTPPort = actualPort
            httpCancelDone = done
        }
        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: acceptQueue)
        source.setEventHandler { [weak self] in
            self?.acceptLoop(listenFD: fd, isHTTP: true)
        }
        source.setCancelHandler {
            close(fd)
            done.signal()
        }
        stateLock.withLock { httpSource = source }
        source.resume()
        return actualPort
    }

    func stopHTTP() {
        let source = stateLock.withLock { () -> DispatchSourceRead? in
            let current = httpSource
            httpSource = nil
            boundHTTPPort = nil
            return current
        }
        source?.cancel()
    }

    func stopAll() {
        let (unix, http, identity) = stateLock.withLock {
            () -> (DispatchSourceRead?, DispatchSourceRead?, (dev: dev_t, ino: ino_t)?) in
            let tuple = (unixSource, httpSource, boundSocketIdentity)
            unixSource = nil
            httpSource = nil
            boundSocketIdentity = nil
            boundHTTPPort = nil
            return tuple
        }
        http?.cancel()
        unix?.cancel()
        if let identity {
            unlinkSocketIfMatching(path: socketURL.path, identity: identity)
        }
    }

    private func prepareSocketPath(address: sockaddr_un) throws {
        var info = stat()
        guard lstat(socketURL.path, &info) == 0 else {
            if errno == ENOENT { return }
            throw LiveActivityServerError.unsafeSocketPath
        }
        guard (info.st_mode & S_IFMT) == S_IFSOCK, info.st_uid == getuid() else {
            throw LiveActivityServerError.unsafeSocketPath
        }
        let probe = socket(AF_UNIX, SOCK_STREAM, 0)
        guard probe >= 0 else { throw LiveActivityServerError.unsafeSocketPath }
        defer { close(probe) }
        var mutableAddress = address
        let result = withUnsafePointer(to: &mutableAddress) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(probe, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        if result == 0 {
            throw LiveActivityServerError.socketAlreadyInUse
        }
        guard errno == ECONNREFUSED else {
            throw LiveActivityServerError.unsafeSocketPath
        }
        guard unlink(socketURL.path) == 0 else {
            throw LiveActivityServerError.unsafeSocketPath
        }
    }

    private func unlinkSocketIfMatching(path: String, identity: (dev: dev_t, ino: ino_t)) {
        var info = stat()
        guard lstat(path, &info) == 0,
              (info.st_mode & S_IFMT) == S_IFSOCK,
              info.st_dev == identity.dev,
              info.st_ino == identity.ino
        else { return }
        unlink(path)
    }

    private func configureListeningSocket(_ fd: Int32) {
        var noSigPipe: Int32 = 1
        _ = setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
        let flags = fcntl(fd, F_GETFL, 0)
        if flags >= 0 {
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)
        }
        let fdFlags = fcntl(fd, F_GETFD, 0)
        if fdFlags >= 0 {
            _ = fcntl(fd, F_SETFD, fdFlags | FD_CLOEXEC)
        }
    }

    private func acceptLoop(listenFD: Int32, isHTTP: Bool) {
        while true {
            let clientFD = accept(listenFD, nil, nil)
            if clientFD < 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { return }
                if errno == EINTR { continue }
                return
            }
            var noSigPipe: Int32 = 1
            _ = setsockopt(clientFD, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            // Darwin inherits O_NONBLOCK from the listening socket; clear it so SO_RCVTIMEO/SO_SNDTIMEO apply cleanly.
            let clientFlags = fcntl(clientFD, F_GETFL, 0)
            if clientFlags >= 0 {
                _ = fcntl(clientFD, F_SETFL, clientFlags & ~O_NONBLOCK)
            }
            var timeout = timeval(tv_sec: 2, tv_usec: 0)
            _ = setsockopt(clientFD, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
            _ = setsockopt(clientFD, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))

            let accepted = stateLock.withLock { () -> Bool in
                guard activeClients < maxConcurrentClients else { return false }
                activeClients += 1
                return true
            }
            guard accepted else {
                if isHTTP {
                    writeHTTPResponse(fd: clientFD, status: "503 Service Unavailable", body: .failure("server busy"))
                } else {
                    writeJSONLine(fd: clientFD, response: .failure("server busy"))
                }
                close(clientFD)
                continue
            }

            clientQueue.async { [weak self] in
                defer {
                    close(clientFD)
                    self?.stateLock.withLock { self?.activeClients -= 1 }
                }
                if isHTTP {
                    self?.handleHTTPClient(fd: clientFD)
                } else {
                    self?.handleUnixClient(fd: clientFD)
                }
            }
        }
    }

    private func consumeRateLimitSlot() -> Bool {
        let now = Date()
        return stateLock.withLock {
            requestTimestamps.removeAll { now.timeIntervalSince($0) >= rateLimitWindowSeconds }
            guard requestTimestamps.count < rateLimitRequests else { return false }
            requestTimestamps.append(now)
            return true
        }
    }

    private func handleUnixClient(fd: Int32) {
        guard let data = readLineOrEOF(from: fd, limit: LiveActivityPayload.maximumPayloadBytes + 1) else {
            writeJSONLine(fd: fd, response: .failure(LiveActivityValidationError.payloadTooLarge.description))
            return
        }
        guard consumeRateLimitSlot() else {
            writeJSONLine(fd: fd, response: .failure("rate limit exceeded"))
            return
        }
        let request: LiveActivityRequest
        do {
            request = try LiveActivityRequest.decode(data: data)
        } catch {
            writeJSONLine(fd: fd, response: .failure("\(error)"))
            return
        }
        let (_, response) = execute(request)
        writeJSONLine(fd: fd, response: response)
    }

    private func handleHTTPClient(fd: Int32) {
        guard let (headBytes, initialBody) = readHTTPHeaders(from: fd, limit: maximumHeaderBytes) else {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid HTTP headers"))
            return
        }
        guard let headText = String(data: headBytes, encoding: .utf8) else {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid HTTP headers"))
            return
        }
        let lines = headText.split(separator: "\r\n", omittingEmptySubsequences: false)
        guard let requestLine = lines.first else {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("missing request line"))
            return
        }
        let parts = requestLine.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count == 3, parts[2].hasPrefix("HTTP/1.") else {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid request line"))
            return
        }
        let method = String(parts[0])
        let target = String(parts[1])

        var headers: [String: String] = [:]
        for line in lines.dropFirst() where !line.isEmpty {
            guard let colon = line.firstIndex(of: ":") else {
                writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("malformed header"))
                return
            }
            let key = line[..<colon].trimmingCharacters(in: .whitespaces).lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            if headers[key] != nil {
                writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("duplicate header"))
                return
            }
            headers[key] = value
        }

        if let host = headers["host"], !isAllowedHostHeader(host) {
            writeHTTPResponse(fd: fd, status: "403 Forbidden", body: .failure("forbidden host"))
            return
        }

        let currentToken = stateLock.withLock { bearerToken }
        guard let authorization = headers["authorization"],
              authorization.hasPrefix("Bearer "),
              !currentToken.isEmpty,
              LiveActivityServer.constantTimeEquals(String(authorization.dropFirst(7)), currentToken)
        else {
            writeHTTPResponse(fd: fd, status: "401 Unauthorized", body: .failure("unauthorized"))
            return
        }

        guard consumeRateLimitSlot() else {
            writeHTTPResponse(fd: fd, status: "429 Too Many Requests", body: .failure("rate limit exceeded"))
            return
        }

        if headers["transfer-encoding"] != nil {
            writeHTTPResponse(fd: fd, status: "413 Payload Too Large", body: .failure("chunked encoding is not supported"))
            return
        }

        let contentLength: Int
        if let rawLength = headers["content-length"] {
            guard let parsed = Int(rawLength), parsed >= 0 else {
                writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid content-length"))
                return
            }
            guard parsed <= LiveActivityPayload.maximumPayloadBytes else {
                writeHTTPResponse(fd: fd, status: "413 Payload Too Large", body: .failure(LiveActivityValidationError.payloadTooLarge.description))
                return
            }
            contentLength = parsed
        } else {
            contentLength = 0
        }

        if let expect = headers["expect"],
           expect.lowercased() == "100-continue",
           contentLength > 0,
           initialBody.count < contentLength {
            writeAll(Data("HTTP/1.1 100 Continue\r\n\r\n".utf8), to: fd)
        }

        guard let body = readExactBody(from: fd, prefix: initialBody, totalLength: contentLength) else {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("incomplete request body"))
            return
        }

        let request: LiveActivityRequest
        do {
            switch (method, target) {
            case ("GET", "/v1/live-activities"):
                request = LiveActivityRequest(command: .list)
            case ("POST", "/v1/live-activities"):
                let payload = try LiveActivityPayload.decode(data: body)
                request = LiveActivityRequest(command: .push, payload: payload)
            case ("PUT", let path) where path.hasPrefix("/v1/live-activities/"):
                let id = String(path.dropFirst("/v1/live-activities/".count))
                guard LiveActivityPayload.isValidID(id) else {
                    writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid id"))
                    return
                }
                let payload = try LiveActivityPayload.decode(data: body)
                guard payload.id == id else {
                    writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("path id does not match payload id"))
                    return
                }
                request = LiveActivityRequest(command: .update, payload: payload, id: id)
            case ("DELETE", let path) where path.hasPrefix("/v1/live-activities/"):
                let id = String(path.dropFirst("/v1/live-activities/".count))
                guard LiveActivityPayload.isValidID(id) else {
                    writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid id"))
                    return
                }
                request = LiveActivityRequest(command: .remove, id: id)
            default:
                writeHTTPResponse(fd: fd, status: "404 Not Found", body: .failure("not found"))
                return
            }
        } catch let error as LiveActivityValidationError {
            let status = error == .payloadTooLarge ? "413 Payload Too Large" : "400 Bad Request"
            writeHTTPResponse(fd: fd, status: status, body: .failure(error.description))
            return
        } catch {
            writeHTTPResponse(fd: fd, status: "400 Bad Request", body: .failure("invalid request"))
            return
        }

        let (status, response) = execute(request)
        writeHTTPResponse(fd: fd, status: status, body: response)
    }

    private func isAllowedHostHeader(_ rawHost: String) -> Bool {
        let lowered = rawHost.lowercased()
        if lowered == "127.0.0.1" || lowered == "localhost" { return true }
        guard let port = stateLock.withLock({ boundHTTPPort }) else { return false }
        return lowered == "127.0.0.1:\(port)" || lowered == "localhost:\(port)"
    }

    private func execute(_ request: LiveActivityRequest) -> (status: String, response: LiveActivityResponse) {
        let now = Date()
        do {
            switch request.command {
            case .list:
                let activities = try repository.loadLiveActivities(at: now)
                return ("200 OK", LiveActivityResponse(ok: true, activities: activities))
            case .push:
                guard let payload = request.payload else {
                    return ("400 Bad Request", .failure("missing payload"))
                }
                let record = try repository.pushLiveActivity(payload, at: now)
                notifyActivitiesChanged(at: now)
                return ("200 OK", LiveActivityResponse(ok: true, activity: record))
            case .update:
                guard let payload = request.payload else {
                    return ("400 Bad Request", .failure("missing payload"))
                }
                guard let record = try repository.updateLiveActivity(payload, at: now) else {
                    return ("404 Not Found", .failure("activity not found"))
                }
                notifyActivitiesChanged(at: now)
                return ("200 OK", LiveActivityResponse(ok: true, activity: record))
            case .remove:
                guard let id = request.id else {
                    return ("400 Bad Request", .failure("missing id"))
                }
                guard try repository.removeLiveActivity(id: id) else {
                    return ("404 Not Found", .failure("activity not found"))
                }
                notifyActivitiesChanged(at: now)
                return ("200 OK", LiveActivityResponse(ok: true))
            }
        } catch let error as AIStateRepositoryError {
            return ("409 Conflict", .failure("\(error)"))
        } catch {
            return ("500 Internal Server Error", .failure("storage error"))
        }
    }

    private func notifyActivitiesChanged(at date: Date) {
        guard let handler = stateLock.withLock({ onChange }) else { return }
        if let records = try? repository.loadLiveActivities(at: date) {
            handler(records)
        }
    }

    private func readLineOrEOF(from fd: Int32, limit: Int) -> Data? {
        var buffer = [UInt8](repeating: 0, count: 4096)
        var collected = Data()
        while true {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if count == 0 { break }
            if let newline = buffer[0..<count].firstIndex(of: 0x0A) {
                let slice = buffer[0..<newline]
                if collected.count + slice.count > LiveActivityPayload.maximumPayloadBytes { return nil }
                collected.append(contentsOf: slice)
                return collected
            }
            if collected.count + count > limit { return nil }
            collected.append(contentsOf: buffer[0..<count])
        }
        return collected.count <= LiveActivityPayload.maximumPayloadBytes ? collected : nil
    }

    private func readHTTPHeaders(from fd: Int32, limit: Int) -> (headers: Data, remainder: Data)? {
        let delimiter = Data([0x0D, 0x0A, 0x0D, 0x0A])
        var buffer = [UInt8](repeating: 0, count: 2048)
        var collected = Data()
        while true {
            let count = Darwin.read(fd, &buffer, buffer.count)
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if count == 0 { return nil }
            collected.append(contentsOf: buffer[0..<count])
            if let range = collected.range(of: delimiter) {
                let headers = collected.subdata(in: 0..<range.lowerBound)
                guard headers.count <= limit else { return nil }
                let remainder = collected.subdata(in: range.upperBound..<collected.count)
                return (headers, remainder)
            }
            if collected.count > limit + delimiter.count { return nil }
        }
    }

    private func readExactBody(from fd: Int32, prefix: Data, totalLength: Int) -> Data? {
        if prefix.count > totalLength { return nil }
        var body = prefix
        var buffer = [UInt8](repeating: 0, count: 4096)
        while body.count < totalLength {
            let remaining = totalLength - body.count
            let count = Darwin.read(fd, &buffer, min(buffer.count, remaining))
            if count < 0 {
                if errno == EINTR { continue }
                return nil
            }
            if count == 0 { return nil }
            body.append(contentsOf: buffer[0..<count])
        }
        return body
    }

    private func writeJSONLine(fd: Int32, response: LiveActivityResponse) {
        guard var data = try? LiveActivityResponse.makeEncoder().encode(response) else { return }
        data.append(0x0A)
        writeAll(data, to: fd)
    }

    private func writeHTTPResponse(fd: Int32, status: String, body: LiveActivityResponse) {
        let json = (try? LiveActivityResponse.makeEncoder().encode(body)) ?? Data(#"{"ok":false,"error":"encode error"}"#.utf8)
        let header = "HTTP/1.1 \(status)\r\nContent-Type: application/json; charset=utf-8\r\nContent-Length: \(json.count)\r\nCache-Control: no-store\r\nX-Content-Type-Options: nosniff\r\nConnection: close\r\n\r\n"
        var payload = Data(header.utf8)
        payload.append(json)
        writeAll(payload, to: fd)
    }

    private func writeAll(_ data: Data, to fd: Int32) {
        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            var sent = 0
            while sent < raw.count {
                let count = Darwin.write(fd, base.advanced(by: sent), raw.count - sent)
                if count < 0 {
                    if errno == EINTR { continue }
                    return
                }
                if count == 0 { return }
                sent += count
            }
        }
    }
}

public enum LiveActivityNoticeBridge {
    public static let prefix = "live-activity-"

    public static func noticeID(for activityID: String) -> String {
        prefix + activityID
    }

    public static func notice(
        from record: LiveActivityRecord,
        now: Date = .now
    ) -> (notice: IslandNotice, expiresAfter: Double?)? {
        guard record.payload.showInCollapsed, !record.isExpired(at: now) else { return nil }
        let detailParts = [record.payload.subtitle, record.payload.value]
            .compactMap { $0 }
            .filter { !$0.isEmpty }
        let notice = IslandNotice(
            id: noticeID(for: record.id),
            title: record.payload.title,
            detail: detailParts.isEmpty ? nil : detailParts.joined(separator: " · "),
            kind: noticeKind(for: record.payload.tone),
            side: .right,
            createdAt: record.updatedAt,
            progress: record.payload.progress,
            style: .status,
            symbolName: record.payload.symbol
        )
        let expiresAfter = record.expiresAt.map { max(0.01, $0.timeIntervalSince(now)) }
        return (notice, expiresAfter)
    }

    @MainActor
    public static func reconcile(
        records: [LiveActivityRecord],
        into queue: SideNoticeQueue,
        now: Date = .now
    ) {
        let desired = LiveActivityRecord.sorted(records).compactMap { notice(from: $0, now: now) }
        let keepIDs = Set(desired.map(\.notice.id))
        queue.removeAll(withIDPrefix: prefix, except: keepIDs)
        for item in desired {
            let existing = (queue.left + queue.right).first { $0.id == item.notice.id }
            if existing == item.notice {
                continue
            }
            queue.enqueue(item.notice, expiresAfter: item.expiresAfter)
        }
    }

    private static func noticeKind(for tone: LiveActivityTone) -> NoticeKind {
        switch tone {
        case .neutral, .info: .info
        case .success: .success
        case .warning: .warning
        case .error: .error
        }
    }
}
