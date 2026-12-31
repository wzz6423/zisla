import Combine
import Foundation
import IOKit.pwr_mgt
import ZislaCore

/// IOPM assertion abstraction for unit test injection.
@MainActor
public protocol PowerAssertionManaging: AnyObject {
    func create(
        type: CFString,
        name: CFString,
        level: IOPMAssertionLevel,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn

    func createTimed(type: CFString, name: CFString, timeout: TimeInterval, assertionID: inout IOPMAssertionID) -> IOReturn
    func release(assertionID: IOPMAssertionID) -> IOReturn
}

@MainActor
public final class IOPMPowerAssertionManager: PowerAssertionManaging {
    public init() {}

    public func create(
        type: CFString,
        name: CFString,
        level: IOPMAssertionLevel,
        assertionID: inout IOPMAssertionID
    ) -> IOReturn {
        IOPMAssertionCreateWithName(type, level, name, &assertionID)
    }

    public func createTimed(type: CFString, name: CFString, timeout: TimeInterval, assertionID: inout IOPMAssertionID) -> IOReturn {
        // Turn off the assertion in powerd on timeout, even if the app cannot run its cleanup task.
        IOPMAssertionCreateWithDescription(
            type, name,
            nil, nil, nil, timeout,
            kIOPMAssertionTimeoutActionTurnOff as CFString,
            &assertionID
        )
    }

    public func release(assertionID: IOPMAssertionID) -> IOReturn {
        IOPMAssertionRelease(assertionID)
    }
}

/// Manages display-on and idle-system-sleep-prevention assertions.
/// - Display on: `kIOPMAssertPreventUserIdleDisplaySleep`
/// - Prevent idle system sleep: `kIOPMAssertPreventUserIdleSystemSleep`
/// Manual and timed keep-awake share the system sleep override for lid closure.
@MainActor
public final class PowerAssertionController: ObservableObject {
    typealias TimedIdleSleepExpiryScheduler = @MainActor (
        ContinuousClock.Instant, @escaping @MainActor () async -> Void
    ) -> Task<Void, Never>

    private struct TimedIdleSleepRequest {
        let id: UUID
        var assertionIDs: [IOPMAssertionID]
        let deadline: ContinuousClock.Instant
        let expiryTask: Task<Void, Never>
        var restoreRetry: Task<Void, Never>?
        var restoreRetryDelay = 1
    }

    private static let timedRestoreError = "无法恢复休眠设置，请重试结束计时。"
    public static let clamshellLimitationHint =
        AppLocalization.text("macOS 仍可能因合盖、低电量、用户主动休眠或硬件策略进入睡眠；外接显示器并接通电源时可获得系统原生 clamshell 支持。")
    public static let timedIdleSleepDefaultDuration: TimeInterval = 30 * 60

    @Published public private(set) var keepDisplayAwake = false
    @Published public private(set) var preventIdleSystemSleep = false
    @Published public private(set) var timedIdleSleepPreventionEnabled = false
    @Published public private(set) var isChangingDisplayAwake = false
    @Published public var displayAwakeError: String?
    @Published private var timedIdleSleepRequest: TimedIdleSleepRequest?

    public var timedIdleSleepDeadline: ContinuousClock.Instant? { timedIdleSleepRequest?.deadline }

    private let manager: any PowerAssertionManaging
    private let startLidClosedSession: @Sendable (LidClosedDisplaySessionMode) async throws -> any LidClosedDisplaySession
    private let applyManualLidSleep: @Sendable (Bool) async throws -> Void
    private let readSystemSleepDisabled: @Sendable () async throws -> Bool
    private let scheduleTimedIdleSleepExpiry: TimedIdleSleepExpiryScheduler
    private var lidClosedSession: (session: any LidClosedDisplaySession, mode: LidClosedDisplaySessionMode)?
    private var hasManualLidSleepOverride = false
    private var timedCancellationPending = false
    private var displayRequestRevision = 0
    private var displayAssertionID: IOPMAssertionID = 0
    private var activityDisplayAssertionID: IOPMAssertionID = 0
    private var systemAssertionID: IOPMAssertionID = 0
    private var hasDisplayAssertion = false
    private var hasActivityDisplayAssertion = false
    private var hasSystemAssertion = false
    private var aiActivityActive = false

    public convenience init() {
        self.init(manager: IOPMPowerAssertionManager())
    }

    public convenience init(manager: any PowerAssertionManaging) {
        self.init(
            manager: manager,
            startLidClosedSession: { mode in
                try await Task.detached(priority: .userInitiated) {
                    try PMSetLidClosedDisplaySession.start(mode: mode)
                }.value
            },
            applyManualLidSleep: { disabled in
                try await Task.detached(priority: .userInitiated) {
                    try PMSetLidClosedDisplaySession.applyManual(disabled: disabled)
                }.value
            },
            readSystemSleepDisabled: {
                try await Task.detached(priority: .utility) {
                    try PMSetLidClosedDisplaySession.readSleepDisabled()
                }.value
            }
        )
    }

    init(
        manager: any PowerAssertionManaging,
        startLidClosedSession: @escaping @Sendable (LidClosedDisplaySessionMode) async throws -> any LidClosedDisplaySession,
        applyManualLidSleep: @escaping @Sendable (Bool) async throws -> Void = { _ in },
        readSystemSleepDisabled: @escaping @Sendable () async throws -> Bool = { false },
        scheduleTimedIdleSleepExpiry: @escaping TimedIdleSleepExpiryScheduler = { deadline, expire in
            Task {
                try? await Task.sleep(until: deadline, clock: .continuous)
                await expire()
            }
        }
    ) {
        self.manager = manager
        self.startLidClosedSession = startLidClosedSession
        self.applyManualLidSleep = applyManualLidSleep
        self.readSystemSleepDisabled = readSystemSleepDisabled
        self.scheduleTimedIdleSleepExpiry = scheduleTimedIdleSleepExpiry
    }

    isolated deinit {
        lidClosedSession?.session.cancel()
        // IOKit release is safe from any thread for teardown.
        if hasDisplayAssertion {
            _ = manager.release(assertionID: displayAssertionID)
        }
        if hasActivityDisplayAssertion {
            _ = manager.release(assertionID: activityDisplayAssertionID)
        }
        if hasSystemAssertion {
            _ = manager.release(assertionID: systemAssertionID)
        }
        if let request = timedIdleSleepRequest {
            releaseTimedIdleSleepRequest(request)
        }
    }

    public func setKeepDisplayAwake(_ enabled: Bool) {
        displayRequestRevision &+= 1
        if enabled {
            acquireDisplay()
        } else {
            hasManualLidSleepOverride = false
            if timedIdleSleepRequest == nil {
                lidClosedSession?.session.cancel()
                lidClosedSession = nil
            } else if let override = lidClosedSession, override.mode == .manual {
                do {
                    try setLidClosedSessionMode(.timed, for: override.session)
                } catch {
                    lidClosedSession?.mode = .timed
                }
            }
            releaseDisplay()
        }
        keepDisplayAwake = hasDisplayAssertion
    }

    public func setKeepDisplayAwakeIncludingLidClose(_ enabled: Bool) async {
        guard !isChangingDisplayAwake else { return }
        isChangingDisplayAwake = true
        displayAwakeError = nil
        displayRequestRevision &+= 1
        let revision = displayRequestRevision
        defer { finishDisplayAwakeChange() }

        if enabled {
            if lidClosedSession?.mode == .timed, timedIdleSleepRequest?.assertionIDs.isEmpty == true {
                displayAwakeError = Self.timedRestoreError
                return
            }
            let alreadyAwake = hasDisplayAssertion
            acquireDisplay()
            guard hasDisplayAssertion else {
                displayAwakeError = "无法开启合盖亮屏，请检查管理员授权后重试。"
                return
            }
            do {
                if let override = lidClosedSession {
                    if override.mode == .timed {
                        try setLidClosedSessionMode(.manual, for: override.session)
                    }
                } else {
                    try await applyManualLidSleep(true)
                }
                guard revision == displayRequestRevision else { return }
                hasManualLidSleepOverride = true
                keepDisplayAwake = true
            } catch {
                guard revision == displayRequestRevision else { return }
                if !alreadyAwake { releaseDisplay() }
                displayAwakeError = "无法开启合盖亮屏，请检查管理员授权后重试。"
            }
        } else {
            do {
                if let override = lidClosedSession {
                    if timedIdleSleepRequest == nil {
                        try await restoreLidSleep(override.session)
                        guard revision == displayRequestRevision else { return }
                        lidClosedSession = nil
                    } else if override.mode == .manual {
                        try setLidClosedSessionMode(.timed, for: override.session)
                    }
                } else if timedIdleSleepRequest == nil && hasManualLidSleepOverride {
                    try await applyManualLidSleep(false)
                }
                guard revision == displayRequestRevision else { return }
                hasManualLidSleepOverride = false
                releaseDisplay()
                keepDisplayAwake = false
            } catch {
                guard revision == displayRequestRevision else { return }
                displayAwakeError = "无法恢复休眠设置，请重试关闭保持亮屏。"
            }
        }
    }

    public func refreshManualKeepDisplayAwakeState() async {
        guard !isChangingDisplayAwake, timedIdleSleepRequest == nil else { return }
        let revision = displayRequestRevision
        guard let sleepDisabled = try? await readSystemSleepDisabled() else { return }
        guard revision == displayRequestRevision, !isChangingDisplayAwake, timedIdleSleepRequest == nil else { return }
        if sleepDisabled {
            hasManualLidSleepOverride = true
            acquireDisplay()
            keepDisplayAwake = true
        } else if hasManualLidSleepOverride {
            hasManualLidSleepOverride = false
            releaseDisplay()
            keepDisplayAwake = false
        }
    }

    public func setPreventIdleSystemSleep(_ enabled: Bool) {
        if enabled {
            acquireSystem()
            if hasSystemAssertion, aiActivityActive {
                acquireActivityDisplay()
            }
        } else {
            releaseActivityDisplay()
            releaseSystem()
        }
        preventIdleSystemSleep = hasSystemAssertion
    }

    public func setTimedIdleSleepPreventionEnabled(_ enabled: Bool) {
        timedIdleSleepPreventionEnabled = enabled
        if !enabled { requestTimedIdleSleepCancellation() }
    }

    public func startTimedIdleSleepPrevention(for duration: TimeInterval) async -> Bool {
        guard timedIdleSleepPreventionEnabled, timedIdleSleepRequest == nil, !isChangingDisplayAwake,
              (1...UserCareInterval.maximumSeconds).contains(duration) else { return false }
        isChangingDisplayAwake = true
        defer { finishDisplayAwakeChange() }

        let sessionMode: LidClosedDisplaySessionMode = hasManualLidSleepOverride ? .manual : .timed
        let newSession: (any LidClosedDisplaySession)?
        if lidClosedSession == nil {
            do {
                newSession = try await startLidClosedSession(sessionMode)
            } catch {
                return false
            }
        } else {
            newSession = nil
        }
        defer {
            if timedIdleSleepRequest == nil { newSession?.cancel() }
        }
        guard !timedCancellationPending, !Task.isCancelled else { return false }

        let deadline = ContinuousClock.now.advanced(by: .seconds(duration))
        var systemID: IOPMAssertionID = 0
        guard manager.createTimed(
            type: kIOPMAssertPreventUserIdleSystemSleep as CFString,
            name: "zisla Timed Prevent Idle Sleep" as CFString,
            timeout: duration,
            assertionID: &systemID
        ) == kIOReturnSuccess else {
            return false
        }
        var displayID: IOPMAssertionID = 0
        guard manager.createTimed(
            type: kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            name: "zisla Timed Keep Screen On" as CFString,
            timeout: duration,
            assertionID: &displayID
        ) == kIOReturnSuccess else {
            _ = manager.release(assertionID: systemID)
            return false
        }

        let id = UUID()
        let expiryTask = scheduleTimedIdleSleepExpiry(deadline) { [weak self] in
            guard !Task.isCancelled, let self, timedIdleSleepRequest?.id == id else { return }
            await cancelTimedIdleSleepPrevention()
        }
        if let newSession { lidClosedSession = (newSession, sessionMode) }
        timedIdleSleepRequest = TimedIdleSleepRequest(
            id: id, assertionIDs: [displayID, systemID], deadline: deadline, expiryTask: expiryTask
        )
        return true
    }

    public func cancelTimedIdleSleepPrevention() async {
        guard !isChangingDisplayAwake else {
            timedCancellationPending = true
            return
        }
        guard let request = timedIdleSleepRequest else { return }
        releaseTimedIdleSleepRequest(request)
        timedIdleSleepRequest?.assertionIDs = []
        timedIdleSleepRequest?.restoreRetry = nil
        if let override = lidClosedSession, override.mode == .timed {
            isChangingDisplayAwake = true
            do {
                defer {
                    timedCancellationPending = false
                    isChangingDisplayAwake = false
                }
                try await restoreLidSleep(override.session)
            } catch {
                guard timedIdleSleepRequest?.id == request.id else { return }
                if displayAwakeError != Self.timedRestoreError { displayAwakeError = Self.timedRestoreError }
                scheduleTimedSleepRestoreRetry()
                return
            }
            guard timedIdleSleepRequest?.id == request.id else { return }
            lidClosedSession = nil
        } else if let override = lidClosedSession, override.mode == .manual {
            // Preserve the manual sleep override; closing the helper frees its lock for future one-shot disables.
            override.session.cancel()
            lidClosedSession = nil
        } else if !hasDisplayAssertion {
            lidClosedSession?.session.cancel()
            lidClosedSession = nil
        }
        timedIdleSleepRequest = nil
        if displayAwakeError == Self.timedRestoreError { displayAwakeError = nil }
    }

    private func scheduleTimedSleepRestoreRetry() {
        guard let request = timedIdleSleepRequest else { return }
        let retryAt = ContinuousClock.now.advanced(by: .seconds(request.restoreRetryDelay))
        timedIdleSleepRequest?.restoreRetry = scheduleTimedIdleSleepExpiry(retryAt) { [weak self] in
            guard !Task.isCancelled, let self, timedIdleSleepRequest?.id == request.id else { return }
            timedIdleSleepRequest?.restoreRetry = nil
            await cancelTimedIdleSleepPrevention()
        }
        timedIdleSleepRequest?.restoreRetryDelay = min(request.restoreRetryDelay * 2, 30)
    }

    private func requestTimedIdleSleepCancellation() {
        if isChangingDisplayAwake {
            timedCancellationPending = true
        } else if let id = timedIdleSleepRequest?.id {
            Task { [weak self] in
                guard let self, timedIdleSleepRequest?.id == id else { return }
                await cancelTimedIdleSleepPrevention()
            }
        }
    }

    private func finishDisplayAwakeChange() {
        isChangingDisplayAwake = false
        if timedCancellationPending {
            timedCancellationPending = false
            requestTimedIdleSleepCancellation()
        }
    }

    private func setLidClosedSessionMode(_ mode: LidClosedDisplaySessionMode, for session: any LidClosedDisplaySession) throws {
        // Queue the mode and commit this owner in the same MainActor turn, before teardown can close the connection.
        try session.setMode(mode)
        lidClosedSession?.mode = mode
    }

    private func restoreLidSleep(_ session: any LidClosedDisplaySession) async throws {
        try await Task.detached(priority: .userInitiated) {
            try session.stop()
        }.value
    }

    private func releaseTimedIdleSleepRequest(_ request: TimedIdleSleepRequest, preservingRestoreRetry: Bool = false) {
        request.expiryTask.cancel()
        if !preservingRestoreRetry { request.restoreRetry?.cancel() }
        for id in request.assertionIDs {
            _ = manager.release(assertionID: id)
        }
    }

    /// Keeps the display awake while an AI task is active, but only when the user has
    /// enabled the separate idle-system-sleep prevention switch.
    public func setAIActivityActive(_ active: Bool) {
        aiActivityActive = active
        guard hasSystemAssertion, active else {
            releaseActivityDisplay()
            return
        }
        acquireActivityDisplay()
    }

    public func releaseAll(preservingTimedSleepRestore: Bool = false) {
        displayRequestRevision &+= 1
        let pendingRestore = preservingTimedSleepRestore && timedIdleSleepRequest != nil
        if !pendingRestore {
            lidClosedSession?.session.cancel()
            lidClosedSession = nil
            displayAwakeError = nil
            timedCancellationPending = isChangingDisplayAwake
        }
        releaseDisplay()
        releaseActivityDisplay()
        releaseSystem()
        if let request = timedIdleSleepRequest {
            releaseTimedIdleSleepRequest(request, preservingRestoreRetry: pendingRestore)
        }
        if pendingRestore {
            timedIdleSleepRequest?.assertionIDs = []
        } else {
            timedIdleSleepRequest = nil
        }
        aiActivityActive = false
        hasManualLidSleepOverride = false
        keepDisplayAwake = false
        preventIdleSystemSleep = false
    }

    private func acquireDisplay() {
        guard !hasDisplayAssertion else { return }
        var id: IOPMAssertionID = 0
        let result = manager.create(
            type: kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            name: "zisla Keep Screen On" as CFString,
            level: IOPMAssertionLevel(kIOPMAssertionLevelOn),
            assertionID: &id
        )
        if result == kIOReturnSuccess {
            displayAssertionID = id
            hasDisplayAssertion = true
        }
    }

    private func releaseDisplay() {
        guard hasDisplayAssertion else { return }
        _ = manager.release(assertionID: displayAssertionID)
        displayAssertionID = 0
        hasDisplayAssertion = false
    }

    private func acquireActivityDisplay() {
        guard !hasActivityDisplayAssertion else { return }
        var id: IOPMAssertionID = 0
        let result = manager.create(
            type: kIOPMAssertPreventUserIdleDisplaySleep as CFString,
            name: "zisla AI Activity Keep Screen On" as CFString,
            level: IOPMAssertionLevel(kIOPMAssertionLevelOn),
            assertionID: &id
        )
        if result == kIOReturnSuccess {
            activityDisplayAssertionID = id
            hasActivityDisplayAssertion = true
        }
    }

    private func releaseActivityDisplay() {
        guard hasActivityDisplayAssertion else { return }
        _ = manager.release(assertionID: activityDisplayAssertionID)
        activityDisplayAssertionID = 0
        hasActivityDisplayAssertion = false
    }

    private func acquireSystem() {
        guard !hasSystemAssertion else { return }
        var id: IOPMAssertionID = 0
        let result = manager.create(
            type: kIOPMAssertPreventUserIdleSystemSleep as CFString,
            name: "zisla Prevent Idle Sleep" as CFString,
            level: IOPMAssertionLevel(kIOPMAssertionLevelOn),
            assertionID: &id
        )
        if result == kIOReturnSuccess {
            systemAssertionID = id
            hasSystemAssertion = true
        }
    }

    private func releaseSystem() {
        guard hasSystemAssertion else { return }
        _ = manager.release(assertionID: systemAssertionID)
        systemAssertionID = 0
        hasSystemAssertion = false
    }
}
