import AppKit
import Combine
import CoreAudio
import AVFoundation
import ZislaCore
import ZislaKit

struct SystemAVHUD: Equatable {
    enum Value: Equatable {
        case outputVolume(Double, muted: Bool)
        case displayBrightness(Double)
        case keyboardBacklight(Double)
        case microphoneMuted(Bool)
        case capsLock(Bool)
    }

    let value: Value
    let style: SystemAVHUDStyle
    let displayID: CGDirectDisplayID?
    let createdAt: Date

    static func isSelected(
        createdAt: Date, notices: [IslandNotice], settings: FeatureSettings, systemMonitorAvailable: Bool
    ) -> Bool {
        let notice = IslandNotice(id: "system-av-hud", title: "", createdAt: createdAt)
        let candidates = notices + [notice]
        return SideNoticeLayoutEngine.selectedCompactStatusPriority(
            for: candidates, settings: settings, systemMonitorAvailable: systemMonitorAvailable
        ) == .transient && SideNoticeLayoutEngine.transientCompactPresentation(for: candidates)?.notice.id == notice.id
    }
}

enum SystemAVUsage: CaseIterable {
    case camera, microphone

    var id: String {
        switch self {
        case .camera: "system-av-camera-in-use"
        case .microphone: "system-av-microphone-in-use"
        }
    }

    var title: String {
        switch self {
        case .camera: "摄像头正在使用"
        case .microphone: "麦克风正在使用"
        }
    }

    private var symbol: String {
        switch self {
        case .camera: "video.fill"
        case .microphone: "mic.fill"
        }
    }

    @MainActor
    func updateNotice(in queue: SideNoticeQueue, active: Bool, locale: Locale) {
        if active {
            queue.enqueue(IslandNotice(
                id: id, title: AppLocalization.string(title, locale: locale),
                detail: self == .microphone ? AppLocalization.string("使用中", locale: locale) : nil,
                side: self == .camera ? .right : .left, symbolName: symbol
            ))
        } else {
            queue.remove(id: id)
        }
    }
}

@MainActor
final class SystemAVControls: ObservableObject {
    enum KeyAccess: Equatable {
        case inactive, inputMonitoringRequired, accessibilityRequired, unavailable, active
    }

    struct Hardware {
        var readOutput: @MainActor () -> SystemAVOutputLevel? = SystemAVHardware.outputLevel
        var setOutput: @MainActor (Double, AudioDeviceID) -> SystemAVOutputLevel? = SystemAVHardware.setOutputLevel
        var muteOutput: @MainActor (Bool, AudioDeviceID) -> SystemAVOutputLevel? = SystemAVHardware.setOutputMute
        var readBrightness: @MainActor () -> SystemAVDisplayLevel? = SystemAVHardware.displayLevel
        var setBrightness: @MainActor (Double, CGDirectDisplayID) -> SystemAVDisplayLevel? = SystemAVHardware.setDisplayLevel
        var readInput: @MainActor () -> SystemAVInputMute? = SystemAVHardware.inputMute
        var muteInput: @MainActor (Bool, AudioDeviceID) -> SystemAVInputMute? = SystemAVHardware.setInputMute
        var cameraInUse: @MainActor () -> Bool? = { SystemAVHardware.otherCameraIsInUse() }
        var microphoneInUse: @MainActor () -> Bool? = SystemAVHardware.otherMicrophoneIsInUse
        var keyboardBacklight: @MainActor () -> Double? = SystemAVHardware.keyboardBacklight
        var capsLock: @MainActor () -> Bool = { CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift) }
        var microphoneAuthorized: @MainActor () -> Bool = { AVCaptureDevice.authorizationStatus(for: .audio) == .authorized }
    }

    struct KeyHooks {
        var canListen: () -> Bool
        var canFilter: () -> Bool
        var setTap: (SystemAVKeyTap.Mode?, @escaping (SystemAVKey, Bool, Bool) -> Bool) -> Bool
        var setShortcut: (VoiceInputHotkeyPreset?, @escaping () -> Void) -> GlobalHotkeyRegistrationResult

        @MainActor
        static func live() -> Self {
            let tap = SystemAVKeyTap()
            let hotkey = GlobalHotkeyManager()
            return Self(canListen: { GlobalHotkeyManager.hasInputMonitoringAccess },
                        canFilter: { AccessibilityPermission.isTrusted },
                        setTap: { mode, handler in
                            guard let mode else {
                                tap.stop()
                                return false
                            }
                            return tap.start(mode: mode, handle: handler)
                        }, setShortcut: { preset, action in
                            guard let preset else {
                                hotkey.unregister()
                                return .registered
                            }
                            return hotkey.register(hotkey: preset, onKeyDown: action, onKeyUp: {})
                        })
        }
    }

    @Published private(set) var output: SystemAVOutputLevel?
    @Published private(set) var brightness: SystemAVDisplayLevel?
    @Published private(set) var input: SystemAVInputMute?
    @Published private(set) var hud: SystemAVHUD?
    @Published private(set) var keyAccess: KeyAccess = .inactive
    @Published private(set) var shortcutResult: GlobalHotkeyRegistrationResult?
    @Published private(set) var externalDisplays: [ExternalDisplayLevels] = []
    @Published private(set) var externalScanInProgress = false
    @Published private(set) var controlFailed = false
    @Published private var externalDrafts: [ExternalKey: Double] = [:]

    var onUsageChange: ((SystemAVUsage, Bool) -> Void)?
    var onShortcutFailure: (() -> Void)?
    var presentExpandedMicrophoneFeedback: ((Bool) -> Bool)?
    var canPresentHUD: (CGDirectDisplayID?) -> Bool = { _ in false }
    let microphoneSpectrum: AudioSpectrumService

    private let hardware: Hardware
    private let keys: KeyHooks
    private var settings = SystemAVControlSettings(enabled: false)
    private var suspended = false
    private var useState: [SystemAVUsage: Bool] = [:]
    private var microphoneInactiveSince: Date?
    private var microphoneUsageNoticeActive = false
    private var lastEffectiveInputID: UInt32?
    private var allowsMicrophoneShortcut = true
    private var requestedShortcut: VoiceInputHotkeyPreset?
    private var shortcutListeningAllowed = false
    private var pollTask: Task<Void, Never>?
    private var hudExpiry: Task<Void, Never>?
    private var backlightTask: Task<Void, Never>?
    private var backlightLevel: Double?
    private var capsLockState: Bool?
    private var microphoneMeterVisible = false
    private let pollInterval: Duration?
    private let now: () -> Date
    private let hudSleeper: @Sendable () async throws -> Void

    private let ddc = ExternalDisplayDDC()
    private var displaysOnPage: [CGDirectDisplayID]?
    private var externalScan: Task<Void, Never>?
    private var externalWrites: [ExternalKey: Task<Void, Never>] = [:]

    private struct ExternalKey: Hashable {
        let id: UInt64
        let control: ExternalDisplayControl
    }

    init(
        hardware: Hardware = .init(),
        keys: KeyHooks? = nil,
        microphoneSpectrum: AudioSpectrumService = .microphone,
        pollInterval: Duration? = .seconds(1),
        now: @escaping () -> Date = Date.init,
        hudSleeper: @escaping @Sendable () async throws -> Void = { try await Task.sleep(for: .milliseconds(1350)) }
    ) {
        self.hardware = hardware
        self.keys = keys ?? .live()
        self.microphoneSpectrum = microphoneSpectrum
        self.pollInterval = pollInterval
        self.now = now
        self.hudSleeper = hudSleeper
    }

    func configure(from features: FeatureSettings) {
        var controls = features.volumeMixerEnabled ? features.systemAVControls : .init(enabled: false)
        if !features.sideNoticesEnabled {
            controls.cameraNoticeEnabled = false
            controls.microphoneNoticeEnabled = false
        }
        configure(controls, allowsMicrophoneShortcut: features.recordingShortcutConflict(for: controls.microphoneMuteShortcut) == nil)
    }

    func configure(_ settings: SystemAVControlSettings, allowsMicrophoneShortcut: Bool = true) {
        guard self.settings != settings || self.allowsMicrophoneShortcut != allowsMicrophoneShortcut else { return }
        self.allowsMicrophoneShortcut = allowsMicrophoneShortcut
        let previous = self.settings
        self.settings = settings
        controlFailed = false
        clearHUD()
        reconcile()
        if previous.externalDisplayControlsEnabled != settings.externalDisplayControlsEnabled
            || previous.outputVolumeEnabled != settings.outputVolumeEnabled
            || previous.displayBrightnessEnabled != settings.displayBrightnessEnabled {
            reloadExternalDisplays()
        }
    }

    func suspend(_ suspended: Bool) {
        guard self.suspended != suspended else { return }
        self.suspended = suspended
        clearHUD()
        reconcile()
        reloadExternalDisplays()
    }

    func stop() {
        configure(.init(enabled: false))
        suspend(true)
    }

    private func reconcile() {
        refresh()
        let needsPolling = !suspended && (settings.outputVolumeEnabled || settings.displayBrightnessEnabled
            || settings.microphoneMuteEnabled || settings.cameraNoticeEnabled || settings.microphoneNoticeEnabled
            || settings.replacesSystemHUD || settings.capsLockHUDEnabled || settings.keyboardBacklightHUDEnabled)
        if needsPolling, pollTask == nil, let pollInterval {
            pollTask = Task { [weak self] in
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: pollInterval)
                    } catch {
                        return
                    }
                    guard let self else { return }
                    self.refresh()
                }
            }
        } else if !needsPolling {
            pollTask?.cancel()
            pollTask = nil
        }
    }

    func refresh() {
        update(\.output, to: !suspended && settings.outputVolumeEnabled ? hardware.readOutput() : nil)
        update(\.brightness, to: !suspended && settings.displayBrightnessEnabled ? hardware.readBrightness() : nil)
        let previousInputID = lastEffectiveInputID
        update(\.input, to: !suspended && settings.microphoneMuteEnabled ? hardware.readInput() : nil)
        let effectiveInput = input ?? (!suspended && settings.microphoneNoticeEnabled ? hardware.readInput() : nil)
        if let hud, case .microphoneMuted(let muted) = hud.value,
           effectiveInput?.isMuted != muted || previousInputID != effectiveInput?.deviceID { clearHUD() }
        lastEffectiveInputID = effectiveInput?.deviceID
        let microphoneMuted = effectiveInput?.isMuted == true
        refreshUsage(.camera, enabled: !suspended && settings.cameraNoticeEnabled, read: hardware.cameraInUse)
        refreshMicrophoneUsage(enabled: !suspended && settings.microphoneNoticeEnabled, muted: microphoneMuted)
        refreshMicrophoneMeter()
        if !suspended, settings.keyboardBacklightHUDEnabled {
            let level = hardware.keyboardBacklight()
            if let previous = backlightLevel, let level, previous != level {
                present(.keyboardBacklight(level))
            }
            backlightLevel = level
        } else {
            backlightLevel = nil
        }
        if !suspended, settings.capsLockHUDEnabled {
            let enabled = hardware.capsLock()
            if let previous = capsLockState, previous != enabled { present(.capsLock(enabled)) }
            capsLockState = enabled
        } else {
            capsLockState = nil
        }
        refreshKeys()
    }

    func setMicrophoneMeterVisible(_ visible: Bool) {
        microphoneMeterVisible = visible
        refreshMicrophoneMeter()
    }

    private func refreshMicrophoneMeter() {
        microphoneSpectrum.startMonitoring(hasActivePlayback: microphoneMeterVisible && !suspended
            && settings.microphoneMuteEnabled && input?.isMuted != true && hardware.microphoneAuthorized())
    }

    private func refreshUsage(_ use: SystemAVUsage, enabled: Bool, read: () -> Bool?) {
        let active = enabled ? read() : nil
        if !enabled {
            if useState.removeValue(forKey: use) == true { onUsageChange?(use, false) }
        } else if let active, useState[use] != active {
            let wasActive = useState.updateValue(active, forKey: use) == true
            if active || wasActive { onUsageChange?(use, active) }
        }
    }

    private func refreshMicrophoneUsage(enabled: Bool, muted: Bool) {
        let use = SystemAVUsage.microphone
        guard enabled else {
            microphoneInactiveSince = nil
            useState.removeValue(forKey: use)
            if microphoneUsageNoticeActive {
                onUsageChange?(use, false)
                microphoneUsageNoticeActive = false
            }
            return
        }
        if muted, microphoneUsageNoticeActive {
            onUsageChange?(use, false)
            microphoneUsageNoticeActive = false
        }
        let active = hardware.microphoneInUse()
        if active == false, useState[use] == true {
            let date = now()
            if let microphoneInactiveSince {
                // A single inactive Core Audio poll must not rearm an ongoing microphone-use session.
                guard date.timeIntervalSince(microphoneInactiveSince) >= 2 else { return }
            } else {
                microphoneInactiveSince = date
                return
            }
        }
        microphoneInactiveSince = nil
        guard let active else { return }
        let wasActive = useState.updateValue(active, forKey: use) == true
        if active, muted {
            if !wasActive { present(.microphoneMuted(true)) }
        } else if active, !microphoneUsageNoticeActive {
            onUsageChange?(use, true)
            microphoneUsageNoticeActive = true
        } else if !active, microphoneUsageNoticeActive {
            onUsageChange?(use, false)
            microphoneUsageNoticeActive = false
        }
    }

    private func refreshKeys() {
        let replacesLevels = !suspended && settings.replacesSystemHUD
            && (settings.outputVolumeEnabled || settings.displayBrightnessEnabled)
        let wantsPassiveKeys = !suspended && (settings.capsLockHUDEnabled || settings.keyboardBacklightHUDEnabled)
        let wantsShortcut = !suspended && settings.microphoneMuteEnabled
        let shortcut = wantsShortcut && allowsMicrophoneShortcut && settings.microphoneMuteShortcut.carbonModifiers != 0
            ? settings.microphoneMuteShortcut : nil
        let canListen = (replacesLevels || wantsPassiveKeys || shortcut?.requiresInputMonitoring == true) && keys.canListen()
        if requestedShortcut != shortcut || (shortcut?.requiresInputMonitoring == true && shortcutListeningAllowed != canListen) {
            requestedShortcut = shortcut
            shortcutListeningAllowed = canListen
            let result = keys.setShortcut(shortcut) { [weak self] in
                guard let self else { return }
                if !self.toggleMicrophone() { self.onShortcutFailure?() }
            }
            update(\.shortcutResult, to: result)
        }
        if shortcut == nil {
            update(\.shortcutResult, to: wantsShortcut ? .registrationFailed : nil)
        }

        func start(_ mode: SystemAVKeyTap.Mode) -> Bool {
            keys.setTap(mode) { [weak self] key, repeating, filtering in
                self?.handle(key, repeating: repeating, filtering: filtering) == true
            }
        }
        let access: KeyAccess
        if !replacesLevels && !wantsPassiveKeys {
            _ = keys.setTap(nil, { _, _, _ in false })
            access = .inactive
        } else if !canListen {
            _ = keys.setTap(nil, { _, _, _ in false })
            access = .inputMonitoringRequired
        } else if replacesLevels && keys.canFilter() {
            if start(.filtering) {
                access = .active
            } else {
                if wantsPassiveKeys { _ = start(.observing) }
                access = .unavailable
            }
        } else {
            if wantsPassiveKeys {
                access = start(.observing) ? (replacesLevels ? .accessibilityRequired : .active) : .unavailable
            } else {
                _ = keys.setTap(nil, { _, _, _ in false })
                access = .accessibilityRequired
            }
        }
        update(\.keyAccess, to: access)
    }

    func setOutput(_ value: Double, expected deviceID: AudioDeviceID) {
        guard !suspended, settings.outputVolumeEnabled else { return }
        if let result = hardware.setOutput(value, deviceID), result.deviceID == deviceID {
            update(\.output, to: result)
            controlFailed = false
        } else {
            update(\.output, to: hardware.readOutput())
            controlFailed = true
        }
    }

    func toggleOutputMute(expected deviceID: AudioDeviceID) {
        guard !suspended, settings.outputVolumeEnabled, let output = hardware.readOutput(),
              output.deviceID == deviceID, let muted = output.isMuted, output.canSetMute else { return }
        if let result = hardware.muteOutput(!muted, deviceID), result.deviceID == deviceID, result.isMuted == !muted {
            update(\.output, to: result)
            controlFailed = false
        } else {
            update(\.output, to: hardware.readOutput())
            controlFailed = true
        }
    }

    func setBrightness(_ value: Double, expected displayID: CGDirectDisplayID) {
        guard !suspended, settings.displayBrightnessEnabled else { return }
        if let result = hardware.setBrightness(value, displayID), result.displayID == displayID {
            update(\.brightness, to: result)
            controlFailed = false
        } else {
            update(\.brightness, to: hardware.readBrightness())
            controlFailed = true
        }
    }

    @discardableResult
    func toggleMicrophone() -> Bool {
        guard !suspended, settings.microphoneMuteEnabled else { return false }
        guard let current = hardware.readInput(), current.canSetMute,
              let after = hardware.muteInput(!current.isMuted, current.deviceID),
              after.deviceID == current.deviceID, after.isMuted != current.isMuted else {
            update(\.input, to: hardware.readInput())
            controlFailed = true
            return false
        }
        update(\.input, to: after)
        refreshMicrophoneUsage(enabled: !suspended && settings.microphoneNoticeEnabled, muted: after.isMuted)
        refreshMicrophoneMeter()
        controlFailed = false
        if presentExpandedMicrophoneFeedback?(after.isMuted) == true {
            clearHUD()
        } else {
            present(.microphoneMuted(after.isMuted))
        }
        return true
    }

    @discardableResult
    func handle(_ key: SystemAVKey, repeating: Bool = false, filtering: Bool) -> Bool {
        guard !suspended, !GlobalHotkeyManager.isRecordingHotkeys else { return false }
        switch key {
        case .capsLock(let enabled):
            capsLockState = enabled
            if settings.capsLockHUDEnabled { present(.capsLock(enabled)) }
            return false
        case .keyboardBacklight:
            guard settings.keyboardBacklightHUDEnabled else { return false }
            backlightTask?.cancel()
            // The system applies the unclaimed illumination keystroke after this callback returns.
            backlightTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(180))
                guard !Task.isCancelled, let self, let level = self.hardware.keyboardBacklight() else { return }
                self.backlightLevel = level
                self.present(.keyboardBacklight(level))
            }
            return false
        default: break
        }
        guard filtering, settings.replacesSystemHUD, keyAccess == .active,
              keys.canListen(), keys.canFilter() else { return false }
        switch key {
        case .volumeUp, .volumeDown, .outputMute:
            guard settings.outputVolumeEnabled, canPresentHUD(nil), let current = hardware.readOutput() else { return false }
            let result: SystemAVOutputLevel?
            if key == .outputMute {
                guard !repeating, current.canSetMute, let muted = current.isMuted else { return false }
                result = hardware.muteOutput(!muted, current.deviceID)
                guard result?.isMuted == !muted else { return false }
            } else {
                // The native keyboard path can unmute according to the system's device policy.
                guard current.canSetLevel, current.isMuted != true else { return false }
                result = hardware.setOutput(Self.step(current.level, up: key == .volumeUp), current.deviceID)
            }
            guard let result, result.deviceID == current.deviceID else { return false }
            update(\.output, to: result)
            present(.outputVolume(result.level, muted: result.isMuted == true))
            return true
        case .brightnessUp, .brightnessDown:
            guard settings.displayBrightnessEnabled, let current = hardware.readBrightness(), current.canSetLevel,
                  canPresentHUD(current.displayID),
                  let result = hardware.setBrightness(Self.step(current.level, up: key == .brightnessUp), current.displayID),
                  result.displayID == current.displayID else { return false }
            update(\.brightness, to: result)
            present(.displayBrightness(result.level), displayID: result.displayID)
            return true
        case .capsLock, .keyboardBacklight: return false
        }
    }

    private static func step(_ level: Double, up: Bool) -> Double {
        min(max(level + (up ? 1 : -1) / 16, 0), 1)
    }

    private func present(_ value: SystemAVHUD.Value, displayID: CGDirectDisplayID? = nil) {
        guard canPresentHUD(displayID) else { return }
        update(\.hud, to: SystemAVHUD(value: value, style: settings.hudStyle, displayID: displayID, createdAt: now()))
        hudExpiry?.cancel()
        hudExpiry = Task { [weak self, hudSleeper] in
            do {
                try await hudSleeper()
            } catch {
                return
            }
            guard !Task.isCancelled else { return }
            self?.update(\.hud, to: nil)
        }
    }

    func clearHUD() {
        hudExpiry?.cancel()
        backlightTask?.cancel()
        update(\.hud, to: nil)
    }

    func setExternalDisplayIDs(_ displayIDs: [CGDirectDisplayID]?) {
        guard displayIDs != displaysOnPage else { return }
        displaysOnPage = displayIDs
        reloadExternalDisplays()
    }

    func reloadExternalDisplays() {
        externalScan?.cancel()
        for task in externalWrites.values { task.cancel() }
        externalWrites.removeAll()
        externalDrafts.removeAll()
        externalDisplays = []
        externalScanInProgress = false

        guard !suspended, settings.externalDisplayControlsEnabled, let displaysOnPage else { return }
        var controls = [ExternalDisplayControl]()
        if settings.displayBrightnessEnabled { controls.append(.brightness) }
        if settings.outputVolumeEnabled { controls.append(.volume) }
        guard !controls.isEmpty else { return }
        externalScanInProgress = true
        externalScan = Task { [weak self, ddc] in
            let displays = await ddc.probe(displayIDs: displaysOnPage, controls: controls)
            guard !Task.isCancelled else { return }
            self?.externalDisplays = displays
            self?.externalScanInProgress = false
        }
    }

    func externalLevel(_ control: ExternalDisplayControl, for display: ExternalDisplayLevels) -> Double? {
        externalDrafts[ExternalKey(id: display.id, control: control)] ?? display.levels[control]
    }

    func setExternalLevel(_ value: Double, control: ExternalDisplayControl, for display: ExternalDisplayLevels) {
        guard !suspended, settings.externalDisplayControlsEnabled, externalDisplays.contains(where: { $0.id == display.id }),
              display.levels[control] != nil else { return }
        let key = ExternalKey(id: display.id, control: control)
        externalDrafts[key] = value
        externalWrites[key]?.cancel()
        externalWrites[key] = Task { [weak self, ddc] in
            do {
                try await Task.sleep(for: .milliseconds(100))
            } catch {
                return
            }
            let level = await ddc.set(value, control: control, for: display)
            guard !Task.isCancelled, let self,
                  let index = self.externalDisplays.firstIndex(where: { $0.id == display.id }) else { return }
            self.externalWrites[key] = nil
            self.externalDrafts[key] = nil
            self.controlFailed = level == nil
            if let level { self.externalDisplays[index].levels[control] = level }
        }
    }

    private func update<Value: Equatable>(_ keyPath: ReferenceWritableKeyPath<SystemAVControls, Value>, to value: Value) {
        if self[keyPath: keyPath] != value { self[keyPath: keyPath] = value }
    }
}
