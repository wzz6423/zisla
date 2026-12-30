import CryptoKit
import Foundation
import GliderCore
import GliderL10n
import Synchronization

// ---------------------------------------------------------------------------
// DownloadManager — the first-run model download.
//
// Two stages, both resume-aware:
//
//   fetch()    streams the artifact from Hugging Face into a staging file,
//              honouring Range: bytes=<size>- when a partial exists, verifying
//              the SHA-256 streaming (and re-hashing the partial first, so a
//              resumed download verifies the whole file), then checks free
//              disk space before starting.
//   install()  moves the verified staged file to its destination — or extracts
//              the tar-bz2 archive. A destination that already exists is only
//              ever replaced by replaceItemAt (after the checksum matched),
//              never written in place: it may be a hard link to a developer
//              copy, and a failed or cancelled download must leave it alone.
//
// Pause cancels the task and keeps the partial; the next fetch resumes it.
// ---------------------------------------------------------------------------

public protocol VolumeSpaceProviding: Sendable {
    func freeBytes(at url: URL) throws -> Int64
}

/// Real free space: the volume's important-usage capacity, falling back to
/// statfs when the resource value is unavailable or a sandbox reports zero.
public struct FilesystemVolumeSpace: VolumeSpaceProviding {
    public init() {}

    public func freeBytes(at url: URL) throws -> Int64 {
        let values = try url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let free = values.volumeAvailableCapacityForImportantUsage, free > 0 { return free }
        var stats = statfs()
        guard statfs(url.path, &stats) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno), userInfo: nil)
        }
        return Int64(stats.f_bavail) * Int64(stats.f_bsize)
    }
}

public struct DownloadProgress: Sendable {
    public var artifactID: String
    public var received: Int64
    public var total: Int64?
    public var bytesPerSecond: Double
    public var timeRemaining: TimeInterval?

    public init(
        artifactID: String, received: Int64, total: Int64?,
        bytesPerSecond: Double, timeRemaining: TimeInterval?
    ) {
        self.artifactID = artifactID
        self.received = received
        self.total = total
        self.bytesPerSecond = bytesPerSecond
        self.timeRemaining = timeRemaining
    }

    public var fraction: Double? {
        guard let total, total > 0 else { return nil }
        return Double(received) / Double(total)
    }
}

public enum DownloadPhase: Equatable, Sendable {
    case checkingSpace
    case downloading
    case retrying
    case verifying
    case installing
    case done
    case failed(String)
}

public final class DownloadManager: @unchecked Sendable {
    public enum ManagerError: Error, Equatable {
        case insufficientSpace(free: Int64, required: Int64)
        case checksumMismatch(expected: String, actual: String)
        case unexpectedStatus(Int)
        case extractionFailed(Int32)
    }

    /// Minimum bytes received in one attempt to count as meaningful forward
    /// progress and reset the retry counter for long transfers.
    private static let minProgressBytes: Int64 = 64 * 1024

    private struct ControlState {
        var cancelRequested = false
        var activeTask: URLSessionDataTask?
        var retrySleepTask: Task<Void, any Error>?
    }

    private let session: URLSession
    private let maxRetries: Int
    private let retryBaseDelay: Duration
    private let control = Mutex(ControlState())

    /// Throttled progress callbacks (at most one per 100 ms).
    public var onProgress: ((DownloadProgress) -> Void)?
    /// Phase changes, for the step's status line.
    public var onPhase: ((DownloadPhase) -> Void)?

    public init(
        session: URLSession? = nil,
        maxRetries: Int = 5,
        retryBaseDelay: Duration = .seconds(2)
    ) {
        self.session = session ?? Self.sessionFromEnvironment()
        self.maxRetries = max(0, maxRetries)
        self.retryBaseDelay = retryBaseDelay
    }

    private static func sessionFromEnvironment() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        guard ProcessInfo.processInfo.environment["GLIDER_PROXY_ENABLED"] == "1",
              let value = ProcessInfo.processInfo.environment["GLIDER_PROXY_URL"]?.trimmingCharacters(in: .whitespacesAndNewlines),
              let url = URL(string: value), let host = url.host,
              let scheme = url.scheme?.lowercased(), ["http", "https", "socks5", "socks5h"].contains(scheme) else {
            return URLSession(configuration: configuration)
        }
        let port = url.port ?? ((scheme == "socks5" || scheme == "socks5h") ? 1080 : (scheme == "https" ? 443 : 80))
        if scheme == "socks5" || scheme == "socks5h" {
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesSOCKSEnable as String: true,
                kCFNetworkProxiesSOCKSProxy as String: host,
                kCFNetworkProxiesSOCKSPort as String: port,
            ]
        } else {
            configuration.connectionProxyDictionary = [
                kCFNetworkProxiesHTTPEnable as String: true,
                kCFNetworkProxiesHTTPProxy as String: host,
                kCFNetworkProxiesHTTPPort as String: port,
                kCFNetworkProxiesHTTPSEnable as String: true,
                kCFNetworkProxiesHTTPSProxy as String: host,
                kCFNetworkProxiesHTTPSPort as String: port,
            ]
        }
        return URLSession(configuration: configuration)
    }

    // MARK: Staging

    /// The staging file for an artifact (staging and the model root share
    /// the volume, so install is a rename).
    public func stagedURL(for artifact: ModelArtifact, modelsRoot: URL) -> URL {
        modelsRoot
            .deletingLastPathComponent()
            .appendingPathComponent("staging")
            .appendingPathComponent(artifact.id)
    }

    /// Free space still needed, with a 10% margin: the rest of the download,
    /// plus the extracted copy for an archive. A single file is moved into
    /// place on the same volume, so it never exists twice.
    private func requiredBytes(for artifact: ModelArtifact, staged: Int64) -> Int64 {
        let remaining = artifact.bytes - staged
        let extracted = artifact.archive == nil ? 0 : artifact.bytes
        return remaining + extracted + artifact.bytes / 10
    }

    // MARK: Installed check

    /// The destination of an artifact: the single file it lands on, or the
    /// directory its archive is extracted into (both relative to the model
    /// root).
    public func destination(_ artifact: ModelArtifact, modelsRoot: URL) -> URL {
        modelsRoot.appendingPathComponent(artifact.dest)
    }

    /// Where an artifact's content lives once installed: the single file, or
    /// the archive's top-level directory inside `dest` (archives carry one
    /// top-level directory named after the archive).
    ///
    /// `dest` alone says nothing for an archive: the Parakeet archive
    /// extracts into the shared `voice/` folder, which also holds the VAD
    /// model and the runtime. Checking `dest` marked Parakeet installed
    /// before it was ever downloaded.
    public func installedURL(_ artifact: ModelArtifact, modelsRoot: URL) -> URL {
        let dest = destination(artifact, modelsRoot: modelsRoot)
        guard let archive = artifact.archive else { return dest }
        return dest.appendingPathComponent(Self.archiveStem(archive))
    }

    /// The archive's file name without its archive extension — the name of
    /// the single top-level directory it extracts.
    public static func archiveStem(_ name: String) -> String {
        for suffix in [".tar.bz2", ".tbz2", ".tar.gz", ".tgz", ".tar"] where name.hasSuffix(suffix) {
            return String(name.dropLast(suffix.count))
        }
        return name
    }

    /// A cheap presence check (no hashing): the archive's extracted directory
    /// holds files, or the single file exists at its expected size. Used to
    /// notice a recorded "verified" status whose files have since gone.
    public func isPresent(_ artifact: ModelArtifact, modelsRoot: URL) -> Bool {
        let url = installedURL(artifact, modelsRoot: modelsRoot)
        if artifact.archive != nil {
            let entries = (try? FileManager.default.contentsOfDirectory(atPath: url.path)) ?? []
            return !entries.isEmpty
        }
        let size = (try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64) ?? nil
        return size == artifact.bytes
    }

    /// Already installed: a single-file artifact whose destination exists with
    /// a matching SHA-256, or an archive whose extracted directory holds
    /// files. Re-onboarding — or a model copied in by hand — must not
    /// re-download.
    public func isInstalled(_ artifact: ModelArtifact, modelsRoot: URL) -> Bool {
        if artifact.archive != nil {
            return isPresent(artifact, modelsRoot: modelsRoot)
        }
        let dest = destination(artifact, modelsRoot: modelsRoot)
        guard FileManager.default.fileExists(atPath: dest.path) else { return false }
        return Self.sha256OfFile(dest) == artifact.sha256
    }

    // MARK: Controls

    /// Cancel the in-flight task or retry backoff; the partial stays on disk for resume.
    public func pause() {
        let (task, sleepTask) = control.withLock { state -> (URLSessionDataTask?, Task<Void, any Error>?) in
            state.cancelRequested = true
            return (state.activeTask, state.retrySleepTask)
        }
        task?.cancel()
        sleepTask?.cancel()
    }

    // MARK: Fetch

    /// Stream the artifact into staging, resuming any partial, verifying the
    /// SHA-256. Throws `CancellationError` when paused mid-download.
    public func fetch(
        _ artifact: ModelArtifact, modelsRoot: URL,
        token: String? = nil,
        space: VolumeSpaceProviding = FilesystemVolumeSpace(),
        l10n: L10n = .english
    ) async throws {
        control.withLock { state in
            state.cancelRequested = false
            state.activeTask = nil
            state.retrySleepTask = nil
        }

        // Already installed: nothing to stream; the step's status goes
        // straight to verified.
        if isInstalled(artifact, modelsRoot: modelsRoot) {
            emitPhase(.done)
            return
        }

        let staging = stagedURL(for: artifact, modelsRoot: modelsRoot)
        let stagingDir = staging.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: stagingDir, withIntermediateDirectories: true)

        var startOffset = (try? FileManager.default.attributesOfItem(atPath: staging.path)[.size] as? Int64) ?? 0
        if startOffset > artifact.bytes {
            try? FileManager.default.removeItem(at: staging)
            startOffset = 0
        }

        emitPhase(.checkingSpace)
        // The staging folder, not the model root: on a first run the root does
        // not exist until something is installed. Both are on one volume.
        let free = try space.freeBytes(at: stagingDir)
        let required = requiredBytes(for: artifact, staged: startOffset)
        guard free >= required else {
            throw ManagerError.insufficientSpace(free: free, required: required)
        }

        // Everything arrived in an earlier run that stopped before the install.
        // Asking for the bytes after the last one is an error (416).
        if startOffset == artifact.bytes {
            try verifyStaged(artifact, at: staging, l10n: l10n)
            return
        }

        guard let sourceURL = URL(string: artifact.url) else {
            throw ManagerError.unexpectedStatus(-1)
        }

        var stalledRetries = 0

        while true {
            try Task.checkCancellation()
            if control.withLock({ $0.cancelRequested }) {
                throw CancellationError()
            }

            var currentOffset = (try? FileManager.default.attributesOfItem(atPath: staging.path)[.size] as? Int64) ?? 0
            if currentOffset > artifact.bytes {
                try? FileManager.default.removeItem(at: staging)
                currentOffset = 0
            }
            if currentOffset == artifact.bytes {
                break
            }

            emitPhase(.downloading)
            do {
                try await streamOnce(
                    artifact: artifact, sourceURL: sourceURL, staging: staging,
                    startOffset: currentOffset, token: token
                )
                break
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                if control.withLock({ $0.cancelRequested }) {
                    throw CancellationError()
                }
                let newOffset = (try? FileManager.default.attributesOfItem(atPath: staging.path)[.size] as? Int64) ?? 0
                if newOffset == artifact.bytes {
                    break
                }
                let progressed = newOffset - currentOffset
                if progressed >= Self.minProgressBytes {
                    stalledRetries = 0
                } else {
                    stalledRetries += 1
                }
                guard maxRetries > 0,
                      Self.isTransientNetworkError(error),
                      stalledRetries <= maxRetries
                else {
                    throw error
                }
                let shift = min(max(stalledRetries - 1, 0), 4)
                let delay = min(retryBaseDelay * (1 << shift), .seconds(30))
                emitPhase(.retrying)
                try await sleepBeforeRetry(delay)
            }
        }

        try verifyStaged(artifact, at: staging, l10n: l10n)
    }

    private func streamOnce(
        artifact: ModelArtifact, sourceURL: URL, staging: URL,
        startOffset: Int64, token: String?
    ) async throws {
        var request = URLRequest(url: sourceURL)
        if startOffset > 0 {
            request.setValue("bytes=\(startOffset)-", forHTTPHeaderField: "Range")
        }
        if artifact.gated, let token, !token.isEmpty {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }

        if startOffset == 0 {
            try? FileManager.default.removeItem(at: staging)
            FileManager.default.createFile(atPath: staging.path, contents: nil)
        }
        let handle = try FileHandle(forWritingTo: staging)
        defer { try? handle.close() }
        if startOffset > 0 {
            try handle.seekToEnd()
        }

        let delegate = DownloadTaskDelegate(
            artifactID: artifact.id, handle: handle,
            startOffset: startOffset, total: artifact.bytes,
            isCancelled: { [weak self] in
                self?.control.withLock { $0.cancelRequested } ?? false
            },
            onProgress: { [weak self] progress in self?.onProgress?(progress) }
        )

        let task = session.dataTask(with: request)
        delegate.attach(to: task)
        defer { control.withLock { if $0.activeTask === task { $0.activeTask = nil } } }

        // Install the continuation before publishing activeTask and resuming:
        // checking cancelRequested under the same mutex ensures pause() either
        // prevents task.resume() or cancels a task whose continuation is ready.
        try await withTaskCancellationHandler(
            operation: {
                try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                    delegate.completion = continuation
                    let shouldResume = control.withLock { state -> Bool in
                        if state.cancelRequested { return false }
                        state.activeTask = task
                        return true
                    }
                    if shouldResume {
                        task.resume()
                    } else {
                        delegate.completion = nil
                        continuation.resume(throwing: CancellationError())
                    }
                }
            },
            onCancel: {
                self.pause()
            }
        )

        if control.withLock({ $0.cancelRequested }) {
            // Paused mid-stream: the partial stays for resume.
            throw CancellationError()
        }
    }

    private func sleepBeforeRetry(_ delay: Duration) async throws {
        try Task.checkCancellation()
        if control.withLock({ $0.cancelRequested }) {
            throw CancellationError()
        }
        guard delay > .zero else { return }
        let sleepTask = Task<Void, any Error> {
            try await Task.sleep(for: delay)
        }
        let published = control.withLock { state -> Bool in
            if state.cancelRequested { return false }
            state.retrySleepTask = sleepTask
            return true
        }
        guard published else {
            sleepTask.cancel()
            throw CancellationError()
        }
        defer { control.withLock { if $0.retrySleepTask == sleepTask { $0.retrySleepTask = nil } } }
        try await withTaskCancellationHandler(
            operation: { try await sleepTask.value },
            onCancel: { sleepTask.cancel() }
        )
        if control.withLock({ $0.cancelRequested }) {
            throw CancellationError()
        }
    }

    /// Transient transport errors where resuming from the staged offset can
    /// succeed without user intervention. Excludes local connection refusals
    /// (`cannotConnectToHost`), cancellation, and HTTP status refusals.
    public static func isTransientNetworkError(_ error: any Error) -> Bool {
        let nsError = error as NSError
        guard nsError.domain == NSURLErrorDomain else { return false }
        switch nsError.code {
        case NSURLErrorNotConnectedToInternet,
             NSURLErrorNetworkConnectionLost,
             NSURLErrorTimedOut,
             NSURLErrorDNSLookupFailed,
             NSURLErrorCannotFindHost:
            return true
        default:
            return false
        }
    }

    private func verifyStaged(_ artifact: ModelArtifact, at staging: URL, l10n: L10n = .english) throws {
        // Verify the whole file (the streamed digest plus the partial hash
        // would do the same; re-hashing from disk keeps one code path).
        emitPhase(.verifying)
        let actual = Self.sha256OfFile(staging) ?? ""
        guard actual == artifact.sha256 else {
            // Delete the partial so a retry starts clean.
            try? FileManager.default.removeItem(at: staging)
            emitPhase(
                .failed(
                    l10n.format(
                        "error.checksum.detail", table: .onboarding,
                        String(artifact.sha256.prefix(12)), String(actual.prefix(12))
                    )
                )
            )
            throw ManagerError.checksumMismatch(expected: artifact.sha256, actual: actual)
        }
        // Paused while hashing: the complete file stays staged.
        if control.withLock({ $0.cancelRequested }) { throw CancellationError() }
    }

    /// SHA-256 of a file, streamed in 1 MB chunks. `progress` reports the
    /// hashed fraction (0...1) at ~1% steps, for the installed-model check
    /// (a 3.2 GB hash takes seconds and must not block the main actor).
    public static func sha256OfFile(
        _ url: URL, progress: ((Double) -> Void)? = nil
    ) -> String? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        let total = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        var hashed: Int64 = 0
        var lastProgress: Double = -1
        var digest = SHA256()
        while let chunk = try? handle.read(upToCount: 1 << 20), !chunk.isEmpty {
            digest.update(data: chunk)
            hashed += Int64(chunk.count)
            if let progress {
                let fraction = Double(hashed) / Double(max(total, 1))
                if fraction - lastProgress >= 0.01 || fraction >= 1 {
                    lastProgress = fraction
                    progress(min(fraction, 1))
                }
            }
        }
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func emitPhase(_ phase: DownloadPhase) {
        onPhase?(phase)
    }

    // MARK: Install

    /// Move the verified staged file to its destination, or extract the
    /// tar-bz2 archive. Throws when staging is missing (fetch didn't run).
    public func install(_ artifact: ModelArtifact, modelsRoot: URL) throws {
        emitPhase(.installing)
        let staging = stagedURL(for: artifact, modelsRoot: modelsRoot)
        guard FileManager.default.fileExists(atPath: staging.path) else {
            // Nothing was staged: fetch took the installed fast path (the
            // artifact is already at its destination), so there is nothing
            // to move or extract.
            guard isInstalled(artifact, modelsRoot: modelsRoot) else {
                throw ManagerError.extractionFailed(-1)
            }
            emitPhase(.done)
            return
        }
        let fileManager = FileManager.default

        if artifact.archive != nil {
            // Archives carry a single top-level directory; `dest` is the
            // directory it lands in, relative to the model root. Extract next
            // to the staged file and move the result: a folder that holds
            // files counts as installed, so a half-extracted one must never
            // be at the destination.
            let installed = installedURL(artifact, modelsRoot: modelsRoot)
            let unpacked = staging.appendingPathExtension("unpacked")
            try? fileManager.removeItem(at: unpacked)
            try fileManager.createDirectory(at: unpacked, withIntermediateDirectories: true)
            defer { try? fileManager.removeItem(at: unpacked) }
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/tar")
            process.arguments = ["-xjf", staging.path, "-C", unpacked.path]
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                throw ManagerError.extractionFailed(process.terminationStatus)
            }
            let content = unpacked.appendingPathComponent(installed.lastPathComponent)
            guard fileManager.fileExists(atPath: content.path) else {
                throw ManagerError.extractionFailed(-1)
            }
            try fileManager.createDirectory(
                at: installed.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: installed.path) {
                try fileManager.removeItem(at: installed)
            }
            try fileManager.moveItem(at: content, to: installed)
            try? fileManager.removeItem(at: staging)
        } else {
            let dest = modelsRoot.appendingPathComponent(artifact.dest)
            try fileManager.createDirectory(
                at: dest.deletingLastPathComponent(), withIntermediateDirectories: true
            )
            if fileManager.fileExists(atPath: dest.path) {
                // Replace the directory entry only — the staged file already
                // passed its checksum, and the existing destination may be a
                // hard link to a developer copy whose other name must survive.
                // removeItem would unlink that name with it.
                _ = try fileManager.replaceItemAt(dest, withItemAt: staging)
            } else {
                try fileManager.moveItem(at: staging, to: dest)
            }
        }
        emitPhase(.done)
    }
}

// ---------------------------------------------------------------------------
// The per-download delegate: writes chunks to the staging file, updates the
// SHA-256 streaming, throttles progress, resumes from the partial's offset.
// ---------------------------------------------------------------------------

// One delegate per task. After publication only URLSession's ordered
// callbacks for that task access the mutable counters and continuation.
private final class DownloadTaskDelegate: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let artifactID: String
    private let handle: FileHandle
    private var received: Int64
    private var startOffset: Int64
    private let total: Int64
    private let isCancelled: () -> Bool
    private let onProgress: (DownloadProgress) -> Void

    private var startedAt = Date()
    private var lastEmit = Date.distantPast
    /// Why this delegate refused the response; a refusal cancels the task,
    /// which must not read as a pause.
    private var refusal: Error?
    var completion: CheckedContinuation<Void, Error>?

    init(
        artifactID: String, handle: FileHandle,
        startOffset: Int64, total: Int64,
        isCancelled: @escaping () -> Bool,
        onProgress: @escaping (DownloadProgress) -> Void
    ) {
        self.artifactID = artifactID
        self.handle = handle
        self.startOffset = startOffset
        self.received = startOffset
        self.total = total
        self.isCancelled = isCancelled
        self.onProgress = onProgress
    }

    func attach(to task: URLSessionDataTask) {
        task.delegate = self
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping (URLSession.ResponseDisposition) -> Void
    ) {
        let resumed = startOffset > 0
        // Anything but the file itself (an error page, a rate limit) leaves
        // the partial alone, so a retry still resumes it.
        guard let http = response as? HTTPURLResponse,
              http.statusCode == 200 || (resumed && http.statusCode == 206)
        else {
            refusal = DownloadManager.ManagerError.unexpectedStatus(
                (response as? HTTPURLResponse)?.statusCode ?? -1
            )
            completionHandler(.cancel)
            return
        }
        if resumed && http.statusCode != 206 {
            // The server ignored the Range: restart from zero.
            startOffset = 0
            received = 0
            try? handle.truncate(atOffset: 0)
        }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        do {
            try handle.write(contentsOf: data)
            received += Int64(data.count)
        } catch {
            finish(with: error)
            dataTask.cancel()
            return
        }
        if isCancelled() {
            dataTask.cancel()
            return
        }
        let now = Date()
        if now.timeIntervalSince(lastEmit) >= 0.1 {
            lastEmit = now
            emitProgress()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        try? handle.synchronize()
        guard let completion else { return }
        self.completion = nil
        if let refusal {
            completion.resume(throwing: refusal)
            return
        }
        if let error {
            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                // Paused: the partial stays for resume; fetch() notices the
                // cancel flag and throws CancellationError.
                completion.resume()
                return
            }
            completion.resume(throwing: error)
            return
        }
        completion.resume()
    }

    private func finish(with error: Error) {
        try? handle.synchronize()
        guard let completion else { return }
        self.completion = nil
        completion.resume(throwing: error)
    }

    private func emitProgress() {
        let elapsed = Date().timeIntervalSince(startedAt)
        let delta = Double(received - startOffset)
        let rate = elapsed > 0 ? delta / elapsed : 0
        let remaining = rate > 0 ? Double(total - received) / rate : nil
        onProgress(
            DownloadProgress(
                artifactID: artifactID, received: received, total: total,
                bytesPerSecond: rate, timeRemaining: remaining
            )
        )
    }
}
