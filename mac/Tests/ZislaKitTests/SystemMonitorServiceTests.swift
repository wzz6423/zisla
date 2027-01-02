import Combine
import Darwin
import Foundation
import Testing

@testable import ZislaKit

// MARK: - Mock FileManager

/// Fake FileManager for dependency injection; never touches the real filesystem.
final class MockFileManager: SystemMonitorFileManaging, @unchecked Sendable {
    private let directoryReadLock = NSLock()
    private var directoryReadCounts: [String: Int] = [:]
    var existingPaths: Set<String> = []
    var directoryContents: [String: [URL]] = [:]
    var directoryErrors: [String: CocoaError.Code] = [:]
    var fileSystemAttributes: [String: [FileAttributeKey: Any]] = [:]
    var fileAttributes: [String: [FileAttributeKey: Any]] = [:]
    var itemAttributeErrors: [String: NSError] = [:]
    var cleanupFlags: [String: UInt32] = [:]
    private var cleanupMetadataReads: [String: Int] = [:]
    var volumeCapacities: [String: (total: UInt64, available: UInt64)] = [:]
    var trashResults: [URL: Result<URL, Error>] = [:]
    var beforeTrash: (@Sendable (URL) -> Void)?
    var trashedURLs: [URL] = []
    var homeDirectory: URL = URL(fileURLWithPath: "/Users/test")
    var temporaryDirectory: URL = URL(fileURLWithPath: "/private/var/folders/test/T")
    var searchPathResults: [FileManager.SearchPathDirectory: [URL]] = [:]
    var fileContentsData: [String: Data] = [:]
    var applicationProcesses: Set<String>? = []

    func applicationExecutablePaths() -> Set<String>? { applicationProcesses }

    func fileExists(atPath path: String) -> Bool {
        existingPaths.contains(path)
    }

    func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
        searchPathResults[directory] ?? []
    }

    func homeDirectoryForCurrentUser() -> URL {
        homeDirectory
    }

    func temporaryDirectoryForCurrentUser() -> URL {
        temporaryDirectory
    }

    func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) throws -> [URL] {
        directoryReadLock.lock()
        directoryReadCounts[url.path, default: 0] += 1
        directoryReadLock.unlock()
        if let error = directoryErrors[url.path] { throw CocoaError(error) }
        return directoryContents[url.path] ?? []
    }

    func directoryReadCount(atPath path: String) -> Int {
        directoryReadLock.lock()
        defer { directoryReadLock.unlock() }
        return directoryReadCounts[path, default: 0]
    }

    func attributesOfFileSystem(forPath path: String) throws -> [FileAttributeKey: Any] {
        guard let attrs = fileSystemAttributes[path] else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError, userInfo: nil)
        }
        return attrs
    }

    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        if let error = itemAttributeErrors[path] { throw error }
        guard let attrs = fileAttributes[path] else {
            throw NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoSuchFileError, userInfo: nil)
        }
        return attrs
    }

    func cleanupItemMetadata(atPath path: String) throws -> (flags: UInt32, isSpecialFile: Bool, owner: UInt32?, isInaccessibleDirectory: Bool) {
        directoryReadLock.lock()
        cleanupMetadataReads[path, default: 0] += 1
        directoryReadLock.unlock()
        if let error = itemAttributeErrors[path] { throw error }
        let attributes = fileAttributes[path] ?? [:]
        let type = attributes[.type] as? FileAttributeType
        return (cleanupFlags[path] ?? 0, type != nil && type != .typeRegular && type != .typeDirectory,
                (attributes[.ownerAccountID] as? NSNumber)?.uint32Value,
                type == .typeDirectory && (attributes[.posixPermissions] as? NSNumber)?.intValue == 0o700)
    }

    func cleanupMetadataReadCount(atPath path: String) -> Int {
        directoryReadLock.lock()
        defer { directoryReadLock.unlock() }
        return cleanupMetadataReads[path, default: 0]
    }
    func enumerator(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) -> FileManager.DirectoryEnumerator? {
        nil
    }

    func trashItem(at url: URL) throws -> URL {
        beforeTrash?(url)
        trashedURLs.append(url)
        if let result = trashResults[url] {
            return try result.get()
        }
        throw NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError, userInfo: nil)
    }

    func createDirectory(at url: URL, withIntermediateDirectories: Bool) throws {
        existingPaths.insert(url.path)
    }

    func removeItem(at url: URL) throws {
        existingPaths.remove(url.path)
    }

    func createFile(atPath path: String, contents data: Data?) -> Bool {
        existingPaths.insert(path)
        return true
    }

    func contents(atPath path: String) -> Data? {
        fileContentsData[path]
    }

    func volumeCapacity(for url: URL) -> (total: UInt64, available: UInt64)? {
        volumeCapacities[url.path]
    }
}

private final class CleanupScanProgressCapture: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [[DiskCleanupCandidate]] = []

    func append(_ candidates: [DiskCleanupCandidate]) {
        lock.lock()
        values.append(candidates)
        lock.unlock()
    }

    func snapshots() -> [[DiskCleanupCandidate]] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}

private struct FoundationVolumeCapacityFileManager: SystemMonitorFileManaging, @unchecked Sendable {
    private let fileManager = FileManager.default

    func fileExists(atPath path: String) -> Bool {
        fileManager.fileExists(atPath: path)
    }

    func urls(for directory: FileManager.SearchPathDirectory, in domainMask: FileManager.SearchPathDomainMask) -> [URL] {
        fileManager.urls(for: directory, in: domainMask)
    }

    func homeDirectoryForCurrentUser() -> URL {
        fileManager.homeDirectoryForCurrentUser
    }

    func temporaryDirectoryForCurrentUser() -> URL {
        fileManager.temporaryDirectory
    }

    func contentsOfDirectory(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) throws -> [URL] {
        try fileManager.contentsOfDirectory(at: url, includingPropertiesForKeys: keys, options: options)
    }

    func attributesOfFileSystem(forPath path: String) throws -> [FileAttributeKey: Any] {
        try fileManager.attributesOfFileSystem(forPath: path)
    }

    func attributesOfItem(atPath path: String) throws -> [FileAttributeKey: Any] {
        try fileManager.attributesOfItem(atPath: path)
    }

    func enumerator(
        at url: URL,
        includingPropertiesForKeys keys: [URLResourceKey]?,
        options: FileManager.DirectoryEnumerationOptions
    ) -> FileManager.DirectoryEnumerator? {
        fileManager.enumerator(at: url, includingPropertiesForKeys: keys, options: options)
    }

    func trashItem(at url: URL) throws -> URL {
        var result: NSURL?
        try fileManager.trashItem(at: url, resultingItemURL: &result)
        return (result as URL?) ?? url
    }

    func createDirectory(at url: URL, withIntermediateDirectories: Bool) throws {
        try fileManager.createDirectory(at: url, withIntermediateDirectories: withIntermediateDirectories, attributes: nil)
    }

    func removeItem(at url: URL) throws {
        try fileManager.removeItem(at: url)
    }

    func createFile(atPath path: String, contents data: Data?) -> Bool {
        fileManager.createFile(atPath: path, contents: data)
    }

    func contents(atPath path: String) -> Data? {
        fileManager.contents(atPath: path)
    }
}

private struct StubPublicIPProvider: PublicIPProviding {
    let address: String?
    var ipv6Address: String? = nil

    func publicIPAddress() async -> PublicIPLookupResult { lookup(address) }
    func publicIPv6Address() async -> PublicIPLookupResult { lookup(ipv6Address) }

    private func lookup(_ value: String?) -> PublicIPLookupResult {
        value.map(PublicIPLookupResult.address) ?? .absent
    }
}

/// Countable public-IP stub that returns addresses in order; tests drive it serially on MainActor, so no lock is needed.
private final class CountingPublicIPProvider: PublicIPProviding, @unchecked Sendable {
    private var addresses: [String?]
    private var ipv6Addresses: [String?]
    private(set) var callCount = 0

    init(addresses: [String?], ipv6Addresses: [String?] = [nil]) {
        self.addresses = addresses
        self.ipv6Addresses = ipv6Addresses
    }

    func publicIPAddress() async -> PublicIPLookupResult {
        callCount += 1
        return lookup(&addresses)
    }

    func publicIPv6Address() async -> PublicIPLookupResult {
        lookup(&ipv6Addresses)
    }

    private func lookup(_ values: inout [String?]) -> PublicIPLookupResult {
        let value: String?
        if values.isEmpty {
            value = nil
        } else if values.count == 1 {
            value = values[0]
        } else {
            value = values.removeFirst()
        }
        return value.map(PublicIPLookupResult.address) ?? .absent
    }
}

/// Returns scripted lookup results. A nil script entry is not used; pass `.absent` or `.failed` explicitly.
private final class ScriptedPublicIPProvider: PublicIPProviding, @unchecked Sendable {
    private var ipv4: [PublicIPLookupResult]
    private var ipv6: [PublicIPLookupResult]

    init(ipv4: [PublicIPLookupResult], ipv6: [PublicIPLookupResult]) {
        self.ipv4 = ipv4
        self.ipv6 = ipv6
    }

    func publicIPAddress() async -> PublicIPLookupResult {
        ipv4.count == 1 ? ipv4[0] : ipv4.removeFirst()
    }

    func publicIPv6Address() async -> PublicIPLookupResult {
        ipv6.count == 1 ? ipv6[0] : ipv6.removeFirst()
    }
}

/// Stands in for the sampled private IPv4 address; tests change it only between awaited samples.
private final class PrivateIPv4Stub: @unchecked Sendable {
    var value: String?

    init(_ value: String?) {
        self.value = value
    }
}

/// Blocks each IPv4 lookup until `release` so overlapping refreshes can finish out of order.
private final class GatedPublicIPProvider: PublicIPProviding, @unchecked Sendable {
    enum WaitError: Error { case timedOut }

    private let lock = NSLock()
    private let addresses: [PublicIPLookupResult]
    private let ipv6Addresses: [PublicIPLookupResult]
    private var startCount = 0
    private var ipv6StartCount = 0
    private var pending: [Int: CheckedContinuation<PublicIPLookupResult, Never>] = [:]
    private var released: Set<Int> = []

    init(addresses: [PublicIPLookupResult], ipv6Addresses: [PublicIPLookupResult] = [.absent]) {
        self.addresses = addresses
        self.ipv6Addresses = ipv6Addresses
    }

    var callCount: Int { lock.withLock { startCount } }
    var pendingCount: Int { lock.withLock { pending.count } }

    func publicIPAddress() async -> PublicIPLookupResult {
        let index: Int = lock.withLock {
            let index = startCount
            startCount += 1
            return index
        }
        let result = addresses.indices.contains(index) ? addresses[index] : .failed
        return await withCheckedContinuation { continuation in
            let alreadyReleased = lock.withLock { () -> Bool in
                if released.contains(index) { return true }
                pending[index] = continuation
                return false
            }
            if alreadyReleased {
                continuation.resume(returning: result)
            }
        }
    }

    func publicIPv6Address() async -> PublicIPLookupResult {
        lock.withLock {
            let index = ipv6StartCount
            ipv6StartCount += 1
            return ipv6Addresses[min(index, ipv6Addresses.count - 1)]
        }
    }

    func waitUntilStarted(_ count: Int, timeout: Duration = .seconds(3)) async throws {
        let deadline = ContinuousClock.now + timeout
        while !lock.withLock({ startCount >= count && ipv6StartCount >= count }) {
            guard ContinuousClock.now < deadline else { throw WaitError.timedOut }
            try await Task.sleep(for: .milliseconds(1))
        }
    }

    func release(_ index: Int) {
        let continuation: CheckedContinuation<PublicIPLookupResult, Never>? = lock.withLock {
            released.insert(index)
            return pending.removeValue(forKey: index)
        }
        let result = addresses.indices.contains(index) ? addresses[index] : .failed
        continuation?.resume(returning: result)
    }

    func releaseAll() {
        let continuations: [CheckedContinuation<PublicIPLookupResult, Never>] = lock.withLock {
            let current = Array(pending.values)
            pending.removeAll()
            released.formUnion(addresses.indices)
            return current
        }
        continuations.forEach { $0.resume(returning: .failed) }
    }
}

private final class CleanupTrashGate: @unchecked Sendable {
    let started: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation
    private let semaphore = DispatchSemaphore(value: 0)

    init() {
        (started, continuation) = AsyncStream<Void>.makeStream()
    }

    func beginMove() {
        continuation.yield(())
        continuation.finish()
        semaphore.wait()
    }

    func release() {
        semaphore.signal()
    }
}

private final class GatedHardwareInfoProvider: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0
    private let releaseGate = DispatchSemaphore(value: 0)
    let readStarted: AsyncStream<Void>
    private let readStartedContinuation: AsyncStream<Void>.Continuation

    init() {
        (readStarted, readStartedContinuation) = AsyncStream<Void>.makeStream()
    }

    var callCount: Int {
        lock.withLock { calls }
    }

    func read() -> SystemHardwareInfo {
        lock.withLock { calls += 1 }
        readStartedContinuation.yield(())
        readStartedContinuation.finish()
        releaseGate.wait()
        return .unavailable
    }

    func release() {
        releaseGate.signal()
    }
}

private final class IncrementingDateProvider: @unchecked Sendable {
    private let lock = NSLock()
    private var calls = 0

    var callCount: Int {
        lock.withLock { calls }
    }

    func now() -> Date {
        let timestamp = lock.withLock {
            calls += 1
            return calls
        }
        return Date(timeIntervalSince1970: Double(timestamp))
    }
}

/// Controllable clock for tests; `dateProvider` is a `@Sendable` closure, and this class is only read/written on the serial test path.
private final class ControllableDateProvider: @unchecked Sendable {
    private var current: Date

    init(_ date: Date) {
        current = date
    }

    func now() -> Date { current }

    func advance(by seconds: TimeInterval) {
        current = current.addingTimeInterval(seconds)
    }
}

// MARK: - Tests
//
// Merged into a single suite so `swift test --filter SystemMonitorServiceTests`
// covers math, path safety, cleanup, and service integration cases.

@MainActor
struct SystemMonitorServiceTests {
    @Test(arguments: [BlockingHistoryPersistence.Operation.load, .append])
    func historyPersistenceKeepsMainActorResponsiveAndSampleCompletionOrdered(
        operation: BlockingHistoryPersistence.Operation
    ) async {
        let persistence = BlockingHistoryPersistence(blockedOperation: operation)
        defer { persistence.release() }
        let now = Date(timeIntervalSince1970: 1_000)
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { now },
            publicIPProvider: StubPublicIPProvider(address: nil), privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )
        var firstReturned = false
        let first = Task { @MainActor in
            let snapshot = await service.sampleOnce()
            firstReturned = true
            return snapshot
        }
        for await _ in persistence.operationStarted { break }

        #expect(persistence.mainThreadOperations.isEmpty)
        #expect(!firstReturned)
        #expect(service.snapshot?.sampledAt == now)
        let (secondStarted, continuation) = AsyncStream<Void>.makeStream()
        let second = Task { @MainActor in
            continuation.yield(())
            continuation.finish()
            return await service.sampleOnce()
        }
        for await _ in secondStarted { break }
        #expect(!firstReturned)

        persistence.release()
        let (firstSnapshot, secondSnapshot) = await (first.value, second.value)
        #expect(firstSnapshot == secondSnapshot)
        #expect(persistence.appendCount == 1)
        #expect(service.historyStats.count == 1)
        #expect(persistence.loadRecords().count == 1)
    }

    @Test
    func clearingHistoryReturnsWhilePersistenceIsBlockedAndOrdersTheNextRead() async {
        let persistence = BlockingHistoryPersistence(
            seed: [SystemMetricsRecord(timestamp: Date(timeIntervalSince1970: 60))],
            blockedOperation: .clear
        )
        defer { persistence.release() }
        let service = SystemMonitorService(historyPersistence: persistence)
        await service.loadHistoryStats()
        #expect(service.historyStats.count == 1)

        service.clearHistory()
        #expect(service.historyStats == .empty)
        for await _ in persistence.operationStarted { break }
        #expect(persistence.mainThreadOperations.isEmpty)
        var readReturned = false
        let (readStarted, continuation) = AsyncStream<Void>.makeStream()
        let read = Task { @MainActor in
            continuation.yield(())
            continuation.finish()
            await service.loadHistoryStats()
            readReturned = true
        }
        for await _ in readStarted { break }
        #expect(!readReturned)

        persistence.release()
        await read.value
        #expect(persistence.loadRecords().isEmpty)
        #expect(service.historyStats == .empty)
    }

    @Test(arguments: ["stop", "cancel", "disable", "reenable", "clear"])
    func historyLifecycleChangesCancelRecordsStillLoadingTheArchive(action: String) async {
        let persistence = BlockingHistoryPersistence()
        defer { persistence.release() }
        let now = Date(timeIntervalSince1970: 1_000)
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { now },
            publicIPProvider: StubPublicIPProvider(address: nil), privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )
        let pending = Task { @MainActor in await service.sampleOnce() }
        for await _ in persistence.operationStarted { break }
        switch action {
        case "stop": service.stop()
        case "cancel": pending.cancel()
        case "disable": service.setHistoryRecordingEnabled(false)
        case "reenable":
            service.setHistoryRecordingEnabled(false)
            service.setHistoryRecordingEnabled(true)
        default: service.clearHistory()
        }
        #expect(persistence.mainThreadOperations.isEmpty)
        persistence.release()
        _ = await pending.value
        await service.loadHistoryStats()

        #expect(persistence.persistedRecords.isEmpty)
        #expect(persistence.appendCount == 0)
        #expect(service.historyStats == .empty)
        service.setHistoryRecordingEnabled(true)
        await service.sampleOnce()
        #expect(persistence.persistedRecords.map(\.timestamp) == [now])
        #expect(service.historyStats.count == 1)
    }

    @Test(arguments: ["stop", "cancel", "disable", "reenable", "clear"])
    func historyLifecycleChangesRespectWritesAlreadySubmittedToPersistence(action: String) async {
        let original = SystemMetricsRecord(timestamp: Date(timeIntervalSince1970: 60))
        let persistence = BlockingHistoryPersistence(seed: [original], blockedOperation: .append)
        defer { persistence.release() }
        let now = Date(timeIntervalSince1970: 1_000)
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { now },
            publicIPProvider: StubPublicIPProvider(address: nil), privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )
        await service.loadHistoryStats()
        var publishedCounts: [Int] = []
        let subscription = service.$historyStats.sink { publishedCounts.append($0.count) }
        defer { subscription.cancel() }
        let pending = Task { @MainActor in await service.sampleOnce() }
        for await _ in persistence.operationStarted { break }
        switch action {
        case "stop": service.stop()
        case "cancel": pending.cancel()
        case "disable": service.setHistoryRecordingEnabled(false)
        case "reenable":
            service.setHistoryRecordingEnabled(false)
            service.setHistoryRecordingEnabled(true)
        default:
            service.clearHistory()
            publishedCounts.removeAll()
        }
        #expect(persistence.mainThreadOperations.isEmpty)
        persistence.release()
        _ = await pending.value
        if action == "stop" || action == "cancel" {
            #expect(service.historyStats.count == 1)
        }
        await service.loadHistoryStats()
        #expect(persistence.appendCount == 1)

        if action == "clear" {
            #expect(persistence.persistedRecords.isEmpty)
            #expect(service.historyStats == .empty)
            #expect(publishedCounts.allSatisfy { $0 == 0 })
            await service.sampleOnce()
            #expect(persistence.persistedRecords.map(\.timestamp) == [now])
            #expect(service.historyStats.count == 1)
        } else {
            #expect(persistence.persistedRecords.map(\.timestamp) == [original.timestamp, now])
            #expect(service.historyStats.count == 2)
        }
    }

    @Test
    func cancellingBeforeHistorySubmissionRestoresThePreviousRecordingInterval() async {
        let persistence = MemoryHistoryPersistence()
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_000))
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { clock.now() },
            publicIPProvider: StubPublicIPProvider(address: nil), privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )
        await service.sampleOnce()
        clock.advance(by: 60)
        var pending: Task<SystemMetricsSnapshot, Never>?
        let subscription = service.$snapshot.sink { snapshot in
            if snapshot?.sampledAt == clock.now() { pending?.cancel() }
        }
        pending = Task { @MainActor in await service.sampleOnce() }
        _ = await pending?.value
        subscription.cancel()
        #expect(persistence.loadRecords().count == 1)

        clock.advance(by: -40)
        await service.sampleOnce()
        #expect(persistence.loadRecords().count == 1)
        clock.advance(by: 40)
        await service.sampleOnce()
        #expect(persistence.loadRecords().map(\.timestamp.timeIntervalSince1970) == [1_000, 1_060])
        #expect(service.historyStats.count == 2)
    }

    @Test
    func cancelledRecordCompletionDoesNotRestoreTheGateAfterReenablingHistory() async {
        let persistence = MemoryHistoryPersistence()
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_000))
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { clock.now() },
            publicIPProvider: StubPublicIPProvider(address: nil), privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )
        await service.sampleOnce()
        clock.advance(by: 60)
        var pending: Task<SystemMetricsSnapshot, Never>?
        let subscription = service.$snapshot.sink { snapshot in
            guard snapshot?.sampledAt == clock.now() else { return }
            pending?.cancel()
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    service.setHistoryRecordingEnabled(false)
                    service.setHistoryRecordingEnabled(true)
                }
            }
        }
        pending = Task { @MainActor in await service.sampleOnce() }
        _ = await pending?.value
        subscription.cancel()
        #expect(persistence.loadRecords().count == 1)

        clock.advance(by: -40)
        await service.sampleOnce()
        #expect(persistence.loadRecords().map(\.timestamp.timeIntervalSince1970) == [1_000, 1_020])
        #expect(service.historyStats.count == 2)
    }

    @Test
    func cancellingTheServiceStopsAfterTheCurrentMoveAndSkipsDiskRefresh() async throws {
        let mock = MockFileManager()
        let first = mock.homeDirectory.appendingPathComponent("Library/Caches/com.example.first")
        let second = mock.homeDirectory.appendingPathComponent("Library/Caches/com.example.second")
        for file in [first, second] {
            mock.existingPaths.insert(file.path)
            mock.fileAttributes[file.path] = [.size: NSNumber(value: 4_096)]
            mock.trashResults[file] = .success(mock.homeDirectory.appendingPathComponent(".Trash/\(file.lastPathComponent)"))
        }
        let gate = CleanupTrashGate()
        mock.beforeTrash = { if $0 == first { gate.beginMove() } }
        let service = SystemMonitorService(fileManager: mock,
                                           publicIPProvider: StubPublicIPProvider(address: nil), hardwareInfoProvider: { .unavailable })
        defer { service.stop() }
        let candidates = [first, second].map {
            DiskCleanupCandidate(url: $0, kind: .appCache, byteSize: 4_096, displayName: $0.lastPathComponent)
        }
        let task = Task { await service.trashSelected(candidates) }
        for await _ in gate.started { break }
        task.cancel()
        gate.release()
        let result = await task.value
        #expect(result.successCount == 1, "Cancellation must leave the second candidate unmoved")
        #expect(result.freedBytes == 4_096)
        #expect(service.snapshot == nil, "Cancelled cleanup must not initiate a disk refresh")
    }

    @Test
    func cancelledCleanupBatchDoesNotMoveMockFiles() async throws {
        let mock = MockFileManager()
        let cache = mock.homeDirectory.appendingPathComponent("Library/Caches/com.example.cache")
        mock.existingPaths.insert(cache.path)
        mock.fileAttributes[cache.path] = [.size: NSNumber(value: 4_096)]
        mock.trashResults[cache] = .success(mock.homeDirectory.appendingPathComponent(".Trash/cache"))
        let task = Task {
            SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(
                url: cache, kind: .appCache, byteSize: 4_096, displayName: "Cache"
            )], fileManager: mock)
        }
        task.cancel()
        let result = await task.value
        #expect(result.successCount == 0)
        #expect(result.freedBytes == 0)
        #expect(result.failures.isEmpty)
        #expect(mock.existingPaths.contains(cache.path))
    }

    @Test
    func defaultRecordingPreservesAllMergedHistoryAndBoundsChartPoints() async throws {
        let sampleCount = 64_000
        let seed = (0..<sampleCount).map { index in
            SystemMetricsRecord(timestamp: Date(timeIntervalSince1970: Double(index) * 60))
        }
        let persistence = MemoryHistoryPersistence(seed: seed)
        let now = Date(timeIntervalSince1970: Double(sampleCount) * 60)
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { now },
            publicIPProvider: StubPublicIPProvider(address: nil), hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true
        )

        await service.loadHistoryStats()
        #expect(service.historyStats.count == sampleCount)
        #expect(service.historyStats.oldest == seed.first?.timestamp)

        _ = await service.sampleOnce()

        #expect(service.historyStats.count == sampleCount + 1)
        #expect(service.historyStats.oldest == seed.first?.timestamp)
        #expect(service.historyStats.newest == now)
        #expect(persistence.loadRecords().count == sampleCount + 1)
        let sections = await service.historySections(range: .all)
        #expect(sections.flatMap(\.series).allSatisfy {
            $0.points.count <= SystemMetricsHistorySeriesBuilder.maximumPoints
        })
        let oldestCPUPoint = try #require(sections.first { $0.id == "cpu" }?.series.first?.points.first)
        #expect(oldestCPUPoint.date < seed[20_800].timestamp)
    }

    @Test
    func batteryHistoryUsesTheInjectedLiveSnapshotAndExistingRecordingSwitch() async throws {
        let persistence = MemoryHistoryPersistence()
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_000))
        var battery: BatterySnapshot? = BatterySnapshot(
            level: 0.8, isCharging: true, isPluggedIn: true, isCharged: false,
            timeRemainingMinutes: nil, powerWatts: 60, adapterRatedWatts: 100, systemLoadWatts: 24
        )
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { clock.now() },
            publicIPProvider: StubPublicIPProvider(address: nil), hardwareInfoProvider: { .unavailable },
            historyPersistence: persistence, isRecordingHistory: true,
            batterySnapshotProvider: { battery }
        )
        let sampled = await service.sampleOnce()
        #expect(sampled.battery == battery)
        let stored = try #require(persistence.loadRecords().first)
        #expect(stored.batteryLevel == 0.8)
        #expect(stored.systemPowerWatts == 24)
        #expect(stored.systemPowerWatts == sampled.battery?.systemPowerWatts)
        let sections = await service.historySections(range: .all)
        #expect(sections.first { $0.id == "power" }?.series.first?.points.first?.value == 24)

        clock.advance(by: 5)
        battery?.systemLoadWatts = 12
        await service.sampleOnce()
        #expect(persistence.loadRecords().count == 1)
        #expect(persistence.loadRecords().first?.systemPowerWatts == 24)
        #expect(service.snapshot?.battery?.systemPowerWatts == 12)

        service.setHistoryRecordingEnabled(false)
        clock.advance(by: 60)
        await service.sampleOnce()
        #expect(persistence.loadRecords().count == 1)
        #expect(service.snapshot?.battery?.systemPowerWatts == 12)

        service.setHistoryRecordingEnabled(true)
        clock.advance(by: 60)
        battery = nil
        await service.sampleOnce()
        let missing = try #require(persistence.loadRecords().last)
        #expect(persistence.loadRecords().count == 2)
        #expect(missing.batteryLevel == nil && missing.systemPowerWatts == nil)
    }

    @Test(arguments: ["stop", "cancel", "disable", "reenable", "clear"])
    func inFlightSamplesCannotWriteAcrossHistoryLifecycleChanges(action: String) async {
        let persistence = MemoryHistoryPersistence()
        let gate = GatedHardwareInfoProvider()
        let service = SystemMonitorService(
            fileManager: MockFileManager(), publicIPProvider: StubPublicIPProvider(address: nil),
            hardwareInfoProvider: { gate.read() }, historyPersistence: persistence,
            isRecordingHistory: true,
            batterySnapshotProvider: {
                BatterySnapshot(level: 0.5, isCharging: false, isPluggedIn: false,
                                isCharged: false, timeRemainingMinutes: nil, powerWatts: 12,
                                systemLoadWatts: 12)
            }
        )
        let pending = Task { @MainActor in await service.sampleOnce() }
        for await _ in gate.readStarted { break }
        switch action {
        case "stop": service.stop()
        case "cancel": pending.cancel()
        case "disable": service.setHistoryRecordingEnabled(false)
        case "reenable":
            service.setHistoryRecordingEnabled(false)
            service.setHistoryRecordingEnabled(true)
        default: service.clearHistory()
        }
        gate.release()
        _ = await pending.value
        #expect(persistence.loadRecords().isEmpty)
        if action == "stop" || action == "cancel" {
            #expect(service.snapshot == nil)
        }
        service.setHistoryRecordingEnabled(true)
        await service.sampleOnce()
        #expect(persistence.loadRecords().count == 1)
        #expect(persistence.loadRecords().first?.systemPowerWatts == 12)
    }

    // MARK: SystemMonitorMath

    @Test
    func cpuMetricsComputesUsageFromTickDelta() {
        let prev = host_cpu_load_info(cpu_ticks: (100, 50, 800, 50))
        let curr = host_cpu_load_info(cpu_ticks: (150, 70, 850, 60))
        // Δ: user=50, system=20, idle=50, nice=10 → total=130
        let metrics = SystemMonitorMath.cpuMetrics(previous: prev, current: curr)

        #expect(metrics.usage > 0.61 && metrics.usage < 0.62)
        #expect(metrics.userFraction > 0.38 && metrics.userFraction < 0.39)
        #expect(metrics.systemFraction > 0.15 && metrics.systemFraction < 0.16)
        #expect(metrics.idleFraction > 0.38 && metrics.idleFraction < 0.39)
        #expect(metrics.niceFraction > 0.07 && metrics.niceFraction < 0.08)
    }

    @Test
    func cpuMetricsReturnsZeroWhenNoTickDelta() {
        let load = host_cpu_load_info(cpu_ticks: (100, 50, 800, 50))
        #expect(SystemMonitorMath.cpuMetrics(previous: load, current: load) == .zero)
    }

    @Test
    func networkRatesComputeBytesPerSecond() {
        let (rx, tx) = SystemMonitorMath.networkRates(
            previousReceived: 1000, previousSent: 500,
            currentReceived: 3000, currentSent: 1500,
            elapsedSeconds: 2.0
        )
        #expect(rx == 1000.0)
        #expect(tx == 500.0)
    }

    @Test
    func networkRatesHandleCounterRollover() {
        // On counter rollover, treat the current value as the delta
        let (rx, tx) = SystemMonitorMath.networkRates(
            previousReceived: 1000, previousSent: 500,
            currentReceived: 100, currentSent: 50,
            elapsedSeconds: 1.0
        )
        #expect(rx == 100.0)
        #expect(tx == 50.0)
    }

    @Test
    func networkRatesReturnZeroForZeroElapsed() {
        let (rx, tx) = SystemMonitorMath.networkRates(
            previousReceived: 1000, previousSent: 500,
            currentReceived: 3000, currentSent: 1500,
            elapsedSeconds: 0
        )
        #expect(rx == 0)
        #expect(tx == 0)
    }

    @Test
    func diskRatesUseCumulativeCounterDelta() {
        let (read, write) = SystemMonitorMath.diskRates(
            previousRead: 1_000,
            previousWrite: 500,
            currentRead: 7_000,
            currentWrite: 2_500,
            elapsedSeconds: 2
        )

        #expect(read == 3_000)
        #expect(write == 1_000)
    }

    @Test
    func memoryPressureRatioClampsBetweenZeroAndOne() {
        #expect(SystemMonitorMath.memoryPressureRatio(usedBytes: 0, totalBytes: 100) == 0)
        #expect(SystemMonitorMath.memoryPressureRatio(usedBytes: 50, totalBytes: 100) == 0.5)
        #expect(SystemMonitorMath.memoryPressureRatio(usedBytes: 100, totalBytes: 100) == 1.0)
        #expect(SystemMonitorMath.memoryPressureRatio(usedBytes: 150, totalBytes: 100) == 1.0)
        #expect(SystemMonitorMath.memoryPressureRatio(usedBytes: 50, totalBytes: 0) == 0)
    }

    @Test
    func appleSMCFloatReaderUsesLittleEndianFloatPayload() {
        let rpm = AppleSMCSensorReader.float32(from: [0x00, 0x60, 0x62, 0x45])
        let temperature = AppleSMCSensorReader.float32(from: [0x00, 0xF0, 0x87, 0x42])

        #expect(rpm == 3622)
        #expect(temperature == 67.96875)
    }

    @Test
    func appleSMCReaderDecodesIntelBatteryTemperature() {
        #expect(AppleSMCSensorReader.signedFixedPointCelsius(from: [0x1E, 0x80]) == 30.5)
        #expect(AppleSMCSensorReader.signedFixedPointCelsius(from: [0xFF, 0x00]) == -1)
        #expect(AppleSMCSensorReader.signedFixedPointCelsius(from: [0x1E]) == nil)
    }

    @Test
    func appleSMCTemperatureAverageRejectsInvalidSensors() {
        let average = AppleSMCSensorReader.averageCelsius([68, 66, 0, 125])

        #expect(average == 67)
        #expect(AppleSMCSensorReader.averageCelsius([0, 125]) == nil)
    }

    @Test
    func appleSMCFanRPMAllowsStoppedFanAndRejectsInvalidValues() {
        #expect(AppleSMCSensorReader.isValidFanRPM(0))
        #expect(AppleSMCSensorReader.isValidFanRPM(20_000))
        #expect(!AppleSMCSensorReader.isValidFanRPM(-0.1))
        #expect(!AppleSMCSensorReader.isValidFanRPM(20_000.1))
        #expect(!AppleSMCSensorReader.isValidFanRPM(.nan))
    }

    @Test
    func metricHistoryKeepsBoundedLayeredSamples() {
        var history = SystemMetricHistory()
        let first = CPUMetrics(usage: 1.2, userFraction: 0.4, systemFraction: 0.3, idleFraction: 0.3, niceFraction: 0)
        let second = CPUMetrics(usage: 0.4, userFraction: 0.2, systemFraction: 0.2, idleFraction: 0.6, niceFraction: 0)
        let third = CPUMetrics(usage: 0.6, userFraction: 0.4, systemFraction: 0.2, idleFraction: 0.4, niceFraction: 0)
        let network = NetworkMetrics.zero

        history.append(
            cpu: first,
            gpu: .available(GPUUsageMetrics(usage: -0.5, rendererUsage: 0.2, tilerUsage: 0.1)),
            network: network,
            limit: 2
        )
        history.append(cpu: second, gpu: .unavailable(reason: "无读数"), network: network, limit: 2)
        history.append(
            cpu: third,
            gpu: .available(GPUUsageMetrics(usage: 0.8, rendererUsage: 0.7, tilerUsage: 0.4)),
            network: network,
            limit: 2
        )

        #expect(history.cpuUsage == [0.4, 0.6])
        #expect(history.gpuUsage == [0, 0.8])
        #expect(history.cpuUser == [0.2, 0.4])
        #expect(history.cpuSystem == [0.2, 0.2])
        #expect(history.cpuIdle == [0.6, 0.4])
        #expect(history.gpuRenderer == [0.2, 0.7])
        #expect(history.gpuTiler == [0.1, 0.4])
    }

    @Test
    func metricHistoryBoundsPercentagesAndPreservesNetworkRatesUnderNoisyInput() {
        var history = SystemMetricHistory()
        let cpu = CPUMetrics(
            usage: .nan,
            userFraction: -0.2,
            systemFraction: 1.3,
            idleFraction: 2,
            niceFraction: 0.8
        )
        let gpu = GPUMetrics.available(
            GPUUsageMetrics(usage: -0.4, rendererUsage: 1.6, tilerUsage: -0.3)
        )
        let network = NetworkMetrics(
            bytesReceived: 10,
            bytesSent: 20,
            receiveBytesPerSecond: -50,
            sendBytesPerSecond: 4_000
        )

        for _ in 0..<3 {
            history.append(cpu: cpu, gpu: gpu, network: network, limit: 0)
        }

        #expect(history.cpuUsage == [0])
        #expect(abs((history.cpuUser.first ?? -.infinity) - 0.6) < 0.000_001)
        #expect(history.cpuSystem == [1])
        #expect(history.cpuIdle == [1])
        #expect(history.gpuUsage == [0])
        #expect(history.gpuRenderer == [1])
        #expect(history.gpuTiler == [0])
        #expect(history.networkDownload == [0])
        #expect(history.networkUpload == [4_000])
    }

    @Test
    func hardwareInfoParsesSystemProfilerJSON() throws {
        let data = try #require(
            """
            {"SPHardwareDataType":[{"chip_type":"Apple M5 Pro","number_processors":"proc 15:5:10:0"}],"SPDisplaysDataType":[{"sppci_device_type":"spdisplays_gpu","sppci_model":"Apple M5 Pro","sppci_cores":"16"}]}
            """.data(using: .utf8)
        )

        let info = SystemHardwareInfoReader.parse(data) { _ in nil }

        #expect(info.cpuName == "Apple M5 Pro")
        #expect(info.gpuName == "Apple M5 Pro")
        #expect(info.gpuCoreCount == 16)
        #expect(info.cpuCoreCount == 15)
        #expect(info.cpuPerformanceCoreCount == nil)
        #expect(info.cpuEfficiencyCoreCount == nil)
    }

    @Test
    func hardwareInfoParsesPhysicalCoreCountFromNumberProcessorsVariants() {
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromNumberProcessorsText: "proc 15:5:10:0") == 15)
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromNumberProcessorsText: "  12  ") == 12)
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromNumberProcessorsText: "proc") == nil)
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromNumberProcessorsText: "") == nil)
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromNumberProcessorsText: "unknown") == nil)
        #expect(
            SystemHardwareInfoReader.physicalCoreCount(
                fromHardwareDictionary: ["number_processors": 10]
            ) == 10
        )
        #expect(
            SystemHardwareInfoReader.physicalCoreCount(
                fromHardwareDictionary: ["number_processors": 0]
            ) == nil
        )
        #expect(SystemHardwareInfoReader.physicalCoreCount(fromHardwareDictionary: nil) == nil)
    }

    @Test
    func hardwareInfoReadsPerformanceAndEfficiencyCoresViaInjectedSysctl() throws {
        let data = try #require(
            """
            {"SPHardwareDataType":[{"chip_type":"Apple M5 Pro","number_processors":"proc 15:5:10:0"}],"SPDisplaysDataType":[]}
            """.data(using: .utf8)
        )

        let info = SystemHardwareInfoReader.parse(data) { name in
            switch name {
            case "hw.perflevel0.physicalcpu": return 5
            case "hw.perflevel1.physicalcpu": return 10
            default: return nil
            }
        }

        #expect(info.cpuCoreCount == 15)
        #expect(info.cpuPerformanceCoreCount == 5)
        #expect(info.cpuEfficiencyCoreCount == 10)
    }

    @Test
    func cpuCoreTopologyIgnoresMissingOrNonPositiveSysctlValues() {
        let missing = CPUCoreTopology.read { _ in nil }
        #expect(missing.performanceCoreCount == nil)
        #expect(missing.efficiencyCoreCount == nil)

        let nonPositive = CPUCoreTopology.read { name in
            switch name {
            case "hw.perflevel0.physicalcpu": return 0
            case "hw.perflevel1.physicalcpu": return -1
            default: return 99
            }
        }
        #expect(nonPositive.performanceCoreCount == nil)
        #expect(nonPositive.efficiencyCoreCount == nil)

        let onlyP = CPUCoreTopology.read { name in
            name == "hw.perflevel0.physicalcpu" ? 8 : nil
        }
        #expect(onlyP.performanceCoreCount == 8)
        #expect(onlyP.efficiencyCoreCount == nil)
    }

    @Test
    func repeatedSamplingDoesNotAccumulateHostSendRights() throws {
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_, host) }
        func references() throws -> mach_port_urefs_t {
            var count: mach_port_urefs_t = 0
            let result = mach_port_get_refs(mach_task_self_, host, mach_port_right_t(MACH_PORT_RIGHT_SEND), &count)
            try #require(result == KERN_SUCCESS)
            return count
        }

        let before = try references()
        for _ in 0..<64 {
            _ = SystemSampler.sampleCPULoad()
            _ = SystemSampler.sampleMemory()
        }
        // Other tests can also acquire the process-wide host port, but growth must stay below one right per sample.
        #expect(try references() < before + 64)
    }

    @Test
    func privateIPv4RecognizesOnlyRFC1918Addresses() {
        #expect(SystemSampler.isPrivateIPv4Address("10.0.0.2"))
        #expect(SystemSampler.isPrivateIPv4Address("172.20.1.2"))
        #expect(SystemSampler.isPrivateIPv4Address("192.168.1.9"))
        #expect(!SystemSampler.isPrivateIPv4Address("172.32.1.2"))
        #expect(!SystemSampler.isPrivateIPv4Address("8.8.8.8"))
    }

    // MARK: SystemMonitorPathSafety

    @Test
    func pathWithinAllowedRootsAcceptsExactMatch() {
        let root = URL(fileURLWithPath: "/Users/test/Library/Caches")
        #expect(SystemMonitorPathSafety.isURL(root, withinAllowedRoots: [root]))
    }

    @Test
    func pathWithinAllowedRootsAcceptsDescendant() {
        let root = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let child = URL(fileURLWithPath: "/Users/test/Library/Caches/com.example")
        #expect(SystemMonitorPathSafety.isURL(child, withinAllowedRoots: [root]))
    }

    @Test
    func pathWithinAllowedRootsRejectsOutside() {
        let root = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let outside = URL(fileURLWithPath: "/Users/other/Library/Caches")
        #expect(!SystemMonitorPathSafety.isURL(outside, withinAllowedRoots: [root]))
    }

    @Test
    func pathWithinAllowedRootsRejectsSiblingPrefix() {
        // Prevent "/a/Caches" from treating "/a/Caches-evil" as a subpath
        let root = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let sibling = URL(fileURLWithPath: "/Users/test/Library/Caches-evil")
        #expect(!SystemMonitorPathSafety.isURL(sibling, withinAllowedRoots: [root]))
    }

    @Test
    func pathWithinAllowedRootsRejectsNonFileURL() {
        let root = URL(fileURLWithPath: "/Users/test")
        let http = URL(string: "https://example.com")!
        #expect(!SystemMonitorPathSafety.isURL(http, withinAllowedRoots: [root]))
    }

    @Test
    func standardizedPathResolvesDotSegments() {
        let url = URL(fileURLWithPath: "/Users/test/./Library/../Library/Caches")
        #expect(SystemMonitorPathSafety.standardizedPath(url) == "/Users/test/Library/Caches")
    }

    @Test
    func pathWithinAllowedRootsRejectsTraversalEscapingRoot() {
        let root = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let escaped = URL(fileURLWithPath: "/Users/test/Library/Caches/../../Secrets")

        #expect(!SystemMonitorPathSafety.isURL(escaped, withinAllowedRoots: [root]))
    }

    @Test
    func defaultAllowedRootsIncludesDeveloperCachesAndUserJunk() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .cachesDirectory: [URL(fileURLWithPath: "/Users/test/Library/Caches")],
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]

        let roots = SystemMonitorPathSafety.defaultAllowedRoots(fileManager: mock)

        // Developer artifacts and package-manager caches
        #expect(roots.contains { $0.path.contains("DerivedData") })
        #expect(roots.contains { $0.path.contains("CoreSimulator/Caches") })
        #expect(roots.contains { $0.path.contains(".npm") })
        #expect(roots.contains { $0.path.contains("org.swift.swiftpm") })
        #expect(roots.contains { $0.path.contains(".bun/install/cache") })
        #expect(roots.contains { $0.path.contains(".cache/uv") })
        #expect(roots.contains { $0.path == "/private/var/folders/test/T" })
        // User caches, logs, and Trash
        #expect(roots.contains { $0.path == "/Users/test/Library/Caches" })
        #expect(roots.contains { $0.path == "/Users/test/Library/Logs" })
        #expect(roots.contains { $0.path == "/Users/test/.Trash" })
        // /private/tmp is added as a temporaryFiles root via the macOS /tmp alias
        #expect(roots.contains { $0.path == "/tmp" })
        // System-level paths remain excluded
        #expect(!roots.contains { $0.path == "/Library/Caches" })
        #expect(!roots.contains { $0.path == "/Library/Logs" })
    }

    @Test
    func defaultAllowedRootsRejectsOtherHomeDirectoryContent() {
        let mock = MockFileManager()
        mock.searchPathResults = [
            .cachesDirectory: [URL(fileURLWithPath: "/Users/test/Library/Caches")],
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]

        let roots = SystemMonitorPathSafety.defaultAllowedRoots(fileManager: mock)
        let documents = URL(fileURLWithPath: "/Users/test/Documents/private.txt")

        #expect(!SystemMonitorPathSafety.isURL(documents, withinAllowedRoots: roots))
    }

    // MARK: SystemDiskCleanup

    @Test
    func allowedScanRootsExcludesApplicationAndSystemData() {
        let mock = MockFileManager()
        mock.searchPathResults = [
            .cachesDirectory: [URL(fileURLWithPath: "/Users/test/Library/Caches")],
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]

        let roots = SystemDiskCleanup.allowedScanRoots(fileManager: mock)

        #expect(roots.contains { $0.kind == .developerArtifacts && $0.url.path.contains("DerivedData") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains(".npm") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains("go/pkg/mod") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains("org.swift.swiftpm") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains("org.carthage.CarthageKit") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains(".bun/install/cache") })
        #expect(roots.contains { $0.kind == .packageManagerCache && $0.url.path.contains(".cache/pip") })
        // Newly added categories
        #expect(roots.contains { $0.kind == .appCache && $0.url.path == "/Users/test/Library/Caches" })
        #expect(roots.contains { $0.kind == .log && $0.url.path == "/Users/test/Library/Logs" })
        #expect(roots.contains { $0.kind == .crashReport && $0.url.path == "/Users/test/Library/Logs/DiagnosticReports" })
        #expect(roots.contains { $0.kind == .trash && $0.url.path == "/Users/test/.Trash" })
        // System-level and broad sensitive roots remain excluded; explicitly owned roots are scoped.
        let excludedPaths = [
            "/Users/test/Library/Application Support/CrashReporter",
            "/Library/Caches",
            "/Library/Logs",
            "/usr/local/var/cache",
            "/opt/homebrew/var/cache",
        ]
        for path in excludedPaths {
            #expect(!roots.contains { $0.url.path == path })
        }
        // A broad Application Support root is never registered.
        #expect(!roots.contains { $0.url.path == "/Users/test/Library/Application Support" })
        // Explicitly owned high-value roots are registered independently.
        #expect(roots.contains {
            $0.kind == .iosBackup
                && $0.url.path == "/Users/test/Library/Application Support/MobileSync/Backup"
        })
        #expect(roots.contains {
            $0.kind == .mailDownloads
                && $0.url.path == "/Users/test/Library/Mail Downloads"
        })
        #expect(roots.contains {
            $0.kind == .xcodeArchive
                && $0.url.path == "/Users/test/Library/Developer/Xcode/Archives"
        })
        #expect(!roots.contains { $0.url.path == "/Users/test/Documents" })
    }

    @Test
    func packageManagerRootsPreferFinerKindOverGenericCache() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .cachesDirectory: [URL(fileURLWithPath: "/Users/test/Library/Caches")],
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]

        let roots = SystemDiskCleanup.allowedScanRoots(fileManager: mock)
        let swiftPM = roots.filter { $0.url.path.contains("org.swift.swiftpm") }
        #expect(swiftPM.count == 1)
        #expect(swiftPM.first?.kind == .packageManagerCache)
        // The same path must not be registered as both cache and packageManagerCache
        let path = swiftPM.first!.url.path
        #expect(roots.filter { $0.url.path == path }.count == 1)
    }

    @Test
    func scanCandidatesDeduplicatesPathPreferringFinerKind() {
        let cacheChild = URL(fileURLWithPath: "/Users/test/Library/Caches/org.swift.swiftpm")
        let coarse = DiskCleanupCandidate(
            url: cacheChild,
            kind: .cache,
            byteSize: 100,
            displayName: "org.swift.swiftpm"
        )
        let fine = DiskCleanupCandidate(
            url: cacheChild,
            kind: .packageManagerCache,
            byteSize: 100,
            displayName: "org.swift.swiftpm"
        )
        let deduped = SystemDiskCleanup.deduplicateCandidates([coarse, fine])
        #expect(deduped.count == 1)
        #expect(deduped.first?.kind == .packageManagerCache)
    }

    @Test
    func scanCandidatesSkipsDedicatedPackageRootUnderApplicationCache() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]
        let userCache = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let packageRoot = userCache.appendingPathComponent("org.swift.swiftpm")
        let packageChild = packageRoot.appendingPathComponent("manifests")
        let genericChild = userCache.appendingPathComponent("com.example.app")

        mock.existingPaths = [userCache.path, packageRoot.path, packageChild.path, genericChild.path]
        mock.directoryContents[userCache.path] = [packageRoot, genericChild]
        mock.directoryContents[packageRoot.path] = [packageChild]
        mock.fileAttributes[packageChild.path] = [.size: NSNumber(value: 2048)]
        mock.fileAttributes[genericChild.path] = [.size: NSNumber(value: 1024)]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.appCache, .packageManagerCache]
        )

        #expect(candidates.contains { $0.kind == .appCache && $0.displayName == "com.example.app 缓存" })
        #expect(candidates.contains { $0.kind == .packageManagerCache && $0.displayName == "manifests" })
        // The package root itself must not also appear as an app-cache child
        #expect(!candidates.contains { $0.kind == .appCache && $0.displayName == "org.swift.swiftpm 缓存" })
        #expect(candidates.filter { $0.url.path == packageChild.path }.count == 1)
    }

    @Test
    func allocatedByteSizeReturnsZeroForNonexistent() {
        let mock = MockFileManager()
        #expect(SystemDiskCleanup.allocatedByteSize(of: URL(fileURLWithPath: "/nope"), fileManager: mock) == 0)
    }

    @Test
    func scanCandidatesReturnsDirectChildrenSortedBySize() {
        let mock = MockFileManager()
        let cacheRoot = URL(fileURLWithPath: "/Users/test/.cache")
        let small = URL(fileURLWithPath: "/Users/test/.cache/app1")
        let big = URL(fileURLWithPath: "/Users/test/.cache/app2")

        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [],
        ]
        mock.existingPaths = [cacheRoot.path, small.path, big.path]
        mock.directoryContents[cacheRoot.path] = [small, big]
        mock.fileAttributes[small.path] = [.size: NSNumber(value: 1024)]
        mock.fileAttributes[big.path] = [.size: NSNumber(value: 8192)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.developerArtifacts])

        #expect(candidates.count == 2)
        #expect(candidates.allSatisfy { $0.kind == .developerArtifacts })
        // Sorted by size descending
        #expect(candidates.first?.displayName == "app2")
    }

    @Test
    func cleanupScanWorkerLimitStaysWithinResourceBudget() {
        #expect(SystemDiskCleanup.scanWorkerLimit(requested: nil, processorCount: 1) == 1)
        #expect(SystemDiskCleanup.scanWorkerLimit(requested: nil, processorCount: 3) == 2)
        #expect(SystemDiskCleanup.scanWorkerLimit(requested: nil, processorCount: 8) == 3)
        #expect(SystemDiskCleanup.scanWorkerLimit(requested: 99, processorCount: 128) == 3)
        #expect(SystemDiskCleanup.scanWorkerLimit(requested: 0, processorCount: 8) == 1)
    }

    @Test(arguments: [1, 2, 3, 99])
    func concurrentCleanupScanMatchesSingleWorkerResults(workerLimit: Int) async {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let caches = home.appendingPathComponent("Library/Caches")
        let cacheChild = caches.appendingPathComponent("com.example.app")
        let logs = home.appendingPathComponent("Library/Logs")
        let logChild = logs.appendingPathComponent("example.log")
        let downloads = home.appendingPathComponent("Downloads")
        let installer = downloads.appendingPathComponent("Installer.pkg")

        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [
            caches.path, cacheChild.path,
            logs.path, logChild.path,
            downloads.path, installer.path,
        ]
        mock.directoryContents[caches.path] = [cacheChild]
        mock.directoryContents[logs.path] = [logChild]
        mock.directoryContents[downloads.path] = [installer]
        mock.fileAttributes[cacheChild.path] = [.size: NSNumber(value: 8_192)]
        mock.fileAttributes[logChild.path] = [.size: NSNumber(value: 4_096)]
        mock.fileAttributes[installer.path] = [.size: NSNumber(value: 2_048)]

        let kinds: Set<DiskCleanupKind> = [.appCache, .log, .diskImage]
        let singleWorker = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: kinds,
            maxConcurrentScans: 1
        )
        let concurrent = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: kinds,
            maxConcurrentScans: workerLimit
        )

        #expect(concurrent == singleWorker)
        #expect(concurrent.map(\.displayName) == ["com.example.app 缓存", "example.log", "Installer.pkg"])

        await withTaskGroup(of: [DiskCleanupCandidate].self) { group in
            // More callers than the CI runner has cores exposes waits on queued scan work.
            for _ in 0..<8 {
                group.addTask {
                    SystemDiskCleanup.scanCandidates(
                        fileManager: mock, kinds: kinds, maxConcurrentScans: workerLimit
                    )
                }
            }
            for await candidates in group {
                #expect(candidates == singleWorker)
            }
        }
    }

    @Test(arguments: [1, 2, 3])
    func cleanupScanPublishesCandidatesAsEachCategoryCompletes(workerLimit: Int) {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let installer = downloads.appendingPathComponent("Installer.pkg")
        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        let caches = home.appendingPathComponent("Library/Caches")
        let cacheChild = caches.appendingPathComponent("com.example.app")
        let logs = home.appendingPathComponent("Library/Logs")
        let logChild = logs.appendingPathComponent("example.log")
        mock.existingPaths = [caches.path, cacheChild.path, logs.path, logChild.path, downloads.path, installer.path]
        mock.directoryContents[caches.path] = [cacheChild]
        mock.directoryContents[logs.path] = [logChild]
        mock.directoryContents[downloads.path] = [installer]
        mock.fileAttributes[cacheChild.path] = [.size: NSNumber(value: 8_192)]
        mock.fileAttributes[logChild.path] = [.size: NSNumber(value: 4_096)]
        mock.fileAttributes[installer.path] = [.size: NSNumber(value: 2_048)]

        let updates = CleanupScanProgressCapture()
        let result = SystemDiskCleanup.scanCandidatesWithProgress(
            fileManager: mock,
            kinds: [.appCache, .log, .diskImage],
            maxConcurrentScans: workerLimit
        ) { candidates in
            updates.append(candidates)
        }
        let snapshots = updates.snapshots()

        #expect(snapshots.count == 3)
        #expect(snapshots.first?.isEmpty == false)
        if workerLimit == 1 {
            #expect(snapshots.first?.map(\.kind) == [.appCache])
        }
        #expect(snapshots.last == result)
        #expect(result.map(\.byteSize) == [8_192, 4_096, 2_048])
        for snapshot in snapshots {
            #expect(snapshot.map(\.byteSize) == snapshot.map(\.byteSize).sorted(by: >))
        }
        for (previous, current) in zip(snapshots, snapshots.dropFirst()) {
            #expect(Set(previous.map(\.url)).isSubset(of: Set(current.map(\.url))))
        }
    }

    @Test
    func scanCandidatesExcludesSystemWideCacheChildren() {
        let mock = MockFileManager()
        let cacheRoot = URL(fileURLWithPath: "/Library/Caches")
        let candidate = cacheRoot.appendingPathComponent("shared-cache")
        mock.existingPaths = [cacheRoot.path, candidate.path]
        mock.directoryContents[cacheRoot.path] = [candidate]
        mock.fileAttributes[candidate.path] = [.size: NSNumber(value: 8192)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.cache])

        #expect(!candidates.contains { $0.url == candidate.standardizedFileURL })
    }

    @Test
    func scanCandidatesFindsApplicationCacheAndLogChildren() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]
        let userCache = URL(fileURLWithPath: "/Users/test/Library/Caches")
        let cacheChild = userCache.appendingPathComponent("com.example.app")
        let userLogs = URL(fileURLWithPath: "/Users/test/Library/Logs")
        let logChild = userLogs.appendingPathComponent("app.log")

        mock.existingPaths = [userCache.path, cacheChild.path, userLogs.path, logChild.path]
        mock.directoryContents[userCache.path] = [cacheChild]
        mock.directoryContents[userLogs.path] = [logChild]
        mock.fileAttributes[cacheChild.path] = [.size: NSNumber(value: 4096)]
        mock.fileAttributes[logChild.path] = [.size: NSNumber(value: 512)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.appCache, .log])

        #expect(candidates.contains { $0.kind == .appCache && $0.displayName == "com.example.app 缓存" })
        #expect(candidates.contains { $0.kind == .log && $0.displayName == "app.log" })
        #expect(candidates.first { $0.kind == .appCache }?.safetyLevel == .safeToClean)
        #expect(candidates.first { $0.kind == .log }?.safetyLevel == .requiresManualReview)
    }

    @Test
    func cleanupKindsKeepUserFilesAndDiagnosticsOutOfSafeBatchSelection() {
        #expect(DiskCleanupKind.appCache.safetyLevel == .safeToClean)
        #expect(DiskCleanupKind.cache.safetyLevel == .safeToClean)
        #expect(DiskCleanupKind.packageManagerCache.safetyLevel == .safeToClean)
        #expect(DiskCleanupKind.duplicateFile.safetyLevel == .requiresManualReview)
        #expect(DiskCleanupKind.largeFile.safetyLevel == .requiresManualReview)
        #expect(DiskCleanupKind.diskImage.safetyLevel == .requiresManualReview)
        #expect(DiskCleanupKind.crashReport.safetyLevel == .requiresManualReview)
        #expect(DiskCleanupKind.iosBackup.safetyLevel == .requiresManualReview)
        #expect(DiskCleanupKind.browserCache.safetyLevel == .safeToClean)
        #expect(DiskCleanupKind.projectBuildArtifact.safetyLevel == .safeToClean)
        #expect(DiskCleanupKind.timeMachineSnapshot.safetyLevel == .analysisOnly)
        #expect(DiskCleanupKind.dockerData.safetyLevel == .analysisOnly)
    }

    @Test
    func analysisOnlyKindsAreExcludedFromCleanupScanAndProgress() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let simulatorDevices = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")
        let dockerData = home.appendingPathComponent("Library/Containers/com.docker.docker")
        mock.homeDirectory = home
        mock.existingPaths = [simulatorDevices.path, dockerData.path]
        mock.fileAttributes[simulatorDevices.path] = [.size: NSNumber(value: 4_096)]
        mock.fileAttributes[dockerData.path] = [.size: NSNumber(value: 8_192)]

        let analysisKinds: Set<DiskCleanupKind> = [
            .simulatorData, .timeMachineSnapshot, .dockerData, .virtualMachineData, .cloudStorageCache,
        ]
        let options = DiskCleanupScanOptions(includeAnalysisOnly: true)
        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: analysisKinds,
            options: options
        )
        let progressCapture = CleanupScanProgressCapture()
        let progressCandidates = SystemDiskCleanup.scanCandidatesWithProgress(
            fileManager: mock,
            kinds: analysisKinds,
            options: options,
            onProgress: progressCapture.append
        )

        #expect(candidates.isEmpty)
        #expect(progressCandidates.isEmpty)
        #expect(progressCapture.snapshots().isEmpty)
    }

    @Test
    func scanCandidatesFindsOnlyApplicationAndContainerCacheDirectories() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let libraryCaches = home.appendingPathComponent("Library/Caches")
        let desktopCache = libraryCaches.appendingPathComponent("com.example.desktop")
        let containers = home.appendingPathComponent("Library/Containers")
        let sandbox = containers.appendingPathComponent("com.example.sandbox")
        let sandboxCache = sandbox.appendingPathComponent("Data/Library/Caches", isDirectory: true)
        let sandboxSupport = sandbox.appendingPathComponent("Data/Library/Application Support")
        let groups = home.appendingPathComponent("Library/Group Containers")
        let group = groups.appendingPathComponent("group.com.example.shared")
        let groupCache = group.appendingPathComponent("Library/Caches", isDirectory: true)
        let groupSupport = group.appendingPathComponent("Library/Application Support")

        mock.existingPaths = [
            libraryCaches.path, desktopCache.path,
            containers.path, sandbox.path, sandboxCache.path, sandboxSupport.path,
            groups.path, group.path, groupCache.path, groupSupport.path,
        ]
        mock.directoryContents[libraryCaches.path] = [desktopCache]
        mock.directoryContents[containers.path] = [sandbox]
        mock.directoryContents[groups.path] = [group]
        mock.fileAttributes[desktopCache.path] = [.size: NSNumber(value: 4_096)]
        mock.fileAttributes[sandboxCache.path] = [.size: NSNumber(value: 8_192)]
        mock.fileAttributes[groupCache.path] = [.size: NSNumber(value: 16_384)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.appCache])

        #expect(candidates.map(\.url).contains(desktopCache.standardizedFileURL))
        #expect(candidates.map(\.url).contains(sandboxCache.standardizedFileURL))
        #expect(candidates.map(\.url).contains(groupCache.standardizedFileURL))
        #expect(candidates.allSatisfy { $0.kind == .appCache })
        #expect(candidates.contains { $0.displayName == "com.example.sandbox 缓存" })
        #expect(candidates.contains { $0.detail?.contains("沙盒应用缓存") == true })
        #expect(!candidates.map(\.url).contains(sandboxSupport.standardizedFileURL))
        #expect(!candidates.map(\.url).contains(groupSupport.standardizedFileURL))
    }

    @Test
    func scanFindsApplicationSupportCachesWithoutOfferingApplicationData() throws {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let support = home.appendingPathComponent("Library/Application Support")
        let app = support.appendingPathComponent("Code")
        let cache = app.appendingPathComponent("Cache", isDirectory: true)
        let codeCache = app.appendingPathComponent("Code Cache", isDirectory: true)
        let gpuCache = app.appendingPathComponent("GPUCache", isDirectory: true)
        let cachedData = app.appendingPathComponent("CachedData", isDirectory: true)
        let workspace = app.appendingPathComponent("workspaceStorage")
        mock.homeDirectory = home
        mock.existingPaths = [support.path, app.path, cache.path, codeCache.path, gpuCache.path, cachedData.path, workspace.path]
        mock.directoryContents[support.path] = [app]
        mock.directoryContents[app.path] = [cache, codeCache, gpuCache, cachedData, workspace]
        for url in [cache, codeCache, gpuCache, cachedData, workspace] {
            mock.fileAttributes[url.path] = [.size: NSNumber(value: 4_096)]
        }

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.appCache])
        let urls = Set(candidates.map(\.url))

        #expect(urls.contains(cache.standardizedFileURL))
        #expect(urls.contains(codeCache.standardizedFileURL))
        #expect(urls.contains(gpuCache.standardizedFileURL))
        #expect(urls.contains(cachedData.standardizedFileURL))
        #expect(!urls.contains(app.standardizedFileURL))
        #expect(!urls.contains(workspace.standardizedFileURL))
        #expect(SystemDiskCleanup.allowedScanRoots(fileManager: mock).contains {
            $0.kind == .appCache && $0.url == cache.standardizedFileURL
        })
        let cacheCandidate = try #require(candidates.first { $0.url == cache.standardizedFileURL })
        #expect(cacheCandidate.safetyLevel == .requiresManualReview)
        let forged = DiskCleanupCandidate(url: workspace, kind: .appCache, byteSize: 4_096, displayName: "workspace")
        mock.trashResults[cache.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/Cache"))
        let result = SystemDiskCleanup.trashSelected(candidates: [cacheCandidate, forged], fileManager: mock)
        #expect(result.successCount == 1)
        #expect(result.failures.map(\.url) == [workspace.standardizedFileURL])
    }

    @Test
    func applicationSupportCacheSymlinkCannotOfferPersistentDataForCleanup() throws {
        let fileManager = FileManager.default
        let home = fileManager.temporaryDirectory.appendingPathComponent("zisla-cache-\(UUID().uuidString)")
        defer { try? fileManager.removeItem(at: home) }
        let support = home.appendingPathComponent("Library/Application Support")
        let app = support.appendingPathComponent("Example")
        let persistent = app.appendingPathComponent("workspaceStorage", isDirectory: true)
        let cache = app.appendingPathComponent("Cache", isDirectory: true)
        try fileManager.createDirectory(at: persistent, withIntermediateDirectories: true)
        try fileManager.createSymbolicLink(at: cache, withDestinationURL: persistent)

        let mock = MockFileManager()
        mock.homeDirectory = home
        mock.existingPaths = [support.path, app.path, persistent.path, cache.path]
        mock.directoryContents[support.path] = [app]
        mock.directoryContents[app.path] = [cache, persistent]
        mock.trashResults[cache.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/Cache"))

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.appCache])
        #expect(!candidates.contains { $0.url.path == cache.path })
        let forged = DiskCleanupCandidate(url: cache, kind: .appCache, byteSize: 0, displayName: "Cache")
        let result = SystemDiskCleanup.trashSelected(candidates: [forged], fileManager: mock)
        #expect(result.successCount == 0)
        #expect(fileManager.fileExists(atPath: persistent.path))
    }

    @Test
    func userSystemCachesAreSeparateFromApplicationCachesAndStayWithinTheirOwner() throws {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let caches = home.appendingPathComponent("Library/Caches")
        let systemCache = caches.appendingPathComponent("com.apple.iconservices")
        let appCache = caches.appendingPathComponent("com.example.app")
        mock.homeDirectory = home
        mock.existingPaths = [caches.path, systemCache.path, appCache.path]
        mock.directoryContents[caches.path] = [systemCache, appCache]
        mock.fileAttributes[systemCache.path] = [.size: NSNumber(value: 4_096)]
        mock.fileAttributes[appCache.path] = [.size: NSNumber(value: 2_048)]
        mock.trashResults[systemCache.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/com.apple.iconservices"))

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.appCache, .cache])
        #expect(candidates.first { $0.url == systemCache.standardizedFileURL }?.kind == .cache)
        #expect(candidates.first { $0.url == systemCache.standardizedFileURL }?.safetyLevel == .requiresManualReview)
        #expect(candidates.first { $0.url == appCache.standardizedFileURL }?.kind == .appCache)
        #expect(SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.cache]).map(\.url) == [systemCache.standardizedFileURL])

        let forged = DiskCleanupCandidate(url: appCache, kind: .cache, byteSize: 2_048, displayName: "forged")
        let systemCandidate = try #require(candidates.first { $0.kind == .cache })
        let result = SystemDiskCleanup.trashSelected(candidates: [forged, systemCandidate], fileManager: mock)
        #expect(result.successCount == 1)
        #expect(result.failures.map(\.url) == [appCache])
    }

    @Test
    func applicationContainerCleanupRootsExcludeApplicationData() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let containers = home.appendingPathComponent("Library/Containers")
        let sandbox = containers.appendingPathComponent("com.example.sandbox")
        let cache = sandbox.appendingPathComponent("Data/Library/Caches", isDirectory: true)
        let applicationSupport = sandbox.appendingPathComponent("Data/Library/Application Support")
        mock.existingPaths = [containers.path, sandbox.path, cache.path, applicationSupport.path]
        mock.directoryContents[containers.path] = [sandbox]

        let roots = SystemDiskCleanup.allowedScanRoots(fileManager: mock)

        #expect(roots.contains { $0.kind == .appCache && $0.url == cache.standardizedFileURL })
        #expect(!roots.contains { $0.url == applicationSupport.standardizedFileURL })
        #expect(!SystemMonitorPathSafety.isURL(applicationSupport, withinAllowedRoots: roots.map(\.url)))
    }

    @Test
    func cleanupRootsExcludeSimulatorDevicesBecauseTheyContainAppData() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let simulatorDevices = home.appendingPathComponent("Library/Developer/CoreSimulator/Devices")

        let roots = SystemDiskCleanup.allowedScanRoots(fileManager: mock)

        #expect(!roots.contains { $0.url == simulatorDevices.standardizedFileURL })
        #expect(!SystemMonitorPathSafety.isURL(simulatorDevices, withinAllowedRoots: roots.map(\.url)))
    }

    @Test
    func trashSelectedAllowsContainerCacheButRejectsNeighboringApplicationData() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let containers = home.appendingPathComponent("Library/Containers")
        let sandbox = containers.appendingPathComponent("com.example.sandbox")
        let cache = sandbox.appendingPathComponent("Data/Library/Caches")
        let cacheFile = cache.appendingPathComponent("thumbnail")
        let applicationSupport = sandbox.appendingPathComponent("Data/Library/Application Support")
        let userData = applicationSupport.appendingPathComponent("database.sqlite")
        mock.existingPaths = [
            containers.path, sandbox.path, cache.path, cacheFile.path, applicationSupport.path, userData.path,
        ]
        mock.directoryContents[containers.path] = [sandbox]
        mock.trashResults[cacheFile.standardizedFileURL] = .success(URL(fileURLWithPath: "/Users/test/.Trash/thumbnail"))

        let result = SystemDiskCleanup.trashSelected(
            urls: [cacheFile, userData],
            fileManager: mock,
            sizeProvider: { _ in 1 }
        )

        #expect(result.successCount == 1)
        #expect(result.failures.count == 1)
        #expect(result.failures.first?.url == userData.standardizedFileURL)
        #expect(result.failures.first?.message.contains("允许清理的用户目录") == true)
    }

    @Test
    func scanCandidatesFindsTrashItems() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        let trashURL = URL(fileURLWithPath: "/Users/test/.Trash")
        mock.searchPathResults = [
            .trashDirectory: [trashURL],
        ]
        let trashedFile = trashURL.appendingPathComponent("old-file.zip")
        mock.existingPaths = [trashURL.path, trashedFile.path]
        mock.directoryContents[trashURL.path] = [trashedFile]
        mock.fileAttributes[trashedFile.path] = [.size: NSNumber(value: 1_048_576)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.trash])

        #expect(candidates.count == 1)
        #expect(candidates.first?.kind == .trash)
        #expect(candidates.first?.displayName == "old-file.zip")
    }

    @Test
    func scanCandidatesFindsOnlyStaleCurrentUserTemporaryFiles() {
        let mock = MockFileManager()
        let temporaryRoot = URL(fileURLWithPath: "/private/var/folders/test/T")
        let stale = temporaryRoot.appendingPathComponent("zisla-build-previous")
        let recent = temporaryRoot.appendingPathComponent("active-build")
        mock.temporaryDirectory = temporaryRoot
        mock.existingPaths = [temporaryRoot.path, stale.path, recent.path]
        mock.directoryContents[temporaryRoot.path] = [stale, recent]
        mock.fileAttributes[stale.path] = [
            .size: NSNumber(value: 4_096),
            .modificationDate: Date().addingTimeInterval(-8 * 24 * 3600),
        ]
        mock.fileAttributes[recent.path] = [
            .size: NSNumber(value: 2_048),
            .modificationDate: Date().addingTimeInterval(-2 * 24 * 3600),
        ]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.temporaryFiles])

        #expect(candidates.count == 1)
        #expect(candidates.first?.kind == .temporaryFiles)
        #expect(candidates.first?.url == stale.standardizedFileURL)
        #expect(candidates.first?.detail?.contains("8 天未修改") == true)
    }

    @Test
    func allowedScanRootsIncludesPrivateTmpAsTemporaryFiles() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.searchPathResults = [
            .cachesDirectory: [URL(fileURLWithPath: "/Users/test/Library/Caches")],
            .libraryDirectory: [URL(fileURLWithPath: "/Users/test/Library")],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]

        let roots = SystemDiskCleanup.allowedScanRoots(fileManager: mock)

        // /private/tmp exists as a temporaryFiles root via the macOS /tmp alias
        #expect(roots.contains { $0.kind == .temporaryFiles && $0.url.path == "/tmp" })
        // /tmp (symlink) and /private/tmp resolve to the same path and must not both appear
        #expect(roots.filter { $0.url.path == "/private/tmp" || $0.url.path == "/tmp" }.count == 1)
    }

    @Test
    func scanCandidatesFindsOnlyStaleFilesInPrivateTmp() {
        let mock = MockFileManager()
        let tmpRoot = URL(fileURLWithPath: "/tmp")
        let stale = tmpRoot.appendingPathComponent("stale-session-cache")
        let recent = tmpRoot.appendingPathComponent("active-process-socket")
        // temporaryDirectory points at a user-private dir and must not stop /private/tmp from being a scan root
        mock.temporaryDirectory = URL(fileURLWithPath: "/private/var/folders/test/T")
        mock.existingPaths = [tmpRoot.path, stale.path, recent.path]
        mock.directoryContents[tmpRoot.path] = [stale, recent]
        mock.fileAttributes[stale.path] = [
            .size: NSNumber(value: 8_192),
            .modificationDate: Date().addingTimeInterval(-10 * 24 * 3600),
        ]
        mock.fileAttributes[recent.path] = [
            .size: NSNumber(value: 1_024),
            .modificationDate: Date().addingTimeInterval(-1 * 24 * 3600),
        ]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.temporaryFiles])

        // Only stale files (≥7 days) are listed
        #expect(candidates.contains { $0.kind == .temporaryFiles && $0.url == stale.standardizedFileURL })
        #expect(!candidates.contains { $0.url == recent.standardizedFileURL })
    }

    @Test
    func scanDiskImagesFindsDmgAndPkgInDownloads() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        let downloads = URL(fileURLWithPath: "/Users/test/Downloads")
        let dmg = downloads.appendingPathComponent("Xcode.dmg")
        let pkg = downloads.appendingPathComponent("Installer.pkg")
        let txt = downloads.appendingPathComponent("readme.txt")

        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]
        mock.existingPaths = [downloads.path, dmg.path, pkg.path, txt.path]
        mock.directoryContents[downloads.path] = [dmg, pkg, txt]
        mock.fileAttributes[dmg.path] = [.size: NSNumber(value: 10_000_000)]
        mock.fileAttributes[pkg.path] = [.size: NSNumber(value: 5_000_000)]
        mock.fileAttributes[txt.path] = [.size: NSNumber(value: 100)]

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.diskImage])

        #expect(candidates.count == 2)
        #expect(candidates.allSatisfy { $0.kind == .diskImage })
        #expect(candidates.contains { $0.displayName == "Xcode.dmg" })
        #expect(candidates.contains { $0.displayName == "Installer.pkg" })
        #expect(!candidates.contains { $0.displayName == "readme.txt" })
    }

    @Test
    func scanFindsBrowserMailBackupAndArchiveOwners() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = home
        let chrome = home.appendingPathComponent("Library/Application Support/Google/Chrome")
        let profile = chrome.appendingPathComponent("Default")
        let browserCache = profile.appendingPathComponent("Cache")
        let browserFile = browserCache.appendingPathComponent("data_0")
        let mail = home.appendingPathComponent("Library/Mail Downloads")
        let attachment = mail.appendingPathComponent("invoice.pdf")
        let backups = home.appendingPathComponent("Library/Application Support/MobileSync/Backup")
        let backup = backups.appendingPathComponent("device-001")
        let archives = home.appendingPathComponent("Library/Developer/Xcode/Archives")
        let archive = archives.appendingPathComponent("2026-08-21/App.xcarchive")

        mock.existingPaths = [
            chrome.path, profile.path, browserCache.path, browserFile.path,
            mail.path, attachment.path, backups.path, backup.path, archives.path, archive.path,
        ]
        mock.directoryContents[chrome.path] = [profile]
        mock.directoryContents[browserCache.path] = [browserFile]
        mock.directoryContents[mail.path] = [attachment]
        mock.directoryContents[backups.path] = [backup]
        mock.directoryContents[archives.path] = [archive]
        for url in [browserFile, attachment, backup, archive] {
            mock.fileAttributes[url.path] = [.size: NSNumber(value: 4096)]
        }

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.browserCache, .mailDownloads, .iosBackup, .xcodeArchive],
            maxConcurrentScans: 1
        )

        #expect(candidates.contains { $0.kind == .browserCache && $0.url.path == browserCache.path })
        #expect(candidates.contains { $0.kind == .mailDownloads && $0.url == attachment.standardizedFileURL })
        #expect(candidates.contains { $0.kind == .iosBackup && $0.url == backup.standardizedFileURL })
        #expect(candidates.contains { $0.kind == .xcodeArchive && $0.url == archive.standardizedFileURL })
    }

    @Test
    func scanDiskImagesTraversesNestedFoldersAndFindsXip() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let nested = downloads.appendingPathComponent("releases")
        let xip = nested.appendingPathComponent("Xcode.xip")
        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, nested.path, xip.path]
        mock.directoryContents[downloads.path] = [nested]
        mock.directoryContents[nested.path] = [xip]
        mock.fileAttributes[xip.path] = [.size: NSNumber(value: 4096)]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.diskImage],
            maxConcurrentScans: 1,
            options: DiskCleanupScanOptions(userFileMaxDepth: 4)
        )

        #expect(candidates.count == 1)
        #expect(candidates.first?.displayName == "Xcode.xip")
        #expect(candidates.first?.detail?.contains("releases") == true)
    }

    @Test
    func scanFindsOldUnfinishedDownloadsAndUsesConfigurableLargeFileThreshold() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let partial = downloads.appendingPathComponent("movie.crdownload")
        let large = downloads.appendingPathComponent("archive.bin")
        let now = Date(timeIntervalSince1970: 2_000_000_000)
        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, partial.path, large.path]
        mock.directoryContents[downloads.path] = [partial, large]
        mock.fileAttributes[partial.path] = [
            .size: NSNumber(value: 2048),
            .modificationDate: now.addingTimeInterval(-5 * 24 * 3600),
        ]
        mock.fileAttributes[large.path] = [
            .size: NSNumber(value: 60 * 1024 * 1024),
            .modificationDate: now.addingTimeInterval(-40 * 24 * 3600),
        ]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.unfinishedDownload, .largeFile],
            maxConcurrentScans: 1,
            options: DiskCleanupScanOptions(referenceDate: now)
        )

        #expect(candidates.contains { $0.kind == .unfinishedDownload && $0.url == partial.standardizedFileURL })
        #expect(candidates.contains { $0.kind == .largeFile && $0.url == large.standardizedFileURL })
    }

    @Test
    func scanFindsProjectBuildArtifactWithProjectMarker() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let projects = home.appendingPathComponent("Projects")
        let project = projects.appendingPathComponent("Demo")
        let marker = project.appendingPathComponent("package.json")
        let nodeModules = project.appendingPathComponent("node_modules")
        let moduleFile = nodeModules.appendingPathComponent("package/index.js")
        mock.homeDirectory = home
        mock.existingPaths = [projects.path, project.path, marker.path, nodeModules.path, nodeModules.appendingPathComponent("package").path, moduleFile.path]
        mock.directoryContents[home.path] = [projects]
        mock.directoryContents[projects.path] = [project]
        mock.directoryContents[project.path] = [marker, nodeModules]
        mock.directoryContents[nodeModules.path] = [nodeModules.appendingPathComponent("package")]
        mock.directoryContents[nodeModules.appendingPathComponent("package").path] = [moduleFile]
        mock.fileAttributes[marker.path] = [.size: NSNumber(value: 10)]
        mock.fileAttributes[moduleFile.path] = [.size: NSNumber(value: 8192)]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.projectBuildArtifact],
            maxConcurrentScans: 1
        )

        #expect(candidates.contains { $0.kind == .projectBuildArtifact && $0.displayName == "node_modules" })
    }

    @Test
    func projectBuildArtifactProtectionUsesExecutableAndWorkingDirectoryPaths() {
        let project = URL(fileURLWithPath: "/Users/test/Projects/Demo")
        let artifact = project.appendingPathComponent(".build")
        let executable = artifact.appendingPathComponent("debug/server").path
        let nestedWorkingDirectory = project.appendingPathComponent("Sources/App").path
        let homeWorkingDirectory = URL(fileURLWithPath: "/Users/test").path
        let unrelatedWorkingDirectory = URL(fileURLWithPath: "/Users/test/Projects/Other").path

        #expect(SystemDiskCleanup.projectContainsRunningProcess(
            projectRoot: project,
            artifactDirectory: artifact,
            executablePaths: [executable],
            workingDirectoryPaths: []
        ))
        #expect(SystemDiskCleanup.projectContainsRunningProcess(
            projectRoot: project,
            artifactDirectory: artifact,
            executablePaths: [],
            workingDirectoryPaths: [nestedWorkingDirectory]
        ))
        #expect(!SystemDiskCleanup.projectContainsRunningProcess(
            projectRoot: project,
            artifactDirectory: artifact,
            executablePaths: [],
            workingDirectoryPaths: [homeWorkingDirectory, unrelatedWorkingDirectory]
        ))

        let lsofFields = """
        p101
        fcwd
        n/Users/test/Projects/Demo
        p102
        fcwd
        n/Users/test/Projects/Other
        """
        #expect(SystemDiskCleanup.workingDirectoryPaths(fromLsofFieldOutput: lsofFields) == Set([
            project.path,
            unrelatedWorkingDirectory,
        ]))
    }

    @Test
    func applicationResidualsUseBundleIdentifierAndAnalysisItemsCannotBeTrashed() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let preferences = home.appendingPathComponent("Library/Preferences")
        let orphan = preferences.appendingPathComponent("net.example.removed.plist")
        let containers = home.appendingPathComponent("Library/Containers")
        let installedContainer = containers.appendingPathComponent("com.example.current")
        let vendorOwnedContainer = containers.appendingPathComponent("com.example.helper")
        let systemContainer = containers.appendingPathComponent("com.apple.Safari")
        let groups = home.appendingPathComponent("Library/Group Containers")
        let installedGroup = groups.appendingPathComponent("group.com.example.current")
        let systemGroup = groups.appendingPathComponent("group.com.apple.Siri")
        let applications = URL(fileURLWithPath: "/Applications")
        let installedApp = applications.appendingPathComponent("Host.app")
        let installedContents = installedApp.appendingPathComponent("Contents")
        let embeddedApps = installedContents.appendingPathComponent("MacOS")
        let embeddedApp = embeddedApps.appendingPathComponent("Current.app")
        let installedInfo = embeddedApp.appendingPathComponent("Contents/Info.plist")
        mock.homeDirectory = home
        mock.existingPaths = [
            preferences.path, orphan.path,
            containers.path, installedContainer.path, vendorOwnedContainer.path, systemContainer.path,
            groups.path, installedGroup.path, systemGroup.path,
            applications.path, installedApp.path, installedContents.path, embeddedApps.path,
            embeddedApp.path, installedInfo.path,
        ]
        mock.directoryContents[preferences.path] = [orphan]
        mock.directoryContents[containers.path] = [installedContainer, vendorOwnedContainer, systemContainer]
        mock.directoryContents[groups.path] = [installedGroup, systemGroup]
        mock.directoryContents[applications.path] = [installedApp]
        mock.directoryContents[installedContents.path] = [embeddedApps]
        mock.directoryContents[embeddedApps.path] = [embeddedApp]
        for url in [orphan, installedContainer, vendorOwnedContainer, systemContainer, installedGroup, systemGroup] {
            mock.fileAttributes[url.path] = [.size: NSNumber(value: 2 * 1024 * 1024)]
        }
        mock.fileContentsData[installedInfo.path] = try! PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": "com.example.current"],
            format: .xml,
            options: 0
        )

        let residuals = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.applicationResidual],
            maxConcurrentScans: 1
        )
        #expect(residuals.contains { $0.source == "net.example.removed" })
        #expect(!residuals.contains { $0.url == installedContainer.standardizedFileURL })
        #expect(!residuals.contains { $0.url == vendorOwnedContainer.standardizedFileURL })
        #expect(!residuals.contains { $0.url == systemContainer.standardizedFileURL })
        #expect(!residuals.contains { $0.url == installedGroup.standardizedFileURL })
        #expect(!residuals.contains { $0.url == systemGroup.standardizedFileURL })

        let analysis = DiskCleanupCandidate(
            url: URL(string: "tmutil://local/com.apple.TimeMachine.test")!,
            kind: .timeMachineSnapshot,
            byteSize: 0,
            displayName: "快照",
            safetyLevel: .analysisOnly
        )
        let result = SystemDiskCleanup.trashSelected(candidates: [analysis], fileManager: mock)
        #expect(result.successCount == 0)
        #expect(result.failures.first?.message.contains("仅用于分析") == true)

        let simulatorCache = home.appendingPathComponent("Library/Developer/CoreSimulator/Caches/device-data")
        mock.existingPaths.insert(simulatorCache.path)
        mock.trashResults[simulatorCache.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/device-data"))
        let forgedAnalysisCandidate = DiskCleanupCandidate(
            url: simulatorCache,
            kind: .simulatorData,
            byteSize: 4096,
            displayName: "模拟器数据",
            safetyLevel: .safeToClean
        )
        let forgedResult = SystemDiskCleanup.trashSelected(candidates: [forgedAnalysisCandidate], fileManager: mock)
        #expect(forgedResult.successCount == 0)
        #expect(forgedResult.failures.first?.message.contains("仅用于分析") == true)
    }

    @Test
    func smallPreferencesRequireInstalledAppEvidenceAndAreRecheckedBeforeTrash() throws {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let preferences = home.appendingPathComponent("Library/Preferences")
        let orphan = preferences.appendingPathComponent("net.example.removed.plist")
        let wrongExtension = preferences.appendingPathComponent("net.example.other.txt")
        mock.homeDirectory = home
        mock.existingPaths = [preferences.path, orphan.path, wrongExtension.path]
        mock.directoryContents[preferences.path] = [orphan, wrongExtension]
        mock.fileAttributes[orphan.path] = [.size: NSNumber(value: 512)]
        mock.fileAttributes[wrongExtension.path] = [.size: NSNumber(value: 512)]

        #expect(SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.applicationResidual]).isEmpty)

        let applications = URL(fileURLWithPath: "/Applications")
        let app = applications.appendingPathComponent("Current.app")
        let info = app.appendingPathComponent("Contents/Info.plist")
        mock.existingPaths.formUnion([applications.path, app.path, info.path])
        mock.directoryContents[applications.path] = [app]
        mock.fileContentsData[info.path] = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": "com.example.current"], format: .xml, options: 0
        )

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.applicationResidual])
        #expect(candidates.map(\.url) == [orphan.standardizedFileURL])
        #expect(candidates.first?.safetyLevel == .requiresManualReview)

        let secondOrphan = preferences.appendingPathComponent("org.other.leftover.plist")
        mock.existingPaths.insert(secondOrphan.path)
        mock.directoryContents[preferences.path] = [orphan, wrongExtension, secondOrphan]
        mock.fileAttributes[secondOrphan.path] = [.size: NSNumber(value: 256)]
        mock.trashResults[secondOrphan.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/org.other.leftover.plist"))
        let selected = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.applicationResidual])
        #expect(selected.count == 2)

        mock.fileContentsData[info.path] = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": "NET.EXAMPLE.REMOVED"], format: .xml, options: 0
        )
        mock.trashResults[orphan.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/net.example.removed.plist"))
        let readsBeforeCleanup = mock.directoryReadCount(atPath: applications.path)
        let result = SystemDiskCleanup.trashSelected(candidates: selected, fileManager: mock)
        #expect(result.successCount == 1)
        #expect(result.failures.map(\.url) == [orphan.standardizedFileURL])
        #expect(result.failures.first?.message.contains("允许清理的用户目录") == true)
        #expect(mock.directoryReadCount(atPath: applications.path) == readsBeforeCleanup + 1)
    }

    @Test
    func applicationResidualsProtectTeamIDAndSavedStateOfInstalledApplications() throws {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let groups = home.appendingPathComponent("Library/Group Containers")
        let teamGroup = groups.appendingPathComponent("AB12CD34EF.com.example.current")
        let teamPrefixedGroup = groups.appendingPathComponent("AB12CD34EF.group.com.example.current")
        let removedTeamGroup = groups.appendingPathComponent("AB12CD34EF.com.removed.legacy")
        let removedTeamPrefixedGroup = groups.appendingPathComponent("AB12CD34EF.group.com.removed.legacy")
        let savedStates = home.appendingPathComponent("Library/Saved Application State")
        let installedSavedState = savedStates.appendingPathComponent("com.example.current.savedState")
        let singleSegmentSavedState = savedStates.appendingPathComponent("standalone.savedState")
        let applications = URL(fileURLWithPath: "/Applications")
        let currentApp = applications.appendingPathComponent("Current.app")
        let currentInfo = currentApp.appendingPathComponent("Contents/Info.plist")
        let standaloneApp = applications.appendingPathComponent("Standalone.app")
        let standaloneInfo = standaloneApp.appendingPathComponent("Contents/Info.plist")
        mock.homeDirectory = home
        mock.existingPaths = [
            groups.path, teamGroup.path, teamPrefixedGroup.path, removedTeamGroup.path, removedTeamPrefixedGroup.path,
            savedStates.path, installedSavedState.path, singleSegmentSavedState.path,
            applications.path, currentApp.path, currentInfo.path, standaloneApp.path, standaloneInfo.path,
        ]
        mock.directoryContents[groups.path] = [teamGroup, teamPrefixedGroup, removedTeamGroup, removedTeamPrefixedGroup]
        mock.directoryContents[savedStates.path] = [installedSavedState, singleSegmentSavedState]
        mock.directoryContents[applications.path] = [currentApp, standaloneApp]
        for url in [teamGroup, teamPrefixedGroup, removedTeamGroup, removedTeamPrefixedGroup, installedSavedState, singleSegmentSavedState] {
            mock.fileAttributes[url.path] = [.size: NSNumber(value: 2 * 1024 * 1024)]
            mock.trashResults[url.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/\(url.lastPathComponent)"))
        }
        mock.fileContentsData[currentInfo.path] = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": "com.example.current"], format: .xml, options: 0
        )
        mock.fileContentsData[standaloneInfo.path] = try PropertyListSerialization.data(
            fromPropertyList: ["CFBundleIdentifier": "standalone"], format: .xml, options: 0
        )

        let residuals = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.applicationResidual],
            maxConcurrentScans: 1
        )
        #expect(Set(residuals.map(\.url)) == [
            removedTeamGroup.standardizedFileURL,
            removedTeamPrefixedGroup.standardizedFileURL,
        ])

        let protectedCandidates = [teamGroup, teamPrefixedGroup, installedSavedState, singleSegmentSavedState].map { url in
            DiskCleanupCandidate(
                url: url,
                kind: .applicationResidual,
                byteSize: 2 * 1024 * 1024,
                displayName: url.lastPathComponent,
                safetyLevel: .requiresManualReview
            )
        }
        let protectedResult = SystemDiskCleanup.trashSelected(candidates: protectedCandidates, fileManager: mock)
        #expect(protectedResult.successCount == 0)
        #expect(Set(protectedResult.failures.map(\.url)) == Set(protectedCandidates.map(\.url)))

        let trashableResult = SystemDiskCleanup.trashSelected(candidates: residuals, fileManager: mock)
        #expect(trashableResult.successCount == 2)
        #expect(trashableResult.failures.isEmpty)
    }

    @Test
    func candidateCleanupRejectsCrossKindPathsWhileAllowingUserFileCandidates() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let importantFile = downloads.appendingPathComponent("important.txt")
        let installer = downloads.appendingPathComponent("Installer.pkg")
        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [importantFile.path, installer.path]
        mock.trashResults[importantFile.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/important.txt"))
        mock.trashResults[installer.standardizedFileURL] = .success(home.appendingPathComponent(".Trash/Installer.pkg"))

        let forgedCacheCandidate = DiskCleanupCandidate(
            url: importantFile,
            kind: .appCache,
            byteSize: 1,
            displayName: "important.txt"
        )
        let validInstallerCandidate = DiskCleanupCandidate(
            url: installer,
            kind: .diskImage,
            byteSize: 1,
            displayName: "Installer.pkg"
        )

        let result = SystemDiskCleanup.trashSelected(
            candidates: [forgedCacheCandidate, validInstallerCandidate],
            fileManager: mock
        )

        #expect(result.successCount == 1)
        #expect(result.failures.count == 1)
        #expect(result.failures.first?.url == importantFile.standardizedFileURL)
        #expect(result.failures.first?.message.contains("允许清理的用户目录") == true)
    }

    @Test
    func scanDuplicateFilesFindsIdenticalContent() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        let downloads = URL(fileURLWithPath: "/Users/test/Downloads")
        let fileA = downloads.appendingPathComponent("photo.jpg")
        let fileB = downloads.appendingPathComponent("copy/photo.jpg")

        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [URL(fileURLWithPath: "/Users/test/.Trash")],
        ]
        mock.existingPaths = [downloads.path, fileA.path, fileB.path]
        mock.directoryContents[downloads.path] = [fileA, downloads.appendingPathComponent("copy")]
        mock.directoryContents[downloads.appendingPathComponent("copy").path] = [fileB]
        mock.fileAttributes[fileA.path] = [.size: NSNumber(value: 2048)]
        mock.fileAttributes[fileB.path] = [.size: NSNumber(value: 2048)]

        let content = Data(repeating: 0xAB, count: 2048)
        mock.fileContentsData[fileA.path] = content
        mock.fileContentsData[fileB.path] = content

        let candidates = SystemDiskCleanup.scanCandidates(fileManager: mock, kinds: [.duplicateFile])

        #expect(candidates.count == 1)
        #expect(candidates.first?.kind == .duplicateFile)
        #expect(candidates.first?.detail?.contains("重复") == true)
        #expect(candidates.first?.detail?.contains(fileA.path) == true)
        #expect(candidates.first?.safetyLevel == .requiresManualReview)
    }

    @Test
    func trashSelectedMovesFilesAndSumsFreedBytes() {
        let mock = MockFileManager()
        let url1 = URL(fileURLWithPath: "/Users/test/Library/Caches/file1")
        let url2 = URL(fileURLWithPath: "/Users/test/Library/Caches/file2")

        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.existingPaths = [url1.path, url2.path]
        mock.trashResults[url1.standardizedFileURL] = .success(URL(fileURLWithPath: "/Users/test/.Trash/file1"))
        mock.trashResults[url2.standardizedFileURL] = .success(URL(fileURLWithPath: "/Users/test/.Trash/file2"))

        let result = SystemDiskCleanup.trashSelected(
            urls: [url1, url2],
            fileManager: mock,
            allowedRoots: [URL(fileURLWithPath: "/Users/test")],
            sizeProvider: { $0 == url1.standardizedFileURL ? 1000 : 2000 }
        )

        #expect(result.successCount == 2)
        #expect(result.freedBytes == 3000)
        #expect(result.failures.isEmpty)
    }

    @Test(arguments: [false, true])
    func trashFailuresPreservePermissionMetadataWithoutDeletingFiles(useCandidates: Bool) {
        let cocoaRead = NSError(domain: NSCocoaErrorDomain, code: NSFileReadNoPermissionError,
                                userInfo: [NSLocalizedDescriptionKey: "diagnostic report access denied"])
        let cocoaWrite = NSError(domain: NSCocoaErrorDomain, code: NSFileWriteNoPermissionError,
                                 userInfo: [NSLocalizedDescriptionKey: "cache write access denied"])
        let posixAccess = NSError(domain: NSPOSIXErrorDomain, code: Int(EACCES), userInfo: nil)
        let posixOperation = NSError(domain: NSPOSIXErrorDomain, code: Int(EPERM), userInfo: nil)
        let cases: [(NSError, Bool)] = [
            (cocoaRead, true),
            (cocoaWrite, true),
            (posixAccess, true),
            (posixOperation, true),
            (NSError(domain: NSCocoaErrorDomain, code: NSFileWriteUnknownError,
                     userInfo: [NSUnderlyingErrorKey: posixAccess]), true),
            (NSError(domain: "wrapper", code: 1, userInfo: [NSUnderlyingErrorKey: cocoaRead]), true),
            (NSError(domain: NSCocoaErrorDomain, code: NSFileNoSuchFileError, userInfo: nil), false),
            (NSError(domain: NSCocoaErrorDomain, code: NSFileWriteOutOfSpaceError, userInfo: nil), false),
            (NSError(domain: NSPOSIXErrorDomain, code: Int(ENOENT), userInfo: nil), false),
            (NSError(domain: NSPOSIXErrorDomain, code: Int(EIO), userInfo: nil), false),
            (NSError(domain: "unrelated", code: Int(EACCES),
                     userInfo: [NSLocalizedDescriptionKey: "Permission denied"]), false),
        ]
        for (error, permissionDenied) in cases {
            let mock = MockFileManager()
            let file = mock.homeDirectory.appendingPathComponent("Library/Caches/com.example.cache")
            mock.existingPaths = [file.path]
            mock.fileAttributes[file.path] = [.type: FileAttributeType.typeRegular]
            mock.trashResults[file] = .failure(error)
            let result: DiskCleanupResult
            if useCandidates {
                result = SystemDiskCleanup.trashSelected(candidates: [DiskCleanupCandidate(
                    url: file, kind: .appCache, byteSize: 128, displayName: "fixture cache"
                )], fileManager: mock)
            } else {
                result = SystemDiskCleanup.trashSelected(urls: [file], fileManager: mock)
            }

            #expect(result.successCount == 0 && result.freedBytes == 0)
            #expect(result.failures == [DiskCleanupFailure(url: file, message: error.localizedDescription,
                                                           isPermissionDenied: permissionDenied)], "Unexpected metadata for \(error.domain):\(error.code)")
            #expect(mock.existingPaths == [file.path])
            #expect(mock.trashedURLs == [file], "A failed item must not be retried or sent to another deletion path")
        }
    }

    @Test
    func trashSelectedRejectsPathOutsideAllowedRoots() {
        let mock = MockFileManager()
        let inside = URL(fileURLWithPath: "/Users/test/Library/Caches/ok")
        let outside = URL(fileURLWithPath: "/etc/passwd")

        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.existingPaths = [inside.path, outside.path]
        mock.trashResults[inside.standardizedFileURL] = .success(inside)

        let result = SystemDiskCleanup.trashSelected(
            urls: [inside, outside],
            fileManager: mock,
            allowedRoots: [URL(fileURLWithPath: "/Users/test")],
            sizeProvider: { _ in 10 }
        )

        #expect(result.successCount == 1)
        #expect(result.failures.count == 1)
        #expect(result.failures[0].url == outside.standardizedFileURL)
        #expect(result.failures[0].message.contains("允许清理的用户目录"))
        #expect(!result.failures[0].isPermissionDenied)
    }

    @Test
    func defaultCleanupRootsRejectSystemCachesAndArbitrarySystemFiles() {
        let mock = MockFileManager()
        let cache = URL(fileURLWithPath: "/Library/Caches/shared-cache")
        let systemFile = URL(fileURLWithPath: "/etc/passwd")
        mock.existingPaths = [cache.path, systemFile.path]
        let result = SystemDiskCleanup.trashSelected(urls: [cache, systemFile], fileManager: mock)

        #expect(result.successCount == 0)
        #expect(result.failures.count == 2)
        #expect(result.failures.map(\.url).contains(cache.standardizedFileURL))
        #expect(result.failures.map(\.url).contains(systemFile.standardizedFileURL))
    }

    @Test
    func trashSelectedRejectsNonFileURL() {
        let mock = MockFileManager()
        let http = URL(string: "https://example.com")!

        let result = SystemDiskCleanup.trashSelected(
            urls: [http],
            fileManager: mock,
            allowedRoots: [URL(fileURLWithPath: "/Users/test")]
        )

        #expect(result.successCount == 0)
        #expect(result.failures.first?.message.contains("本地文件路径") == true)
        #expect(result.failures.first?.isPermissionDenied == false)
    }

    @Test
    func trashSelectedRecordsAnAlreadyAbsentFileWithoutClaimingFreedSpace() {
        let mock = MockFileManager()
        let missing = URL(fileURLWithPath: "/Users/test/Library/Caches/missing")
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")

        let result = SystemDiskCleanup.trashSelected(
            urls: [missing],
            fileManager: mock,
            allowedRoots: [URL(fileURLWithPath: "/Users/test")]
        )

        #expect(result.successCount == 0)
        #expect(result.freedBytes == 0)
        #expect(result.failures.isEmpty)
        #expect(result.alreadyAbsentCount == 1)
    }

    // MARK: SystemMonitorService

    @Test
    func serviceInitializesWithSaneDefaults() {
        let service = SystemMonitorService()
        #expect(service.samplingInterval == 1.5)
        #expect(service.snapshot == nil)
        #expect(!service.isSampling)
    }

    @Test
    func serviceClampsSamplingIntervalToMinimum() {
        #expect(SystemMonitorService(samplingInterval: 0.01).samplingInterval == 0.2)
    }

    @Test
    func defaultVolumeCapacityRefreshesCachedResourceValues() throws {
        let fileManager = FoundationVolumeCapacityFileManager()
        let foundation = FileManager.default
        let volumeURL = foundation.temporaryDirectory.appendingPathComponent(
            "zisla-capacity-\(UUID().uuidString)", isDirectory: true
        )
        try foundation.createDirectory(at: volumeURL, withIntermediateDirectories: false)
        defer { try? foundation.removeItem(at: volumeURL) }

        #expect(try #require(fileManager.volumeCapacity(for: volumeURL)).total > 0)
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
        ]
        let initial = try volumeURL.resourceValues(forKeys: keys)
        let total = try #require(initial.volumeTotalCapacity)
        let available = try #require(initial.volumeAvailableCapacityForImportantUsage)
        try foundation.removeItem(at: volumeURL)

        // A removed directory makes stale URL values distinguishable without relying on disk-space fluctuations.
        let cached = try volumeURL.resourceValues(forKeys: keys)
        #expect(cached.volumeTotalCapacity == total)
        #expect(cached.volumeAvailableCapacityForImportantUsage == available)
        #expect(fileManager.volumeCapacity(for: volumeURL) == nil)
    }

    @Test
    func sampleOnceProducesDiskMetricsAndValidGPUFanData() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 500_000_000_000),
            .systemFreeSize: NSNumber(value: 100_000_000_000),
        ]

        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            publicIPProvider: StubPublicIPProvider(address: "203.0.113.8"),
            hardwareInfoProvider: { .unavailable }
        )
        let snapshot = await service.sampleOnce()

        #expect(snapshot.disk.totalBytes == 500_000_000_000)
        #expect(snapshot.disk.freeBytes == 100_000_000_000)
        #expect(snapshot.disk.usedBytes == 400_000_000_000)

        // GPU without readings must be explicitly unavailable; IOAccelerator readings stay in a valid range.
        switch snapshot.gpu {
        case let .unavailable(gpuReason): #expect(gpuReason.contains("GPU"))
        case let .available(metrics): #expect((0...1).contains(metrics.usage))
        }
        switch snapshot.fan {
        case let .unavailable(reason):
            #expect(!reason.isEmpty)
        case let .available(rpm, detail):
            #expect(!rpm.isEmpty)
            #expect(rpm.allSatisfy { (0...20_000).contains($0) })
            #expect(detail == "AppleSMC 只读")
        }

        // First sample has no history, so CPU and network rates are 0
        #expect(snapshot.cpu.usage == 0)
        #expect(snapshot.network.receiveBytesPerSecond == 0)
        #expect(snapshot.network.sendBytesPerSecond == 0)
        #expect(snapshot.networkIdentity.publicIPAddress == nil)
        #expect(service.snapshot == snapshot)

        await service.refreshPublicIPAddress()
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "203.0.113.8")
    }

    @Test
    func concurrentSampleRequestsShareOneInFlightTask() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 500_000_000_000),
            .systemFreeSize: NSNumber(value: 100_000_000_000),
        ]
        let hardwareProvider = GatedHardwareInfoProvider()
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            publicIPProvider: StubPublicIPProvider(address: nil),
            hardwareInfoProvider: { hardwareProvider.read() }
        )

        let first = Task { @MainActor in await service.sampleOnce() }
        for await _ in hardwareProvider.readStarted { break }
        let (secondStarted, secondStartedContinuation) = AsyncStream<Void>.makeStream()
        let second = Task { @MainActor in
            secondStartedContinuation.yield(())
            secondStartedContinuation.finish()
            return await service.sampleOnce()
        }
        for await _ in secondStarted { break }
        hardwareProvider.release()
        let (firstSnapshot, secondSnapshot) = await (first.value, second.value)

        #expect(firstSnapshot == secondSnapshot)
        #expect(hardwareProvider.callCount == 1)
    }

    @Test
    func cancellingOneSharedSampleWaiterLeavesTheOtherWaiterAndSnapshotIntact() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 500_000_000_000),
            .systemFreeSize: NSNumber(value: 100_000_000_000),
        ]
        let hardwareProvider = GatedHardwareInfoProvider()
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            publicIPProvider: StubPublicIPProvider(address: nil),
            hardwareInfoProvider: { hardwareProvider.read() }
        )

        let cancelledWaiter = Task { @MainActor in await service.sampleOnce() }
        for await _ in hardwareProvider.readStarted { break }
        let activeWaiter = Task { @MainActor in await service.sampleOnce() }
        await waitUntil(timeoutSeconds: 3) { service.sampleWaiterCount == 2 }
        cancelledWaiter.cancel()
        #expect(service.sampleWaiterCount == 1)
        hardwareProvider.release()
        let (_, activeSnapshot) = await (cancelledWaiter.value, activeWaiter.value)

        #expect(service.snapshot == activeSnapshot)
        #expect(hardwareProvider.callCount == 1)
    }

    @Test
    func cancellingOnlySampleWaiterWaitsForOldSampleThenRetries() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 500_000_000_000),
            .systemFreeSize: NSNumber(value: 100_000_000_000),
        ]
        let hardwareProvider = GatedHardwareInfoProvider()
        let dateProvider = IncrementingDateProvider()
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            dateProvider: { dateProvider.now() },
            publicIPProvider: StubPublicIPProvider(address: nil),
            privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { hardwareProvider.read() }
        )
        var publishedSampleDates: [Date] = []
        let snapshotSubscription = service.$snapshot.sink { snapshot in
            if let sampledAt = snapshot?.sampledAt { publishedSampleDates.append(sampledAt) }
        }
        defer { snapshotSubscription.cancel() }

        let cancelledWaiter = Task { @MainActor in await service.sampleOnce() }
        for await _ in hardwareProvider.readStarted { break }
        cancelledWaiter.cancel()
        #expect(service.sampleWaiterCount == 0)

        let (retryRequested, retryRequestedContinuation) = AsyncStream<Void>.makeStream()
        let retryWaiter = Task { @MainActor in
            retryRequestedContinuation.yield(())
            retryRequestedContinuation.finish()
            return await service.sampleOnce()
        }
        for await _ in retryRequested { break }
        #expect(service.sampleWaiterCount == 0)
        #expect(dateProvider.callCount == 1)
        #expect(service.snapshot == nil)

        hardwareProvider.release()
        let (cancelledSnapshot, retriedSnapshot) = await (cancelledWaiter.value, retryWaiter.value)

        #expect(retriedSnapshot.sampledAt > cancelledSnapshot.sampledAt)
        #expect(service.snapshot == retriedSnapshot)
        #expect(retriedSnapshot.sampledAt == Date(timeIntervalSince1970: 2))
        #expect(retriedSnapshot.disk.freeBytes == 100_000_000_000)
        #expect(hardwareProvider.callCount == 1)
        #expect(!publishedSampleDates.isEmpty)
        #expect(publishedSampleDates.allSatisfy { $0 == retriedSnapshot.sampledAt })
    }

    @Test
    func scanCleanupCandidatesEmptyWithoutRoots() async {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        let service = SystemMonitorService(fileManager: mock)
        #expect(await service.scanCleanupCandidates().isEmpty)
    }

    @Test
    func scanCleanupCandidatesReturnsDeveloperCacheChild() async {
        let mock = MockFileManager()
        let cacheRoot = URL(fileURLWithPath: "/Users/test/.cache")
        let child = URL(fileURLWithPath: "/Users/test/.cache/app")
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.existingPaths = [cacheRoot.path, child.path]
        mock.directoryContents[cacheRoot.path] = [child]
        mock.fileAttributes[child.path] = [.size: NSNumber(value: 4096)]

        let candidates = await SystemMonitorService(fileManager: mock).scanCleanupCandidates()

        #expect(candidates.count == 1)
        #expect(candidates.first?.kind == .developerArtifacts)
        #expect(candidates.first?.displayName == "app")
    }

    @Test
    func serviceTrashSelectedMovesFileToTrash() async {
        let mock = MockFileManager()
        let file = URL(fileURLWithPath: "/Users/test/.cache/temp")
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.existingPaths = [file.path]
        mock.fileAttributes[file.path] = [.size: NSNumber(value: 1024)]
        mock.trashResults[file.standardizedFileURL] = .success(URL(fileURLWithPath: "/Users/test/.Trash/temp"))
        mock.volumeCapacities[mock.homeDirectory.path] = (total: 1_000, available: 400)

        let service = SystemMonitorService(fileManager: mock, hardwareInfoProvider: { .unavailable })
        _ = await service.sampleOnce()
        mock.volumeCapacities[mock.homeDirectory.path] = (total: 1_000, available: 700)

        let result = await service.trashSelected([file])

        #expect(result.successCount == 1)
        #expect(result.failures.isEmpty)
        #expect(service.snapshot?.disk.freeBytes == 700)
    }

    @Test
    func successfulCleanupRefreshesDiskCapacityAgainAfterConfiguredDelay() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        let file = volume.appendingPathComponent(".cache/temp")
        mock.homeDirectory = volume
        mock.existingPaths = [file.path]
        mock.fileAttributes[file.path] = [.size: NSNumber(value: 1024)]
        mock.trashResults[file.standardizedFileURL] = .success(URL(fileURLWithPath: "/Users/test/.Trash/temp"))
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 400)

        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            hardwareInfoProvider: { .unavailable },
            postCleanupDiskRefreshDelay: .milliseconds(10)
        )
        _ = await service.sampleOnce()
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 700)

        _ = await service.trashSelected([file])
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 900)

        await waitUntil(timeoutSeconds: 2) {
            service.snapshot?.disk.freeBytes == 900
        }
    }

    @Test
    func startThenStopTogglesSamplingFlag() {
        let mock = MockFileManager()
        mock.homeDirectory = URL(fileURLWithPath: "/Users/test")
        mock.fileSystemAttributes["/Users/test"] = [
            .systemSize: NSNumber(value: 1_000_000_000),
            .systemFreeSize: NSNumber(value: 500_000_000),
        ]
        let service = SystemMonitorService(samplingInterval: 10.0, fileManager: mock)

        #expect(!service.isSampling)
        service.start()
        #expect(service.isSampling)
        service.stop()
        #expect(!service.isSampling)
    }

    @Test
    func diskCapacityTimerRefreshesCapacityIndependentlyOfRegularSampling() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 400)
        let service = SystemMonitorService(
            samplingInterval: 10,
            fileManager: mock,
            volumeURL: volume,
            hardwareInfoProvider: { .unavailable },
            diskCapacityRefreshInterval: 0.01
        )
        _ = await service.sampleOnce()
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 700)

        service.start()
        await waitUntil(timeoutSeconds: 2) {
            service.snapshot?.disk.freeBytes == 700
        }
        service.stop()

        #expect(service.snapshot?.disk.freeBytes == 700)
    }

    @Test(arguments: [true, false])
    func cancelledSampleDoesNotThrottleDiskCapacityOnRestart(readSucceeds: Bool) async {
        let mock = MockFileManager()
        let volume = mock.homeDirectory
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 400)
        let gate = GatedHardwareInfoProvider()
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let service = SystemMonitorService(
            samplingInterval: 60,
            fileManager: mock,
            dateProvider: { clock.now() },
            publicIPProvider: StubPublicIPProvider(address: nil),
            privateIPv4AddressProvider: { nil },
            hardwareInfoProvider: { gate.read() }
        )

        service.start()
        for await _ in gate.readStarted { break }
        service.stop()
        clock.advance(by: 1)
        mock.volumeCapacities[volume.path] = readSucceeds ? (total: 1_000, available: 700) : nil
        service.start()
        defer { service.stop() }
        gate.release()
        await waitUntil(timeoutSeconds: 3) { service.snapshot?.sampledAt == clock.now() }

        #expect(service.history.cpuUsage.count == 1, "Only the restarted sample should reach history")
        let expectedFreeBytes: UInt64 = readSucceeds ? 700 : 0
        #expect(service.snapshot?.disk.freeBytes == expectedFreeBytes)
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 900)
        clock.advance(by: 19)
        #expect(await service.sampleOnce().disk.freeBytes == expectedFreeBytes)
        clock.advance(by: 1)
        #expect(await service.sampleOnce().disk.freeBytes == 900)
    }

    @Test
    func diskCapacityRefreshesAfterTwentySeconds() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 400)
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            dateProvider: { clock.now() },
            publicIPProvider: StubPublicIPProvider(address: nil),
            hardwareInfoProvider: { .unavailable }
        )

        _ = await service.sampleOnce()
        #expect(service.snapshot?.disk.freeBytes == 400)
        mock.volumeCapacities[volume.path] = (total: 1_000, available: 700)
        clock.advance(by: 20 - 1)
        _ = await service.sampleOnce()
        #expect(service.snapshot?.disk.freeBytes == 400)

        clock.advance(by: 1)
        _ = await service.sampleOnce()
        #expect(service.snapshot?.disk.freeBytes == 700)
    }

    @Test
    func slowMetricsRefreshOnlyAfterConfiguredInterval() {
        let initial = Date(timeIntervalSince1970: 1_700_000_000)
        let interval = SystemMonitorService.slowMetricsRefreshInterval

        #expect(interval == 5)
        #expect(SystemMonitorService.shouldRefreshSlowMetrics(
            lastSampledAt: nil,
            now: initial,
            interval: interval
        ))
        #expect(!SystemMonitorService.shouldRefreshSlowMetrics(
            lastSampledAt: initial,
            now: initial.addingTimeInterval(4.9),
            interval: interval
        ))
        #expect(SystemMonitorService.shouldRefreshSlowMetrics(
            lastSampledAt: initial,
            now: initial.addingTimeInterval(5),
            interval: interval
        ))
    }

    @Test
    func publicIPAutoRefreshesOnSampleAfterInterval() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 1_000_000_000),
            .systemFreeSize: NSNumber(value: 500_000_000),
        ]

        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let provider = CountingPublicIPProvider(
            addresses: ["203.0.113.1", "203.0.113.2"],
            ipv6Addresses: ["2001:db8::1", "2001:db8::2"]
        )
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            dateProvider: { clock.now() },
            publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )

        // sampleOnce schedules a background periodic query; the first call should write the public IP.
        _ = await service.sampleOnce()
        await waitUntil(timeoutSeconds: 2) {
            service.snapshot?.networkIdentity.publicIPAddress == "203.0.113.1"
        }
        #expect(provider.callCount == 1)
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "203.0.113.1")
        #expect(service.publicIPAddress == "203.0.113.1")
        #expect(service.publicIPv6Address == "2001:db8::1")
        #expect(service.snapshot?.networkIdentity.publicIPv6Address == "2001:db8::1")

        // Within the throttle window: another sample must not hit the provider.
        clock.advance(by: 5 * 60)
        _ = await service.sampleOnce()
        await Task.yield()
        try? await Task.sleep(nanoseconds: 50_000_000)
        #expect(provider.callCount == 1)

        // After the period elapses, sampling should refresh automatically.
        clock.advance(by: 5 * 60)
        _ = await service.sampleOnce()
        await waitUntil(timeoutSeconds: 2) {
            service.snapshot?.networkIdentity.publicIPAddress == "203.0.113.2"
        }
        #expect(provider.callCount == 2)
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "203.0.113.2")
        #expect(service.publicIPAddress == "203.0.113.2")
        #expect(service.publicIPv6Address == "2001:db8::2")
        #expect(service.snapshot?.networkIdentity.publicIPv6Address == "2001:db8::2")
    }

    @Test
    func publicIPUserRefreshBypassesThrottleAndUpdatesSnapshot() async {
        let mock = MockFileManager()
        let volume = URL(fileURLWithPath: "/Users/test")
        mock.homeDirectory = volume
        mock.fileSystemAttributes[volume.path] = [
            .systemSize: NSNumber(value: 1_000_000_000),
            .systemFreeSize: NSNumber(value: 500_000_000),
        ]

        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let provider = CountingPublicIPProvider(addresses: ["198.51.100.1", "198.51.100.2"])
        let service = SystemMonitorService(
            fileManager: mock,
            volumeURL: volume,
            dateProvider: { clock.now() },
            publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )
        _ = await service.sampleOnce()
        await waitUntil(timeoutSeconds: 2) {
            service.snapshot?.networkIdentity.publicIPAddress == "198.51.100.1"
        }
        #expect(provider.callCount == 1)
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "198.51.100.1")

        // Explicit user refresh must call again and update the snapshot even if the background period has not elapsed.
        clock.advance(by: 1)
        await service.refreshPublicIPAddress()
        #expect(provider.callCount == 2)
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "198.51.100.2")
        #expect(service.publicIPAddress == "198.51.100.2")
    }

    @Test(arguments: [
        NetworkIdentity(publicIPAddress: "203.0.113.8", publicIPv6Address: "2001:db8::8"),
        NetworkIdentity(publicIPAddress: "203.0.113.8"),
        NetworkIdentity(publicIPv6Address: "2001:db8::8"),
        NetworkIdentity(),
    ])
    func publicIPRefreshPublishesEachAvailableFamilyBeforeTheFirstSample(identity: NetworkIdentity) async {
        let service = SystemMonitorService(publicIPProvider: StubPublicIPProvider(
            address: identity.publicIPAddress, ipv6Address: identity.publicIPv6Address
        ))
        await service.refreshPublicIPAddress()

        #expect(service.publicIPAddress == identity.publicIPAddress)
        #expect(service.publicIPv6Address == identity.publicIPv6Address)
        #expect(service.snapshot == nil)
        #expect(!service.isRefreshingPublicIPAddress)
    }

    @Test
    func publicIPRefreshClearsMissingFamiliesAndPreservesOtherSnapshotMetrics() async throws {
        let provider = CountingPublicIPProvider(
            addresses: ["203.0.113.1", nil, "203.0.113.3", nil],
            ipv6Addresses: ["2001:db8::1", "2001:db8::2", nil, nil]
        )
        let service = SystemMonitorService(
            fileManager: MockFileManager(), publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )
        await service.refreshPublicIPAddress()
        let initial = await service.sampleOnce()
        #expect(initial.networkIdentity.publicIPAddress == "203.0.113.1")
        #expect(initial.networkIdentity.publicIPv6Address == "2001:db8::1")

        for expected in [
            NetworkIdentity(publicIPv6Address: "2001:db8::2"),
            NetworkIdentity(publicIPAddress: "203.0.113.3"),
            NetworkIdentity(),
        ] {
            await service.refreshPublicIPAddress()
            let current = try #require(service.snapshot)
            #expect(current.networkIdentity.publicIPAddress == expected.publicIPAddress)
            #expect(current.networkIdentity.publicIPv6Address == expected.publicIPv6Address)
            #expect(service.publicIPAddress == expected.publicIPAddress)
            #expect(service.publicIPv6Address == expected.publicIPv6Address)
            #expect(current.networkIdentity.privateIPv4Address == initial.networkIdentity.privateIPv4Address)
            #expect(current.cpu == initial.cpu && current.network == initial.network)
            #expect(!service.isRefreshingPublicIPAddress)
        }
    }

    @Test
    func publicIPRefreshKeepsKnownAddressesWhenALookupFails() async throws {
        let provider = ScriptedPublicIPProvider(
            ipv4: [.address("203.0.113.8"), .failed, .address("203.0.113.9")],
            ipv6: [.address("2001:db8::8"), .absent, .failed]
        )
        let service = SystemMonitorService(
            fileManager: MockFileManager(), publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )
        await service.refreshPublicIPAddress()
        let initial = await service.sampleOnce()
        #expect(initial.networkIdentity.publicIPAddress == "203.0.113.8")
        #expect(initial.networkIdentity.publicIPv6Address == "2001:db8::8")

        await service.refreshPublicIPAddress()
        let cleared = try #require(service.snapshot)
        #expect(cleared.networkIdentity.publicIPAddress == "203.0.113.8")
        #expect(cleared.networkIdentity.publicIPv6Address == nil)
        #expect(service.publicIPAddress == "203.0.113.8")
        #expect(service.publicIPv6Address == nil)
        #expect(cleared.cpu == initial.cpu && cleared.network == initial.network)

        await service.refreshPublicIPAddress()
        #expect(service.publicIPAddress == "203.0.113.9")
        #expect(service.publicIPv6Address == nil)
        #expect(service.snapshot?.networkIdentity.publicIPv6Address == nil)
        #expect(!service.isRefreshingPublicIPAddress)
    }

    @Test
    func networkChangeDropsThePreviousPublicIPAndLooksUpAgainWithinTheThrottleWindow() async {
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let privateIP = PrivateIPv4Stub("192.168.1.20")
        let provider = ScriptedPublicIPProvider(
            ipv4: [.address("203.0.113.8"), .address("198.51.100.9"), .failed],
            ipv6: [.address("2001:db8::8"), .address("2001:db8::9"), .failed]
        )
        let service = SystemMonitorService(
            fileManager: MockFileManager(),
            dateProvider: { clock.now() },
            publicIPProvider: provider,
            privateIPv4AddressProvider: { privateIP.value },
            hardwareInfoProvider: { .unavailable }
        )
        await service.refreshPublicIPAddress()
        // The first sample has no earlier network to compare with, so the address just looked up stays.
        let first = await service.sampleOnce()
        #expect(first.networkIdentity.publicIPAddress == "203.0.113.8")
        #expect(first.networkIdentity.publicIPv6Address == "2001:db8::8")

        privateIP.value = "10.0.0.7"
        clock.advance(by: 1)
        _ = await service.sampleOnce()
        await waitUntil(timeoutSeconds: 2) {
            service.publicIPAddress == "198.51.100.9" && !service.isRefreshingPublicIPAddress
        }
        #expect(service.publicIPv6Address == "2001:db8::9")
        #expect(service.snapshot?.networkIdentity.publicIPAddress == "198.51.100.9")
        #expect(service.snapshot?.networkIdentity.publicIPv6Address == "2001:db8::9")

        // The next lookup fails, so nothing may bring back the address of the network that was left.
        privateIP.value = "172.16.0.3"
        clock.advance(by: 1)
        let switched = await service.sampleOnce()
        #expect(switched.networkIdentity.privateIPv4Address == "172.16.0.3")
        #expect(switched.networkIdentity.publicIPAddress == nil)
        #expect(switched.networkIdentity.publicIPv6Address == nil)
        #expect(service.publicIPAddress == nil)
        #expect(service.publicIPv6Address == nil)
    }

    @Test
    func publicIPRefreshPublishesOnlyTheNewestOverlappingResult() async throws {
        let provider = GatedPublicIPProvider(addresses: [
            .address("198.51.100.1"),
            .address("198.51.100.2"),
        ])
        defer { provider.releaseAll() }
        let service = SystemMonitorService(
            fileManager: MockFileManager(), publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )

        let older = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(1)
        let newer = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(2)

        provider.release(1)
        await newer.value
        #expect(service.publicIPAddress == "198.51.100.2")
        #expect(!service.isRefreshingPublicIPAddress)

        provider.release(0)
        await older.value
        #expect(service.publicIPAddress == "198.51.100.2")
        #expect(service.publicIPv6Address == nil)
        #expect(!service.isRefreshingPublicIPAddress)
    }

    @Test
    func publicIPRefreshStaysMarkedRefreshingUntilTheNewestRequestFinishes() async throws {
        let provider = GatedPublicIPProvider(addresses: [
            .address("198.51.100.1"),
            .address("198.51.100.2"),
        ])
        defer { provider.releaseAll() }
        let service = SystemMonitorService(
            fileManager: MockFileManager(), publicIPProvider: provider,
            hardwareInfoProvider: { .unavailable }
        )

        let older = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(1)
        let newer = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(2)

        provider.release(0)
        await older.value
        #expect(service.publicIPAddress == nil)
        #expect(service.isRefreshingPublicIPAddress)

        provider.release(1)
        await newer.value
        #expect(service.publicIPAddress == "198.51.100.2")
        #expect(!service.isRefreshingPublicIPAddress)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPGateMissingFamilyTimesOutAndReleasesThePendingLookup() async throws {
        let provider = GatedPublicIPProvider(addresses: [.address("198.51.100.1")])
        defer { provider.releaseAll() }
        let pending = Task { await provider.publicIPAddress() }
        await waitUntil(timeoutSeconds: 2) { provider.pendingCount == 1 }
        try #require(provider.pendingCount == 1)
        do {
            try await provider.waitUntilStarted(1, timeout: .milliseconds(20))
            Issue.record("An omitted IPv6 request must fail the observer instead of hanging")
        } catch {
            #expect(error is GatedPublicIPProvider.WaitError)
        }
        provider.releaseAll()
        #expect(await pending.value == .failed)
        #expect(provider.callCount == 1 && provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPGateCancellationExitsWithoutWaitingForAMissingRequest() async {
        let provider = GatedPublicIPProvider(addresses: [.absent])
        defer { provider.releaseAll() }
        let pending = Task { try await provider.waitUntilStarted(1) }
        pending.cancel()
        do {
            try await pending.value
            Issue.record("A cancelled observer must not wait for a request that never starts")
        } catch {
            #expect(error is CancellationError)
        }
        #expect(provider.callCount == 0 && provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPStopClearsLoadingBeforeAnUncooperativeLookupCompletes() async throws {
        let provider = GatedPublicIPProvider(addresses: [.address("198.51.100.1")])
        defer { provider.releaseAll() }
        let service = SystemMonitorService(fileManager: MockFileManager(), publicIPProvider: provider)
        let pending = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(1)

        #expect(service.isRefreshingPublicIPAddress)
        service.stop()
        #expect(!service.isRefreshingPublicIPAddress,
                "Disabling monitoring must finish loading even when the provider ignores cancellation")

        provider.release(0)
        await pending.value
        #expect(provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPStopRejectsLateAddressesWithoutClearingTheLastPublishedPair() async throws {
        let provider = GatedPublicIPProvider(
            addresses: [.address("203.0.113.8"), .address("198.51.100.9")],
            ipv6Addresses: [.address("2001:db8::8"), .address("2001:db8::9")]
        )
        defer { provider.releaseAll() }
        let service = SystemMonitorService(fileManager: MockFileManager(), publicIPProvider: provider)
        provider.release(0)
        await service.refreshPublicIPAddress()
        var publishedIPv4: [String?] = []
        var publishedIPv6: [String?] = []
        let ipv4Subscription = service.$publicIPAddress.sink { publishedIPv4.append($0) }
        let ipv6Subscription = service.$publicIPv6Address.sink { publishedIPv6.append($0) }
        defer {
            ipv4Subscription.cancel()
            ipv6Subscription.cancel()
        }

        let pending = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(2)
        service.stop()
        provider.release(1)
        await pending.value

        #expect(service.publicIPAddress == "203.0.113.8")
        #expect(service.publicIPv6Address == "2001:db8::8")
        #expect(publishedIPv4 == ["203.0.113.8"], "Stopped lookups must not publish an IPv4 event")
        #expect(publishedIPv6 == ["2001:db8::8"], "Stopped lookups must not publish an IPv6 event")
        #expect(!service.isRefreshingPublicIPAddress)
        #expect(service.snapshot == nil && !service.isSampling)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [false, true])
    func publicIPStopKeepsOldCompletionsOutOfANewManualRefresh(oldFinishesFirst: Bool) async throws {
        let provider = GatedPublicIPProvider(
            addresses: [.address("198.51.100.1"), .address("198.51.100.2")],
            ipv6Addresses: [.address("2001:db8::1"), .address("2001:db8::2")]
        )
        defer { provider.releaseAll() }
        let service = SystemMonitorService(fileManager: MockFileManager(), publicIPProvider: provider)
        let old = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(1)
        service.stop()
        let current = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(2)

        if oldFinishesFirst {
            provider.release(0)
            await old.value
            #expect(service.publicIPAddress == nil && service.publicIPv6Address == nil)
            #expect(service.isRefreshingPublicIPAddress,
                    "An old request's defer must not finish the new manual refresh")
        }
        provider.release(1)
        await current.value
        if !oldFinishesFirst {
            provider.release(0)
            await old.value
        }

        #expect(service.publicIPAddress == "198.51.100.2")
        #expect(service.publicIPv6Address == "2001:db8::2")
        #expect(!service.isRefreshingPublicIPAddress && !service.isSampling)
        #expect(provider.callCount == 2 && provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPStopLetsTheNextPeriodicLookupRecoverWithinThePreviousThrottleWindow() async throws {
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let provider = GatedPublicIPProvider(addresses: [
            .address("198.51.100.1"), .address("198.51.100.2"), .address("198.51.100.3"),
        ])
        defer { provider.releaseAll() }
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { clock.now() }, publicIPProvider: provider
        )
        let stopped = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(1)
        service.stop()
        provider.releaseAll()
        await stopped.value

        clock.advance(by: 1)
        await service.refreshPublicIPAddressIfNeeded()
        #expect(provider.callCount == 2,
                "The next periodic lookup must not inherit a stopped lookup's ten-minute throttle")
        #expect(service.publicIPAddress == "198.51.100.2")
        #expect(!service.isRefreshingPublicIPAddress)

        clock.advance(by: 599)
        await service.refreshPublicIPAddressIfNeeded()
        #expect(provider.callCount == 2, "A successful replacement lookup must still be throttled")
        clock.advance(by: 1)
        await service.refreshPublicIPAddressIfNeeded()
        #expect(provider.callCount == 3)
        #expect(service.publicIPAddress == "198.51.100.3")
        #expect(provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)), arguments: [PublicIPLookupResult.absent, .failed])
    func publicIPStopRejectsLateFailuresAndAllowsANewPeriodicLookup(result: PublicIPLookupResult) async throws {
        let clock = ControllableDateProvider(Date(timeIntervalSince1970: 1_700_000_000))
        let provider = GatedPublicIPProvider(
            addresses: [.address("203.0.113.8"), result, .address("198.51.100.9")],
            ipv6Addresses: [.address("2001:db8::8"), result, .address("2001:db8::9")]
        )
        defer { provider.releaseAll() }
        let service = SystemMonitorService(
            fileManager: MockFileManager(), dateProvider: { clock.now() }, publicIPProvider: provider
        )
        provider.release(0)
        await service.refreshPublicIPAddress()
        let stopped = Task { await service.refreshPublicIPAddress() }
        try await provider.waitUntilStarted(2)
        service.stop()
        provider.release(1)
        await stopped.value
        #expect(service.publicIPAddress == "203.0.113.8")
        #expect(service.publicIPv6Address == "2001:db8::8")

        provider.release(2)
        clock.advance(by: 1)
        await service.refreshPublicIPAddressIfNeeded()
        #expect(provider.callCount == 3)
        #expect(service.publicIPAddress == "198.51.100.9")
        #expect(service.publicIPv6Address == "2001:db8::9")
        #expect(!service.isRefreshingPublicIPAddress && provider.pendingCount == 0)
    }

    @Test(.timeLimit(.minutes(1)))
    func publicIPStopRepeatedLifecycleEventsHaveBoundedRequestsAndNoLatePublications() async throws {
        let cycles = 16
        let provider = GatedPublicIPProvider(
            addresses: (1...cycles).map { .address("198.51.100.\($0)") },
            ipv6Addresses: [.address("2001:db8::1")]
        )
        defer { provider.releaseAll() }
        weak var releasedService: SystemMonitorService?
        do {
            let service = SystemMonitorService(fileManager: MockFileManager(), publicIPProvider: provider)
            releasedService = service
            var seed: UInt64 = 0x51_5A_1111
            for cycle in 0..<cycles {
                let pending = Task { await service.refreshPublicIPAddress() }
                try await provider.waitUntilStarted(cycle + 1)
                seed = seed &* 6_364_136_223_846_793_005 &+ 1
                for _ in 0..<Int(1 + seed % 4) { service.stop() }
                #expect(!service.isRefreshingPublicIPAddress,
                        "Repeated stop events must be idle in cycle \(cycle)")
                provider.release(cycle)
                await pending.value
                #expect(service.publicIPAddress == nil && service.publicIPv6Address == nil,
                        "A stopped request must not publish in cycle \(cycle)")
                #expect(provider.callCount == cycle + 1 && provider.pendingCount == 0,
                        "Each cycle must issue one request and release every fixture continuation")
            }
            #expect(service.snapshot == nil && !service.isSampling)
        }
        #expect(releasedService == nil, "Completed stopped lookups must not retain the service")
    }

    /// Poll until the condition holds or times out; used to wait for the public-IP task scheduled by sampleOnce.
    private func waitUntil(
        timeoutSeconds: TimeInterval,
        pollNanoseconds: UInt64 = 10_000_000,
        condition: () -> Bool
    ) async {
        let deadline = Date().addingTimeInterval(timeoutSeconds)
        while Date() < deadline {
            if condition() { return }
            try? await Task.sleep(nanoseconds: pollNanoseconds)
        }
        #expect(condition())
    }

    // MARK: - Streaming enumeration and duplicate detection

    @Test
    func recursiveUserFileScanFindsLargeFiles() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let nested = downloads.appendingPathComponent("projects")
        let file1 = downloads.appendingPathComponent("a.txt")
        let file2 = nested.appendingPathComponent("b.txt")

        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, nested.path, file1.path, file2.path]
        mock.directoryContents[downloads.path] = [file1, nested]
        mock.directoryContents[nested.path] = [file2]
        let oldDate = Date().addingTimeInterval(-60 * 24 * 3600)
        mock.fileAttributes[file1.path] = [.size: NSNumber(value: 1024), .modificationDate: oldDate]
        mock.fileAttributes[file2.path] = [.size: NSNumber(value: 2048), .modificationDate: oldDate]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.largeFile, .duplicateFile],
            options: DiskCleanupScanOptions(largeFileThreshold: 512, oldFileAge: 30 * 24 * 3600, userFileMaxDepth: 3)
        )

        #expect(candidates.contains { $0.kind == .largeFile && $0.url == file1.standardizedFileURL })
        #expect(candidates.contains { $0.kind == .largeFile && $0.url == file2.standardizedFileURL })
    }

    @Test
    func duplicateFileDetectionGroupsBySizeThenHashesOnlyCollisions() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let fileA = downloads.appendingPathComponent("photo.jpg")
        let fileB = downloads.appendingPathComponent("photo-copy.jpg")
        let fileC = downloads.appendingPathComponent("unique.txt")

        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, fileA.path, fileB.path, fileC.path]
        mock.directoryContents[downloads.path] = [fileA, fileB, fileC]
        mock.fileAttributes[fileA.path] = [.size: NSNumber(value: 2048)]
        mock.fileAttributes[fileB.path] = [.size: NSNumber(value: 2048)]
        mock.fileAttributes[fileC.path] = [.size: NSNumber(value: 1024)]

        let contentAB = Data(repeating: 0xAB, count: 2048)
        let contentC = Data(repeating: 0xCD, count: 1024)
        mock.fileContentsData[fileA.path] = contentAB
        mock.fileContentsData[fileB.path] = contentAB
        mock.fileContentsData[fileC.path] = contentC

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.duplicateFile],
            options: DiskCleanupScanOptions(userFileMaxDepth: 1)
        )

        #expect(candidates.count == 1)
        #expect(candidates.first?.kind == .duplicateFile)
        #expect(candidates.first?.url == fileB.standardizedFileURL)
        #expect(candidates.first?.detail?.contains("photo.jpg") == true)
    }

    @Test
    func recursiveDiskImageScanFindsNestedInstallersButIgnoresOrdinaryArchives() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let nested = downloads.appendingPathComponent("installers")
        let dmg = nested.appendingPathComponent("App.dmg")
        let pkg = downloads.appendingPathComponent("Tool.pkg")
        let archive = downloads.appendingPathComponent("Tool.zip")

        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, nested.path, dmg.path, pkg.path, archive.path]
        mock.directoryContents[downloads.path] = [nested, pkg, archive]
        mock.directoryContents[nested.path] = [dmg]
        mock.fileAttributes[dmg.path] = [.size: NSNumber(value: 10_000_000)]
        mock.fileAttributes[pkg.path] = [.size: NSNumber(value: 5_000_000)]
        mock.fileAttributes[archive.path] = [.size: NSNumber(value: 4_000_000)]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.diskImage],
            options: DiskCleanupScanOptions(userFileMaxDepth: 3)
        )

        #expect(candidates.count == 2)
        #expect(candidates.contains { $0.url == dmg.standardizedFileURL && $0.kind == .diskImage })
        #expect(candidates.contains { $0.url == pkg.standardizedFileURL && $0.kind == .diskImage })
        #expect(!candidates.contains { $0.url == archive.standardizedFileURL })
    }

    @Test
    func streamingUnfinishedDownloadScanFiltersRecentFiles() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")
        let stale = downloads.appendingPathComponent("movie.crdownload")
        let recent = downloads.appendingPathComponent("document.download")
        let now = Date(timeIntervalSince1970: 2_000_000_000)

        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path, stale.path, recent.path]
        mock.directoryContents[downloads.path] = [stale, recent]
        mock.fileAttributes[stale.path] = [
            .size: NSNumber(value: 4096),
            .modificationDate: now.addingTimeInterval(-5 * 24 * 3600),
        ]
        mock.fileAttributes[recent.path] = [
            .size: NSNumber(value: 2048),
            .modificationDate: now.addingTimeInterval(-1 * 24 * 3600),
        ]

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.unfinishedDownload],
            options: DiskCleanupScanOptions(
                unfinishedDownloadAge: 3 * 24 * 3600,
                userFileMaxDepth: 2,
                referenceDate: now
            )
        )

        #expect(candidates.count == 1)
        #expect(candidates.first?.url == stale.standardizedFileURL)
        #expect(candidates.first?.kind == .unfinishedDownload)
    }

    @Test
    func duplicateDetectionRejectsSameSizeDifferentContent() {
        let mock = MockFileManager()
        let home = URL(fileURLWithPath: "/Users/test")
        let downloads = home.appendingPathComponent("Downloads")

        mock.homeDirectory = home
        mock.searchPathResults = [
            .downloadsDirectory: [downloads],
            .trashDirectory: [home.appendingPathComponent(".Trash")],
        ]
        mock.existingPaths = [downloads.path]
        mock.directoryContents[downloads.path] = []

        var files: [URL] = []
        for i in 0..<100 {
            let file = downloads.appendingPathComponent("file\(i).dat")
            files.append(file)
            mock.existingPaths.insert(file.path)
            let size = UInt64((i % 10 + 1) * 1024)
            mock.fileAttributes[file.path] = [.size: NSNumber(value: size)]
            mock.fileContentsData[file.path] = Data(repeating: UInt8(i % 256), count: Int(size))
        }
        mock.directoryContents[downloads.path] = files

        let candidates = SystemDiskCleanup.scanCandidates(
            fileManager: mock,
            kinds: [.duplicateFile],
            options: DiskCleanupScanOptions(userFileMaxDepth: 1)
        )

        #expect(candidates.isEmpty)
    }

}
