import Foundation
import CoreAudio
import Testing

@testable import ZislaKit

struct AudioPlaybackMonitorTests {
    @Test @MainActor
    func blockedListenerSetupDoesNotBlockStartupOrAccumulateRefreshTasks() async throws {
        let registration = AudioPlaybackRegistrationFixture(blocksFirstAdd: true)
        let current = source(id: "audio", pids: [101], bundleIdentifier: "fixture.audio")
        let monitor = AudioPlaybackMonitor(readSources: { ([11], [current]) },
                                           workerRegisterProperty: { registration.register($0, $1, $2, $3) },
                                           applicationNotifications: NotificationCenter(), scheduleRefresh: { _ in {} })
        defer { monitor.stop(); registration.release() }
        monitor.start()
        try await registration.wait { $0.count == 1 }
        #expect(!registration.calledOnMainThread)
        for _ in 0..<20 { monitor.refresh() }
        #expect(monitor.sources == [current])
        registration.release()
        try await registration.wait { $0.filter(\.adding).count == 2 }
        #expect(registration.events.filter(\.adding).count == 2)
        #expect(Set(registration.events.filter(\.adding).map(\.object)) == [AudioObjectID(kAudioObjectSystemObject), 11])
    }

    @Test @MainActor
    func stoppingDuringListenerSetupReleasesTheMonitorAndCleansTheLateRegistration() async throws {
        let registration = AudioPlaybackRegistrationFixture(blocksFirstAdd: true)
        var monitor: AudioPlaybackMonitor? = AudioPlaybackMonitor(readSources: { ([], []) },
                                                                  workerRegisterProperty: { registration.register($0, $1, $2, $3) },
                                                                  applicationNotifications: NotificationCenter(), scheduleRefresh: { _ in {} })
        defer { monitor?.stop(); registration.release() }
        monitor?.start()
        try await registration.wait { $0.count == 1 }
        weak let releasedMonitor = monitor
        monitor = nil
        #expect(releasedMonitor == nil)
        registration.release()
        try await registration.wait { $0.count == 2 }
        #expect(registration.events.map(\.adding) == [true, false])
        #expect(registration.events.allSatisfy { $0.object == AudioObjectID(kAudioObjectSystemObject) })
        #expect(!registration.calledOnMainThread)
    }

    @Test @MainActor
    func failedListenerRegistrationRetriesOnRefreshAndRecoveryStillPublishesSources() async throws {
        let registration = AudioPlaybackRegistrationFixture()
        registration.refusesAdds = true
        var current: [AudioPlaybackSource] = []
        let monitor = AudioPlaybackMonitor(readSources: { ([11], current) },
                                           workerRegisterProperty: { registration.register($0, $1, $2, $3) },
                                           applicationNotifications: NotificationCenter(), scheduleRefresh: { _ in {} })
        defer { monitor.stop() }
        monitor.start()
        try await registration.wait { $0.count >= 2 }
        #expect(monitor.sources.isEmpty)
        registration.refusesAdds = false
        current = [source(id: "recovered-audio", pids: [101], bundleIdentifier: "fixture.audio")]
        monitor.refresh()
        try await registration.wait {
            Set($0.filter { $0.adding && $0.result == noErr }.map(\.object)) == [AudioObjectID(kAudioObjectSystemObject), 11]
        }
        #expect(monitor.sources == current)
        let successfulAdds = registration.events.filter { $0.adding && $0.result == noErr }
        #expect(Set(successfulAdds.map(\.object)) == [AudioObjectID(kAudioObjectSystemObject), 11])
        monitor.stop()
        try await registration.wait { $0.filter { !$0.adding }.count == 2 }
        #expect(registration.events.filter { !$0.adding }.allSatisfy { $0.result == noErr })
    }

    @Test @MainActor
    func oldListenerCallbacksDoNotRefreshAReplacedSession() async throws {
        let registration = AudioPlaybackRegistrationFixture()
        var reads = 0
        let monitor = AudioPlaybackMonitor(readSources: { reads += 1; return ([], []) },
                                           workerRegisterProperty: { registration.register($0, $1, $2, $3) },
                                           applicationNotifications: NotificationCenter(), scheduleRefresh: { _ in {} })
        defer { monitor.stop() }
        monitor.start()
        try await registration.wait { $0.count == 1 }
        let old = try #require(registration.listener)
        monitor.stop()
        monitor.start()
        try await registration.wait { $0.count == 3 }
        let before = reads
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList,
                                                 mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        withUnsafePointer(to: &address) { old(1, $0) }
        #expect(reads == before)
        let latest = try #require(registration.listener)
        withUnsafePointer(to: &address) { latest(1, $0) }
        #expect(reads == before + 1)
    }

    @Test @MainActor
    func failedRemovalKeepsItsCleanupResponsibilityAfterTheMonitorIsReleased() async throws {
        let registration = AudioPlaybackRegistrationFixture()
        var monitor: AudioPlaybackMonitor? = AudioPlaybackMonitor(readSources: { ([], []) },
                                                                  workerRegisterProperty: { registration.register($0, $1, $2, $3) },
                                                                  applicationNotifications: NotificationCenter(), scheduleRefresh: { _ in {} })
        monitor?.start()
        try await registration.wait { $0.count == 1 }
        registration.failedRemovalsRemaining = 1
        weak let released = monitor
        monitor = nil
        #expect(released == nil)
        try await registration.wait { $0.filter { !$0.adding && $0.result == noErr }.count == 1 }
        let removals = registration.events.filter { !$0.adding }
        #expect(removals.map(\.result) == [kAudioHardwareUnspecifiedError, noErr])
        #expect(!registration.calledOnMainThread)
    }

    @Test @MainActor
    func consumersShareOnePollingAndListenerLifecycleWithoutStoppingEachOther() {
        let fixture = AudioPlaybackMonitorFixture()
        let backend = fixture.monitor
        let media = AudioPlaybackMonitor(sharedMonitor: backend)
        var mixer: AudioPlaybackMonitor? = AudioPlaybackMonitor(sharedMonitor: backend)
        defer { media.stop(); mixer?.stop() }
        let playing = source(id: "music", pids: [101], bundleIdentifier: "fixture.music")
        fixture.sources = [playing]
        fixture.objects = [11]
        media.start()
        mixer?.start()
        media.start()
        #expect(fixture.refreshEvents.count == 1)
        #expect(fixture.sourceReads == 1)
        #expect(fixture.propertyEvents.count == 2)
        #expect(media.sources == [playing])
        #expect(mixer?.sources == [playing])

        for _ in 0..<60 { fixture.fireRefresh() }
        #expect(fixture.sourceReads == 61, "Two consumers must share one reconciliation per second")
        media.stop()
        #expect(fixture.cancelledRefreshes.isEmpty)
        fixture.sources = []
        fixture.fireRefresh()
        #expect(mixer?.sources.isEmpty == true)
        #expect(media.sources.isEmpty)
        fixture.sources = [playing]
        mixer?.refresh()
        #expect(mixer?.sources == [playing])

        weak let released = mixer
        mixer = nil
        #expect(released == nil)
        #expect(fixture.observedObjects.isEmpty)
        #expect(fixture.cancelledRefreshes == [0])
        fixture.sources = []
        media.start()
        #expect(media.sources.isEmpty, "Restart cannot restore a stopped backend's old sources")
        #expect(fixture.refreshEvents.count == 2)
    }

    @Test @MainActor
    func aConsumerStoppedDuringPublicationCannotReceiveTheSameSnapshot() {
        let fixture = AudioPlaybackMonitorFixture()
        let first = AudioPlaybackMonitor(sharedMonitor: fixture.monitor)
        let second = AudioPlaybackMonitor(sharedMonitor: fixture.monitor)
        defer { first.stop(); second.stop() }
        first.start()
        second.start()
        var publications = 0
        first.onSourcesChanged = { if !$0.isEmpty { publications += 1; second.stop() } }
        second.onSourcesChanged = { if !$0.isEmpty { publications += 1; first.stop() } }
        fixture.sources = [source(id: "music", pids: [101], bundleIdentifier: "fixture.music")]
        fixture.fireRefresh()
        #expect(first.sources.isEmpty != second.sources.isEmpty,
                "The first consumer to receive playback stops the other before its queued publication")
        #expect(publications == 1, "A stopped consumer must reject the backend's already queued snapshot")
    }

    @Test @MainActor
    func sharedConsumersRecoverMissedEventsWhenPropertyRegistrationFails() {
        let fixture = AudioPlaybackMonitorFixture()
        fixture.refusesProperties = true
        fixture.sources = [source(id: "music", pids: [101], bundleIdentifier: "fixture.music")]
        let media = AudioPlaybackMonitor(sharedMonitor: fixture.monitor)
        let mixer = AudioPlaybackMonitor(sharedMonitor: fixture.monitor)
        defer { media.stop(); mixer.stop() }
        media.start()
        mixer.start()
        #expect(media.sources == fixture.sources && mixer.sources == fixture.sources)
        #expect(fixture.refreshEvents.count == 1)
        fixture.sources = []
        fixture.fireRefresh()
        #expect(media.sources.isEmpty && mixer.sources.isEmpty)
        media.stop()
        fixture.sources = [source(id: "video", pids: [202], bundleIdentifier: "fixture.video")]
        fixture.fireRefresh()
        #expect(mixer.sources == fixture.sources && media.sources.isEmpty)
        mixer.stop()
        #expect(fixture.cancelledRefreshes == [0])
        #expect(fixture.observedObjects.isEmpty)
    }

    @Test @MainActor
    func slowSystemQueriesLeaveTheMainThreadFreeAndCoalesceRefreshes() async {
        let reader = AudioPlaybackProcessReaderFixture()
        let fixture = AudioPlaybackMonitorFixture()
        let monitor = fixture.makeMonitor(readProcesses: { reader.read() })
        defer { monitor.stop(); reader.release() }
        var started = reader.started.makeAsyncIterator()
        var applied = fixture.processesApplied.makeAsyncIterator()
        monitor.start()
        #expect(await started.next() == 1)

        for _ in 0..<20 { monitor.refresh() }
        #expect(!reader.readOnMainThread)
        #expect(fixture.observedObjects == [AudioObjectID(kAudioObjectSystemObject)])
        reader.release()
        #expect(await applied.next() == 11)
        #expect(await started.next() == 2)
        #expect(reader.readCount == 2)
        reader.release()
        #expect(await applied.next() == 12)
        #expect(reader.readCount == 2)
    }

    @Test @MainActor
    func aStoppedSystemQueryCannotPublishIntoTheNextSession() async {
        let reader = AudioPlaybackProcessReaderFixture()
        let fixture = AudioPlaybackMonitorFixture()
        let monitor = fixture.makeMonitor(readProcesses: { reader.read() })
        defer { monitor.stop(); reader.release() }
        var started = reader.started.makeAsyncIterator()
        var applied = fixture.processesApplied.makeAsyncIterator()
        monitor.start()
        #expect(await started.next() == 1)
        monitor.stop()
        monitor.start()
        reader.release()
        #expect(await started.next() == 2)
        reader.release()
        #expect(await applied.next() == 12)
        #expect(!fixture.observedObjects.contains(11))
        #expect(fixture.observedObjects == [AudioObjectID(kAudioObjectSystemObject), 12])
    }

    @Test @MainActor
    func aBlockedSystemQueryDoesNotRetainTheStoppedMonitor() async {
        let reader = AudioPlaybackProcessReaderFixture()
        let fixture = AudioPlaybackMonitorFixture()
        var monitor: AudioPlaybackMonitor? = fixture.makeMonitor(readProcesses: { reader.read() })
        var started = reader.started.makeAsyncIterator()
        monitor?.start()
        #expect(await started.next() == 1)
        weak let released = monitor
        monitor = nil
        #expect(released == nil)
        #expect(fixture.observedObjects.isEmpty)
        reader.release()
    }

    @Test @MainActor
    func stoppedOutputDisappearsWithoutAPropertyNotification() {
        let fixture = AudioPlaybackMonitorFixture()
        defer { fixture.monitor.stop() }
        let youku = source(id: "youku", pids: [101], bundleIdentifier: "com.example.youku")
        fixture.sources = [youku]
        fixture.objects = [11]
        fixture.monitor.start()
        #expect(fixture.monitor.sources == [youku])

        fixture.sources = []
        fixture.objects = []
        fixture.fireRefresh()

        #expect(fixture.monitor.sources.isEmpty, "停止播放且没有 HAL 通知时，音量列表也必须移除应用")
        #expect(!fixture.observedObjects.contains(11), "退出的音频对象不能留下监听")
    }

    @Test @MainActor
    func resumedOutputAppearsWithoutAPropertyNotification() {
        let fixture = AudioPlaybackMonitorFixture()
        defer { fixture.monitor.stop() }
        fixture.monitor.start()
        let youku = source(id: "youku", pids: [102], bundleIdentifier: "com.example.youku")

        fixture.sources = [youku]
        fixture.objects = [12]
        fixture.fireRefresh()

        #expect(fixture.monitor.sources == [youku], "空列表仍须发现没有 HAL 通知的重新播放")
    }

    @Test @MainActor
    func unchangedRefreshesDoNotRepublishOrDuplicateMonitoring() {
        let fixture = AudioPlaybackMonitorFixture()
        defer { fixture.monitor.stop() }
        fixture.sources = [source(id: "youku", pids: [101], bundleIdentifier: "com.example.youku")]
        fixture.objects = [11]
        var changes: [[AudioPlaybackSource]] = []
        fixture.monitor.onSourcesChanged = { changes.append($0) }
        fixture.monitor.start()
        fixture.monitor.start()
        fixture.fireRefresh()
        fixture.fireRefresh()

        #expect(changes == [fixture.sources])
        #expect(fixture.refreshEvents.count == 1, "重复 start 不能创建第二个复核任务")
        #expect(fixture.observedObjects == [AudioObjectID(kAudioObjectSystemObject), 11])
    }

    @Test @MainActor
    func refusedPropertyListenersStillRecoverAndStopCleanly() {
        let fixture = AudioPlaybackMonitorFixture()
        fixture.refusesProperties = true
        fixture.sources = [source(id: "youku", pids: [101], bundleIdentifier: "com.example.youku")]
        fixture.objects = [11]
        fixture.monitor.start()
        fixture.sources = []
        fixture.fireRefresh()

        #expect(fixture.monitor.sources.isEmpty)
        fixture.monitor.stop()
        #expect(fixture.observedObjects.isEmpty)
        #expect(fixture.cancelledRefreshes == [0])
    }

    @Test @MainActor
    func callbacksQueuedBeforeStopCannotRepublishOrCrossAReplacedSession() {
        let fixture = AudioPlaybackMonitorFixture()
        defer { fixture.monitor.stop() }
        fixture.sources = [source(id: "youku", pids: [101], bundleIdentifier: "com.example.youku")]
        fixture.objects = [11]
        fixture.monitor.start()
        let oldProperty = fixture.propertyEvents.first?.1
        fixture.monitor.stop()
        fixture.fireRefresh(at: 0)
        fixture.fireProperty(oldProperty)

        #expect(fixture.monitor.sources.isEmpty, "已停止的监听回调不能重新发布应用")
        #expect(fixture.observedObjects.isEmpty)
        #expect(fixture.cancelledRefreshes == [0])

        fixture.sources = []
        fixture.objects = []
        fixture.monitor.start()
        fixture.sources = [source(id: "other", pids: [201], bundleIdentifier: "com.example.other")]
        fixture.objects = [21]
        fixture.fireRefresh(at: 0)
        fixture.fireProperty(oldProperty)
        #expect(fixture.monitor.sources.isEmpty, "上一会话的回调不能进入重新启动的会话")
        fixture.fireRefresh(at: 1)
        #expect(fixture.monitor.sources == fixture.sources)
    }

    @Test @MainActor
    func releasingTheMonitorCancelsRefreshAndRemovesListeners() {
        let fixture = AudioPlaybackMonitorFixture()
        fixture.objects = [11]
        var monitor: AudioPlaybackMonitor? = fixture.makeMonitor()
        monitor?.start()
        weak let released = monitor

        monitor = nil

        #expect(released == nil)
        #expect(fixture.cancelledRefreshes == [0], "释放监控对象也必须取消复核任务")
        #expect(fixture.observedObjects.isEmpty)
    }

    @Test @MainActor
    func refreshingStoppedOutputRemovesTheMixerRowAndResumingRestoresItsVolume() throws {
        let fixture = AudioPlaybackMonitorFixture()
        let youku = source(id: "youku", pids: [101], bundleIdentifier: "com.example.youku")
        fixture.sources = [youku]
        fixture.objects = [11]
        let suite = "Zisla.AudioPlaybackMixer.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let backend = AudioPlaybackMixerBackendStub()
        let service = ApplicationVolumeMixerService(
            monitor: fixture.monitor, backend: backend,
            ownProcessIdentifier: -1, ownBundleIdentifier: "fixture.zisla", defaults: defaults
        )
        defer { service.stop() }
        service.start()
        service.setVolume(0.35, for: "youku")

        fixture.sources = []
        fixture.objects = []
        fixture.fireRefresh()

        #expect(service.applications.isEmpty, "停止输出复核必须直接移除混音器中的旧应用")
        #expect(backend.requests.isEmpty, "移除应用也必须释放音频控制请求")
        fixture.sources = [youku]
        fixture.objects = [11]
        fixture.fireRefresh()
        #expect(service.applications.first?.volume == 0.35)
        #expect(service.applications.first?.isControlled == true)
        #expect(backend.requests == [ApplicationVolumeRequest(id: "youku", processIdentifiers: [101], gain: 0.35)])
    }

    @Test
    func activatedProcessWinsBeforeBundleFallback() {
        let sources = [
            source(id: "music", pids: [101], bundleIdentifier: "com.example.music"),
            source(id: "video", pids: [202], bundleIdentifier: "com.example.video"),
        ]

        #expect(
            AudioPlaybackMonitor.sourceID(
                processIdentifier: 202,
                bundleIdentifier: "com.example.music",
                sources: sources
            ) == "video"
        )
        #expect(
            AudioPlaybackMonitor.sourceID(
                processIdentifier: nil,
                bundleIdentifier: "com.example.video",
                sources: sources
            ) == "video"
        )
    }

    @Test
    func unknownActivatedProcessClearsThePreviousSourcePreference() {
        let sources = [
            source(id: "music", pids: [101], bundleIdentifier: "com.example.music"),
        ]

        #expect(
            AudioPlaybackMonitor.sourceID(
                processIdentifier: 404,
                bundleIdentifier: "com.example.unknown",
                sources: sources
            ) == nil
        )
    }

    private func source(
        id: String,
        pids: [pid_t],
        bundleIdentifier: String
    ) -> AudioPlaybackSource {
        AudioPlaybackSource(
            id: id,
            processIdentifiers: pids,
            bundleIdentifier: bundleIdentifier,
            applicationName: id,
            iconData: nil,
            isFrontmost: false
        )
    }
}

@MainActor
private final class AudioPlaybackMixerBackendStub: ApplicationVolumeMixing {
    var isSupported = true
    var playingApplications: Set<String> = []
    var onOutputChanged: (@MainActor () -> Void)?
    var onControlFailure: (@MainActor (String, ApplicationVolumeFailure) -> Void)?
    var onPlaybackChanged: (@MainActor (Set<String>) -> Void)?
    var requests: [ApplicationVolumeRequest] = []

    func start() {}
    func stop(waitForHardware: Bool) { requests = []; playingApplications = [] }
    func apply(
        _ requests: [ApplicationVolumeRequest], retryingApplication: String?,
        completion: @escaping @MainActor ([String: ApplicationVolumeFailure]) -> Void
    ) {
        self.requests = requests
        let next = Set(requests.map(\.id))
        let changed = next != playingApplications
        playingApplications = next
        completion([:])
        if changed { onPlaybackChanged?(next) }
    }
}

@MainActor
private final class AudioPlaybackMonitorFixture {
    var sources: [AudioPlaybackSource] = []
    var objects: [AudioObjectID] = []
    var refusesProperties = false
    var observedObjects: Set<AudioObjectID> = []
    var propertyEvents: [(AudioObjectPropertyAddress, AudioObjectPropertyListenerBlock)] = []
    var refreshEvents: [@MainActor @Sendable () -> Void] = []
    var cancelledRefreshes: Set<Int> = []
    var sourceReads = 0
    let processesApplied: AsyncStream<AudioObjectID>
    private let appliedContinuation: AsyncStream<AudioObjectID>.Continuation

    init() {
        (processesApplied, appliedContinuation) = AsyncStream.makeStream()
    }

    lazy var monitor = makeMonitor()

    func makeMonitor(readProcesses: AudioPlaybackMonitor.ProcessReading? = nil) -> AudioPlaybackMonitor {
        let readSources: AudioPlaybackMonitor.SourceReading?
        if readProcesses == nil {
            readSources = { [unowned self] in
                sourceReads += 1
                return (objects, sources)
            }
        } else {
            readSources = nil
        }
        return AudioPlaybackMonitor(
            readSources: readSources,
            readProcesses: readProcesses ?? { ([], []) },
            registerProperty: { [unowned self] object, address, event, adding in
                if adding {
                    guard !refusesProperties else { return kAudioHardwareBadObjectError }
                    observedObjects.insert(object)
                    propertyEvents.append((address, event))
                    if object != AudioObjectID(kAudioObjectSystemObject) { appliedContinuation.yield(object) }
                } else {
                    observedObjects.remove(object)
                }
                return noErr
            },
            applicationNotifications: NotificationCenter(),
            scheduleRefresh: { [unowned self] event in
                let index = refreshEvents.count
                refreshEvents.append(event)
                return { [unowned self] in cancelledRefreshes.insert(index) }
            }
        )
    }

    func fireRefresh(at index: Int = 0) {
        if refreshEvents.indices.contains(index) { refreshEvents[index]() }
    }

    func fireProperty(_ event: AudioObjectPropertyListenerBlock?) {
        var address = CoreAudioVolumeHardware.address(kAudioHardwarePropertyProcessObjectList)
        withUnsafePointer(to: &address) { event?(1, $0) }
    }
}

private final class AudioPlaybackRegistrationFixture: @unchecked Sendable {
    struct Event {
        let object: AudioObjectID
        let adding: Bool
        let result: OSStatus
    }

    private let lock = NSLock()
    private let gate = DispatchSemaphore(value: 0)
    private let blocksFirstAdd: Bool
    private var recorded: [Event] = []
    private var usedMainThread = false
    private var refuses = false
    private var failedRemovals = 0
    private var savedListener: AudioObjectPropertyListenerBlock?

    init(blocksFirstAdd: Bool = false) { self.blocksFirstAdd = blocksFirstAdd }

    var events: [Event] { lock.withLock { recorded } }
    var calledOnMainThread: Bool { lock.withLock { usedMainThread } }
    var listener: AudioObjectPropertyListenerBlock? { lock.withLock { savedListener } }
    var refusesAdds: Bool {
        get { lock.withLock { refuses } }
        set { lock.withLock { refuses = newValue } }
    }
    var failedRemovalsRemaining: Int {
        get { lock.withLock { failedRemovals } }
        set { lock.withLock { failedRemovals = newValue } }
    }

    func register(_ object: AudioObjectID, _ address: AudioObjectPropertyAddress,
                  _ listener: @escaping AudioObjectPropertyListenerBlock, _ adding: Bool) -> OSStatus {
        let (shouldBlock, result) = lock.withLock {
            usedMainThread = usedMainThread || Thread.isMainThread
            let block = blocksFirstAdd && recorded.isEmpty && adding
            let result: OSStatus
            if !adding && failedRemovals > 0 {
                failedRemovals -= 1
                result = kAudioHardwareUnspecifiedError
            } else {
                result = adding && refuses ? kAudioHardwareBadObjectError : noErr
            }
            if adding && result == noErr { savedListener = listener }
            recorded.append(Event(object: object, adding: adding, result: result))
            return (block, result)
        }
        if shouldBlock { _ = gate.wait(timeout: .now() + 3) }
        return result
    }

    func release() { gate.signal() }

    @MainActor
    func wait(_ predicate: ([Event]) -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(2)
        while !predicate(events), ContinuousClock.now < deadline { await Task.yield() }
        try #require(predicate(events), "The serialized property worker must complete the expected operation")
    }
}

private final class AudioPlaybackProcessReaderFixture: @unchecked Sendable {
    let started: AsyncStream<Int>
    private let continuation: AsyncStream<Int>.Continuation
    private let gate = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var count = 0
    private var usedMainThread = false

    init() {
        (started, continuation) = AsyncStream.makeStream()
    }

    var readCount: Int { lock.withLock { count } }
    var readOnMainThread: Bool { lock.withLock { usedMainThread } }

    func read() -> (objects: [AudioObjectID], pids: [pid_t]) {
        let index = lock.withLock {
            count += 1
            usedMainThread = usedMainThread || Thread.isMainThread
            return count
        }
        continuation.yield(index)
        _ = gate.wait(timeout: .now() + 3)
        return ([AudioObjectID(10 + index)], [])
    }

    func release() { gate.signal() }
}
