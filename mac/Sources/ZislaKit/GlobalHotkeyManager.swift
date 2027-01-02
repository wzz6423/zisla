import AppKit
import ApplicationServices
import Carbon.HIToolbox
import Foundation
import ZislaCore

public enum GlobalHotkeyRegistrationResult: Equatable, Sendable {
    case registered
    case inputMonitoringPermissionRequired
    case registrationFailed
}

/// Resolve overlapping shortcuts in one event tap. A shorter chord cannot fire while the
/// user is still pressing the keys of a longer one.
final class VoiceOptionHotkeys: @unchecked Sendable {
    private let bindings: [(keys: Set<UInt32>, binding: VoiceInputBinding)]
    private let inputMode: VoiceInputMode
    private let onPress: (VoiceInputBinding) -> Void
    private let onRelease: () -> Void
    private var pending: Task<Void, Never>?
    private var pressed = false
    private var capturing = false
    private var consumed: Set<UInt32> = []

    convenience init(
        bindings: [VoiceInputBinding], inputMode: VoiceInputMode,
        onPress: @escaping (VoiceInputRecognitionMode) -> Void, onRelease: @escaping () -> Void
    ) {
        self.init(bindings: bindings, inputMode: inputMode, onPressBinding: { onPress($0.mode) }, onRelease: onRelease)
    }

    init(
        bindings: [VoiceInputBinding], inputMode: VoiceInputMode,
        onPressBinding: @escaping (VoiceInputBinding) -> Void, onRelease: @escaping () -> Void
    ) {
        self.bindings = bindings.compactMap { binding in
            binding.hotkey.voiceOptionKeys.map { ($0, binding) }
        }
        self.inputMode = inputMode
        self.onPress = onPressBinding
        self.onRelease = onRelease
    }

    func handle(_ type: CGEventType, keyCode: UInt32, modifiers: Set<VoiceInputModifier>) -> Bool {
        switch type {
        case .flagsChanged:
            if keyCode == VoiceInputModifier.rightOption.keyCode, modifiers == [.rightOption] {
                guard !capturing, consumed.isEmpty else { return false }
                capturing = true
                scheduleHold()
            } else if capturing {
                finish(commit: keyCode == VoiceInputModifier.rightOption.keyCode && modifiers.isEmpty)
            }
        case .keyDown:
            if consumed.contains(keyCode) { return true }
            guard capturing else { return false }
            let keys = consumed.union([keyCode])
            guard modifiers == [.rightOption], !pressed, bindings.contains(where: { keys.isSubset(of: $0.keys) }) else {
                finish(commit: false)
                return false
            }
            consumed = keys
            scheduleHold()
            return true
        case .keyUp:
            guard consumed.contains(keyCode) else { return false }
            finish(commit: true)
            consumed.remove(keyCode)
            return true
        default:
            break
        }
        return false
    }

    private var selection: VoiceInputBinding? {
        bindings.first(where: { $0.keys == consumed })?.binding
    }

    private func scheduleHold() {
        guard inputMode == .pushToTalk else { return }
        pending?.cancel()
        guard selection != nil else { return }
        if !consumed.isEmpty, !bindings.contains(where: { consumed.isStrictSubset(of: $0.keys) }) {
            beginHold()
            return
        }
        pending = Task { @MainActor [weak self] in
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            self?.beginHold()
        }
    }

    private func beginHold() {
        guard capturing, !pressed, let selection else { return }
        pressed = true
        onPress(selection)
    }

    private func finish(commit: Bool) {
        guard capturing else { return }
        capturing = false
        pending?.cancel()
        pending = nil
        if pressed {
            pressed = false
            onRelease()
        } else if commit, inputMode == .toggle, let selection {
            onPress(selection)
        }
    }

    func cancel() {
        finish(commit: false)
        consumed.removeAll()
    }
}

/// Global hotkey wrapper: generic combinations use Carbon; combinations requiring left/right side
/// modifiers prefer a filtering event tap and fall back to a read-only tap.
/// The event tap is added to the main RunLoop, so its callbacks and register/unregister calls
/// are all serialized on the main thread.
public final class GlobalHotkeyManager: @unchecked Sendable {
    private nonisolated(unsafe) static let instances = NSHashTable<GlobalHotkeyManager>.weakObjects()
    private nonisolated(unsafe) static var recordingOwners: Set<UUID> = []
    private var suspensionReasons: Set<String> = []
    private var requestedRegistration: (() -> GlobalHotkeyRegistrationResult)?

    @MainActor
    public static var isRecordingHotkeys: Bool { !recordingOwners.isEmpty }

    /// Release global registrations, including voice and quick actions, until every recorder finishes.
    @MainActor
    public static func beginRecording() -> UUID {
        let owner = UUID()
        recordingOwners.insert(owner)
        for manager in instances.allObjects { manager.setSuspended(true, reason: "recording") }
        return owner
    }

    @MainActor
    public static func endRecording(_ owner: UUID) {
        recordingOwners.remove(owner)
        guard recordingOwners.isEmpty else { return }
        for manager in instances.allObjects { manager.setSuspended(false, reason: "recording") }
    }

    public func setSuspended(_ suspended: Bool, reason: String) {
        let wasSuspended = !suspensionReasons.isEmpty
        if suspended { suspensionReasons.insert(reason) } else { suspensionReasons.remove(reason) }
        guard wasSuspended != !suspensionReasons.isEmpty else { return }
        if suspended { handleCarbonHotkeyReleased() }
        unregisterActiveRegistration()
        if suspensionReasons.isEmpty { _ = requestedRegistration?() }
    }

    public var isSuspended: Bool { !suspensionReasons.isEmpty }
    var hasActiveRegistration: Bool { hotKeyRef != nil || eventTap != nil }
    // CGEventFlags preserves device-specific bits that distinguish left and right physical modifier keys.
    private static let deviceModifierMasks: [(modifier: VoiceInputModifier, mask: UInt64)] = [
        (.leftControl, 0x0000_0000_0000_0001),
        (.leftShift, 0x0000_0000_0000_0002),
        (.rightShift, 0x0000_0000_0000_0004),
        (.leftCommand, 0x0000_0000_0000_0008),
        (.rightCommand, 0x0000_0000_0000_0010),
        (.leftOption, 0x0000_0000_0000_0020),
        (.rightOption, 0x0000_0000_0000_0040),
        (.rightControl, 0x0000_0000_0000_2000),
    ]

    private var hotKeyRef: EventHotKeyRef?
    private let hasInputMonitoringAccessProvider: () -> Bool
    private let makeSideSpecificEventTap: (CGEventMask, UnsafeMutableRawPointer) -> (port: CFMachPort, canSuppress: Bool)?
    private let makeEventTapRunLoopSource: (CFMachPort) -> CFRunLoopSource?
    private let setEventTapEnabled: (CFMachPort, Bool) -> Void
    fileprivate private(set) var registeredCarbonHotkeyID: UInt32?
    private var carbonHotkey: (keyCode: UInt32, modifiers: UInt32)?
    private var carbonHotkeyIsPressed = false
    private var menuTrackingPressConsumedAt: Date?
    private var menuTrackingObservers: [NSObjectProtocol] = []
    private var menuTrackingPollTimer: Timer?
    private var eventHandler: EventHandlerRef?
    private var eventTap: CFMachPort?
    private var eventTapRunLoopSource: CFRunLoopSource?
    fileprivate var canSuppressSideSpecificEvents = false
    fileprivate var sideSpecificHotkey: VoiceInputHotkeyPreset?
    private var sideSpecificHotkeyIsPressed = false
    private var voiceOptions: VoiceOptionHotkeys?
    private var pressedModifierSides: Set<VoiceInputModifier> = []
    var onKeyDown: (() -> Void)?
    var onKeyUp: (() -> Void)?

    private let observeModifierHold: Bool

    public convenience init(observeModifierHold: Bool = false) {
        self.init(
            observeModifierHold: observeModifierHold,
            hasInputMonitoringAccess: { Self.hasInputMonitoringAccess },
            makeSideSpecificEventTap: { eventMask, selfPtr in
                let filteringTap = observeModifierHold ? nil : CGEvent.tapCreate(
                    tap: .cgSessionEventTap,
                    place: .headInsertEventTap,
                    options: .defaultTap,
                    eventsOfInterest: eventMask,
                    callback: globalHotkeyEventTapCallback,
                    userInfo: selfPtr
                )
                let eventTap = filteringTap ?? CGEvent.tapCreate(
                    tap: .cgSessionEventTap,
                    place: .headInsertEventTap,
                    options: .listenOnly,
                    eventsOfInterest: eventMask,
                    callback: globalHotkeyEventTapCallback,
                    userInfo: selfPtr
                )
                return eventTap.map { ($0, filteringTap != nil) }
            },
            makeEventTapRunLoopSource: {
                CFMachPortCreateRunLoopSource(kCFAllocatorDefault, $0, 0)
            },
            setEventTapEnabled: { CGEvent.tapEnable(tap: $0, enable: $1) }
        )
    }

    init(
        observeModifierHold: Bool = false,
        hasInputMonitoringAccess: @escaping () -> Bool,
        makeSideSpecificEventTap: @escaping (CGEventMask, UnsafeMutableRawPointer) -> (port: CFMachPort, canSuppress: Bool)?,
        makeEventTapRunLoopSource: @escaping (CFMachPort) -> CFRunLoopSource?,
        setEventTapEnabled: @escaping (CFMachPort, Bool) -> Void = { CGEvent.tapEnable(tap: $0, enable: $1) }
    ) {
        self.observeModifierHold = observeModifierHold
        hasInputMonitoringAccessProvider = hasInputMonitoringAccess
        self.makeSideSpecificEventTap = makeSideSpecificEventTap
        self.makeEventTapRunLoopSource = makeEventTapRunLoopSource
        self.setEventTapEnabled = setEventTapEnabled
        Self.instances.add(self)
        if !Self.recordingOwners.isEmpty { suspensionReasons.insert("recording") }
    }

    @MainActor
    public static func isSystemShortcut(_ hotkey: VoiceInputHotkeyPreset) -> Bool {
        var shortcuts: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&shortcuts) == noErr,
              let bindings = shortcuts?.takeRetainedValue() as? [[String: NSNumber]] else { return false }
        return containsSystemShortcut(hotkey, in: bindings)
    }

    static func containsSystemShortcut(_ hotkey: VoiceInputHotkeyPreset, in bindings: [[String: NSNumber]]) -> Bool {
        let mask = UInt32(controlKey | optionKey | shiftKey | cmdKey)
        return bindings.contains {
            $0[kHISymbolicHotKeyEnabled]?.boolValue == true
                && $0[kHISymbolicHotKeyCode]?.uint32Value == hotkey.keyCode
                && $0[kHISymbolicHotKeyModifiers].map { $0.uint32Value & mask } == hotkey.carbonModifiers
        }
    }

    public static var hasInputMonitoringAccess: Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    @MainActor
    public static func requestInputMonitoringAccess() -> Bool {
        let authorizationHost = WindowPlacement.authorizationPromptHost()
        defer {
            authorizationHost?.orderOut(nil)
            authorizationHost?.close()
        }
        return CGRequestListenEventAccess()
    }

    @discardableResult
    public func register(
        hotkey: VoiceInputHotkeyPreset,
        onKeyDown: @escaping () -> Void,
        onKeyUp: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        guard hotkey.additionalKeyCode == nil else { return .registrationFailed }
        return register(hotkey: hotkey, voiceOptions: nil, onKeyDown: onKeyDown, onKeyUp: onKeyUp)
    }

    public func registerVoiceOptions(
        _ bindings: [VoiceInputBinding], inputMode: VoiceInputMode,
        onPress: @escaping (VoiceInputRecognitionMode) -> Void, onRelease: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        registerVoiceOptions(
            bindings,
            inputMode: inputMode,
            onPressBinding: { onPress($0.mode) },
            onRelease: onRelease
        )
    }

    public func registerVoiceOptions(
        _ bindings: [VoiceInputBinding], inputMode: VoiceInputMode,
        onPressBinding: @escaping (VoiceInputBinding) -> Void, onRelease: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        let options = VoiceOptionHotkeys(
            bindings: bindings,
            inputMode: inputMode,
            onPressBinding: onPressBinding,
            onRelease: onRelease
        )
        return register(hotkey: .rightOption, voiceOptions: options, onKeyDown: {}, onKeyUp: {})
    }

    private func register(
        hotkey: VoiceInputHotkeyPreset, voiceOptions: VoiceOptionHotkeys?,
        onKeyDown: @escaping () -> Void, onKeyUp: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        unregister()
        let registration: () -> GlobalHotkeyRegistrationResult = { [weak self] in
            guard let self else { return .registrationFailed }
            if hotkey.requiresInputMonitoring {
                guard self.hasInputMonitoringAccessProvider() else { return .inputMonitoringPermissionRequired }
                self.voiceOptions = voiceOptions
                return self.registerSideSpecific(hotkey: hotkey, onKeyDown: onKeyDown, onKeyUp: onKeyUp)
            }
            return self.registerCarbon(keyCode: hotkey.keyCode, modifiers: hotkey.carbonModifiers,
                                       onKeyDown: onKeyDown, onKeyUp: onKeyUp)
        }
        requestedRegistration = registration
        if hotkey.requiresInputMonitoring, !hasInputMonitoringAccessProvider() {
            return .inputMonitoringPermissionRequired
        }
        return isSuspended ? .registered : registration()
    }

    /// Registers a conventional combination hotkey that only needs a press action.
    @discardableResult
    public func register(
        keyCode: UInt32,
        modifiers: UInt32,
        action: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        register(hotkey: .init(keyCode: keyCode, carbonModifiers: modifiers, keyDisplayName: ""),
                 onKeyDown: action, onKeyUp: {})
    }

    public func unregister() {
        requestedRegistration = nil
        unregisterActiveRegistration()
    }

    private func unregisterActiveRegistration() {
        voiceOptions?.cancel()
        voiceOptions = nil
        releaseSideSpecificHotkey()
        stopObservingMenuTracking()
        carbonHotkey = nil
        carbonHotkeyIsPressed = false
        menuTrackingPressConsumedAt = nil
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
        registeredCarbonHotkeyID = nil
        if let eventHandler {
            RemoveEventHandler(eventHandler)
            self.eventHandler = nil
        }
        if let eventTap {
            setEventTapEnabled(eventTap, false)
        }
        if let eventTapRunLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), eventTapRunLoopSource, .commonModes)
            self.eventTapRunLoopSource = nil
        }
        if let eventTap {
            // Invalidate the Mach port after detaching the source to break their retain cycle and
            // drop the kernel receive right immediately.
            CFMachPortInvalidate(eventTap)
            self.eventTap = nil
        }
        canSuppressSideSpecificEvents = false
        sideSpecificHotkey = nil
        pressedModifierSides.removeAll()
        onKeyDown = nil
        onKeyUp = nil
    }

    deinit {
        unregister()
    }

    private func registerCarbon(
        keyCode: UInt32,
        modifiers: UInt32,
        onKeyDown: @escaping () -> Void,
        onKeyUp: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        self.onKeyDown = onKeyDown
        self.onKeyUp = onKeyUp

        var specs = [
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
        ]

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard InstallEventHandler(
            GetApplicationEventTarget(),
            globalHotkeyEventHandlerCallback,
            2,
            &specs,
            selfPtr,
            &eventHandler
        ) == noErr else {
            self.onKeyDown = nil
            self.onKeyUp = nil
            return .registrationFailed
        }

        let hotKeyID = EventHotKeyID(
            signature: OSType(0x4F524254),
            id: (keyCode << 16) | (modifiers & 0xFFFF)
        )
        guard RegisterEventHotKey(
            keyCode,
            modifiers,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &hotKeyRef
        ) == noErr else {
            if let eventHandler {
                RemoveEventHandler(eventHandler)
                self.eventHandler = nil
            }
            self.onKeyDown = nil
            self.onKeyUp = nil
            return .registrationFailed
        }
        registeredCarbonHotkeyID = hotKeyID.id
        carbonHotkey = (keyCode: keyCode, modifiers: modifiers & 0xFFFF)
        startObservingMenuTracking()
        return .registered
    }

    /// An NSMenu tracking session pre-empts the application event loop that dispatches Carbon hot
    /// keys, so a press made while one of our own menus is open only arrives once the menu closes.
    /// Sampling the hardware key state during tracking keeps the shortcut usable in that window.
    private func startObservingMenuTracking() {
        // A bare key belongs to the open menu (Esc closes it, letters type-select), so only modifier
        // combinations — the ones meant to work globally — get the polling fallback.
        guard let carbonHotkey, carbonHotkey.modifiers != 0 else { return }
        guard menuTrackingObservers.isEmpty else { return }
        let center = NotificationCenter.default
        menuTrackingObservers = [
            center.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.beginMenuTrackingPolling() }
            },
            center.addObserver(forName: NSMenu.didEndTrackingNotification, object: nil, queue: nil) {
                [weak self] _ in
                MainActor.assumeIsolated { self?.endMenuTrackingPolling() }
            },
        ]
    }

    private func stopObservingMenuTracking() {
        for observer in menuTrackingObservers {
            NotificationCenter.default.removeObserver(observer)
        }
        menuTrackingObservers.removeAll()
        endMenuTrackingPolling()
    }

    private func beginMenuTrackingPolling() {
        guard carbonHotkey != nil, menuTrackingPollTimer == nil else { return }
        let timer = Timer(timeInterval: 0.025, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.pollCarbonHotkeyDuringMenuTracking() }
        }
        menuTrackingPollTimer = timer
        // Event tracking mode belongs to the common modes, so the timer keeps firing while the menu
        // owns the main run loop.
        RunLoop.main.add(timer, forMode: .common)
    }

    private func endMenuTrackingPolling() {
        menuTrackingPollTimer?.invalidate()
        menuTrackingPollTimer = nil
    }

    private func pollCarbonHotkeyDuringMenuTracking() {
        guard let carbonHotkey else { return }
        let isPressed = CGEventSource.keyState(
            .combinedSessionState,
            key: CGKeyCode(carbonHotkey.keyCode)
        ) && Self.carbonModifiers(from: NSEvent.modifierFlags) == carbonHotkey.modifiers
        guard isPressed != carbonHotkeyIsPressed else { return }
        if isPressed {
            handleCarbonHotkeyPressed()
            menuTrackingPressConsumedAt = Date()
        } else {
            handleCarbonHotkeyReleased()
        }
    }

    public static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        return modifiers
    }

    fileprivate func handleCarbonHotkeyPressed(replayedAfterMenuTracking: Bool = false) {
        if replayedAfterMenuTracking, let consumedAt = menuTrackingPressConsumedAt {
            menuTrackingPressConsumedAt = nil
            // The queued press the tracking loop replays once the menu closes was already delivered
            // by polling; anything older belongs to a later, genuine keystroke.
            if Date().timeIntervalSince(consumedAt) < 1 { return }
        }
        guard !carbonHotkeyIsPressed else { return }
        carbonHotkeyIsPressed = true
        onKeyDown?()
    }

    fileprivate func handleCarbonHotkeyReleased() {
        guard carbonHotkeyIsPressed else { return }
        carbonHotkeyIsPressed = false
        onKeyUp?()
    }

    private func registerSideSpecific(
        hotkey: VoiceInputHotkeyPreset,
        onKeyDown: @escaping () -> Void,
        onKeyUp: @escaping () -> Void
    ) -> GlobalHotkeyRegistrationResult {
        let eventMask = eventMask(for: [.flagsChanged, .keyDown, .keyUp])
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = makeSideSpecificEventTap(eventMask, selfPtr) else {
            return .registrationFailed
        }
        let eventTap = tap.port

        guard let runLoopSource = makeEventTapRunLoopSource(eventTap) else {
            CFMachPortInvalidate(eventTap)
            return .registrationFailed
        }
        self.eventTap = eventTap
        eventTapRunLoopSource = runLoopSource
        canSuppressSideSpecificEvents = tap.canSuppress
        sideSpecificHotkey = hotkey
        pressedModifierSides = currentModifierSides()
        self.onKeyDown = onKeyDown
        self.onKeyUp = onKeyUp
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        setEventTapEnabled(eventTap, true)
        return .registered
    }

    func handleSideSpecificEvent(
        _ sideSpecificHotkey: VoiceInputHotkeyPreset,
        type: CGEventType,
        keyCode: UInt32?,
        flags: CGEventFlags
    ) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            voiceOptions?.cancel()
            releaseSideSpecificHotkey(resamplingModifierSides: true)
            if let eventTap {
                setEventTapEnabled(eventTap, true)
            }
            return false
        }

        if let voiceOptions, let keyCode {
            if type == .flagsChanged {
                pressedModifierSides = Self.modifierSides(afterFlagsChangedFor: keyCode, flags: flags, from: pressedModifierSides)
            }
            return voiceOptions.handle(type, keyCode: keyCode, modifiers: pressedModifierSides)
        }

        // A hold shares its modifier with ordinary shortcuts. Cancel on the first chord event
        // even if the user keeps holding the modifier after releasing the other key.
        if observeModifierHold, sideSpecificHotkeyIsPressed, type == .keyDown {
            releaseSideSpecificHotkey()
            return false
        }
        switch type {
        case .flagsChanged:
            guard let keyCode else { return false }
            pressedModifierSides = Self.modifierSides(
                afterFlagsChangedFor: keyCode,
                flags: flags,
                from: pressedModifierSides
            )
            guard sideSpecificHotkey.isModifierOnly else {
                return false
            }
            let shouldSuppress = Self.shouldSuppressModifierOnlyEvent(
                hotkey: sideSpecificHotkey,
                hotkeyIsPressed: sideSpecificHotkeyIsPressed,
                keyCode: keyCode,
                modifierSides: pressedModifierSides
            )
            if !sideSpecificHotkeyIsPressed,
               sideSpecificHotkey.matches(keyCode: keyCode, modifierSides: pressedModifierSides) {
                sideSpecificHotkeyIsPressed = true
                onKeyDown?()
                return !observeModifierHold
            } else if sideSpecificHotkeyIsPressed,
                      (observeModifierHold || keyCode == sideSpecificHotkey.keyCode),
                      !sideSpecificHotkey.matches(
                          keyCode: keyCode,
                          modifierSides: pressedModifierSides
                      ) {
                releaseSideSpecificHotkey()
            }
            return !observeModifierHold && shouldSuppress
        case .keyDown:
            guard let keyCode,
                  keyCode == sideSpecificHotkey.keyCode else {
                return false
            }
            // Keep auto-repeat events from leaking the registered key into the frontmost app.
            if sideSpecificHotkeyIsPressed { return true }
            pressedModifierSides = currentModifierSides()
            guard sideSpecificHotkey.matches(
                keyCode: keyCode,
                modifierSides: pressedModifierSides
            ) else {
                return false
            }
            sideSpecificHotkeyIsPressed = true
            onKeyDown?()
            return true
        case .keyUp:
            guard sideSpecificHotkeyIsPressed,
                  keyCode == sideSpecificHotkey.keyCode
            else {
                return false
            }
            releaseSideSpecificHotkey()
            return true
        default:
            break
        }
        return false
    }

    static func shouldSuppressModifierOnlyEvent(
        hotkey: VoiceInputHotkeyPreset,
        hotkeyIsPressed: Bool,
        keyCode: UInt32,
        modifierSides: Set<VoiceInputModifier>
    ) -> Bool {
        guard hotkey.isModifierOnly else { return false }
        if hotkeyIsPressed {
            return keyCode == hotkey.keyCode
                && !hotkey.matches(keyCode: keyCode, modifierSides: modifierSides)
        }
        return hotkey.matches(keyCode: keyCode, modifierSides: modifierSides)
    }

    static func modifierSides(
        afterFlagsChangedFor keyCode: UInt32,
        flags: CGEventFlags,
        from pressedModifierSides: Set<VoiceInputModifier>
    ) -> Set<VoiceInputModifier> {
        let deviceModifierSides = Self.modifierSides(from: flags)
        if !deviceModifierSides.isEmpty {
            return deviceModifierSides
        }

        guard let modifier = VoiceInputModifier(keyCode: keyCode) else {
            return pressedModifierSides
        }

        let isModifierPressed: Bool = switch modifier {
        case .leftControl, .rightControl: flags.contains(.maskControl)
        case .leftOption, .rightOption: flags.contains(.maskAlternate)
        case .leftCommand, .rightCommand: flags.contains(.maskCommand)
        case .leftShift, .rightShift: flags.contains(.maskShift)
        }

        var modifierSides = pressedModifierSides
        if !isModifierPressed {
            modifierSides.remove(modifier)
        } else if modifierSides.contains(modifier),
                  modifierSides.contains(where: {
                      $0 != modifier && $0.carbonModifier == modifier.carbonModifier
                  }) {
            modifierSides.remove(modifier)
        } else {
            modifierSides.insert(modifier)
        }
        return modifierSides
    }

    public static func modifierSides(from flags: CGEventFlags) -> Set<VoiceInputModifier> {
        Set(Self.deviceModifierMasks.compactMap { entry in
            flags.rawValue & entry.mask == 0 ? nil : entry.modifier
        })
    }

    private func currentModifierSides() -> Set<VoiceInputModifier> {
        let deviceModifierSides = Self.modifierSides(
            from: CGEventSource.flagsState(.combinedSessionState)
        )
        guard deviceModifierSides.isEmpty else {
            return deviceModifierSides
        }
        return Set(VoiceInputModifier.allCases.filter {
            CGEventSource.keyState(.combinedSessionState, key: CGKeyCode($0.keyCode))
        })
    }

    private func releaseSideSpecificHotkey(resamplingModifierSides: Bool = false) {
        if resamplingModifierSides {
            pressedModifierSides = currentModifierSides()
        }
        guard sideSpecificHotkeyIsPressed else { return }
        sideSpecificHotkeyIsPressed = false
        onKeyUp?()
    }

    private func eventMask(for eventTypes: [CGEventType]) -> CGEventMask {
        eventTypes.reduce(CGEventMask(0)) { mask, eventType in
            mask | (CGEventMask(1) << eventType.rawValue)
        }
    }
}

private func globalHotkeyEventHandlerCallback(
    _ nextHandler: EventHandlerCallRef?,
    _ event: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let event, let userData else { return OSStatus(eventNotHandledErr) }
    let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
    var hotkeyID = EventHotKeyID()
    guard GetEventParameter(
              event,
              EventParamName(kEventParamDirectObject),
              EventParamType(typeEventHotKeyID),
              nil,
              MemoryLayout<EventHotKeyID>.size,
              nil,
              &hotkeyID
          ) == noErr,
          hotkeyID.id == manager.registeredCarbonHotkeyID
    else { return OSStatus(eventNotHandledErr) }
    let kind = GetEventKind(event)
    MainActor.assumeIsolated {
        if kind == UInt32(kEventHotKeyPressed) {
            manager.handleCarbonHotkeyPressed(replayedAfterMenuTracking: true)
        } else if kind == UInt32(kEventHotKeyReleased) {
            manager.handleCarbonHotkeyReleased()
        }
    }
    return noErr
}

private func globalHotkeyEventTapCallback(
    _ proxy: CGEventTapProxy,
    _ type: CGEventType,
    _ event: CGEvent,
    _ userData: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard let userData else { return Unmanaged.passUnretained(event) }
    let manager = Unmanaged<GlobalHotkeyManager>.fromOpaque(userData).takeUnretainedValue()
    let keyCode: UInt32? = switch type {
    case .flagsChanged, .keyDown, .keyUp:
        UInt32(event.getIntegerValueField(.keyboardEventKeycode))
    default:
        nil
    }
    let flags = event.flags
    let shouldSuppress = MainActor.assumeIsolated {
        guard let hotkey = manager.sideSpecificHotkey else { return false }
        return manager.handleSideSpecificEvent(hotkey, type: type, keyCode: keyCode, flags: flags)
    }
    return shouldSuppress && manager.canSuppressSideSpecificEvents
        ? nil
        : Unmanaged.passUnretained(event)
}
