import AVFoundation
import CoreAudio
import CoreGraphics
import ObjectiveC.runtime
import ZislaCore

public struct SystemAVOutputLevel: Equatable, Sendable {
    public let deviceID: AudioDeviceID
    public let level: Double
    public let isMuted: Bool?
    public let canSetLevel: Bool
    public let canSetMute: Bool

    public init(deviceID: AudioDeviceID, level: Double, isMuted: Bool?, canSetLevel: Bool, canSetMute: Bool) {
        self.deviceID = deviceID
        self.level = level
        self.isMuted = isMuted
        self.canSetLevel = canSetLevel
        self.canSetMute = canSetMute
    }
}

public struct SystemAVInputMute: Equatable, Sendable {
    public let deviceID: AudioDeviceID
    public let isMuted: Bool
    public let canSetMute: Bool

    public init(deviceID: AudioDeviceID, isMuted: Bool, canSetMute: Bool) {
        self.deviceID = deviceID
        self.isMuted = isMuted
        self.canSetMute = canSetMute
    }
}

public struct SystemAVDisplayLevel: Equatable, Sendable {
    public let displayID: CGDirectDisplayID
    public let level: Double
    public let canSetLevel: Bool

    public init(displayID: CGDirectDisplayID, level: Double, canSetLevel: Bool) {
        self.displayID = displayID
        self.level = level
        self.canSetLevel = canSetLevel
    }
}

public enum SystemAVHardware {
    private typealias Levels = MenuBarSystemLevelReader
    private static let output = kAudioDevicePropertyScopeOutput
    private static let input = kAudioDevicePropertyScopeInput

    public static func outputLevel() -> SystemAVOutputLevel? {
        guard let deviceID = outputDevice() else { return nil }
        return outputLevel(deviceID: deviceID)
    }

    private static func outputLevel(deviceID: AudioDeviceID) -> SystemAVOutputLevel? {
        let levels = volumeControls(deviceID: deviceID)
        let mute = muteControls(deviceID: deviceID, scope: output)
        let muted = mute.map { $0.allSatisfy { $0.value != 0 } }
        guard let level = levels.map({ $0.map(\.value).reduce(0, +) / Float32($0.count) }).map(Double.init)
            ?? Levels.readVolume(deviceID: deviceID) else { return nil }
        return SystemAVOutputLevel(deviceID: deviceID, level: level, isMuted: muted,
                                   canSetLevel: levels?.allSatisfy(\.canSet) == true,
                                   canSetMute: mute?.allSatisfy(\.canSet) == true)
    }

    public static func setOutputLevel(_ value: Double, deviceID: AudioDeviceID) -> SystemAVOutputLevel? {
        guard let value = Levels.normalizedLevel(value), outputDevice() == deviceID,
              let controls = volumeControls(deviceID: deviceID) else { return nil }
        let average = controls.map(\.value).reduce(0, +) / Float32(controls.count)
        let delta = Float32(value) - average
        let targets = controls.map { control in
            value == 0 || value == 1 ? Float32(value) : min(max(control.value + delta, 0), 1)
        }
        guard commit(deviceID: deviceID, scope: output, selector: kAudioDevicePropertyVolumeScalar,
                     controls: controls, targets: targets, matches: { abs($0 - $1) <= 0.025 }),
            outputDevice() == deviceID else { return nil }
        return outputLevel(deviceID: deviceID)
    }

    public static func setOutputMute(_ muted: Bool, deviceID: AudioDeviceID) -> SystemAVOutputLevel? {
        guard outputDevice() == deviceID, setMute(muted, deviceID: deviceID, scope: output),
              outputDevice() == deviceID, let result = outputLevel(deviceID: deviceID),
              result.isMuted == muted else { return nil }
        return result
    }

    public static func inputMute() -> SystemAVInputMute? {
        guard let deviceID = inputDevice(), let controls = muteControls(deviceID: deviceID, scope: input) else {
            return nil
        }
        return SystemAVInputMute(deviceID: deviceID, isMuted: controls.allSatisfy { $0.value != 0 },
                                 canSetMute: controls.allSatisfy(\.canSet))
    }

    public static func setInputMute(_ muted: Bool, deviceID: AudioDeviceID) -> SystemAVInputMute? {
        guard inputDevice() == deviceID, setMute(muted, deviceID: deviceID, scope: input),
              let result = inputMute(), result.deviceID == deviceID, result.isMuted == muted else { return nil }
        return result
    }

    private static func outputDevice() -> AudioDeviceID? {
        Levels.defaultAudioDevice(kAudioHardwarePropertyDefaultOutputDevice)
    }

    private static func inputDevice() -> AudioDeviceID? {
        Levels.defaultAudioDevice(kAudioHardwarePropertyDefaultInputDevice)
    }

    private static func setMute(_ muted: Bool, deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> Bool {
        guard let controls = muteControls(deviceID: deviceID, scope: scope) else { return false }
        return commit(deviceID: deviceID, scope: scope, selector: kAudioDevicePropertyMute, controls: controls,
                      targets: controls.map { _ in UInt32(muted ? 1 : 0) }, matches: { ($0 != 0) == ($1 != 0) })
    }

    private static func volumeControls(deviceID: AudioDeviceID) -> [AudioControl<Float32>]? {
        controls(deviceID: deviceID, scope: output, selector: kAudioDevicePropertyVolumeScalar,
                 initial: Float32.nan, isValid: { Levels.normalizedLevel(Double($0)) != nil })
    }

    private static func muteControls(deviceID: AudioDeviceID, scope: AudioObjectPropertyScope) -> [AudioControl<UInt32>]? {
        controls(deviceID: deviceID, scope: scope, selector: kAudioDevicePropertyMute, initial: UInt32(), isValid: { _ in true })
    }

    private struct AudioControl<Value> {
        let element: AudioObjectPropertyElement
        let value: Value
        let canSet: Bool
    }

    private static func controls<Value>(
        deviceID: AudioDeviceID, scope: AudioObjectPropertyScope, selector: AudioObjectPropertySelector,
        initial: Value, isValid: (Value) -> Bool
    ) -> [AudioControl<Value>]? {
        func read(_ element: AudioObjectPropertyElement) -> Levels.AudioProperty<AudioControl<Value>> {
            switch Levels.audioProperty(object: deviceID, selector: selector, scope: scope, element: element, initialValue: initial) {
            case .unsupported: return .unsupported
            case .failed: return .failed
            case .value(let value):
                guard isValid(value) else { return .failed }
                var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: element)
                var settable: DarwinBoolean = false
                let canSet = AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr && settable.boolValue
                return .value(AudioControl(element: element, value: value, canSet: canSet))
            }
        }
        switch read(kAudioObjectPropertyElementMain) {
        case .value(let control): return [control]
        case .failed: return nil
        case .unsupported: break
        }
        guard let count = Levels.readChannelCount(deviceID, scope: scope) else { return nil }
        let channels = (1...count).compactMap { element -> AudioControl<Value>? in
            guard case .value(let control) = read(element) else { return nil }
            return control
        }
        // A subset cannot prove that the device is muted or control all of its channels.
        return channels.count == count ? channels : nil
    }

    private static func commit<Value>(
        deviceID: AudioDeviceID, scope: AudioObjectPropertyScope, selector: AudioObjectPropertySelector,
        controls: [AudioControl<Value>], targets: [Value], matches: (Value, Value) -> Bool
    ) -> Bool {
        guard controls.allSatisfy(\.canSet) else { return false }
        return writeControls(originals: controls.map(\.value), targets: targets,
                             isSelected: { (scope == input ? inputDevice() : outputDevice()) == deviceID },
                             matches: matches, read: { index in
                                 guard case .value(let value) = Levels.audioProperty(
                                     object: deviceID, selector: selector, scope: scope, element: controls[index].element,
                                     initialValue: controls[index].value
                                 ) else { return nil }
                                 return value
                             }, write: { index, value in
                                 var value = value
                                 var address = AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: controls[index].element)
                                 return withUnsafePointer(to: &value) {
                                     AudioObjectSetPropertyData(deviceID, &address, 0, nil, UInt32(MemoryLayout<Value>.size), $0) == noErr
                                 }
                             })
    }

    static func writeControls<Value>(
        originals: [Value], targets: [Value], isSelected: () -> Bool = { true },
        matches: (Value, Value) -> Bool, read: (Int) -> Value?, write: (Int, Value) -> Bool
    ) -> Bool {
        var attempted = 0
        let verified = targets.indices.allSatisfy { index in
            guard isSelected() else { return false }
            attempted += 1
            let target = targets[index]
            guard write(index, target), let result = read(index) else { return false }
            return matches(result, target)
        }
        guard verified, isSelected() else {
            // Core Audio cannot atomically update all channels or lock the default device.
            for index in 0..<attempted { _ = write(index, originals[index]) }
            return false
        }
        return true
    }

    public static func displayLevel() -> SystemAVDisplayLevel? {
        let displays = Levels.onlineDisplays().filter { CGDisplayIsActive($0) != 0 }
        let ordered = displays.filter { CGDisplayIsBuiltin($0) != 0 }
            + displays.filter { $0 == CGMainDisplayID() && CGDisplayIsBuiltin($0) == 0 }
        for id in ordered {
            if let level = Levels.readDisplayBrightness(id) {
                return SystemAVDisplayLevel(displayID: id, level: level, canSetLevel: brightnessSetter() != nil)
            }
        }
        return nil
    }

    public static func setDisplayLevel(_ value: Double, displayID: CGDirectDisplayID) -> SystemAVDisplayLevel? {
        guard let value = Levels.normalizedLevel(value), let setter = brightnessSetter(),
              CGDisplayIsActive(displayID) != 0,
              let previous = Levels.readDisplayBrightness(displayID),
              setter(displayID, Float32(value)) == 0 else { return nil }
        guard let result = Levels.readDisplayBrightness(displayID), abs(result - value) <= 0.025 else {
            _ = setter(displayID, Float32(previous))
            return nil
        }
        return SystemAVDisplayLevel(displayID: displayID, level: result, canSetLevel: true)
    }

    private typealias BrightnessSetter = @convention(c) (CGDirectDisplayID, Float32) -> Int32

    private static func brightnessSetter() -> BrightnessSetter? {
        guard let symbol = Levels.displayServicesSymbol("DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(symbol, to: BrightnessSetter.self)
    }

    public static var microphoneUsageAvailable: Bool {
        if #available(macOS 14.4, *) { return true }
        return false
    }

    public static func otherMicrophoneIsInUse() -> Bool? {
        guard #available(macOS 14.4, *), let objects = AudioPlaybackMonitor.processObjects() else { return nil }
        return otherMicrophoneIsInUse(
            objects,
            currentPID: ProcessInfo.processInfo.processIdentifier,
            pid: AudioPlaybackMonitor.pid(of:),
            running: { object in
                guard case .value(let running) = Levels.audioProperty(
                    object: object, selector: kAudioProcessPropertyIsRunningInput,
                    scope: kAudioObjectPropertyScopeGlobal, initialValue: UInt32()
                ) else { return nil }
                return running != 0
            }
        )
    }

    static func otherMicrophoneIsInUse(
        _ objects: [AudioObjectID], currentPID: pid_t,
        pid: (AudioObjectID) -> pid_t?, running: (AudioObjectID) -> Bool?
    ) -> Bool? {
        var unknown = false
        for object in objects {
            let isRunning = running(object)
            if isRunning == false { continue }
            let process = pid(object)
            if process == currentPID { continue }
            guard process != nil, let isRunning else {
                unknown = true
                continue
            }
            if isRunning { return true }
        }
        return unknown ? nil : false
    }

    @MainActor
    public static func keyboardBacklight() -> Double? {
        guard let clientClass = keyboardBrightnessClientClass else { return nil }
        let idsSelector = NSSelectorFromString("copyKeyboardBacklightIDs")
        let levelSelector = NSSelectorFromString("backlightLevelForKeyboard:")
        guard let idsMethod = class_getInstanceMethod(clientClass, idsSelector),
              let idsEncoding = method_getTypeEncoding(idsMethod), String(cString: idsEncoding) == "@16@0:8",
              let levelMethod = class_getInstanceMethod(clientClass, levelSelector),
              let levelEncoding = method_getTypeEncoding(levelMethod), String(cString: levelEncoding) == "f24@0:8Q16"
        else { return nil }
        let client = clientClass.init()
        guard let ids = client.perform(idsSelector)?.takeRetainedValue() as? [NSNumber],
              ids.count == 1, let id = ids.first else { return nil }
        // The event does not identify a keyboard, so an ambiguous device list cannot supply a level.
        typealias Level = @convention(c) (AnyObject, Selector, UInt64) -> Float32
        let level = unsafeBitCast(method_getImplementation(levelMethod), to: Level.self)
        return Levels.normalizedLevel(Double(level(client, levelSelector, id.uint64Value)))
    }

    @MainActor
    private static let keyboardBrightnessClientClass: NSObject.Type? = {
        guard dlopen(
            "/System/Library/PrivateFrameworks/CoreBrightness.framework/CoreBrightness", RTLD_LAZY | RTLD_LOCAL
        ) != nil else { return nil }
        return NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type
    }()

    @MainActor
    public static func otherCameraIsInUse() -> Bool {
        let devices = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInWideAngleCamera, .external, .continuityCamera],
            mediaType: .video, position: .unspecified
        ).devices
        return devices.contains { $0.isConnected && !$0.isSuspended && $0.isInUseByAnotherApplication }
    }
}
