import AppKit
import Carbon.HIToolbox
import IOKit.hidsystem

public enum SystemAVKey: Hashable, Sendable {
    case volumeUp, volumeDown, outputMute
    case brightnessUp, brightnessDown
    case keyboardBacklight
    case capsLock(Bool)

    static let auxiliaryEventType: UInt32 = 14

    static func auxiliary(subtype: Int16, data: Int) -> (key: SystemAVKey, down: Bool, repeating: Bool)? {
        guard subtype == NX_SUBTYPE_AUX_CONTROL_BUTTONS else { return nil }
        let state = (data >> 8) & 0xFF
        guard state == 0x0A || state == 0x0B else { return nil }
        let key: SystemAVKey? = switch Int32((data >> 16) & 0xFFFF) {
        case NX_KEYTYPE_SOUND_UP: .volumeUp
        case NX_KEYTYPE_SOUND_DOWN: .volumeDown
        case NX_KEYTYPE_MUTE: .outputMute
        case NX_KEYTYPE_BRIGHTNESS_UP: .brightnessUp
        case NX_KEYTYPE_BRIGHTNESS_DOWN: .brightnessDown
        case NX_KEYTYPE_ILLUMINATION_UP, NX_KEYTYPE_ILLUMINATION_DOWN, NX_KEYTYPE_ILLUMINATION_TOGGLE: .keyboardBacklight
        default: nil
        }
        guard let key else { return nil }
        return (key, state == 0x0A, (data & 1) != 0)
    }
}

@MainActor
public final class SystemAVKeyTap {
    public enum Mode: Equatable {
        case filtering, observing
    }

    private var port: CFMachPort?
    private var source: CFRunLoopSource?
    private var mode: Mode?
    private var claimedKeys: Set<SystemAVKey> = []
    private var capsLockIsOn = false
    private var handle: ((SystemAVKey, Bool, Bool) -> Bool)?

    public init() {}

    isolated deinit { stop() }

    @discardableResult
    public func start(mode: Mode, handle: @escaping (SystemAVKey, Bool, Bool) -> Bool) -> Bool {
        if self.mode == mode, let port, CGEvent.tapIsEnabled(tap: port) {
            self.handle = handle
            return true
        }
        stop()
        let mask = (CGEventMask(1) << SystemAVKey.auxiliaryEventType)
            | (CGEventMask(1) << CGEventType.flagsChanged.rawValue)
        guard let port = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .tailAppendEventTap,
            options: mode == .filtering ? .defaultTap : .listenOnly,
            eventsOfInterest: mask, callback: Self.callback,
            userInfo: Unmanaged.passUnretained(self).toOpaque()
        ), let source = CFMachPortCreateRunLoopSource(nil, port, 0) else { return false }
        self.port = port
        self.source = source
        self.mode = mode
        self.handle = handle
        capsLockIsOn = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        return true
    }

    public func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let port { CFMachPortInvalidate(port) }
        source = nil
        port = nil
        mode = nil
        handle = nil
        claimedKeys.removeAll()
    }

    private static let callback: CGEventTapCallBack = { _, type, event, context in
        guard let context, let keyEvent = KeyEvent(type, event: event) else { return Unmanaged.passUnretained(event) }
        let tap = Unmanaged<SystemAVKeyTap>.fromOpaque(context).takeUnretainedValue()
        precondition(Thread.isMainThread)
        let claimed = MainActor.assumeIsolated { tap.process(keyEvent) }
        return claimed ? nil : Unmanaged.passUnretained(event)
    }

    private enum KeyEvent: Sendable {
        case tapDisabled
        case capsLock(Bool)
        case auxiliary(SystemAVKey, down: Bool, repeating: Bool, modified: Bool)

        init?(_ type: CGEventType, event: CGEvent) {
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                self = .tapDisabled
            } else if type == .flagsChanged, event.getIntegerValueField(.keyboardEventKeycode) == kVK_CapsLock {
                self = .capsLock(event.flags.contains(.maskAlphaShift))
            } else if type.rawValue == SystemAVKey.auxiliaryEventType, let native = NSEvent(cgEvent: event),
                      let key = SystemAVKey.auxiliary(subtype: native.subtype.rawValue, data: native.data1) {
                let modified = !event.flags.intersection([.maskShift, .maskControl, .maskAlternate, .maskCommand]).isEmpty
                self = .auxiliary(key.key, down: key.down, repeating: key.repeating, modified: modified)
            } else {
                return nil
            }
        }
    }

    private func process(_ event: KeyEvent) -> Bool {
        switch event {
        case .tapDisabled:
            claimedKeys.removeAll()
            capsLockIsOn = CGEventSource.flagsState(.combinedSessionState).contains(.maskAlphaShift)
            if let port { CGEvent.tapEnable(tap: port, enable: true) }
        case .capsLock(let isOn):
            if capsLockIsOn != isOn {
                capsLockIsOn = isOn
                _ = handle?(.capsLock(isOn), false, false)
            }
        case .auxiliary(let key, let down, let repeating, let modified):
            if !down { return claimedKeys.remove(key) != nil }
            // Modifier chords retain the system's fine-volume and Settings shortcuts.
            guard !modified else {
                claimedKeys.remove(key)
                return false
            }
            return handleAuxiliaryKey(key, repeating: repeating)
        }
        return false
    }

    private func handleAuxiliaryKey(_ key: SystemAVKey, repeating: Bool) -> Bool {
        let filtering = mode == .filtering
        if key == .outputMute, repeating { return filtering && claimedKeys.contains(key) }
        let claimed = handle?(key, repeating, filtering) == true && filtering
        if claimed {
            claimedKeys.insert(key)
        } else {
            claimedKeys.remove(key)
        }
        return claimed
    }
}
