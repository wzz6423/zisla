import AppKit
import Combine
import CoreServices
import Darwin
import Foundation
import ZislaCore

public extension FeatureSettings {
    var showsBrowserDownloadProgress: Bool {
        sideNoticesEnabled && browserDownloadIslandEnabled
    }

    var observesBrowserDownloads: Bool {
        showsBrowserDownloadProgress || (clipboardAssistantEnabled && downloadCompletionFolderActionEnabled)
    }
}

/// File transfer source to display in the collapsed Dynamic Island.
public enum BrowserDownloadAgent: String, CaseIterable, Sendable {
    case airDrop
    case safari
    case chrome
    case edge
    case firefox
    case brave
    case vivaldi
    case opera
    case arc

    public var displayName: String {
        switch self {
        case .airDrop: "AirDrop"
        case .safari: "Safari"
        case .chrome: "Chrome"
        case .edge: "Microsoft Edge"
        case .firefox: "Firefox"
        case .brave: "Brave"
        case .vivaldi: "Vivaldi"
        case .opera: "Opera"
        case .arc: "Arc"
        }
    }

    /// Stable and preview releases of the same browser share download behavior; listed by priority.
    public var bundleIdentifiers: [String] {
        switch self {
        case .airDrop: ["com.apple.sharingd"]
        case .safari: ["com.apple.Safari", "com.apple.SafariTechnologyPreview"]
        case .chrome: ["com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary"]
        case .edge: ["com.microsoft.edgemac", "com.microsoft.edgemac.Beta"]
        case .firefox: ["org.mozilla.firefox", "org.mozilla.firefoxdeveloperedition"]
        case .brave: ["com.brave.Browser", "com.brave.Browser.beta"]
        case .vivaldi: ["com.vivaldi.Vivaldi"]
        case .opera: ["com.operasoftware.Opera", "com.operasoftware.OperaGX"]
        case .arc: ["company.thebrowser.Browser"]
        }
    }

    public var bundleIdentifier: String { bundleIdentifiers[0] }

    public var symbolName: String {
        switch self {
        case .airDrop: "dot.radiowaves.left.and.right"
        default: "arrow.down.circle.fill"
        }
    }
}
/// Temp-file extension for browser downloads → possible download sources; same-family browsers share an extension, so quarantine or runtime state is needed to distinguish them.
/// `.part` is also the temp suffix used by curl and other non-browser tools.
enum BrowserDownloadTempExtension: String, CaseIterable, Sendable {
    case crdownload
    case download
    case part
    case opdownload

    /// Candidate sources for this extension, ordered by commonality.
    var candidates: [BrowserDownloadAgent] {
        switch self {
        case .crdownload: [.chrome, .edge, .brave, .arc, .vivaldi]
        case .download: [.safari]
        case .part: [.firefox]
        case .opdownload: [.opera]
        }
    }

    static func temporaryURLs(for url: URL) -> [URL] {
        if Self(rawValue: url.pathExtension.lowercased()) != nil { return [url] }
        return allCases.map { url.appendingPathExtension($0.rawValue) }
    }
}

/// The third field of `com.apple.quarantine` is the download agent name (e.g., `Chrome`, `Safari`), which lets us identify the browser precisely.
enum QuarantineAgentReader {
    static func agentName(ofFileAt url: URL) -> String? {
        let path = url.path
        let name = "com.apple.quarantine"
        let size = getxattr(path, name, nil, 0, 0, XATTR_NOFOLLOW)
        guard size > 0 else { return nil }
        var buffer = [UInt8](repeating: 0, count: size)
        let read = getxattr(path, name, &buffer, size, 0, XATTR_NOFOLLOW)
        guard read > 0,
              let value = String(bytes: buffer[0..<read], encoding: .utf8)
        else { return nil }
        let fields = value.split(separator: ";", omittingEmptySubsequences: false)
        guard fields.count >= 3 else { return nil }
        let agent = fields[2].trimmingCharacters(in: .whitespaces)
        return agent.isEmpty ? nil : agent
    }
}

/// Display snapshot of a browser download entry or its compact-island summary.
public struct BrowserDownloadSnapshot: Equatable, Identifiable, Sendable {
    public let id: UUID
    public var agent: BrowserDownloadAgent?
    public var fileName: String
    /// 0...1; nil when total size is unknown.
    public var fraction: Double?
    public var isFinished: Bool

    public init(
        id: UUID = UUID(),
        agent: BrowserDownloadAgent?,
        fileName: String,
        fraction: Double?,
        isFinished: Bool
    ) {
        self.id = id
        self.agent = agent
        self.fileName = fileName
        self.fraction = fraction.flatMap {
            $0.isFinite ? min(max($0, 0), 1) : nil
        }
        self.isFinished = isFinished
    }

    /// Caps in-progress display at 99%, reserving 100% for the finished green checkmark so the two states look distinct.
    public var progressText: String {
        guard let fraction, fraction.isFinite else { return isFinished ? "100%" : "…" }
        if isFinished { return "100%" }
        return "\(min(99, Int(fraction * 100)))%"
    }

    /// The UI only uses source, file name, percentage text, and finished state; deduplicating on this key avoids refreshing the Dynamic Island on every poll cycle.
    var displayKey: String {
        "\(agent?.rawValue ?? "-")|\(fileName)|\(progressText)|\(isFinished)"
    }
}

/// Processes with writable download handles. `unknown` means inspection failed.
enum BrowserDownloadFileWriters: Equatable, Sendable {
    /// `hasOtherProcess` identifies a non-browser writer such as curl.
    case inspected(browserBundleIdentifiers: Set<String>, hasOtherProcess: Bool)
    case unknown
}

/// Pure logic for resolving the download source, decoupled from `NSProgress` for unit testing.
enum BrowserDownloadAgentResolver {
    static func agent(
        forFileOperationKind kind: Progress.FileOperationKind?
    ) -> BrowserDownloadAgent? {
        kind == .receiving ? .airDrop : nil
    }

    /// The quarantine agent name may be a display name (`Google Chrome`), a short name (`Chrome`), or a bundle ID.
    static func agent(forQuarantineAgentName name: String) -> BrowserDownloadAgent? {
        let normalized = name.lowercased().trimmingCharacters(in: .whitespaces)
        guard !normalized.isEmpty else { return nil }
        for agent in BrowserDownloadAgent.allCases
            where agent.bundleIdentifiers.contains(where: { $0.lowercased() == normalized }) {
            return agent
        }
        // Whole-word match, not substring: short names like `arc` would otherwise match unrelated words like `search`.
        let tokens = Set(
            normalized
                .split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init)
        )
        for agent in BrowserDownloadAgent.allCases where tokens.contains(agent.rawValue.lowercased()) {
            return agent
        }
        return nil
    }

    /// When quarantine info is absent, intersects the extension candidate set with currently running browsers.
    /// `.part` is shared with non-browser tools, so an empty writer set never becomes Firefox.
    static func agent(
        forTempExtension tempExtension: BrowserDownloadTempExtension?,
        runningBundleIdentifiers: Set<String>,
        writers: BrowserDownloadFileWriters = .unknown
    ) -> BrowserDownloadAgent? {
        if let tempExtension {
            let candidates = tempExtension.candidates
            if tempExtension == .part {
                return partAgent(
                    candidates: candidates,
                    runningBundleIdentifiers: runningBundleIdentifiers,
                    writers: writers
                )
            }
            if candidates.count == 1 { return candidates[0] }
            if let running = candidates.first(where: {
                $0.bundleIdentifiers.contains(where: runningBundleIdentifiers.contains)
            }) {
                return running
            }
            return candidates.first
        }
        let running = BrowserDownloadAgent.allCases.filter {
            $0 != .airDrop
                && $0.bundleIdentifiers.contains(where: runningBundleIdentifiers.contains)
        }
        return running.count == 1 ? running[0] : nil
    }

    /// A `.part` file is Firefox only when Firefox has it open. If that cannot be
    /// inspected, require Firefox to be running so other tools are not labeled by default.
    private static func partAgent(
        candidates: [BrowserDownloadAgent],
        runningBundleIdentifiers: Set<String>,
        writers: BrowserDownloadFileWriters
    ) -> BrowserDownloadAgent? {
        switch writers {
        case let .inspected(bundles, _):
            // Idle and non-browser openers both fail this match. Do not guess Firefox.
            return candidates.first {
                $0.bundleIdentifiers.contains(where: bundles.contains)
            }
        case .unknown:
            return candidates.first {
                $0.bundleIdentifiers.contains(where: runningBundleIdentifiers.contains)
            }
        }
    }

    /// Display file name: strips intermediate extensions such as `.crdownload`.
    static func displayFileName(for url: URL) -> String {
        let name = url.lastPathComponent
        guard let tempExtension = BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased())
        else { return name }
        return String(name.dropLast(tempExtension.rawValue.count + 1))
    }
}
struct AirDropBatch: Sendable {
    var id: UUID
    var fileNames: [String]
    var fraction: Double?
    var startedAt: Date

    var snapshot: BrowserDownloadSnapshot {
        BrowserDownloadSnapshot(
            id: id,
            agent: .airDrop,
            fileName: fileNames.count == 1 ? fileNames[0] : AppLocalization.text("%ld 项下载", fileNames.count),
            fraction: fraction,
            isFinished: false
        )
    }
}

enum AirDropBatchParser {
    static func batches(from data: Data) -> [AirDropBatch]? {
        guard let payload = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let received = payload["receiveTransfers"] as? [[String: Any]]
        else { return nil }
        // Swift encodes this UUID-keyed dictionary as alternating keys and transfer values.
        return received.compactMap { transfer in
            guard let identifier = (transfer["receiveID"] as? String).flatMap(UUID.init(uuidString:)),
                  let request = transfer["askRequest"] as? [String: Any],
                  let items = request["items"] as? [[String: Any]],
                  let state = transfer["state"] as? [String: Any],
                  let receiving = state["transferring"] as? [String: Any]
            else { return nil }
            let fileNames = items.compactMap { $0["fileName"] as? String }
            guard !fileNames.isEmpty else { return nil }
            let progress = (receiving["progress"] as? [String: Any])?["transferring"] as? [String: Any]
            let total = (progress?["totalBytes"] as? NSNumber)?.doubleValue ?? 0
            let completed = (progress?["bytesCopied"] as? NSNumber)?.doubleValue
            return AirDropBatch(
                id: identifier,
                fileNames: fileNames,
                fraction: total > 0 ? completed.map { $0 / total } : nil,
                startedAt: Date(timeIntervalSinceReferenceDate: (transfer["startDate"] as? Double) ?? 0)
            )
        }
    }
}

struct BrowserDownloadFileIdentity: Hashable, Sendable {
    let device: dev_t
    let inode: ino_t

    init(device: dev_t, inode: ino_t) {
        self.device = device
        self.inode = inode
    }

    init?(url: URL) {
        guard url.isFileURL else { return nil }
        var metadata = stat()
        guard lstat(url.path, &metadata) == 0,
              (metadata.st_mode & S_IFMT) == S_IFREG else { return nil }
        device = metadata.st_dev
        inode = metadata.st_ino
    }
}

/// State machine for download cards and the compact-island summary.
struct BrowserDownloadTracker: Sendable {
    struct Entry: Sendable {
        var fileURL: URL?
        var fileIdentity: BrowserDownloadFileIdentity? = nil
        var agent: BrowserDownloadAgent?
        var fileName: String
        var fraction: Double?
        var startedAt: Date
    }

    private(set) var entries: [UUID: Entry] = [:]
    private var hiddenTokens: Set<UUID> = []
    private var airDropBatches: [AirDropBatch] = []
    private var airDropSummaryID = UUID()
    private var airDropItemCount = 0
    private var finishedSnapshot: BrowserDownloadSnapshot?

    var snapshots: [BrowserDownloadSnapshot] {
        var cards = entries.compactMap { token, entry -> (BrowserDownloadSnapshot, Date)? in
            guard entry.agent != .airDrop, !hiddenTokens.contains(token) else { return nil }
            return (
                BrowserDownloadSnapshot(
                    id: token, agent: entry.agent, fileName: entry.fileName,
                    fraction: entry.fraction, isFinished: false
                ),
                entry.startedAt
            )
        }
        if !airDropBatches.isEmpty {
            cards += airDropBatches.map { ($0.snapshot, $0.startedAt) }
        } else {
            let airDropEntries = entries.values.filter { $0.agent == .airDrop }
            if let latest = airDropEntries.max(by: { $0.startedAt < $1.startedAt }) {
                let fractions = airDropEntries.compactMap(\.fraction)
                // Repeated copies of one batch must not lose a percentage point through summation error.
                let fraction = fractions.first.map { baseline in
                    baseline + fractions.reduce(0) { $0 + ($1 - baseline) } / Double(fractions.count)
                }
                cards.append((
                    BrowserDownloadSnapshot(
                        id: airDropSummaryID,
                        agent: .airDrop,
                        fileName: airDropItemCount == 1 ? latest.fileName : AppLocalization.text("%ld 项下载", airDropItemCount),
                        fraction: fraction,
                        isFinished: false
                    ),
                    latest.startedAt
                ))
            }
        }
        let active = cards.sorted { $0.1 > $1.1 }.map(\.0)
        return active.isEmpty ? finishedSnapshot.map { [$0] } ?? [] : active
    }

    var uniqueAgents: [BrowserDownloadAgent] {
        var seen = Set<BrowserDownloadAgent>()
        return snapshots.compactMap(\.agent).filter { seen.insert($0).inserted }
    }

    var hasActiveAirDrop: Bool {
        !airDropBatches.isEmpty || entries.values.contains { $0.agent == .airDrop }
    }

    var activeAirDropBatchIDs: Set<UUID> { Set(airDropBatches.map(\.id)) }

    func airDropBatchID(for fileName: String) -> UUID? {
        let matches = airDropBatches.filter { $0.fileNames.contains(fileName) }
        return matches.count == 1 ? matches[0].id : nil
    }

    var snapshot: BrowserDownloadSnapshot? {
        let active = snapshots
        guard !active.isEmpty else { return nil }
        guard active.count > 1 else { return active[0] }
        let fractions = active.compactMap(\.fraction)
        return BrowserDownloadSnapshot(
            agent: nil,
            fileName: AppLocalization.text("%ld 项下载", active.count),
            fraction: fractions.isEmpty ? nil : fractions.reduce(0, +) / Double(fractions.count),
            isFinished: false
        )
    }

    mutating func insert(token: UUID, entry: Entry) {
        finishedSnapshot = nil
        hiddenTokens.remove(token)
        entries[token] = entry
        if entry.agent == .airDrop { rememberAirDropItemCount() }
    }

    mutating func update(token: UUID, fraction: Double?) {
        entries[token]?.fraction = fraction
    }

    mutating func update(token: UUID, agent: BrowserDownloadAgent?) {
        guard let existing = entries[token], let agent, existing.agent != agent else { return }
        entries[token]?.agent = agent
        if agent == .airDrop { rememberAirDropItemCount() }
    }

    mutating func updateAirDropBatches(_ batches: [AirDropBatch]) {
        airDropBatches = batches
        if !batches.isEmpty { finishedSnapshot = nil }
    }

    mutating func update(token: UUID, fileURL: URL?, fileName: String?) {
        guard entries[token] != nil else { return }
        if let fileURL { entries[token]?.fileURL = fileURL }
        if let fileName { entries[token]?.fileName = fileName }
    }

    mutating func updateIdentity(token: UUID, identity: BrowserDownloadFileIdentity?) {
        entries[token]?.fileIdentity = identity
    }

    mutating func hide(token: UUID) { hiddenTokens.insert(token) }

    mutating func show(token: UUID) { hiddenTokens.remove(token) }

    mutating func finish(token: UUID, succeeded: Bool) -> Bool {
        guard let entry = entries[token] else { return false }
        let batch = entry.agent == .airDrop
            ? airDropBatches.first(where: { $0.fileNames.contains(entry.fileName) })?.snapshot
            ?? snapshots.first(where: { $0.agent == .airDrop })
            : nil
        entries.removeValue(forKey: token)
        hiddenTokens.remove(token)
        guard succeeded else { return false }
        finishedSnapshot = BrowserDownloadSnapshot(
            id: batch?.id ?? token,
            agent: entry.agent,
            fileName: batch?.fileName ?? entry.fileName,
            fraction: 1,
            isFinished: true
        )
        return true
    }

    mutating func clearFinishedHold() { finishedSnapshot = nil }

    mutating func removeAll() {
        entries.removeAll()
        hiddenTokens.removeAll()
        airDropBatches.removeAll()
        airDropItemCount = 0
        finishedSnapshot = nil
    }

    private mutating func rememberAirDropItemCount() {
        let count = entries.values.filter { $0.agent == .airDrop }.count
        if count == 1 {
            airDropSummaryID = UUID()
            airDropItemCount = 1
        } else {
            airDropItemCount = max(airDropItemCount, count)
        }
    }
}

public struct BrowserCompletedTransfer: Equatable, Sendable {
    public let id: UUID
    public let fileName: String
    public let directoryURL: URL
}

struct BrowserDownloadCompletionTracker {
    static let resolutionWindow: TimeInterval = 10

    private struct Candidate {
        var token: UUID
        var sourceURL: URL
        var fileIdentity: BrowserDownloadFileIdentity?
        var agent: BrowserDownloadAgent
        var fileName: String
        var airDropBatchID: UUID?
        var resolutionStartedAt: Date?
    }

    private var candidates: [Candidate] = []

    var hasPending: Bool { !candidates.isEmpty }

    mutating func record(
        token: UUID,
        entry: BrowserDownloadTracker.Entry?,
        succeeded: Bool,
        airDropBatchID: UUID? = nil,
        at date: Date
    ) {
        guard succeeded, let entry, let agent = entry.agent,
              let url = entry.fileURL, url.isFileURL else { return }
        candidates.append(Candidate(
            token: token, sourceURL: url,
            fileIdentity: entry.fileIdentity ?? BrowserDownloadFileIdentity(url: url),
            agent: agent, fileName: entry.fileName,
            airDropBatchID: airDropBatchID,
            resolutionStartedAt: agent == .airDrop ? nil : date
        ))
    }

    mutating func resolve(
        at date: Date,
        directories: [URL],
        hasActiveAirDrop: Bool,
        activeAirDropBatchIDs: Set<UUID> = [],
        fileManager: FileManager = .default
    ) -> BrowserCompletedTransfer? {
        for index in candidates.indices.reversed() {
            let candidate = candidates[index]
            if candidate.agent == .airDrop {
                if let batchID = candidate.airDropBatchID {
                    guard !activeAirDropBatchIDs.contains(batchID) else { continue }
                } else {
                    guard !hasActiveAirDrop else { continue }
                }
            }
            let startedAt = candidate.resolutionStartedAt ?? date
            candidates[index].resolutionStartedAt = startedAt
            guard date.timeIntervalSince(startedAt) < Self.resolutionWindow else {
                candidates.remove(at: index)
                continue
            }
            guard let fileURL = completedFileURL(
                for: candidate, directories: directories, fileManager: fileManager
            ) else { continue }
            candidates.removeSubrange(...index)
            return BrowserCompletedTransfer(
                id: candidate.token,
                fileName: fileURL.lastPathComponent,
                directoryURL: fileURL.deletingLastPathComponent()
            )
        }
        return nil
    }

    mutating func removeAll() {
        candidates.removeAll()
    }

    static func renamedFinalURL(
        for temporaryURL: URL,
        identity: BrowserDownloadFileIdentity,
        fileManager: FileManager
    ) -> URL? {
        guard BrowserDownloadFileIdentity(url: temporaryURL) != identity,
              let files = try? fileManager.contentsOfDirectory(
                  at: temporaryURL.deletingLastPathComponent(), includingPropertiesForKeys: nil
              ) else { return nil }
        return files.first {
            BrowserDownloadTempExtension(rawValue: $0.pathExtension.lowercased()) == nil
                && BrowserDownloadFileIdentity(url: $0) == identity
        }
    }

    private func completedFileURL(
        for candidate: Candidate,
        directories: [URL],
        fileManager: FileManager
    ) -> URL? {
        let source = candidate.sourceURL.standardizedFileURL
        let isAirDropStaging = candidate.agent == .airDrop
            && source.pathComponents.contains { $0.hasPrefix("NSIRD_") }
        if isAirDropStaging, fileManager.fileExists(atPath: source.path) { return nil }
        if !isAirDropStaging {
            let isBrowserTemporary = candidate.agent != .airDrop
                && BrowserDownloadTempExtension(rawValue: source.pathExtension.lowercased()) != nil
            if isBrowserTemporary, let identity = candidate.fileIdentity {
                return Self.renamedFinalURL(for: source, identity: identity, fileManager: fileManager)
            }
            let finalURL = isBrowserTemporary ? source.deletingPathExtension() : source
            if fileManager.fileExists(atPath: finalURL.path) { return finalURL }
        }
        guard candidate.agent == .airDrop,
              candidate.fileName != "/",
              candidate.fileName == URL(fileURLWithPath: candidate.fileName).lastPathComponent
        else { return nil }
        return directories.lazy
            .map { $0.appendingPathComponent(candidate.fileName).standardizedFileURL }
            .first { fileManager.fileExists(atPath: $0.path) }
    }
}

struct BrowserDownloadMonitorLifecycle: Sendable {
    private(set) var generation: UInt64 = 0

    mutating func start() -> UInt64 {
        generation &+= 1
        return generation
    }

    mutating func stop() {
        generation &+= 1
    }

    func accepts(_ callbackGeneration: UInt64) -> Bool {
        generation == callbackGeneration
    }
}
/// Only writable handles establish download ownership; preview and event-only handles do not.
enum BrowserDownloadFileOpener {
    static func writersInBackground(ofFileAt url: URL) async -> BrowserDownloadFileWriters {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(returning: writers(ofFileAt: url))
            }
        }
    }

    static func writers(ofFileAt url: URL) -> BrowserDownloadFileWriters {
        guard let identity = BrowserDownloadFileIdentity(url: url) else { return .unknown }
        return url.path.withCString { path in
            let needed = proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, path, UInt32(PROC_LISTPIDSPATH_EXCLUDE_EVTONLY), nil, 0)
            guard needed > 0, needed < 1_048_576 else {
                return needed == 0
                    ? .inspected(browserBundleIdentifiers: [], hasOtherProcess: false)
                    : .unknown
            }
            let count = Int(needed) / MemoryLayout<pid_t>.size
            guard count > 0 else { return .inspected(browserBundleIdentifiers: [], hasOtherProcess: false) }
            var pids = [pid_t](repeating: 0, count: count)
            let written = pids.withUnsafeMutableBytes { buffer -> Int32 in
                guard let base = buffer.baseAddress else { return -1 }
                return proc_listpidspath(UInt32(PROC_ALL_PIDS), 0, path, UInt32(PROC_LISTPIDSPATH_EXCLUDE_EVTONLY), base, Int32(buffer.count))
            }
            guard written > 0 else {
                return written == 0
                    ? .inspected(browserBundleIdentifiers: [], hasOtherProcess: false)
                    : .unknown
            }
            let listed = min(count, Int(written) / MemoryLayout<pid_t>.size)
            let browserIDs = Set(BrowserDownloadAgent.allCases.flatMap(\.bundleIdentifiers))
            var bundles = Set<String>()
            var hasOtherProcess = false
            var inspectionFailed = false
            for pid in pids.prefix(listed) where pid > 0 {
                guard let writes = hasWriteHandle(pid: pid, identity: identity) else {
                    inspectionFailed = true
                    continue
                }
                guard writes else { continue }
                if let bundleID = bundleIdentifier(for: pid), browserIDs.contains(bundleID) {
                    bundles.insert(bundleID)
                } else {
                    hasOtherProcess = true
                }
            }
            if bundles.isEmpty && !hasOtherProcess && inspectionFailed { return .unknown }
            return .inspected(browserBundleIdentifiers: bundles, hasOtherProcess: hasOtherProcess)
        }
    }

    static func hasWriteHandle(pid: pid_t, identity: BrowserDownloadFileIdentity) -> Bool? {
        let needed = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard needed > 0, needed < 1_048_576 else { return nil }
        var descriptors = [proc_fdinfo](repeating: proc_fdinfo(), count: Int(needed) / MemoryLayout<proc_fdinfo>.size)
        let written = descriptors.withUnsafeMutableBytes {
            proc_pidinfo(pid, PROC_PIDLISTFDS, 0, $0.baseAddress, Int32($0.count))
        }
        guard written > 0 else { return nil }
        var inspectionFailed = false
        for descriptor in descriptors.prefix(Int(written) / MemoryLayout<proc_fdinfo>.size)
            where descriptor.proc_fdtype == PROX_FDTYPE_VNODE {
            var info = vnode_fdinfo()
            let size = Int32(MemoryLayout<vnode_fdinfo>.size)
            errno = 0
            guard proc_pidfdinfo(pid, descriptor.proc_fd, PROC_PIDFDVNODEINFO, &info, size) == size else {
                // Concurrent threads in the inspected process may close or repurpose unrelated descriptors mid-scan.
                if errno != EBADF { inspectionFailed = true }
                continue
            }
            if info.pvi.vi_stat.vst_dev == UInt32(bitPattern: identity.device),
               info.pvi.vi_stat.vst_ino == UInt64(identity.inode),
               info.pfi.fi_openflags & UInt32(FWRITE) != 0 {
                return true
            }
        }
        return inspectionFailed ? nil : false
    }

    private static func bundleIdentifier(for pid: pid_t) -> String? {
        if let identifier = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier,
           BrowserDownloadAgent.allCases.contains(where: { $0.bundleIdentifiers.contains(identifier) }) {
            return identifier
        }
        var buffer = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &buffer, UInt32(buffer.count)) > 0 else { return nil }
        let end = buffer.firstIndex(of: 0) ?? buffer.endIndex
        let path = String(decoding: buffer[..<end].map { UInt8(bitPattern: $0) }, as: UTF8.self)
        var url = URL(fileURLWithPath: path)
        while url.path != "/" {
            if url.pathExtension == "app" {
                if let identifier = Bundle(url: url)?.bundleIdentifier,
                   BrowserDownloadAgent.allCases.contains(where: { $0.bundleIdentifiers.contains(identifier) }) {
                    return identifier
                }
            }
            url.deleteLastPathComponent()
        }
        return nil
    }
}

/// Monitors `NSProgress` published by browsers to the downloads directory and shows an icon and percentage in the collapsed Dynamic Island.
///
/// Uses the system's public progress-publishing mechanism (Chrome, Safari, etc. publish progress during downloads).
/// Modern AirDrop batches come from a read-only system event stream; public item publications provide a grouped fallback.
@MainActor
public final class BrowserDownloadMonitor: ObservableObject {
    /// How long the green checkmark stays visible after a successful download.
    public static let finishedHoldDuration: Double = 3
    private static let missingProgressHoldDuration: TimeInterval = 0.5
    private static let fileNameRetryInterval: TimeInterval = 1

    @Published public private(set) var snapshot: BrowserDownloadSnapshot?
    @Published public private(set) var snapshots: [BrowserDownloadSnapshot] = []
    public var uniqueAgents: [BrowserDownloadAgent] { tracker.uniqueAgents }
    public var onCompletedTransfer: (@MainActor (BrowserCompletedTransfer) -> Void)?

    private var tracker = BrowserDownloadTracker()
    private var completionTracker = BrowserDownloadCompletionTracker()
    private struct ObservedDownload {
        var temporaryURL: URL
        var token: UUID
        var missingSince: Date? = nil
    }

    private struct FileNameRequest: Hashable {
        let token: UUID
        let url: URL
        let agent: BrowserDownloadAgent
        let identity: BrowserDownloadFileIdentity?

        var matchesCurrentFile: Bool {
            identity == nil || BrowserDownloadFileIdentity(url: url) == identity
        }
    }

    private var subscriberTokens: [URL: Any] = [:]
    private var progressBoxes: [UUID: ProgressBox] = [:]
    private var progressDirectories: [UUID: URL] = [:]
    private var observedDownloads: [BrowserDownloadFileIdentity: ObservedDownload] = [:]
    private struct ProgressTempSibling: Hashable, Sendable {
        let url: URL
        let identity: BrowserDownloadFileIdentity
    }

    private var progressMissingSince: [UUID: Date] = [:]
    private var progressTempSiblings: [UUID: ProgressTempSibling] = [:]
    private var fileWriterTasks: [ProgressTempSibling: Task<Void, Never>] = [:]
    private var fileWriterFinalURLs: [BrowserDownloadFileIdentity: URL] = [:]
    private var pendingProgressCompletions: [UUID: (succeeded: Bool, fileURL: URL?)] = [:]
    private var recentCompletions: [BrowserDownloadFileIdentity: Date] = [:]
    private var fileEventStream: BrowserDownloadFileEventStream?
    private var airDropEventStream: AirDropTransferEventStream?
    private var timer: AnyCancellable?
    private var finishedClearTask: Task<Void, Never>?
    private var fileNameResolutionTask: Task<Void, Never>?
    private var nextFileNameAttempts: [FileNameRequest: Date] = [:]
    private var lifecycle = BrowserDownloadMonitorLifecycle()
    private var isRunning = false
    private let directories: [URL]
    private let eventPaths: [URL]
    private let excludedEventPaths: [URL]
    private let pollInterval: Double
    private let fileManager: FileManager
    private let holdSleeper: @Sendable (Duration) async throws -> Void
    private let fileNameResolver: @Sendable ([URL: BrowserDownloadAgent]) async -> [URL: String]
    private let fileWriterResolver: @Sendable (URL) async -> BrowserDownloadFileWriters
    private let eventFileIdentityResolver: ((URL, ino_t) -> BrowserDownloadFileIdentity?)?
    private let urlFileIdentityResolver: ((URL) -> BrowserDownloadFileIdentity?)?

    public convenience init() {
        self.init(
            directories: [Self.defaultDownloadsDirectory].compactMap { $0 },
            excludedEventPaths: [
                FileManager.default.temporaryDirectory,
                URL(fileURLWithPath: "/private/tmp", isDirectory: true),
                URL(fileURLWithPath: "/private/var/tmp", isDirectory: true),
            ]
        )
    }

    init(
        directories: [URL],
        eventPaths: [URL] = [URL(fileURLWithPath: "/", isDirectory: true)],
        excludedEventPaths: [URL] = [],
        pollInterval: Double = 0.35,
        fileManager: FileManager = .default,
        holdSleeper: @escaping @Sendable (Duration) async throws -> Void = {
            try await Task.sleep(for: $0)
        },
        fileNameResolver: @escaping @Sendable ([URL: BrowserDownloadAgent]) async -> [URL: String] = {
            [resolver = BrowserDownloadFileNameResolver()] downloads in
            await resolver.fileNamesInBackground(for: downloads)
        },
        fileWriterResolver: @escaping @Sendable (URL) async -> BrowserDownloadFileWriters = {
            await BrowserDownloadFileOpener.writersInBackground(ofFileAt: $0)
        },
        eventFileIdentityResolver: ((URL, ino_t) -> BrowserDownloadFileIdentity?)? = nil,
        urlFileIdentityResolver: ((URL) -> BrowserDownloadFileIdentity?)? = nil
    ) {
        self.directories = directories
        self.eventPaths = eventPaths
        self.excludedEventPaths = excludedEventPaths
        self.pollInterval = pollInterval
        self.fileManager = fileManager
        self.holdSleeper = holdSleeper
        self.fileNameResolver = fileNameResolver
        self.fileWriterResolver = fileWriterResolver
        self.eventFileIdentityResolver = eventFileIdentityResolver
        self.urlFileIdentityResolver = urlFileIdentityResolver
    }

    isolated deinit { stopObserving() }

    private static var defaultDownloadsDirectory: URL? {
        FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
    }

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        let callbackGeneration = lifecycle.start()
        startAirDropObservation(callbackGeneration: callbackGeneration)
        for directory in directories {
            subscribe(to: directory, callbackGeneration: callbackGeneration)
        }
        let stream = BrowserDownloadFileEventStream(paths: eventPaths) { [weak self] url, fileID, renamed, removed in
            guard let self, self.lifecycle.accepts(callbackGeneration) else { return }
            self.handleFileEvent(at: url, fileID: fileID, renamed: renamed, removed: removed)
        }
        if stream.start(excluding: excludedEventPaths) { fileEventStream = stream }
    }

    private func subscribe(to directory: URL, callbackGeneration: UInt64) {
        let directory = directory.standardizedFileURL.resolvingSymlinksInPath()
        guard subscriberTokens[directory] == nil else { return }
        let token = Progress.addSubscriber(forFileURL: directory) { @Sendable [weak self] published in
            let entryToken = UUID()
            let box = ProgressBox(published)
            DispatchQueue.main.async { [weak self] in
                MainActor.assumeIsolated {
                    guard let self, self.lifecycle.accepts(callbackGeneration) else { return }
                    self.register(token: entryToken, box: box, directory: directory)
                }
            }
            let unregister: @MainActor @Sendable (Bool, URL?) -> Void = { [weak self] succeeded, fileURL in
                guard let self, self.lifecycle.accepts(callbackGeneration) else { return }
                self.unregister(token: entryToken, succeeded: succeeded, publishedFileURL: fileURL)
            }
            return {
                // Connection is torn down after unpublish; read values synchronously here before hopping to the main thread.
                let succeeded = Self.completedSuccessfully(box.progress)
                let fileURL = box.progress.fileURL ?? box.progress.userInfo[.fileURLKey] as? URL
                // Keep teardown on the same serial queue as registration so a short-lived publication cannot finish first.
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        unregister(succeeded, fileURL)
                    }
                }
            }
        }
        subscriberTokens[directory] = token
    }

    public func stop() {
        stopObserving()
        nextFileNameAttempts.removeAll()
        progressBoxes.removeAll()
        progressDirectories.removeAll()
        progressMissingSince.removeAll()
        progressTempSiblings.removeAll()
        observedDownloads.removeAll()
        recentCompletions.removeAll()
        tracker.removeAll()
        completionTracker.removeAll()
        snapshot = nil
        snapshots = []
    }

    private func stopObserving() {
        isRunning = false
        lifecycle.stop()
        fileEventStream?.stop()
        fileEventStream = nil
        airDropEventStream?.stop()
        airDropEventStream = nil
        for token in subscriberTokens.values { Progress.removeSubscriber(token) }
        subscriberTokens.removeAll()
        timer?.cancel()
        timer = nil
        finishedClearTask?.cancel()
        finishedClearTask = nil
        fileNameResolutionTask?.cancel()
        fileNameResolutionTask = nil
        for task in fileWriterTasks.values { task.cancel() }
        fileWriterTasks.removeAll()
        fileWriterFinalURLs.removeAll()
        pendingProgressCompletions.removeAll()
    }
    func register(token: UUID, box: ProgressBox, directory: URL) {
        let progress = box.progress
        let fileURL = box.publishedFileURL ?? Self.fileURL(for: progress)
        let operationKind = box.publishedFileOperationKind ?? progress.fileOperationKind
        let agent = BrowserDownloadAgentResolver.agent(forFileOperationKind: operationKind)
            ?? fileURL.flatMap { resolveAgent(forFileAt: $0) }
        let publishedFraction = Self.fraction(of: progress)
        var entry = BrowserDownloadTracker.Entry(
            fileURL: fileURL,
            fileIdentity: box.publishedFileIdentity ?? fileURL.flatMap(BrowserDownloadFileIdentity.init),
            agent: agent,
            fileName: fileURL.map(BrowserDownloadAgentResolver.displayFileName) ?? "下载",
            fraction: publishedFraction,
            startedAt: Date()
        )
        let matchingDownloads = observedDownloads.filter { identity, observed in
            guard entry.agent != .airDrop else { return false }
            return identity == entry.fileIdentity
                || entry.fileURL == observed.temporaryURL.deletingPathExtension()
                || (entry.fileIdentity == nil
                    && observed.temporaryURL.deletingLastPathComponent()
                    .standardizedFileURL.resolvingSymlinksInPath() == directory)
        }
        if matchingDownloads.count == 1, let match = matchingDownloads.first {
            entry.agent = entry.agent ?? tracker.entries[match.value.token]?.agent
            entry.fileIdentity = match.key
            _ = tracker.finish(token: match.value.token, succeeded: false)
            observedDownloads[match.key]?.token = token
        }
        progressBoxes[token] = box
        progressDirectories[token] = directory
        tracker.insert(token: token, entry: entry)
        if entry.agent != .airDrop,
           let capturedURL = box.publishedTemporaryURL,
           let capturedIdentity = box.publishedTemporaryIdentity,
           acceptsTemporaryFile(capturedURL, agent: entry.agent) {
            progressTempSiblings[token] = ProgressTempSibling(url: capturedURL, identity: capturedIdentity)
        } else if entry.agent != .airDrop, let fileURL, let sibling = existingTempFile(for: fileURL, agent: entry.agent) {
            progressTempSiblings[token] = sibling
        }
        if entry.agent == nil,
           (box.publishedTemporaryURL ?? fileURL)?.pathExtension.lowercased() == BrowserDownloadTempExtension.part.rawValue {
            tracker.hide(token: token)
        }
        startTimerIfNeeded()
        refresh()
    }

    private func unregister(token: UUID, succeeded: Bool, publishedFileURL: URL?) {
        let box = progressBoxes[token]
        if tracker.entries[token]?.agent == nil,
           let identity = box?.publishedTemporaryIdentity,
           fileWriterTasks.keys.contains(where: { $0.identity == identity }) {
            pendingProgressCompletions[token] = (succeeded, publishedFileURL)
            return
        }
        let rejectedPart = tracker.entries[token]?.agent == nil
            && (box?.publishedTemporaryURL ?? box?.publishedFileURL)?.pathExtension.lowercased() == BrowserDownloadTempExtension.part.rawValue
        let succeeded = succeeded && !rejectedPart
        if let publishedFileURL,
           let entry = tracker.entries[token],
           Self.shouldReplacePublishedFileURL(
               entry.fileURL, with: publishedFileURL, agent: entry.agent
           ) {
            tracker.update(
                token: token,
                fileURL: publishedFileURL,
                fileName: BrowserDownloadAgentResolver.displayFileName(for: publishedFileURL)
            )
            tracker.updateIdentity(token: token, identity: BrowserDownloadFileIdentity(url: publishedFileURL))
        }
        completionTracker.record(
            token: token, entry: tracker.entries[token], succeeded: succeeded,
            airDropBatchID: tracker.entries[token].flatMap { tracker.airDropBatchID(for: $0.fileName) },
            at: Date()
        )
        progressBoxes.removeValue(forKey: token)
        progressMissingSince.removeValue(forKey: token)
        progressTempSiblings.removeValue(forKey: token)
        let directory = progressDirectories.removeValue(forKey: token)
        if tracker.finish(token: token, succeeded: succeeded) {
            scheduleFinishedClear()
        }
        if progressBoxes.isEmpty && !completionTracker.hasPending && observedDownloads.isEmpty {
            timer?.cancel()
            timer = nil
        }
        if completionTracker.hasPending { startTimerIfNeeded() }
        resolveCompletedTransfers()
        refresh()
        if let directory { releaseUnusedSubscription(for: directory) }
    }

    func handleFileEvent(
        at fileURL: URL,
        fileID: ino_t,
        renamed: Bool,
        removed: Bool = false,
        runningBundleIdentifiers: Set<String>? = nil,
        writers: BrowserDownloadFileWriters? = nil
    ) {
        guard isRunning else { return }
        let isTemporary = BrowserDownloadTempExtension(rawValue: fileURL.pathExtension.lowercased()) != nil
        if !isTemporary && (!renamed || (observedDownloads.isEmpty && fileWriterTasks.isEmpty)) {
            return
        }
        guard let identity = fileIdentity(forEventAt: fileURL, fileID: fileID) else { return }
        if isTemporary {
            let directory = fileURL.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            if removed && !renamed {
                if let observed = observedDownloads[identity], observed.temporaryURL == fileURL {
                    observedDownloads.removeValue(forKey: identity)
                    dismissDownload(token: observed.token)
                    refresh()
                }
                releaseUnusedSubscription(for: directory)
                return
            }
            if let currentIdentity = BrowserDownloadFileIdentity(url: fileURL), currentIdentity != identity {
                return
            }
            if fileURL.pathExtension.lowercased() == BrowserDownloadTempExtension.part.rawValue,
               writers == nil, BrowserDownloadFileIdentity(url: fileURL) == identity {
                requestFileWriters(at: fileURL, identity: identity, renamed: renamed,
                                   runningBundleIdentifiers: runningBundleIdentifiers)
                return
            }
            if shouldDropPartDownload(at: fileURL, runningBundleIdentifiers: runningBundleIdentifiers, writers: writers) {
                observedDownloads.removeValue(forKey: identity)
                let tokens = tracker.entries.compactMap { token, entry -> UUID? in
                    guard entry.agent == nil || entry.agent == .firefox,
                          entry.fileIdentity == identity || progressTempSiblings[token]?.identity == identity
                          || progressBoxes[token]?.publishedTemporaryIdentity == identity
                          || (entry.fileIdentity == nil && progressTempSiblings[token] == nil
                              && progressBoxes[token]?.publishedTemporaryIdentity == nil
                              && (entry.fileURL == fileURL || entry.fileURL == fileURL.deletingPathExtension()))
                    else { return nil }
                    return token
                }
                for token in tokens {
                    _ = tracker.finish(token: token, succeeded: false)
                    progressTempSiblings.removeValue(forKey: token)
                    progressMissingSince.removeValue(forKey: token)
                }
                releaseUnusedSubscription(for: directory)
                refresh()
                return
            }
            if var observed = observedDownloads[identity] {
                if fileManager.fileExists(atPath: fileURL.path) {
                    let previousURL = observed.temporaryURL
                    let previousDirectory = observed.temporaryURL.deletingLastPathComponent()
                    observed.temporaryURL = fileURL
                    observed.missingSince = nil
                    observedDownloads[identity] = observed
                    if progressBoxes[observed.token] != nil {
                        progressTempSiblings[observed.token] = ProgressTempSibling(url: fileURL, identity: identity)
                        progressMissingSince.removeValue(forKey: observed.token)
                        tracker.show(token: observed.token)
                    }
                    tracker.update(
                        token: observed.token, fileURL: fileURL,
                        fileName: previousURL == fileURL
                            ? nil : BrowserDownloadAgentResolver.displayFileName(for: fileURL)
                    )
                    subscribe(to: directory, callbackGeneration: lifecycle.generation)
                    releaseUnusedSubscription(for: previousDirectory)
                    refresh()
                } else {
                    // The temp path is already gone (curl `mv`, or a rename event for the old name).
                    settleMissingDownload(identity: identity, at: Date())
                    refresh()
                }
                return
            }
            let running = runningBundleIdentifiers ?? Self.runningBundleIdentifiers()
            guard let agent = resolveAgent(
                forFileAt: fileURL,
                runningBundleIdentifiers: running,
                writers: writers
            ), agent != .airDrop else { return }
            if BrowserDownloadTempExtension(rawValue: fileURL.pathExtension.lowercased()) == .part,
               !fileManager.fileExists(atPath: fileURL.path),
               !Self.writersInclude(agent, writers) {
                return
            }
            subscribe(to: directory, callbackGeneration: lifecycle.generation)
            let matchingProgress = progressDirectories.compactMap { token, progressDirectory -> UUID? in
                guard progressDirectory == directory,
                      let entry = tracker.entries[token], entry.agent != .airDrop,
                      !observedDownloads.values.contains(where: { $0.token == token }),
                      entry.fileIdentity == identity
                      || entry.fileURL == fileURL.deletingPathExtension()
                      || (entry.fileIdentity == nil && entry.fileURL == fileURL)
                else { return nil }
                return token
            }
            let token = matchingProgress.count == 1 ? matchingProgress[0] : UUID()
            if tracker.entries[token] == nil {
                tracker.insert(token: token, entry: BrowserDownloadTracker.Entry(
                    fileURL: fileURL,
                    fileIdentity: identity,
                    agent: agent,
                    fileName: BrowserDownloadAgentResolver.displayFileName(for: fileURL),
                    fraction: nil,
                    startedAt: Date()
                ))
            } else {
                tracker.updateIdentity(token: token, identity: identity)
                tracker.update(token: token, agent: agent)
                tracker.show(token: token)
            }
            if progressBoxes[token] != nil {
                progressTempSiblings[token] = ProgressTempSibling(url: fileURL, identity: identity)
            }
            observedDownloads[identity] = ObservedDownload(temporaryURL: fileURL, token: token)
            startTimerIfNeeded()
            if !fileManager.fileExists(atPath: fileURL.path) {
                settleMissingDownload(identity: identity, at: Date())
            }
            refresh()
            return
        }
        if let observed = observedDownloads[identity] {
            guard fileIdentity(for: fileURL) == identity else { return }
            let directory = fileURL.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath()
            observedDownloads.removeValue(forKey: identity)
            tracker.update(token: observed.token, fileURL: fileURL, fileName: fileURL.lastPathComponent)
            if tracker.finish(token: observed.token, succeeded: true) { scheduleFinishedClear() }
            resolveCompletedTransfers()
            emitCompletedTransfer(BrowserCompletedTransfer(
                id: observed.token,
                fileName: fileURL.lastPathComponent,
                directoryURL: directory
            ))
            releaseUnusedSubscription(for: observed.temporaryURL.deletingLastPathComponent())
            refresh()
            return
        }
        guard fileWriterTasks.keys.contains(where: { $0.identity == identity }),
              fileIdentity(for: fileURL) == identity else { return }
        fileWriterFinalURLs[identity] = fileURL
    }

    private func fileIdentity(forEventAt url: URL, fileID: ino_t) -> BrowserDownloadFileIdentity? {
        if let eventFileIdentityResolver { return eventFileIdentityResolver(url, fileID) }
        guard fileID > 0 else { return nil }
        var metadata = stat()
        guard lstat(url.deletingLastPathComponent().path, &metadata) == 0 else { return nil }
        return BrowserDownloadFileIdentity(device: metadata.st_dev, inode: fileID)
    }

    private func fileIdentity(for url: URL) -> BrowserDownloadFileIdentity? {
        if let urlFileIdentityResolver { return urlFileIdentityResolver(url) }
        return BrowserDownloadFileIdentity(url: url)
    }

    private func releaseUnusedSubscription(for directory: URL) {
        let directory = directory.standardizedFileURL.resolvingSymlinksInPath()
        guard !directories.contains(where: {
                  $0.standardizedFileURL.resolvingSymlinksInPath() == directory
              }),
              !observedDownloads.values.contains(where: {
                  $0.temporaryURL.deletingLastPathComponent().standardizedFileURL.resolvingSymlinksInPath() == directory
              }),
              !progressDirectories.values.contains(directory),
              let token = subscriberTokens.removeValue(forKey: directory)
        else { return }
        Progress.removeSubscriber(token)
    }

    private func pruneMissingDownloads(at now: Date) {
        for identity in Array(observedDownloads.keys) {
            settleMissingDownload(identity: identity, at: now)
        }
    }

    /// Hides a card whose temp file is gone. A still-published `NSProgress` must not pin it.
    private func settleMissingDownload(identity: BrowserDownloadFileIdentity, at now: Date) {
        guard let observed = observedDownloads[identity] else { return }
        if BrowserDownloadFileIdentity(url: observed.temporaryURL) == identity {
            observedDownloads[identity]?.missingSince = nil
            tracker.show(token: observed.token)
            return
        }
        if let finalURL = BrowserDownloadCompletionTracker.renamedFinalURL(
            for: observed.temporaryURL, identity: identity, fileManager: fileManager
        ) {
            handleFileEvent(at: finalURL, fileID: identity.inode, renamed: true)
            if observedDownloads[identity] == nil { return }
        }
        let missingSince = observed.missingSince ?? now
        if observed.missingSince == nil {
            observedDownloads[identity]?.missingSince = missingSince
        }
        if now.timeIntervalSince(missingSince) >= Self.missingProgressHoldDuration {
            dismissDownload(token: observed.token)
        }
        // Keep the identity for a late rename event after the stale card is hidden.
        guard now.timeIntervalSince(missingSince) >= BrowserDownloadCompletionTracker.resolutionWindow else { return }
        observedDownloads.removeValue(forKey: identity)
        dismissDownload(token: observed.token)
        releaseUnusedSubscription(for: observed.temporaryURL.deletingLastPathComponent())
    }

    private func shouldDropPartDownload(
        at url: URL,
        runningBundleIdentifiers: Set<String>?,
        writers: BrowserDownloadFileWriters?
    ) -> Bool {
        guard BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased()) == .part else {
            return false
        }
        // A closed handle is not evidence against Firefox. Only a non-browser opener is.
        guard case let .inspected(bundles, hasOtherProcess) = writers, hasOtherProcess else { return false }
        return BrowserDownloadAgentResolver.agent(
            forTempExtension: .part,
            runningBundleIdentifiers: runningBundleIdentifiers ?? [],
            writers: .inspected(browserBundleIdentifiers: bundles, hasOtherProcess: true)
        ) == nil
    }

    private static func writersInclude(
        _ agent: BrowserDownloadAgent,
        _ writers: BrowserDownloadFileWriters?
    ) -> Bool {
        guard case let .inspected(bundles, _) = writers else { return false }
        return agent.bundleIdentifiers.contains(where: bundles.contains)
    }

    /// Progress often publishes the final path while the bytes still live in a temp sibling.
    /// Remember that sibling so a later rename can finish, and a delete can dismiss, without waiting for unpublish.
    private func trackPublishedTempFile(token: UUID, at now: Date) {
        guard let entry = tracker.entries[token], let fileURL = entry.fileURL, entry.agent != .airDrop else {
            progressMissingSince.removeValue(forKey: token)
            progressTempSiblings.removeValue(forKey: token)
            return
        }
        let live = existingTempFile(for: fileURL, agent: entry.agent)
        if let remembered = progressTempSiblings[token] {
            if live?.identity == remembered.identity {
                if let live { progressTempSiblings[token] = live }
                progressMissingSince.removeValue(forKey: token)
                tracker.show(token: token)
                return
            }
            // A new file at the temp path must not erase the inode we were following.
            settleRememberedTempSibling(token: token, sibling: remembered, at: now)
            return
        }
        if let live {
            progressTempSiblings[token] = live
            progressMissingSince.removeValue(forKey: token)
            tracker.show(token: token)
            return
        }
        guard let sibling = rememberedTempFile(token: token, fileURL: fileURL) else {
            progressMissingSince.removeValue(forKey: token)
            return
        }
        progressTempSiblings[token] = sibling
        settleRememberedTempSibling(token: token, sibling: sibling, at: now)
    }

    private func settleRememberedTempSibling(token: UUID, sibling: ProgressTempSibling, at now: Date) {
        guard tracker.entries[token] != nil else {
            progressMissingSince.removeValue(forKey: token)
            progressTempSiblings.removeValue(forKey: token)
            return
        }
        if BrowserDownloadFileIdentity(url: sibling.url) == sibling.identity {
            progressMissingSince.removeValue(forKey: token)
            tracker.show(token: token)
            return
        }
        if let finalURL = BrowserDownloadCompletionTracker.renamedFinalURL(
            for: sibling.url, identity: sibling.identity, fileManager: fileManager
        ) {
            finishPublishedDownload(token: token, finalURL: finalURL)
            return
        }
        let missingSince = progressMissingSince[token] ?? now
        if progressMissingSince[token] == nil {
            progressMissingSince[token] = missingSince
        }
        guard now.timeIntervalSince(missingSince) >= Self.missingProgressHoldDuration else { return }
        dismissDownload(token: token)
    }

    private func rememberedTempFile(token: UUID, fileURL: URL) -> ProgressTempSibling? {
        guard acceptsTemporaryFile(fileURL, agent: tracker.entries[token]?.agent),
              let identity = tracker.entries[token]?.fileIdentity else { return nil }
        return ProgressTempSibling(url: fileURL, identity: identity)
    }

    private func existingTempFile(for fileURL: URL, agent: BrowserDownloadAgent?) -> ProgressTempSibling? {
        for candidate in BrowserDownloadTempExtension.temporaryURLs(for: fileURL)
            where acceptsTemporaryFile(candidate, agent: agent) {
            if let identity = BrowserDownloadFileIdentity(url: candidate) {
                return ProgressTempSibling(url: candidate, identity: identity)
            }
        }
        return nil
    }

    private func acceptsTemporaryFile(_ url: URL, agent: BrowserDownloadAgent?) -> Bool {
        guard let suffix = BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased()) else { return false }
        if let agent { return suffix.candidates.contains(agent) }
        return suffix != .part
    }

    private func dismissDownload(token: UUID) {
        if progressBoxes[token] != nil {
            tracker.hide(token: token)
        } else {
            _ = tracker.finish(token: token, succeeded: false)
        }
    }

    private func requestFileWriters(
        at url: URL, identity: BrowserDownloadFileIdentity, renamed: Bool,
        runningBundleIdentifiers: Set<String>?
    ) {
        let request = ProgressTempSibling(url: url, identity: identity)
        guard fileWriterTasks[request] == nil else { return }
        let resolver = fileWriterResolver
        let running = runningBundleIdentifiers ?? Self.runningBundleIdentifiers()
        fileWriterTasks[request] = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let writers = await resolver(url)
            guard !Task.isCancelled, let self else { return }
            self.fileWriterTasks.removeValue(forKey: request)
            let tokens = self.progressBoxes.keys.filter {
                self.progressBoxes[$0]?.publishedTemporaryIdentity == identity
                    || self.progressTempSiblings[$0]?.identity == identity
                    || self.tracker.entries[$0]?.fileIdentity == identity
            }
            let currentIdentity = BrowserDownloadFileIdentity(url: url)
            let finalURL = self.fileWriterFinalURLs.removeValue(forKey: identity)
                ?? (currentIdentity == nil ? BrowserDownloadCompletionTracker.renamedFinalURL(
                    for: url, identity: identity, fileManager: self.fileManager
                ) : nil)
            if currentIdentity == identity {
                self.handleFileEvent(at: url, fileID: identity.inode, renamed: renamed,
                                     runningBundleIdentifiers: running, writers: writers)
            } else if let agent = BrowserDownloadAgentResolver.agent(
                forTempExtension: .part, runningBundleIdentifiers: running, writers: writers
            ) {
                for token in tokens { self.tracker.update(token: token, agent: agent) }
                if let finalURL, BrowserDownloadFileIdentity(url: finalURL) == identity {
                    let token = tokens.count == 1 ? tokens[0] : UUID()
                    if self.tracker.entries[token] == nil {
                        self.tracker.insert(token: token, entry: BrowserDownloadTracker.Entry(
                            fileURL: finalURL, fileIdentity: identity, agent: agent,
                            fileName: finalURL.lastPathComponent, fraction: 1, startedAt: Date()
                        ))
                    }
                    self.finishPublishedDownload(token: token, finalURL: finalURL)
                    self.refresh()
                }
            }
            for token in tokens {
                if let completion = self.pendingProgressCompletions.removeValue(forKey: token) {
                    self.unregister(token: token, succeeded: completion.succeeded, publishedFileURL: completion.fileURL)
                }
            }
        }
    }

    private func finishPublishedDownload(token: UUID, finalURL: URL) {
        guard tracker.entries[token] != nil else { return }
        tracker.update(token: token, fileURL: finalURL, fileName: finalURL.lastPathComponent)
        tracker.updateIdentity(token: token, identity: BrowserDownloadFileIdentity(url: finalURL))
        progressTempSiblings.removeValue(forKey: token)
        progressMissingSince.removeValue(forKey: token)
        if tracker.finish(token: token, succeeded: true) {
            scheduleFinishedClear()
        }
        emitCompletedTransfer(BrowserCompletedTransfer(
            id: token,
            fileName: finalURL.lastPathComponent,
            directoryURL: finalURL.deletingLastPathComponent()
        ))
    }

    private func emitCompletedTransfer(_ transfer: BrowserCompletedTransfer) {
        let now = Date()
        recentCompletions = recentCompletions.filter {
            now.timeIntervalSince($0.value) < BrowserDownloadCompletionTracker.resolutionWindow
        }
        let fileURL = transfer.directoryURL.appendingPathComponent(transfer.fileName)
        if let identity = BrowserDownloadFileIdentity(url: fileURL) {
            guard recentCompletions[identity] == nil else { return }
            recentCompletions[identity] = now
        }
        onCompletedTransfer?(transfer)
    }

    nonisolated static func completedSuccessfully(_ progress: Progress) -> Bool {
        !progress.isCancelled && progress.isFinished
    }

    /// Returns nil when total size is unknown, to avoid staying stuck at 0% for a long time.
    private static func fraction(of progress: Progress) -> Double? {
        guard progress.totalUnitCount > 0 else { return nil }
        let fraction = progress.fractionCompleted
        return fraction.isFinite ? fraction : nil
    }

    /// `fileURL` is often nil at publication time; the real path is then carried in userInfo.
    private static func fileURL(for progress: Progress) -> URL? {
        progress.fileURL ?? progress.userInfo[.fileURLKey] as? URL
    }

    private func startTimerIfNeeded() {
        guard timer == nil else { return }
        timer = Timer.publish(every: pollInterval, tolerance: min(0.2, pollInterval * 0.2), on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] now in
                MainActor.assumeIsolated { self?.poll(at: now) }
            }
    }

    func poll(at now: Date) {
        guard !progressBoxes.isEmpty || completionTracker.hasPending || !observedDownloads.isEmpty else {
            timer?.cancel()
            timer = nil
            return
        }
        pruneMissingDownloads(at: now)
        var runningBundleIdentifiers: Set<String>?
        for (token, box) in progressBoxes {
            let progress = box.progress
            let publishedFraction = Self.fraction(of: progress)
            if let agent = BrowserDownloadAgentResolver.agent(
                forFileOperationKind: progress.fileOperationKind
            ) {
                tracker.update(token: token, agent: agent)
            }
            // Update fileURL if it becomes available after initial registration
            let currentFileURL = Self.fileURL(for: progress)
            if let currentFileURL,
               let entry = tracker.entries[token],
               !(progressTempSiblings[token].map { sibling in
                   currentFileURL == box.publishedFileURL
                       && sibling.url != currentFileURL
                       && entry.fileIdentity == sibling.identity
                       && BrowserDownloadFileIdentity(url: currentFileURL) != sibling.identity
               } ?? false),
               Self.shouldReplacePublishedFileURL(
                   entry.fileURL,
                   with: currentFileURL,
                   agent: entry.agent
               ) {
                tracker.update(
                    token: token,
                    fileURL: currentFileURL,
                    fileName: BrowserDownloadAgentResolver.displayFileName(for: currentFileURL)
                )
                let identity = BrowserDownloadFileIdentity(url: currentFileURL)
                tracker.updateIdentity(token: token, identity: identity)
                if currentFileURL != box.publishedFileURL,
                   let sibling = existingTempFile(for: currentFileURL, agent: entry.agent) {
                    progressTempSiblings[token] = sibling
                    progressMissingSince.removeValue(forKey: token)
                }
                if let identity, let observed = observedDownloads[identity],
                   observed.temporaryURL == currentFileURL, progressBoxes[observed.token] == nil {
                    _ = tracker.finish(token: observed.token, succeeded: false)
                    observedDownloads[identity]?.token = token
                }
            }
            if tracker.entries[token]?.fileIdentity == nil,
               let fileURL = tracker.entries[token]?.fileURL {
                tracker.updateIdentity(token: token, identity: BrowserDownloadFileIdentity(url: fileURL))
            }
            // The temp file may appear on disk after progress is published; keep retrying while the source is unresolved.
            if tracker.entries[token]?.agent == nil,
               let fileURL = tracker.entries[token]?.fileURL {
                if runningBundleIdentifiers == nil {
                    runningBundleIdentifiers = Self.runningBundleIdentifiers()
                }
                tracker.update(
                    token: token,
                    agent: resolveAgent(
                        forFileAt: box.publishedTemporaryURL ?? fileURL,
                        runningBundleIdentifiers: runningBundleIdentifiers ?? []
                    )
                )
            }
            trackPublishedTempFile(token: token, at: now)
            tracker.update(token: token, fraction: publishedFraction)
        }
        refresh()
        resolveFileNames(at: now)
        resolveCompletedTransfers()
        if progressBoxes.isEmpty && !completionTracker.hasPending && observedDownloads.isEmpty {
            timer?.cancel()
            timer = nil
        }
    }

    nonisolated static func shouldReplacePublishedFileURL(
        _ existingURL: URL?,
        with currentURL: URL,
        agent: BrowserDownloadAgent?
    ) -> Bool {
        guard existingURL != currentURL else { return false }
        return agent != .airDrop || existingURL == nil
    }

    private func resolveFileNames(at now: Date) {
        guard fileNameResolutionTask == nil else { return }
        let pending = tracker.entries.compactMap { token, entry -> FileNameRequest? in
            guard let url = entry.fileURL, let agent = entry.agent,
                  BrowserDownloadFileNameResolver.supports(url, agent: agent),
                  url.deletingPathExtension().pathExtension.isEmpty,
                  entry.fileName == BrowserDownloadAgentResolver.displayFileName(for: url)
            else { return nil }
            return FileNameRequest(token: token, url: url, agent: agent, identity: entry.fileIdentity)
        }
        let pendingRequests = Set(pending)
        nextFileNameAttempts = nextFileNameAttempts.filter { pendingRequests.contains($0.key) }
        let requests = pending.filter {
            now >= nextFileNameAttempts[$0, default: .distantPast] && $0.matchesCurrentFile
        }
        guard !requests.isEmpty else { return }

        let downloads = requests.reduce(into: [URL: BrowserDownloadAgent]()) { $0[$1.url] = $1.agent }
        for request in requests { nextFileNameAttempts[request] = now.addingTimeInterval(Self.fileNameRetryInterval) }
        let resolver = fileNameResolver
        let callbackGeneration = lifecycle.generation
        fileNameResolutionTask = Task { [weak self] in
            guard !Task.isCancelled else { return }
            let names = await resolver(downloads)
            guard let self, self.lifecycle.accepts(callbackGeneration) else { return }
            self.fileNameResolutionTask = nil
            for request in requests {
                guard downloads[request.url] == request.agent,
                      let name = names[request.url], let entry = self.tracker.entries[request.token],
                      entry.fileURL == request.url, entry.agent == request.agent,
                      entry.fileIdentity == request.identity, request.matchesCurrentFile else { continue }
                self.tracker.update(token: request.token, fileURL: nil, fileName: name)
            }
            self.refresh()
        }
    }

    private func startAirDropObservation(callbackGeneration: UInt64) {
        let stream = AirDropTransferEventStream(onEvent: { [weak self] data in
            guard let self, self.lifecycle.accepts(callbackGeneration),
                  let batches = AirDropBatchParser.batches(from: data)
            else { return }
            self.tracker.updateAirDropBatches(batches)
            self.resolveCompletedTransfers()
            self.refresh()
        }, onUnavailable: { [weak self] in
            guard let self, self.lifecycle.accepts(callbackGeneration) else { return }
            self.tracker.updateAirDropBatches([])
            self.resolveCompletedTransfers()
            self.refresh()
        })
        if stream.start() { airDropEventStream = stream }
    }

    private func scheduleFinishedClear() {
        finishedClearTask?.cancel()
        let sleeper = holdSleeper
        let duration = Self.finishedHoldDuration
        let callbackGeneration = lifecycle.generation
        finishedClearTask = Task { [weak self, sleeper] in
            do {
                try await sleeper(.seconds(duration))
            } catch {
                return
            }
            guard let self else { return }
            guard self.lifecycle.accepts(callbackGeneration) else { return }
            self.tracker.clearFinishedHold()
            self.refresh()
        }
    }

    private func refresh() {
        let nextSnapshots = tracker.snapshots
        if snapshots != nextSnapshots {
            snapshots = nextSnapshots
        }
        let next = tracker.snapshot
        guard snapshot?.displayKey != next?.displayKey else { return }
        snapshot = next
    }

    private func resolveCompletedTransfers() {
        if let transfer = completionTracker.resolve(
            at: Date(), directories: directories, hasActiveAirDrop: tracker.hasActiveAirDrop,
            activeAirDropBatchIDs: tracker.activeAirDropBatchIDs,
            fileManager: fileManager
        ) {
            emitCompletedTransfer(transfer)
        }
    }

    /// Quarantine gives a precise source; falls back to extension candidates intersected with running browsers when absent.
    private func resolveAgent(
        forFileAt url: URL,
        runningBundleIdentifiers: Set<String>? = nil,
        writers: BrowserDownloadFileWriters? = nil
    ) -> BrowserDownloadAgent? {
        let tempURL = temporaryFileURL(for: url)
        let target = tempURL ?? url
        let tempExtension = BrowserDownloadTempExtension(rawValue: target.pathExtension.lowercased())
        if tempExtension != .part,
           let name = QuarantineAgentReader.agentName(ofFileAt: target),
           let agent = BrowserDownloadAgentResolver.agent(forQuarantineAgentName: name) {
            return agent
        }
        if tempExtension == .part, writers == nil {
            if let identity = BrowserDownloadFileIdentity(url: target) {
                requestFileWriters(at: target, identity: identity, renamed: false,
                                   runningBundleIdentifiers: runningBundleIdentifiers)
            }
            return nil
        }
        return BrowserDownloadAgentResolver.agent(
            forTempExtension: tempExtension,
            runningBundleIdentifiers: runningBundleIdentifiers ?? Self.runningBundleIdentifiers(),
            writers: writers ?? .unknown
        )
    }

    /// Progress is usually published with the final path; the temp file is a sibling in the same directory with an extension like `.crdownload`.
    private func temporaryFileURL(for url: URL) -> URL? {
        for candidate in BrowserDownloadTempExtension.temporaryURLs(for: url) {
            if fileManager.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private static func runningBundleIdentifiers() -> Set<String> {
        Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }
}

@MainActor
private final class BrowserDownloadFileEventStream {
    private struct FileEvent {
        let url: URL
        let fileID: ino_t
        let renamed: Bool
        let removed: Bool

        var isTemporary: Bool {
            BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased()) != nil
        }
    }

    private let onEvent: @MainActor (URL, ino_t, Bool, Bool) -> Void
    private let paths: [URL]
    private let startedAt = Date()
    private var stream: FSEventStreamRef?

    init(paths: [URL], onEvent: @escaping @MainActor (URL, ino_t, Bool, Bool) -> Void) {
        self.paths = paths
        self.onEvent = onEvent
    }

    func start(excluding directories: [URL]) -> Bool {
        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil,
            release: nil,
            copyDescription: nil
        )
        let flags = FSEventStreamCreateFlags(
            kFSEventStreamCreateFlagUseCFTypes
                | kFSEventStreamCreateFlagUseExtendedData
                | kFSEventStreamCreateFlagFileEvents
                | kFSEventStreamCreateFlagNoDefer
        )
        guard let stream = FSEventStreamCreate(
            nil,
            { _, context, count, paths, flags, _ in
                guard let context else { return }
                let observer = Unmanaged<BrowserDownloadFileEventStream>
                    .fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated {
                    observer.receive(count: count, paths: paths, flags: flags)
                }
            },
            &context,
            paths.map(\.path) as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            0.1,
            flags
        ) else { return false }
        // Scratch files created by other apps can have the same extensions as browser downloads.
        let configured = directories.isEmpty || FSEventStreamSetExclusionPaths(stream, directories.map(\.path) as CFArray)
        FSEventStreamSetDispatchQueue(stream, .main)
        guard configured, FSEventStreamStart(stream) else {
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
            return false
        }
        self.stream = stream
        return true
    }

    func stop() {
        guard let stream else { return }
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
        self.stream = nil
    }

    private func receive(
        count: Int,
        paths: UnsafeMutableRawPointer,
        flags: UnsafePointer<FSEventStreamEventFlags>
    ) {
        let records = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as NSArray
        var events: [FileEvent] = []
        let transferChanges = FSEventStreamEventFlags(
            kFSEventStreamEventFlagItemCreated | kFSEventStreamEventFlagItemModified
                | kFSEventStreamEventFlagItemRenamed | kFSEventStreamEventFlagItemRemoved
        )
        for index in 0..<count {
            let eventFlags = flags[index]
            guard eventFlags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemIsFile) != 0,
                  eventFlags & transferChanges != 0,
                  let data = records[index] as? [String: Any],
                  let path = data["path"] as? String,
                  let fileID = (data["fileID"] as? NSNumber)?.uint64Value
            else { continue }
            let url = URL(fileURLWithPath: path)
            let renamed = eventFlags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRenamed) != 0
            guard renamed || BrowserDownloadTempExtension(rawValue: url.pathExtension.lowercased()) != nil
            else { continue }
            let removed = eventFlags & FSEventStreamEventFlags(kFSEventStreamEventFlagItemRemoved) != 0
            // A metadata change can carry coalesced creation and write flags from before this stream started.
            if !renamed, !removed,
               let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate,
               modified < startedAt { continue }
            events.append(FileEvent(
                url: url,
                fileID: ino_t(fileID),
                renamed: renamed,
                removed: removed
            ))
        }
        // The old temporary path may already be gone when a fast rename batch arrives.
        for event in events where event.isTemporary {
            onEvent(event.url, event.fileID, event.renamed, event.removed)
        }
        for event in events where !event.isTemporary {
            onEvent(event.url, event.fileID, event.renamed, event.removed)
        }
    }
}

/// `Progress` is not `Sendable`; this read-only box carries it across thread boundaries using only named accessors,
/// not `userInfo` enumeration (the publisher may mutate that dictionary concurrently).
final class ProgressBox: @unchecked Sendable {
    let progress: Progress
    let publishedFileURL: URL?
    let publishedFileIdentity: BrowserDownloadFileIdentity?
    let publishedFileOperationKind: Progress.FileOperationKind?
    let publishedTemporaryURL: URL?
    let publishedTemporaryIdentity: BrowserDownloadFileIdentity?

    init(_ progress: Progress) {
        self.progress = progress
        publishedFileURL = progress.fileURL ?? progress.userInfo[.fileURLKey] as? URL
        publishedFileIdentity = publishedFileURL.flatMap(BrowserDownloadFileIdentity.init)
        publishedFileOperationKind = progress.fileOperationKind
        let temporary = publishedFileURL.flatMap { url in
            BrowserDownloadTempExtension.temporaryURLs(for: url).compactMap { candidate in
                BrowserDownloadFileIdentity(url: candidate).map { (candidate, $0) }
            }.first
        }
        publishedTemporaryURL = temporary?.0
        publishedTemporaryIdentity = temporary?.1
    }
}
